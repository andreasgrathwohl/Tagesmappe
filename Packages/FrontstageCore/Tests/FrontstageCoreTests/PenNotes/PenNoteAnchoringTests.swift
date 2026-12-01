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

  @Test("Unsichere Karte: alles über die Seitenzahl")
  func unreliableMapFallsBackToIndex() {
    let structure = PresentationStructure(slides: [Self.slide(256)], slideSize: Self.size)
    let unsure = PresentationPageMap(pageCount: 4, structure: structure)
    let note = Self.note(2, slideID: 256)
    #expect(PenNoteAnchoring.resolve([note], map: unsure).byPage[2] == note)
  }

  @Test("Ohne Struktur: Notizen mit slideID nicht am Index, sondern structureUnavailable; ohne slideID am Index")
  func missingStructureHoldsBackAnchoredNotes() {
    let anchored = Self.note(2, slideID: 258)
    let legacy = Self.note(0, slideID: nil)
    let result = PenNoteAnchoring.resolve([anchored, legacy], map: nil)
    #expect(result.byPage == [0: legacy])
    #expect(result.unplaced == [UnplacedPenNote(page: anchored, reason: .structureUnavailable)])
    // Ein neuer Strich auf Seite 2 bekommt einen eigenen Index: Index 2 gehört der zurückgehaltenen Notiz.
    let assigned = result.byPage.mapValues(\.index)
    #expect(PenNoteAnchoring.fileIndex(forPage: 2, assigned: assigned, usedIndices: [0, 2]) == 3)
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

  @Test("Dateiindex: zugeordnet bleibt, freie Seitenzahl gilt, belegte weicht hinter den höchsten aus")
  func fileIndexNeverOverwritesOtherNotes() {
    // Notiz der Datei mit Index 2 steht nach dem Einfügen auf Seite 3.
    let assigned = [3: 2]
    #expect(PenNoteAnchoring.fileIndex(forPage: 3, assigned: assigned, usedIndices: [2]) == 2)
    // Seite 0 ist in der Datei frei.
    #expect(PenNoteAnchoring.fileIndex(forPage: 0, assigned: assigned, usedIndices: [2]) == 0)
    // Seite 2 ist von der verschobenen Notiz belegt: neuer Index hinter dem höchsten (auch verwaiste zählen).
    #expect(PenNoteAnchoring.fileIndex(forPage: 2, assigned: assigned, usedIndices: [2, 7]) == 8)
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
