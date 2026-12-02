import Foundation
import Testing

@testable import FrontstageCore

@Suite("PenNoteAnchoring") struct PenNoteAnchoringTests {
  static func note(_ index: Int, slideID: Int?) -> PenNotePage {
    PenNotePage(
      index: index, width: 595, height: 842, drawing: Data([UInt8(index)]),
      updatedAt: Date(timeIntervalSince1970: 0), slideID: slideID)
  }

  static func slide(_ id: Int, hidden: Bool = false) -> PresentationSlide {
    PresentationSlide(slideID: id, partName: "ppt/slides/slide\(id).xml", isHidden: hidden, speakerNote: nil)
  }

  static let size = SlideSize(width: 12_192_000, height: 6_858_000)

  @Test("Notiz folgt der Folie nach Einfügen davor; ohne Kennung bleibt die Seitenzahl; unbekannte Folie verwaist")
  func anchoringFollowsSlideID() {
    // Vorher: 256, 257, 258. Nachher: neue Folie 300 vorn eingefügt.
    let after = PresentationStructure(
      slides: [Self.slide(300), Self.slide(256), Self.slide(257), Self.slide(258)], slideSize: Self.size)
    let map = PresentationPageMap(pageCount: 4, structure: after)
    let onSlide3 = Self.note(2, slideID: 258)
    let legacy = Self.note(0, slideID: nil)
    let gone = Self.note(1, slideID: 999)

    let result = PenNoteAnchoring.resolve([legacy, gone, onSlide3], map: map)
    #expect(result.byPage[3] == onSlide3)
    #expect(result.byPage[0] == legacy)
    #expect(result.unplaced == [UnplacedPenNote(page: gone, reason: .slideRemoved)])
    #expect(result.byPage.count == 2)
  }

  @Test("Ausgeblendete Folie bei „nur sichtbare“: slideHidden")
  func hiddenSlideIsUnplaced() {
    let structure = PresentationStructure(
      slides: [Self.slide(256), Self.slide(257, hidden: true), Self.slide(258)], slideSize: Self.size)
    let map = PresentationPageMap(pageCount: 2, structure: structure)
    #expect(map.basis == .visibleSlides)
    let hidden = Self.note(1, slideID: 257)
    let result = PenNoteAnchoring.resolve([hidden], map: map)
    #expect(result.byPage.isEmpty)
    #expect(result.unplaced == [UnplacedPenNote(page: hidden, reason: .slideHidden)])
  }

  @Test("Seite schon belegt: pageTaken, auch für Notiz ohne slideID gegen eine Notiz mit slideID")
  func takenPageIsUnplaced() {
    let structure = PresentationStructure(slides: [Self.slide(256), Self.slide(257)], slideSize: Self.size)
    let map = PresentationPageMap(pageCount: 2, structure: structure)
    let anchored = Self.note(5, slideID: 257)  // gehört auf Seite 1
    let legacy = Self.note(1, slideID: nil)  // index 1 ist schon belegt
    let result = PenNoteAnchoring.resolve([legacy, anchored], map: map)
    #expect(result.byPage[1] == anchored)
    #expect(result.unplaced == [UnplacedPenNote(page: legacy, reason: .pageTaken)])

    // Zwei Notizen mit derselben Folie: die zweite ist pageTaken.
    let twin = Self.note(6, slideID: 257)
    let second = PenNoteAnchoring.resolve([anchored, twin], map: map)
    #expect(second.unplaced == [UnplacedPenNote(page: twin, reason: .pageTaken)])
  }

  @Test("Unsichere Karte: ohne Kennung über die Seitenzahl, mit Kennung zurückgehalten (slidesMismatch)")
  func unreliableMapFallsBackToIndex() {
    let structure = PresentationStructure(slides: [Self.slide(256)], slideSize: Self.size)
    let unsure = PresentationPageMap(pageCount: 4, structure: structure)
    let anchored = Self.note(2, slideID: 256)
    let legacy = Self.note(1, slideID: nil)
    let result = PenNoteAnchoring.resolve([anchored, legacy], map: unsure)
    #expect(result.byPage == [1: legacy])
    #expect(result.unplaced == [UnplacedPenNote(page: anchored, reason: .slidesMismatch)])
  }

  @Test("Ohne Struktur: Notizen mit slideID nicht am Index, sondern structureUnavailable; ohne slideID am Index")
  func missingStructureHoldsBackAnchoredNotes() {
    let anchored = Self.note(2, slideID: 258)
    let legacy = Self.note(0, slideID: nil)
    let result = PenNoteAnchoring.resolve([anchored, legacy], map: nil)
    #expect(result.byPage == [0: legacy])
    #expect(result.unplaced == [UnplacedPenNote(page: anchored, reason: .structureUnavailable)])
    // Ein neuer Strich auf Seite 2 bekommt Index 2 ohne Kennung; die zurückgehaltene Notiz muss umziehen.
    let assigned = result.byPage.mapValues(\.index)
    let placed = PenNoteAnchoring.placement(forPage: 2, assigned: assigned, pages: [legacy, anchored], map: nil)
    #expect(placed.index == 2)
    #expect(placed.slideID == nil)
    #expect(placed.relocate == 2)
  }

