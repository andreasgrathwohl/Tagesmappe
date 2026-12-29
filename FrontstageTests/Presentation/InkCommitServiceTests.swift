import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Graph-Ersatz für das Übernehmen: liefert eTag und Präsentation je Abruf der Reihe nach, zeichnet die Uploads auf und
/// antwortet je Upload mit dem nächsten vorgegebenen Fehler (`nil` = Erfolg).
actor FakePresentationFiles: PresentationFileWriting {
  private var eTags: [String]
  private var files: [Data]
  private var uploadErrors: [(any Error)?]
  private let offline: Bool
  private(set) var uploads: [(data: Data, ifMatch: String)] = []
  private var eTagCalls = 0
  private var fileCalls = 0

  init(eTags: [String], files: [Data], uploadErrors: [(any Error)?] = [nil], offline: Bool = false) {
    self.eTags = eTags
    self.files = files
    self.uploadErrors = uploadErrors
    self.offline = offline
  }

  func itemETag(driveID: String, itemID: String) throws -> String? {
    if offline { throw URLError(.notConnectedToInternet) }
    defer { eTagCalls += 1 }
    return eTags[min(eTagCalls, eTags.count - 1)]
  }

  func presentationFile(driveID: String, itemID: String) throws -> Data {
    if offline { throw URLError(.notConnectedToInternet) }
    defer { fileCalls += 1 }
    return files[min(fileCalls, files.count - 1)]
  }

  func replaceContent(_ data: Data, driveID: String, itemID: String, ifMatch: String) throws {
    let error = uploadErrors.isEmpty ? nil : uploadErrors.removeFirst()
    uploads.append((data, ifMatch))
    if let error { throw error }
  }
}

/// Erfundene Testpräsentation (3 Folien „Folie 1“ bis „Folie 3“, Folie 2 ausgeblendet) aus den Kern-Tests.
enum PresentationFixture {
  static func data() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    // Datei, Presentation, FrontstageTests -> Repo-Wurzel
    for _ in 0..<3 { url.deleteLastPathComponent() }
    url.append(path: "Packages/FrontstageCore/Tests/FrontstageCoreTests/Resources/Praesentation-Test.pptx")
    return try Data(contentsOf: url)
  }

  /// Dieselbe Präsentation mit einem zusätzlichen Teil – steht für eine Änderung am Mac.
  static func editedElsewhere() throws -> Data {
    var package = try OPCPackage(data: data())
    package.set(Data("<edit/>".utf8), for: "docProps/edited-elsewhere.xml")
    return try package.serialized()
  }

  static func structure() throws -> PresentationStructure {
    try PresentationStructure.read(OPCPackage(data: data()))
  }

  /// Ein Strich von 3 cm × 4 cm nach 13 cm × 9 cm.
  static func ink(slideID: Int) -> SlideInk {
    SlideInk(
      slideID: slideID,
      strokes: [
        InkStroke(
          points: [InkPoint(x: 3, y: 4, pressure: 0.5), InkPoint(x: 13, y: 9, pressure: 0.5)], colorHex: "#1F4E79",
          widthCM: 0.1, isHighlighter: false)
      ],
      fallbackPNG: InkStrokeConversion.transparentPixelPNG)
  }
}

@MainActor struct InkCommitServiceTests {
  static let reference = MaterialReference(
    folderGrantName: "Unterricht", relativePath: "Englisch/Unit 2.pptx", displayName: "Unit 2.pptx",
    fileKind: .presentation, oneDriveItemID: "01ABC", oneDriveDriveID: "b!x")

  static func service(_ files: FakePresentationFiles, online: Bool = true, authorized: Bool = true) -> InkCommitService {
    InkCommitService(
      files: files,
      authorize: { _ in if !authorized { throw MicrosoftAccountError.interactionRequired } },
      isOnline: { online }, identify: { _ in nil })
  }

