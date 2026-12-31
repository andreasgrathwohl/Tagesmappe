import Foundation
import FrontstageCore
import PencilKit
import Testing

@testable import Frontstage

/// Übernehmen-Ersatz: zeichnet die Striche auf und antwortet der Reihe nach; mit `holds` wartet er bis `release()` oder
/// bis zum Abbruch.
@MainActor final class FakeInkCommitter: InkCommitting {
  var results: [InkCommitResult]
  var access: InkCommitFailure?
  var holds = false
  private(set) var commits: [[Int]] = []
  private(set) var isHolding = false

  init(_ results: [InkCommitResult] = [.committed]) { self.results = results }

  func release() { holds = false }

  func commit(_ inks: [SlideInk], to reference: MaterialReference, anchor: AuthPresentationAnchor?) async
    -> InkCommitResult
  {
    commits.append(inks.map(\.slideID))
    while holds {
      isHolding = true
      if Task.isCancelled { return .failed(.failed) }
      try? await Task.sleep(for: .milliseconds(5))
    }
    isHolding = false
    return results.count > 1 ? results.removeFirst() : results[0]
  }

  func ensureAccess(anchor: AuthPresentationAnchor?) async -> InkCommitFailure? { access }
}

/// Direktes Speichern neuer Striche in die Präsentation (ADR-0026, FR-6.6).
@MainActor struct InkAutoSaverTests {
  /// Swift-Hinweis: Verschachtelte Typen erben `@MainActor` nicht vom äußeren; ohne eigene Angabe verbietet Swift 6 den
  /// Aufruf von `slideIDsInNotes()` aus den Tests.
  @MainActor struct Setup {
    let saver: InkAutoSaver
    let store: DataStore
    let link: MaterialLinkRecord
    let files: InMemoryPenNoteFiles
    let committer: FakeInkCommitter
    let defaults: UserDefaults
    let first: Int
    let third: Int

    func slideIDsInNotes() async -> Set<Int> {
      guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else { return [] }
      return Set(file.pages.compactMap(\.slideID))
    }
  }

  /// Zuordnung mit Notizen auf der ersten und dritten Folie; direktes Speichern ist an.
  static func make(
    _ results: [InkCommitResult] = [.committed], rendition: RenditionResult? = nil, openLimit: Duration = .seconds(8)
  ) async throws -> Setup {
    let structure = try PresentationFixture.structure()
    let first = structure.slides[0].slideID
    let third = structure.slides[2].slideID
    let store = try makeStore()
    let link = try store.assign(TestFiles.reference("Unit 2.pptx"), to: TestKeys.tue8bEnglish)
    let files = InMemoryPenNoteFiles()
    let stamp = Date(timeIntervalSince1970: 1_800_000_000)
    let size = PresentationViewerTests.pageSize
    let pages = [(0, first), (2, third)].map { index, slideID in
      PenNotePage(
        index: index, width: size.width, height: size.height, drawing: TestDrawings.word.dataRepresentation(),
        updatedAt: stamp, slideID: slideID)
    }
    try await files.put(
      PenNoteFile(
        lessonKey: TestKeys.tue8bEnglish, document: link.content.displayName, device: "test", updatedAt: stamp, pages: pages),
      for: link.reference)
    let fresh = RenditionResult.fresh(try PresentationViewerTests.renditionFile(pages: 3), structure: structure)
    let committer = FakeInkCommitter(results)
    let defaults = try #require(UserDefaults(suiteName: "ink-auto-save-\(UUID().uuidString)"))
    let saver = InkAutoSaver(
      store: store, files: files, renditions: FixedRenditions(rendition ?? fresh), committer: committer,
      defaults: defaults, openLimit: openLimit)
    saver.setPreference(.on)
    return Setup(
      saver: saver, store: store, link: link, files: files, committer: committer, defaults: defaults, first: first,
      third: third)
  }

