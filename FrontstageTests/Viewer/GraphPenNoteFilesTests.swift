import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Stiftnotizen neben direkt gewähltem OneDrive-Material über Graph (FR-3.5, ADR-0011, ADR-0022).
@MainActor @Suite struct GraphPenNoteFilesTests {
  let drive = FakeDirectOneDrive()
  let staging = FileManager.default.temporaryDirectory.appending(
    path: "direct-pen-notes-\(UUID().uuidString)", directoryHint: .isDirectory)
  let cache = FileManager.default.temporaryDirectory.appending(
    path: "direct-pen-notes-cache-\(UUID().uuidString)", directoryHint: .isDirectory)
  let notesFolder = "Englisch/Arbeitsblatt Vokabeln.frontstage-notizen"

  private func sut() -> GraphPenNoteFiles {
    GraphPenNoteFiles(client: drive, stagingRoot: staging, lastKnown: DirectPenNoteCache(directory: cache))
  }

  /// Legt das Arbeitsblatt in OneDrive an und liefert den direkten Verweis darauf.
  private func worksheet() -> MaterialReference {
    let id = drive.addFile("Englisch/Arbeitsblatt Vokabeln.pdf", data: Data("original".utf8))
    return DirectOneDrive.reference(
      driveID: FakeDirectOneDrive.driveID, itemID: id, name: "Arbeitsblatt Vokabeln.pdf",
      parentPath: "/drive/root:/Englisch")!
  }