  @Test("Struktur übersteht JSON-Rundreise (Zwischenspeicher der App)")
  func structureRoundTripsThroughJSON() throws {
    let structure = PresentationStructure(
      slides: [
        PresentationSlide(slideID: 256, partName: "ppt/slides/slide1.xml", isHidden: false, speakerNote: "Folie 1"),
        Self.slide(257, hidden: true),
      ], slideSize: Self.size)
    let again = try JSONDecoder().decode(PresentationStructure.self, from: JSONEncoder().encode(structure))
    #expect(again == structure)
  }

  @Test("Alte JSON-Notiz ohne slideID lesbar, Rundreise mit slideID")
  func penNotePageDecodesWithoutSlideID() throws {
    let old = Data(
      """
      {"index":0,"width":1,"height":2,"drawing":"AA==","updatedAt":0}
      """.utf8)
    let decoder = JSONDecoder()
    #expect(try decoder.decode(PenNotePage.self, from: old).slideID == nil)

    let page = Self.note(1, slideID: 258)
    let again = try JSONDecoder().decode(PenNotePage.self, from: JSONEncoder().encode(page))
    #expect(again == page)
    #expect(again.slideID == 258)
  }

  @Test("Platzierung bei sicherer Karte: eigene Notiz weiter, freie Seite direkt, Belegung durch Kennung zieht um")
  func placementWithReliableMap() {
    let after = PresentationStructure(
      slides: [Self.slide(300), Self.slide(256), Self.slide(257), Self.slide(258)], slideSize: Self.size)
    let map = PresentationPageMap(pageCount: 4, structure: after)
    // Notiz von Folie 258 liegt unter Index 2 und steht nach dem Einfügen auf Seite 3; verwaiste Notiz unter Index 7.
    let moved = Self.note(2, slideID: 258)
    let orphan = Self.note(7, slideID: 999)
    let pages = [moved, orphan]
    let assigned = [3: 2]
    let own = PenNoteAnchoring.placement(forPage: 3, assigned: assigned, pages: pages, map: map)
    #expect(own.index == 2 && own.slideID == 258 && own.relocate == nil)
    let free = PenNoteAnchoring.placement(forPage: 0, assigned: assigned, pages: pages, map: map)
    #expect(free.index == 0 && free.slideID == 300 && free.relocate == nil)
    // Seite 2 (Folie 257): Index 2 gehört Folie 258 → sie muss umziehen, der Strich bekommt Index 2.
    let taken = PenNoteAnchoring.placement(forPage: 2, assigned: assigned, pages: pages, map: map)
    #expect(taken.index == 2 && taken.slideID == 257)
    #expect(taken.relocate == 2)
  }

  @Test("Unsichere Karte: nie in eine Notizseite mit Kennung schreiben; Notiz ohne Kennung am Index weiter")
  func placementWithUnreliableMapNeverWritesIntoAnchoredNote() {
    let structure = PresentationStructure(slides: [Self.slide(256), Self.slide(257)], slideSize: Self.size)
    let unsure = PresentationPageMap(pageCount: 5, structure: structure)
    let anchored = Self.note(1, slideID: 257)
    let legacy = Self.note(0, slideID: nil)
    // Auch wenn eine Zuordnung die Notiz mit Kennung nennt (Abwehr), wird sie nicht beschrieben.
    let placed = PenNoteAnchoring.placement(forPage: 1, assigned: [1: 1], pages: [legacy, anchored], map: unsure)
    #expect(placed.index == 1 && placed.slideID == nil)
    #expect(placed.relocate == 1)
    let own = PenNoteAnchoring.placement(forPage: 0, assigned: [0: 0], pages: [legacy, anchored], map: unsure)
    #expect(own.index == 0 && own.slideID == nil && own.relocate == nil)
  }

  static func file(_ pages: [PenNotePage]) -> PenNoteFile {
    PenNoteFile(
      lessonKey: LessonKey(
        date: CalendarDay(year: 2026, month: 12, day: 1), schoolClass: SchoolClass("8b"), subject: Subject("Englisch"),
        ordinal: 1),
      document: "Unit 2.pptx", device: "test", updatedAt: Date(timeIntervalSince1970: 0), pages: pages)
  }

