import Foundation
import FrontstageCore
import PencilKit
import Testing

@testable import Frontstage

/// Übernehmen aus der Anzeige (FR-6.6): welche Striche hinausgehen und was danach in der Stunde bleibt.
@MainActor struct InkCommitViewerTests {
  /// Anzeige der Testpräsentation (Folie 2 ausgeblendet → Seite 1 = erste, Seite 2 = dritte Folie) mit Notizen auf
  /// beiden gezeigten Folien und echtem Übernehmen über einen Graph-Ersatz.
  static func make(uploadErrors: [(any Error)?] = [nil]) async throws -> (
    ViewerModel, InMemoryPenNoteFiles, FakePresentationFiles, MaterialLinkRecord, first: Int, third: Int
  ) {
    let structure = try PresentationFixture.structure()
    let first = structure.slides[0].slideID
    let third = structure.slides[2].slideID
    let graph = FakePresentationFiles(
      eTags: ["\"{A},1\"", "\"{A},2\""], files: [try PresentationFixture.data()], uploadErrors: uploadErrors)
    let service = InkCommitService(
      files: graph, authorize: { _ in }, isOnline: { true },
      identify: { _ in OneDriveIdentifiers(driveID: "b!x", itemID: "01ABC") })
    let (model, files, _, link) = try await PresentationViewerTests.make(
      rendition: .fresh(try PresentationViewerTests.renditionFile(pages: 3), structure: structure),
      notes: [(index: 0, slideID: first), (index: 2, slideID: third)], inkCommits: service)
    await model.load()
    return (model, files, graph, link, first, third)
  }

  @Test("Erfolg: nur die Striche dieser Folie verlassen die Stunde, die anderen bleiben (FR-6.6)")
  func commitRemovesOnlyThatSlide() async throws {
    let (model, files, graph, link, first, third) = try await Self.make()
    #expect(model.presentation?.map.basis == .visibleSlides)
    #expect(model.inkCommitBlocker(.currentSlide) == nil)

    let result = await model.commitInk(.currentSlide, anchor: nil)

    #expect(result == .committed)
    #expect(await graph.uploads.count == 1)
    #expect(model.drawing(forPage: 0) == nil)
    #expect(model.drawing(forPage: 1) != nil)
    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    #expect(file.pages.compactMap(\.slideID) == [third])
    #expect(!file.pages.contains { $0.slideID == first })
    #expect(model.inkCommitBlocker(.currentSlide) == .noStrokes)
    #expect(model.isCommittingInk == false)
  }

  @Test("Review Focus 1: zweimal 412 → Fehler, Notizen der Stunde unverändert")
  func doubleConflictKeepsNotes() async throws {
    let (model, files, graph, link, first, third) = try await Self.make(
      uploadErrors: [GraphError.httpStatus(412), GraphError.httpStatus(412)])

    let result = await model.commitInk(.allSlides, anchor: nil)

    #expect(result == .failed(.conflict))
    #expect(await graph.uploads.count == 2)
    #expect(model.drawing(forPage: 0) != nil)
    #expect(model.drawing(forPage: 1) != nil)
    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    #expect(Set(file.pages.compactMap(\.slideID)) == [first, third])
  }

  @Test("Unsichere Karte: Übernehmen gesperrt mit Grund, nichts hochgeladen")
  func unreliableMapBlocksCommit() async throws {
    let structure = try PresentationFixture.structure()
    let graph = FakePresentationFiles(eTags: ["e"], files: [try PresentationFixture.data()])
    let service = InkCommitService(
      files: graph, authorize: { _ in }, isOnline: { true },
      identify: { _ in OneDriveIdentifiers(driveID: "b!x", itemID: "01ABC") })
    let (model, _, _, _) = try await PresentationViewerTests.make(
      rendition: .fresh(try PresentationViewerTests.renditionFile(pages: 5), structure: structure),
      notes: [(index: 0, slideID: nil)], inkCommits: service)
    await model.load()

    #expect(model.inkCommitBlocker(.allSlides) == .slidesUnclear)
    #expect(await model.commitInk(.allSlides, anchor: nil) == .failed(.slidesUnclear))
    #expect(await graph.uploads.isEmpty)
  }