  @Test("Schreiben legt die Stunden-Datei im Notiz-Ordner an; das Original wird nie hochgeladen (AK-13, FR-3.4)")
  func writeCreatesLessonFile() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    _ = try await sut().write(
      TestFiles.note(key, pages: [0]), changedPages: [0], moves: [], reference: reference, key: key)
    #expect(drive.files[notesFolder + "/2026-11-17_8b_englisch_1.json"] != nil)
    #expect(drive.files["Englisch/Arbeitsblatt Vokabeln.pdf"] == Data("original".utf8))
    #expect(!drive.uploadedPaths.contains("Arbeitsblatt Vokabeln.pdf"))
    guard case .notes(let read, _) = await sut().read(reference, key: key) else { Issue.record(); return }
    #expect(read.pages.map(\.index) == [0])
    // Der temporäre Spiegel ist wieder weg.
    let left = (try? FileManager.default.contentsOfDirectory(atPath: staging.path(percentEncoded: false))) ?? []
    #expect(left.isEmpty)
  }

  @Test("Zweites Schreiben liest OneDrive neu und behält die Seite des anderen Geräts (Review Focus 6)")
  func secondWriteKeepsForeignPage() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    _ = try await sut().write(
      TestFiles.note(key, pages: [1]), changedPages: [1], moves: [], reference: reference, key: key)
    let written = try await sut().write(
      TestFiles.note(key, pages: [0]), changedPages: [0], moves: [], reference: reference, key: key)
    #expect(written.pages.map(\.index) == [0, 1])
  }

  @Test("Notiz-PDF wird neben dem Dokument hochgeladen und wieder entfernt")
  func pdfUploadAndRemove() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    try await sut().writePDF(Data("notes-pdf".utf8), reference: reference, key: key)
    let paths = try #require(await sut().existingNotesPaths(for: reference))
    let pdfs = paths.filter { !$0.contains("/") }
    #expect(pdfs.count == 1)
    #expect(drive.files["Englisch/" + pdfs[0]] == Data("notes-pdf".utf8))
    try await sut().removePDF(reference: reference, key: key)
    #expect(drive.files["Englisch/" + pdfs[0]] == nil)
    #expect(drive.files["Englisch/Arbeitsblatt Vokabeln.pdf"] != nil)
  }

  @Test("Schieben benennt die Stunden-Datei in OneDrive um (AK-22)")
  func moveRenamesLessonFile() async throws {
    let reference = worksheet()
    let from = TestKeys.tue8bEnglish
    let to = TestKeys.thu8bEnglish
    _ = try await sut().write(
      TestFiles.note(from, pages: [0]), changedPages: [0], moves: [], reference: reference, key: from)
    let existing = try #require(await sut().existingNotesPaths(for: reference))
    let plan = PenNoteRelocation.planMove(
      documentFileName: "Arbeitsblatt Vokabeln.pdf", from: from, to: to, existing: existing)
    try await sut().apply(plan, from: reference, to: reference, combine: { $0 + $1 })
    #expect(await sut().read(reference, key: from) == .none)
    guard case .notes(let moved, _) = await sut().read(reference, key: to) else { Issue.record(); return }
    #expect(moved.lessonKey == to.storageText)
    #expect(drive.files[notesFolder + "/2026-11-17_8b_englisch_1.json"] == nil)
  }

  @Test("Ohne Zustimmung zu Files.ReadWrite oder bei 403 → notWritable (Ersatz in den App-Daten)")
  func missingConsentIsNotWritable() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    let failures: [any Error] = [MicrosoftAccountError.interactionRequired, GraphError.httpStatus(403)]
    for failure in failures {
      drive.writeFailure = failure
      await #expect(throws: PenNoteWriteError.notWritable) {
        _ = try await sut().write(
          TestFiles.note(key, pages: [0]), changedPages: [0], moves: [], reference: reference, key: key)
      }
    }
  }

  @Test("Ohne Zustimmung oder bei 403 beginnt die Stunde leer: Zeichnen bleibt möglich (AK-102)")
  func missingConsentReadsNone() async throws {
    let reference = worksheet()
    let failures: [any Error] = [MicrosoftAccountError.interactionRequired, GraphError.httpStatus(403)]
    for failure in failures {
      drive.failure = failure
      #expect(await sut().read(reference, key: TestKeys.tue8bEnglish) == .none)
    }
  }

  @Test("Offline: der zuletzt bekannte Stand; nach dem Schieben kein alter Stand mehr (NFR-1)")
  func offlineReadsLastKnown() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    _ = try await sut().write(
      TestFiles.note(key, pages: [0, 2]), changedPages: [0, 2], moves: [], reference: reference, key: key)
    drive.failure = URLError(.notConnectedToInternet)
    guard case .notes(let known, _) = await sut().read(reference, key: key) else { Issue.record(); return }
    #expect(known.pages.map(\.index) == [0, 2])

    drive.failure = nil
    let existing = try #require(await sut().existingNotesPaths(for: reference))
    let plan = PenNoteRelocation.planMove(
      documentFileName: "Arbeitsblatt Vokabeln.pdf", from: key, to: TestKeys.thu8bEnglish, existing: existing)
    try await sut().apply(plan, from: reference, to: reference, combine: { $0 + $1 })
    drive.failure = URLError(.notConnectedToInternet)
    #expect(await sut().read(reference, key: key) == .none)
  }

  @Test("Offline ohne bekannten Stand: Stunde beginnt leer, Schreiben scheitert vorläufig")
  func offlineStartsEmptyAndWriteFails() async throws {
    let reference = worksheet()
    let key = TestKeys.tue8bEnglish
    drive.failure = URLError(.notConnectedToInternet)
    #expect(await sut().read(reference, key: key) == .none)
    await #expect(throws: PenNoteWriteError.failed) {
      _ = try await sut().write(
        TestFiles.note(key, pages: [0]), changedPages: [0], moves: [], reference: reference, key: key)
    }
  }

  @Test("Dokument in OneDrive gelöscht: keine Notizen bekannt")
  func missingDocumentReadsNone() async throws {
    let reference = worksheet()
    drive.remove(itemID: reference.oneDriveItemID!)
    #expect(await sut().read(reference, key: TestKeys.tue8bEnglish) == .none)
  }
}
