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
}