  @Test("Nur die beschriebene Folie wird gespeichert; ältere Notizen bleiben in der Stunde")
  func savesOnlyMarkedSlides() async throws {
    let setup = try await Self.make()
    setup.saver.mark(setup.link.id, slideID: setup.first)

    await setup.saver.processPending()

    #expect(setup.committer.commits == [[setup.first]])
    #expect(await setup.slideIDsInNotes() == [setup.third])
    #expect(setup.saver.pending.isEmpty)
    #expect(setup.saver.status == .saved(name: "Unit 2.pptx"))
    // Das Notiz-PDF folgt dem neuen Stand der Stunde.
    #expect(await setup.files.pdfWriteCount == 1)
  }

  @Test("Fehler: Notizen und Auftrag bleiben, der nächste Versuch speichert; derselbe Grund erscheint nur einmal")
  func failureKeepsNotesAndOrder() async throws {
    let setup = try await Self.make([.failed(.locked), .failed(.locked), .committed])
    setup.saver.mark(setup.link.id, slideID: setup.first)

    await setup.saver.processPending()
    #expect(setup.saver.status == .waiting(name: "Unit 2.pptx", .locked))
    #expect(setup.saver.isWaiting(setup.link.id))
    #expect(await setup.slideIDsInNotes() == [setup.first, setup.third])

    await setup.saver.processPending()
    #expect(setup.saver.status == nil)

    await setup.saver.processPending()
    #expect(setup.saver.pending.isEmpty)
    #expect(await setup.slideIDsInNotes() == [setup.third])
  }

  @Test("Aufträge und Einstellung überstehen das Beenden der App")
  func pendingSurvivesRestart() async throws {
    let setup = try await Self.make()
    setup.saver.mark(setup.link.id, slideID: setup.third)

    let restarted = InkAutoSaver(
      store: setup.store, files: setup.files, renditions: FixedRenditions(.unavailable(.offline)),
      committer: setup.committer, defaults: setup.defaults)

    #expect(restarted.preference == .on)
    #expect(restarted.pending == [setup.link.id: [setup.third]])
    await restarted.processPending()
    #expect(restarted.status == .waiting(name: "Unit 2.pptx", .offline))
    #expect(setup.committer.commits.isEmpty)
  }

  @Test("Offene Anzeige: nichts wird gespeichert, bis sie zu ist")
  func openViewerBlocksSaving() async throws {
    let setup = try await Self.make()
    setup.saver.beginEditing(setup.link.id)
    setup.saver.mark(setup.link.id, slideID: setup.first)

    await setup.saver.processPending()
    #expect(setup.committer.commits.isEmpty)
    #expect(setup.saver.isWaiting(setup.link.id) == false)

    setup.saver.endEditing(setup.link.id)
    await setup.saver.processPending()
    #expect(setup.committer.commits == [[setup.first]])
  }

  @Test("Wieder öffnen während des Speicherns: höchstens die Frist warten, dann abbrechen; der Auftrag bleibt")
  func reopeningAbortsSlowSave() async throws {
    let setup = try await Self.make(openLimit: .milliseconds(50))
    setup.committer.holds = true
    setup.saver.mark(setup.link.id, slideID: setup.first)
    let saving = Task { await setup.saver.processPending() }
    try await InkCommitViewerTests.waitUntil { setup.committer.isHolding }

    setup.saver.beginEditing(setup.link.id)
    await setup.saver.waitBeforeOpening(setup.link.id)
    await saving.value

    #expect(setup.saver.pending == [setup.link.id: [setup.first]])
    #expect(setup.saver.status == nil)
    #expect(await setup.slideIDsInNotes() == [setup.first, setup.third])
  }

