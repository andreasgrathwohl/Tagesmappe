import Foundation
import FrontstageCore
import PDFKit
import PencilKit
import Testing

@testable import Frontstage

/// Fassung mit festem Ergebnis.
@MainActor final class FixedRenditions: PresentationRenditionProviding {
  var result: RenditionResult

  init(_ result: RenditionResult) { self.result = result }

  func rendition(for reference: MaterialReference) async -> RenditionResult { result }
}

@MainActor struct PresentationViewerTests {
  /// Zahl der Striche einer gespeicherten Zeichnung.
  /// Swift-Hinweis: `PKDrawing.dataRepresentation()` ist nicht deterministisch – zwei gleich gebaute Zeichnungen
  /// ergeben verschiedene Bytes. Wie in `PenNoteStoreTests` wird deshalb über die Strichzahl verglichen.
  static func strokeCount(_ data: Data?) -> Int? {
    data.flatMap { try? PKDrawing(data: $0) }?.strokes.count
  }

  static let slideSize = SlideSize(width: 12_192_000, height: 6_858_000)
  static let pageSize = PageSize(width: 960, height: 540)

  static func slide(_ id: Int, hidden: Bool = false) -> PresentationSlide {
    PresentationSlide(slideID: id, partName: "ppt/slides/slide\(id).xml", isHidden: hidden, speakerNote: nil)
  }

  /// Fassung mit `pages` Seiten als Datei (wie aus dem Zwischenspeicher).
  static func renditionFile(pages: Int) throws -> URL {
    let folder = try TestFolders.make(with: ["Unit 2.pdf": TestDocuments.pdfData(pages: pages, size: pageSize)])
    return folder.appending(path: "Unit 2.pdf", directoryHint: .notDirectory)
  }

  /// Anzeige einer erfundenen Präsentation „Unit 2.pptx“ mit Notizseiten (Index, Folienkennung).
  static func make(
    rendition: RenditionResult, notes: [(index: Int, slideID: Int?)] = [], inkCommits: (any InkCommitting)? = nil,
    renditions: (any PresentationRenditionProviding)? = nil
  ) async throws -> (ViewerModel, InMemoryPenNoteFiles, SecondScreenState, MaterialLinkRecord) {
    let store = try makeStore()
    let link = try store.assign(TestFiles.reference("Unit 2.pptx"), to: TestKeys.tue8bEnglish)
    let files = InMemoryPenNoteFiles()
    if !notes.isEmpty {
      let stamp = Date(timeIntervalSince1970: 1_800_000_000)
      let file = PenNoteFile(
        lessonKey: TestKeys.tue8bEnglish, document: link.content.displayName, device: "test", updatedAt: stamp,
        pages: notes.map {
          PenNotePage(
            index: $0.index, width: pageSize.width, height: pageSize.height,
            drawing: TestDrawings.word.dataRepresentation(), updatedAt: stamp, slideID: $0.slideID)
        })
      try await files.put(file, for: link.reference)
    }
    let screen = SecondScreenState()
    let penNotes = PenNoteStore(link: link, files: files, fallback: store, saveDelay: .milliseconds(10))
    let model = ViewerModel(
      link: link, notes: penNotes, fileReader: StubReader(data: Data(), error: StubError.unresolvable), files: files,
      secondScreen: screen,
      presentation: PresentationViewerSource(
        renditions: renditions ?? FixedRenditions(rendition), inkCommits: inkCommits))
    return (model, files, screen, link)
  }