  // MARK: Abschluss-Review

  /// Wie `make`, aber mit eigener Quelle der Fassungen und dem Zweitbildschirm.
  static func makeWithScreen(
    renditions: any PresentationRenditionProviding, notes: [(index: Int, slideID: Int?)]? = nil
  ) async throws -> (ViewerModel, InMemoryPenNoteFiles, SecondScreenState, MaterialLinkRecord, first: Int, third: Int) {
    let structure = try PresentationFixture.structure()
    let first = structure.slides[0].slideID
    let third = structure.slides[2].slideID
    let graph = FakePresentationFiles(eTags: ["\"{A},1\"", "\"{A},2\""], files: [try PresentationFixture.data()])
    let service = InkCommitService(
      files: graph, authorize: { _ in }, isOnline: { true },
      identify: { _ in OneDriveIdentifiers(driveID: "b!x", itemID: "01ABC") })
    let (model, files, screen, link) = try await PresentationViewerTests.make(
      rendition: .unavailable(.failed), notes: notes ?? [(index: 0, slideID: first), (index: 2, slideID: third)],
      inkCommits: service, renditions: renditions)
    await model.load()
    return (model, files, screen, link, first, third)
  }

  static func freshRendition() throws -> RenditionResult {
    .fresh(try PresentationViewerTests.renditionFile(pages: 3), structure: try PresentationFixture.structure())
  }

  /// Eine neue Fassung nach dem Übernehmen: andere Bytes als `freshRendition` (doppelte Seitengröße, gleiches Format).
  static func newerRendition() throws -> RenditionResult {
    let folder = try TestFolders.make(with: [
      "Unit 2 neu.pdf": TestDocuments.pdfData(pages: 3, size: PageSize(width: 1920, height: 1080))
    ])
    return .fresh(
      folder.appending(path: "Unit 2 neu.pdf", directoryHint: .notDirectory),
      structure: try PresentationFixture.structure())
  }