  @Test("Ausradiert, Zuordnung weg oder Seiten unklar: nichts Falsches wird geschrieben")
  func nothingToSaveAndUnclearSlides() async throws {
    // Auf der gemerkten Folie steht nichts mehr.
    let erased = try await Self.make()
    erased.saver.mark(erased.link.id, slideID: 99_999)
    await erased.saver.processPending()
    #expect(erased.committer.commits.isEmpty)
    #expect(erased.saver.pending.isEmpty)
    #expect(erased.saver.status == nil)

    // Die Zuordnung gibt es nicht mehr.
    erased.saver.mark(UUID(), slideID: 256)
    await erased.saver.processPending()
    #expect(erased.saver.pending.isEmpty)

    // Fassung und Folien passen nicht zusammen: nicht raten.
    let unclear = try await Self.make(
      rendition: .fresh(
        try PresentationViewerTests.renditionFile(pages: 5), structure: try PresentationFixture.structure()))
    unclear.saver.mark(unclear.link.id, slideID: unclear.first)
    await unclear.saver.processPending()
    #expect(unclear.committer.commits.isEmpty)
    #expect(unclear.saver.status == .waiting(name: "Unit 2.pptx", .slidesUnclear))
  }

  @Test("Einmalige Frage: ohne Antwort wird gemerkt, aber nicht gespeichert; „aus“ verwirft die Aufträge")
  func undecidedAsksAndOffClears() async throws {
    let setup = try await Self.make()
    setup.saver.setPreference(.undecided)
    #expect(setup.saver.needsDecision == false)
    setup.saver.mark(setup.link.id, slideID: setup.first)
    #expect(setup.saver.needsDecision)
    await setup.saver.processPending()
    #expect(setup.committer.commits.isEmpty)

    setup.saver.setPreference(.off)
    #expect(setup.saver.pending.isEmpty)
    setup.saver.mark(setup.link.id, slideID: setup.first)
    #expect(setup.saver.pending.isEmpty)
    #expect(await setup.slideIDsInNotes() == [setup.first, setup.third])
  }

  #if os(iOS)
    @Test("Anzeige: Zeichnen merkt die Folie, Übernehmen von Hand erledigt den Auftrag")
    func viewerMarksAndResolves() async throws {
      let setup = try await Self.make()
      let notes = PenNoteStore(
        link: setup.link, files: setup.files, fallback: setup.store, saveDelay: .milliseconds(10))
      let fresh = RenditionResult.fresh(
        try PresentationViewerTests.renditionFile(pages: 3), structure: try PresentationFixture.structure())
      let model = ViewerModel(
        link: setup.link, notes: notes, fileReader: StubReader(data: Data(), error: StubError.unresolvable),
        files: setup.files, secondScreen: SecondScreenState(),
        presentation: PresentationViewerSource(
          renditions: FixedRenditions(fresh), inkCommits: setup.committer, inkAutoSaver: setup.saver))
      await model.load()

      // Folie 2 ist ausgeblendet: Seite 2 der Anzeige ist die dritte Folie.
      model.drawingChanged(TestDrawings.twoWords, pageIndex: 1)
      #expect(setup.saver.pending == [setup.link.id: [setup.third]])

      #expect(await model.commitInk(.slides([setup.third]), anchor: nil) == .committed)
      #expect(setup.committer.commits == [[setup.third]])
      #expect(setup.saver.pending.isEmpty)
      #expect(await setup.slideIDsInNotes() == [setup.first])
    }
  #endif
}

/// Geschlossene Anzeigen, die im Hintergrund noch schreiben.
@MainActor struct ViewerClosingsTests {
  @MainActor private final class Log {
    var entries: [String] = []
  }

  @Test("Wieder öffnen wartet auf das Schreiben; zweimal schließen läuft nacheinander")
  func waitsForRunningClose() async throws {
    let closings = ViewerClosings()
    let id = UUID()
    let log = Log()
    closings.run(id) {
      try? await Task.sleep(for: .milliseconds(30))
      log.entries.append("first")
    }
    closings.run(id) { log.entries.append("second") }

    await closings.wait(for: UUID())
    #expect(log.entries.isEmpty)
    await closings.wait(for: id)
    #expect(log.entries == ["first", "second"])
  }
}