  /// Seite mit eigener Zeichnung (`mark`), um Stände zu unterscheiden.
  static func note(_ index: Int, slideID: Int?, mark: UInt8) -> PenNotePage {
    var page = note(index, slideID: slideID)
    page.drawing = Data([mark])
    return page
  }

  @Test("Umzug beim Schreiben: Stand der Platte zieht um (Änderung eines anderen Geräts bleibt), neue Seite an from")
  func moveTakesDiskVersion() {
    let ourCopy = Self.note(1, slideID: 257, mark: 10)
    let disk = Self.file([Self.note(0, slideID: nil, mark: 1), Self.note(1, slideID: 257, mark: 77)])
    let local = Self.file([Self.note(0, slideID: nil, mark: 1), Self.note(1, slideID: nil, mark: 20)])
    let merged = PenNoteFile.merged(
      local: local, changedPages: [1], onDisk: disk, moves: [PenNotePageMove(from: 1, page: ourCopy)])
    #expect(merged.pages.map(\.index) == [0, 1, 2])
    #expect(merged.pages[1].drawing == Data([20]))
    #expect(merged.pages[1].slideID == nil)
    #expect(merged.pages[2].slideID == 257)
    #expect(merged.pages[2].drawing == Data([77]))
    #expect(PenNotePageMove(from: 1, page: ourCopy).destination(in: merged) == 2)
  }

  @Test("Umzug: Ziel liegt hinter allen Indizes der Platte, eine dort neu angelegte Seite bleibt")
  func moveTargetBeyondDiskPages() {
    let ourCopy = Self.note(1, slideID: 257, mark: 10)
    // Anderes Gerät hat inzwischen Index 2 und 5 angelegt; lokal wäre 2 der nächste freie gewesen.
    let disk = Self.file([
      Self.note(1, slideID: 257, mark: 10), Self.note(2, slideID: 300, mark: 2), Self.note(5, slideID: 301, mark: 5),
    ])
    let local = Self.file([Self.note(1, slideID: nil, mark: 20)])
    let merged = PenNoteFile.merged(
      local: local, changedPages: [1], onDisk: disk, moves: [PenNotePageMove(from: 1, page: ourCopy)])
    #expect(merged.pages.map(\.index) == [1, 2, 5, 6])
    #expect(merged.pages.first { $0.index == 2 }?.drawing == Data([2]))
    #expect(merged.pages.first { $0.index == 6 }?.slideID == 257)
  }

  @Test("Umzug: schon von einem anderen Gerät umgezogen → kein Doppel; im Speicher geändert → unser Stand")
  func moveAlreadyDoneElsewhereOrEdited() {
    let ourCopy = Self.note(1, slideID: 257, mark: 10)
    let disk = Self.file([Self.note(1, slideID: nil, mark: 30), Self.note(4, slideID: 257, mark: 10)])
    let local = Self.file([Self.note(1, slideID: nil, mark: 20)])
    let merged = PenNoteFile.merged(
      local: local, changedPages: [1], onDisk: disk, moves: [PenNotePageMove(from: 1, page: ourCopy)])
    #expect(merged.pages.map(\.index) == [1, 4])
    #expect(PenNotePageMove(from: 1, page: ourCopy).destination(in: merged) == 4)

    var edited = PenNotePageMove(from: 1, page: Self.note(1, slideID: 258, mark: 99), isEdited: true)
    edited.isEdited = true
    let diskWithOld = Self.file([Self.note(1, slideID: 258, mark: 40)])
    let mergedEdited = PenNoteFile.merged(
      local: Self.file([Self.note(1, slideID: nil, mark: 20)]), changedPages: [1], onDisk: diskWithOld,
      moves: [edited])
    #expect(mergedEdited.pages.first { $0.slideID == 258 }?.drawing == Data([99]))
  }

  @Test("Seite mit Folienkennung schreiben; ohne Kennung bleibt die vorhandene")
  func updatingSetsOrKeepsSlideID() {
    let file = PenNoteFile(
      lessonKey: LessonKey(
        date: CalendarDay(year: 2026, month: 12, day: 1), schoolClass: SchoolClass("8b"), subject: Subject("Englisch"),
        ordinal: 1),
      document: "Unit 2.pptx", device: "test", updatedAt: Date(timeIntervalSince1970: 0), pages: [])
    let first = file.updating(
      pageIndex: 1, drawing: Data([1]), currentSize: PageSize(width: 960, height: 540),
      now: Date(timeIntervalSince1970: 1), device: "test", slideID: 257)
    #expect(first.pages.first?.slideID == 257)
    let second = first.updating(
      pageIndex: 1, drawing: Data([2]), currentSize: PageSize(width: 960, height: 540),
      now: Date(timeIntervalSince1970: 2), device: "test")
    #expect(second.pages.first?.slideID == 257)
    #expect(second.pages.first?.drawing == Data([2]))
  }
}
