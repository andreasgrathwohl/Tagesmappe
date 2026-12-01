import Foundation
import Testing

@testable import FrontstageCore

/// Folienstruktur und Sprechernotizen aus der Testpräsentation (FR-6.5).
@Suite("PresentationStructure") struct PresentationStructureTests {
  @Test("Liest Folien, Kennungen, ausgeblendete Folie und Größe der Testpräsentation")
  func readsFixtureStructure() throws {
    let package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let structure = try PresentationStructure.read(package)
    #expect(structure.slides.count == 3)
    #expect(structure.slides.map(\.slideID) == [256, 257, 258])
    #expect(structure.slides.map(\.isHidden) == [false, true, false])
    #expect(structure.slides.map(\.partName) == [
      "ppt/slides/slide1.xml", "ppt/slides/slide2.xml", "ppt/slides/slide3.xml",
    ])
    #expect(structure.slides.allSatisfy { $0.speakerNote == nil })
    #expect(structure.slideSize == SlideSize(width: 12_192_119, height: 6_858_000))
  }

  @Test("Liest den Text der Notizfolie, Absätze mit Zeilenumbruch")
  func speakerNotesParsed() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let relsPart = "ppt/slides/_rels/slide1.xml.rels"
    var rels = String(decoding: try #require(try package.data(of: relsPart)), as: UTF8.self)
    rels = rels.replacingOccurrences(
      of: "</Relationships>",
      with: "<Relationship Id=\"rId99\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide\" Target=\"../notesSlides/notesSlide1.xml\"/></Relationships>")
    package.set(Data(rels.utf8), for: relsPart)
    // Kopf- und Foliennummer-Platzhalter dürfen nicht in die Notiz geraten.
    let notes = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <q:notes xmlns:q="http://schemas.openxmlformats.org/presentationml/2006/main" \
      xmlns:x="http://schemas.openxmlformats.org/drawingml/2006/main"><q:cSld><q:spTree>
      <q:sp><q:nvSpPr><q:nvPr><q:ph type="sldImg"/></q:nvPr></q:nvSpPr></q:sp>
      <q:sp><q:nvSpPr><q:nvPr><q:ph type="body" idx="1"/></q:nvPr></q:nvSpPr><q:txBody>
      <x:p><x:r><x:t>Frage nach </x:t></x:r><x:r><x:t>dem Wochenende</x:t></x:r></x:p>
      <x:p><x:r><x:t>Zweiter Absatz</x:t></x:r></x:p></q:txBody></q:sp>
      <q:sp><q:nvSpPr><q:nvPr><q:ph type="sldNum"/></q:nvPr></q:nvSpPr><q:txBody>
      <x:p><x:r><x:t>7</x:t></x:r></x:p></q:txBody></q:sp>
      </q:spTree></q:cSld></q:notes>
      """
    package.set(Data(notes.utf8), for: "ppt/notesSlides/notesSlide1.xml")
    let structure = try PresentationStructure.read(package)
    #expect(structure.slides[0].speakerNote == "Frage nach dem Wochenende\nZweiter Absatz")
    #expect(structure.slides[1].speakerNote == nil)
  }

  @Test("Beziehungsziele werden relativ zum Quellteil aufgelöst")
  func resolvesTargets() {
    #expect(PresentationStructure.resolve("slides/slide1.xml", from: "ppt/presentation.xml") == "ppt/slides/slide1.xml")
    #expect(
      PresentationStructure.resolve("../notesSlides/notesSlide1.xml", from: "ppt/slides/slide1.xml")
        == "ppt/notesSlides/notesSlide1.xml")
    #expect(PresentationStructure.resolve("/ppt/media/a.png", from: "ppt/slides/slide1.xml") == "ppt/media/a.png")
  }

  @Test("Fehlende presentation.xml wirft partMissing")
  func missingPresentationThrows() throws {
    let zip = try #require(Data(base64Encoded: OPCPackageTests.dataDescriptorZip))
    let package = try OPCPackage(data: zip)
    #expect(throws: OPCError.partMissing("ppt/presentation.xml")) { try PresentationStructure.read(package) }
  }
}