  @Test("Übernehmen: aktuelle Präsentation mit Freihand hochgeladen, If-Match mit dem eTag vor dem Laden (FR-6.6)")
  func commitUploadsInkWithETag() async throws {
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let files = FakePresentationFiles(eTags: ["\"{A},1\""], files: [try PresentationFixture.data()])

    let result = await Self.service(files).commit(
      [PresentationFixture.ink(slideID: slideID)], to: Self.reference, anchor: nil)

    #expect(result == .committed)
    let uploads = await files.uploads
    #expect(uploads.count == 1)
    #expect(uploads.first?.ifMatch == "\"{A},1\"")
    let written = try OPCPackage(data: try #require(uploads.first?.data))
    #expect(written.partNames.contains("ppt/ink/ink1.xml"))
  }

  @Test("Review Focus 1: 412 → neu laden, zweiter Versuch enthält die Änderung vom Mac und die Freihand")
  func commitRetriesOnConflictWithFreshFile() async throws {
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let files = FakePresentationFiles(
      eTags: ["\"{A},1\"", "\"{A},2\""], files: [try PresentationFixture.data(), try PresentationFixture.editedElsewhere()],
      uploadErrors: [GraphError.httpStatus(412), nil])

    let result = await Self.service(files).commit(
      [PresentationFixture.ink(slideID: slideID)], to: Self.reference, anchor: nil)

    #expect(result == .committed)
    let uploads = await files.uploads
    #expect(uploads.map(\.ifMatch) == ["\"{A},1\"", "\"{A},2\""])
    let second = try OPCPackage(data: try #require(uploads.last?.data))
    #expect(second.partNames.contains("docProps/edited-elsewhere.xml"))
    #expect(second.partNames.contains("ppt/ink/ink1.xml"))
  }

  @Test("Zweimal 412 → Konflikt, kein dritter Versuch")
  func secondConflictFails() async throws {
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let files = FakePresentationFiles(
      eTags: ["\"{A},1\"", "\"{A},2\""], files: [try PresentationFixture.data()],
      uploadErrors: [GraphError.httpStatus(412), GraphError.httpStatus(412), nil])

    let result = await Self.service(files).commit(
      [PresentationFixture.ink(slideID: slideID)], to: Self.reference, anchor: nil)

    #expect(result == .failed(.conflict))
    #expect(await files.uploads.count == 2)
  }

  @Test("Offline, ohne Berechtigung, gesperrt, Folie fehlt: Fehler mit Grund, nichts hochgeladen bzw. kein Erfolg")
  func failuresAreReported() async throws {
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let data = try PresentationFixture.data()
    let ink = [PresentationFixture.ink(slideID: slideID)]

    let offline = FakePresentationFiles(eTags: ["e"], files: [data])
    #expect(await Self.service(offline, online: false).commit(ink, to: Self.reference, anchor: nil) == .failed(.offline))
    let dropped = FakePresentationFiles(eTags: ["e"], files: [data], offline: true)
    #expect(await Self.service(dropped).commit(ink, to: Self.reference, anchor: nil) == .failed(.offline))
    let denied = FakePresentationFiles(eTags: ["e"], files: [data])
    #expect(
      await Self.service(denied, authorized: false).commit(ink, to: Self.reference, anchor: nil)
        == .failed(.notAuthorized))
    #expect(await denied.uploads.isEmpty)
    let locked = FakePresentationFiles(eTags: ["e"], files: [data], uploadErrors: [GraphError.httpStatus(423)])
    #expect(await Self.service(locked).commit(ink, to: Self.reference, anchor: nil) == .failed(.locked))
    let missing = FakePresentationFiles(eTags: ["e"], files: [data])
    #expect(
      await Self.service(missing).commit([PresentationFixture.ink(slideID: 99_999)], to: Self.reference, anchor: nil)
        == .failed(.slideMissing))
    #expect(await missing.uploads.isEmpty)
  }

  @Test("Wiederholung nach einem Abbruch: dieselbe Freihand wird nicht noch einmal angefügt (ADR-0026)")
  func repeatedCommitDoesNotDuplicate() async throws {
    let structure = try PresentationFixture.structure()
    let first = PresentationFixture.ink(slideID: structure.slides[0].slideID)
    let third = PresentationFixture.ink(slideID: structure.slides[2].slideID)
    let withFirst = try InkCommitService.applying(try PresentationFixture.data(), [first])

    // Alles schon da: Erfolg ohne Hochladen.
    let done = FakePresentationFiles(eTags: ["e"], files: [withFirst])
    #expect(await Self.service(done).commit([first], to: Self.reference, anchor: nil) == .committed)
    #expect(await done.uploads.isEmpty)

    // Nur die fehlende Folie kommt dazu.
    let partly = FakePresentationFiles(eTags: ["e"], files: [withFirst])
    #expect(await Self.service(partly).commit([first, third], to: Self.reference, anchor: nil) == .committed)
    let written = try OPCPackage(data: try #require(await partly.uploads.first?.data))
    #expect(written.partNames.filter { $0.hasPrefix("ppt/ink/ink") }.count == 2)
  }

  @Test("Berechtigung im Voraus: offline, abgelehnt, erteilt")
  func ensureAccessReportsReason() async throws {
    let files = FakePresentationFiles(eTags: ["e"], files: [])
    #expect(await Self.service(files, online: false).ensureAccess(anchor: nil) == .offline)
    #expect(await Self.service(files, authorized: false).ensureAccess(anchor: nil) == .notAuthorized)
    #expect(await Self.service(files).ensureAccess(anchor: nil) == nil)
  }

  @Test("Selbstprüfung vor dem Hochladen: gültiges Ergebnis besteht, verstümmeltes oder ohne Folie wird abgelehnt")
  func selfCheckRejectsBrokenOutput() throws {
    let data = try PresentationFixture.data()
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let original = Set(try OPCPackage(data: data).partNames)
    let written = try InkCommitService.applying(data, [PresentationFixture.ink(slideID: slideID)])

    try InkCommitService.selfCheck(written, originalParts: original, slideIDs: [slideID])
    #expect(throws: OPCError.self) {
      try InkCommitService.selfCheck(written.prefix(written.count / 2), originalParts: original, slideIDs: [slideID])
    }
    #expect(throws: OPCError.self) {
      try InkCommitService.selfCheck(written, originalParts: original, slideIDs: [99_999])
    }
    #expect(throws: OPCError.self) {
      try InkCommitService.selfCheck(written, originalParts: original.union(["ppt/gone.xml"]), slideIDs: [slideID])
    }
  }

  @Test("Selbstprüfung scheitert → nichts hochgeladen, Fehler „nicht ergänzbar“")
  func failedSelfCheckUploadsNothing() async throws {
    let slideID = try #require(try PresentationFixture.structure().slides.first?.slideID)
    let files = FakePresentationFiles(eTags: ["e"], files: [try PresentationFixture.data()])
    let service = InkCommitService(
      files: files, authorize: { _ in }, isOnline: { true }, identify: { _ in nil },
      apply: { data, _ in
        try InkCommitService.selfCheck(data.prefix(64), originalParts: [], slideIDs: [])
        return data
      })

    let result = await service.commit([PresentationFixture.ink(slideID: slideID)], to: Self.reference, anchor: nil)

    #expect(result == .failed(.unreadablePresentation))
    #expect(await files.uploads.isEmpty)
  }
}