  @Test("Review Focus 2: Notiz auf Folie 3 bleibt nach Einfügen davor auf Folie 3, verwaiste wird gezählt (FR-6.5)")
  func noteFollowsSlideAfterInsertion() async throws {
    // Vorher 256, 257, 258; am Mac vorn Folie 300 eingefügt. Notiz auf Folie 258 (vorher Seite 3) und eine auf
    // einer inzwischen gelöschten Folie 999.
    let after = PresentationStructure(
      slides: [Self.slide(300), Self.slide(256), Self.slide(257), Self.slide(258)], slideSize: Self.slideSize)
    let (model, _, screen, _) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 4), structure: after),
      notes: [(index: 2, slideID: 258), (index: 1, slideID: 999)])

    await model.load()

    #expect(model.phase == .ready)
    #expect(model.drawing(forPage: 3) != nil)
    #expect(model.drawing(forPage: 2) == nil)
    #expect(model.unplacedNoteCounts == [.slideRemoved: 1])
    #expect(model.currentSlide?.slideID == 300)
    #expect(model.slidesMismatchPages == false)
    #expect(model.renditionFetchedAt == nil)
    // Der Zweitbildschirm zeigt die Fassung wie ein PDF, mit der Notiz auf der Seite der Folie.
    #expect(screen.material?.kind == .pdf)
    #expect(screen.material?.drawings[3] != nil)
  }

  @Test("Neue Notizen tragen die Folienkennung und überschreiben keine verschobene Notizseite")
  func savingSetsSlideIDWithoutOverwriting() async throws {
    let after = PresentationStructure(
      slides: [Self.slide(300), Self.slide(256), Self.slide(257), Self.slide(258)], slideSize: Self.slideSize)
    let (model, files, _, link) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 4), structure: after), notes: [(index: 2, slideID: 258)])
    await model.load()

    // Seite 1 (Folie 300) ist in der Datei frei; Index 2 der Seite 3 (Folie 257) belegt die verschobene Notiz von
    // Folie 258 – sie zieht unverändert auf einen freien Index um, der neue Strich bekommt Index 2.
    model.drawingChanged(TestDrawings.twoWords, pageIndex: 0)
    model.drawingChanged(TestDrawings.twoWords, pageIndex: 2)
    await model.flushNow()

    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    let bySlide = Dictionary(uniqueKeysWithValues: file.pages.compactMap { page in page.slideID.map { ($0, page) } })
    #expect(file.pages.count == 3)
    #expect(bySlide[300]?.index == 0)
    #expect(bySlide[258]?.index == 3)
    #expect(Self.strokeCount(bySlide[258]?.drawing) == TestDrawings.word.strokes.count)
    #expect(bySlide[257]?.index == 2)
  }

  @Test("Ausgeblendete Folie in der Fassung: Seite entfällt, Zuordnung „nur sichtbare“")
  func hiddenSlidePagesAreRemoved() async throws {
    let structure = PresentationStructure(
      slides: [Self.slide(256), Self.slide(257, hidden: true), Self.slide(258)], slideSize: Self.slideSize)
    let (model, _, screen, _) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 3), structure: structure), notes: [(index: 0, slideID: 257)])

    await model.load()

    #expect(model.document?.pageCount == 2)
    #expect(model.presentation?.map.basis == .visibleSlides)
    #expect(model.presentation?.map.slide(forPage: 1)?.slideID == 258)
    #expect(model.unplacedNoteCounts == [.slideHidden: 1])
    let shown = try #require(screen.material?.documentData)
    #expect(PDFDocument(data: shown)?.pageCount == 2)
  }

  @Test("Seitenzahl passt zu nichts: Hinweis; ohne Kennung an der Seitenzahl, mit Kennung wartet")
  func mismatchFallsBackToPageIndex() async throws {
    let structure = PresentationStructure(slides: [Self.slide(256), Self.slide(257)], slideSize: Self.slideSize)
    let (model, _, _, _) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 5), structure: structure),
      notes: [(index: 4, slideID: nil), (index: 1, slideID: 257)])

    await model.load()

    #expect(model.slidesMismatchPages)
    #expect(model.drawing(forPage: 4) != nil)
    #expect(model.drawing(forPage: 1) == nil)
    #expect(model.unplacedNoteCounts == [.slidesMismatch: 1])
    #expect(model.currentSlide == nil)
  }

  @Test("Unsichere Karte: Strich auf der Seite einer Notiz mit Kennung landet in einer neuen Notizseite ohne Kennung")
  func unreliableMapNeverWritesIntoAnchoredNote() async throws {
    let structure = PresentationStructure(slides: [Self.slide(256), Self.slide(257)], slideSize: Self.slideSize)
    let (model, files, _, link) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 5), structure: structure), notes: [(index: 1, slideID: 257)])
    await model.load()

    model.drawingChanged(TestDrawings.twoWords, pageIndex: 1)
    await model.flushNow()

    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    #expect(file.pages.count == 2)
    let anchored = try #require(file.pages.first { $0.slideID == 257 })
    #expect(anchored.index == 2)
    #expect(Self.strokeCount(anchored.drawing) == TestDrawings.word.strokes.count)
    let added = try #require(file.pages.first { $0.slideID == nil })
    #expect(added.index == 1)
    #expect(Self.strokeCount(added.drawing) == TestDrawings.twoWords.strokes.count)
  }

  @Test("Ältere Fassung: Stand wird gezeigt; ohne Struktur hängen Notizen an der Seitenzahl")
  func staleRenditionShowsFetchDate() async throws {
    let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
    let (model, _, _, _) = try await Self.make(
      rendition: .stale(try Self.renditionFile(pages: 2), fetchedAt: fetchedAt, structure: nil),
      notes: [(index: 1, slideID: nil)])

    await model.load()

    #expect(model.phase == .ready)
    #expect(model.renditionFetchedAt == fetchedAt)
    #expect(model.presentation?.map == nil)
    #expect(model.drawing(forPage: 1) != nil)
  }

  @Test("Struktur fehlt: Notiz mit Folienkennung wartet; neuer Strich auf ihrer Seite bekommt eigene Notizseite ohne Kennung")
  func missingStructureNeverWritesIntoAnchoredNote() async throws {
    // Notiz von Folie 258 liegt unter Index 2; zur gezeigten Fassung fehlt die Struktur.
    let (model, files, _, link) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 4), structure: nil), notes: [(index: 2, slideID: 258)])
    await model.load()

    #expect(model.phase == .ready)
    #expect(model.drawing(forPage: 2) == nil)
    #expect(model.unplacedNoteCounts == [.structureUnavailable: 1])

    model.drawingChanged(TestDrawings.twoWords, pageIndex: 2)
    await model.flushNow()

    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    // Die Notiz von Folie 258 zieht unverändert auf Index 3 um; der Strich bekommt Index 2 ohne Kennung und
    // erscheint so auch ohne Struktur auf seiner Seite.
    let anchored = try #require(file.pages.first { $0.slideID == 258 })
    #expect(anchored.index == 3)
    #expect(Self.strokeCount(anchored.drawing) == TestDrawings.word.strokes.count)
    let added = try #require(file.pages.first { $0.slideID == nil })
    #expect(added.index == 2)
    #expect(Self.strokeCount(added.drawing) == TestDrawings.twoWords.strokes.count)
  }

  @Test("Umzug gegen den Plattenstand: Änderung eines anderen Geräts bleibt, dessen neue Seite wird nicht überschrieben")
  func relocationUsesDiskVersion() async throws {
    let structure = PresentationStructure(slides: [Self.slide(256), Self.slide(257)], slideSize: Self.slideSize)
    let (model, files, _, link) = try await Self.make(
      rendition: .fresh(try Self.renditionFile(pages: 5), structure: structure), notes: [(index: 1, slideID: 257)])
    await model.load()

    // Nach dem Öffnen schreibt ein anderes Gerät: Notiz von Folie 257 geändert, neue Notizseite unter Index 2.
    let stamp = Date(timeIntervalSince1970: 1_800_000_100)
    let otherDevice = PenNoteFile(
      lessonKey: TestKeys.tue8bEnglish, document: link.content.displayName, device: "mac", updatedAt: stamp,
      pages: [
        PenNotePage(
          index: 1, width: Self.pageSize.width, height: Self.pageSize.height,
          drawing: TestDrawings.twoWords.dataRepresentation(), updatedAt: stamp, slideID: 257),
        PenNotePage(
          index: 2, width: Self.pageSize.width, height: Self.pageSize.height,
          drawing: TestDrawings.word.dataRepresentation(), updatedAt: stamp, slideID: 256),
      ])
    try await files.put(otherDevice, for: link.reference)

    let ours = TestDrawings.line(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 300, y: 200))
    model.drawingChanged(ours, pageIndex: 1)
    await model.flushNow()

    guard case .notes(let file, _) = await files.read(link.reference, key: TestKeys.tue8bEnglish) else {
      Issue.record("Notiz-Datei fehlt")
      return
    }
    #expect(file.pages.map(\.index) == [1, 2, 3])
    let moved = try #require(file.pages.first { $0.slideID == 257 })
    #expect(moved.index == 3)
    #expect(Self.strokeCount(moved.drawing) == TestDrawings.twoWords.strokes.count)
    #expect(file.pages.first { $0.index == 2 }?.slideID == 256)
    let added = try #require(file.pages.first { $0.index == 1 })
    #expect(added.slideID == nil)
    #expect(added.drawing == ours.dataRepresentation())
  }

  @Test("Review Focus 5: keine Fassung → Rückfall gemeldet, Zweitbildschirm unberührt")
  func unavailableRenditionReportsFallback() async throws {
    let (model, files, screen, _) = try await Self.make(
      rendition: .unavailable(.offline), notes: [(index: 0, slideID: 256)])

    await model.load()

    #expect(model.phase == .renditionUnavailable(.offline))
    #expect(screen.material == nil)
    #expect(await files.writeCount == 0)
  }
}