  /// Wartet (höchstens etwa 10 s), bis die Bedingung gilt.
  static func waitUntil(_ condition: @MainActor () -> Bool) async throws {
    for _ in 0..<2000 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(5))
    }
    Issue.record("Bedingung nicht erreicht")
  }

  @Test("Final Review I-2: übernommene Striche bleiben sichtbar, bis die neue Fassung geladen ist")
  func strokesStayUntilNewRendition() async throws {
    let gate = GatedRenditions(first: try Self.freshRendition())
    let (model, _, screen, _, _, _) = try await Self.makeWithScreen(renditions: gate)
    #expect(screen.material?.drawings[0]?.strokes.isEmpty == false)

    let task = Task { await model.commitInk(.currentSlide, anchor: nil) }
    try await Self.waitUntil { gate.isWaiting }

    // Die neue Fassung lädt noch: Striche weiter an Tablet und Zweitbildschirm, Zeichnen gesperrt.
    #expect(model.isCommittingInk)
    #expect(model.drawing(forPage: 0) != nil)
    #expect(screen.material?.drawings[0]?.strokes.isEmpty == false)

    gate.release(try Self.newerRendition())
    #expect(await task.value == .committed)
    // Erst jetzt in einem Schritt gewechselt: die Freihand steckt in der neuen Fassung, nicht mehr in der Stunde.
    #expect(model.drawing(forPage: 0) == nil)
    #expect(model.drawing(forPage: 1) != nil)
    #expect(screen.material?.drawings[0] == nil)
    #expect(screen.material?.drawings[1] != nil)
    #expect(model.committedInkAwaitsRendition == false)
  }

  /// Was das Neuladen nach dem Übernehmen liefert, ohne dass eine neue Fassung kommt.
  enum NoNewRendition: String, CaseIterable, Sendable {
    /// Keine Fassung.
    case unavailable
    /// Die alte aus dem Zwischenspeicher („Stand von …“; nach dem Übernehmen gibt es immer eine).
    case stale
    /// `.fresh`, aber mit dem alten eTag: dieselbe gespeicherte Datei.
    case freshWithOldETag
  }

  @Test(
    "Final Review I-2, Re-Review: keine neue Fassung → Striche in die gezeigte Fassung eingezeichnet, ruhiger Hinweis",
    arguments: NoNewRendition.allCases)
  func failedRefreshDrawsCommittedInkIntoRendition(_ outcome: NoNewRendition) async throws {
    let first = try Self.freshRendition()
    let renditions = FixedRenditions(first)
    let (model, _, screen, _, _, _) = try await Self.makeWithScreen(renditions: renditions)
    guard case .fresh(let oldURL, let structure) = first else { return }
    switch outcome {
    case .unavailable: renditions.result = .unavailable(.offline)
    case .stale:
      renditions.result = .stale(oldURL, fetchedAt: Date(timeIntervalSince1970: 1_800_000_000), structure: structure)
    case .freshWithOldETag: renditions.result = first
    }

    let result = await model.commitInk(.currentSlide, anchor: nil)

    #expect(result == .committed)
    #expect(model.committedInkAwaitsRendition)
    // Nicht mehr in der Stunde (kein Zurückschreiben beim nächsten Strich), aber als Teil der Fassung zu sehen.
    #expect(model.drawing(forPage: 0) == nil)
    #expect(model.document?.page(at: 0)?.annotations.isEmpty == false)
    #expect(model.document?.page(at: 1)?.annotations.isEmpty == true)
    #expect(model.document?.pageCount == 2)
    #expect(screen.material?.documentData == model.documentData)
    #expect(screen.material?.drawings[0] == nil)
    #expect(screen.material?.drawings[1] != nil)
    #expect(model.isCommittingInk == false)
  }

  @Test("T5-3: Seite an einem anderen Gerät geändert → übernommen, Hinweis, dass Striche in der Stunde blieben")
  func pageChangedElsewhereReportsNotesKept() async throws {
    let (model, files, _, link, first, third) = try await Self.makeWithScreen(
      renditions: FixedRenditions(try Self.freshRendition()))
    // Nach dem Laden schreibt ein anderes Gerät die Notiz der ersten Folie weiter.
    let stamp = Date(timeIntervalSince1970: 1_800_000_100)
    let size = PresentationViewerTests.pageSize
    try await files.put(
      PenNoteFile(
        lessonKey: TestKeys.tue8bEnglish, document: link.content.displayName, device: "other", updatedAt: stamp,
        pages: [
          PenNotePage(
            index: 0, width: size.width, height: size.height, drawing: TestDrawings.twoWords.dataRepresentation(),
            updatedAt: stamp, slideID: first),
          PenNotePage(
            index: 2, width: size.width, height: size.height, drawing: TestDrawings.word.dataRepresentation(),
            updatedAt: stamp, slideID: third),
        ]),
      for: link.reference)

    #expect(await model.commitInk(.currentSlide, anchor: nil) == .committedNotesKept)
  }

  @Test("T5-2: nur Notizen ohne Folienkennung → Übernehmen gesperrt mit Grund")
  func notesWithoutSlideIDBlockCommit() async throws {
    let (model, _, _, _, _, _) = try await Self.makeWithScreen(
      renditions: FixedRenditions(try Self.freshRendition()), notes: [(index: 0, slideID: nil)])

    #expect(model.presentation?.map.isReliable == true)
    #expect(model.drawing(forPage: 0) != nil)
    #expect(model.inkCommitBlocker(.currentSlide) == .noStrokes)
    #expect(model.inkCommitBlocker(.allSlides) == .noStrokes)
  }
}

/// Fassungen der Reihe nach: der erste Abruf sofort, jeder weitere wartet, bis der Test ihn freigibt.
@MainActor final class GatedRenditions: PresentationRenditionProviding {
  private let first: RenditionResult
  private var calls = 0
  private var released: RenditionResult?
  private(set) var isWaiting = false

  init(first: RenditionResult) { self.first = first }

  func release(_ result: RenditionResult) { released = result }

  func rendition(for reference: MaterialReference) async -> RenditionResult {
    calls += 1
    if calls == 1 { return first }
    isWaiting = true
    defer { isWaiting = false }
    while true {
      if let released { return released }
      try? await Task.sleep(for: .milliseconds(5))
    }
  }
}
