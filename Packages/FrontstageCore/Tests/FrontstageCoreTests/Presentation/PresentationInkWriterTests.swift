import Foundation
import Testing

@testable import FrontstageCore

#if canImport(FoundationXML)
  import FoundationXML
#endif

/// Striche als PowerPoint-Freihand (InkML) in Folien schreiben (FR-6.6), an der synthetischen Testpräsentation.
/// Folien-IDs des Fixtures: 256 (Folie 1), 257 (Folie 2, ausgeblendet), 258 (Folie 3).
@Suite("PresentationInkWriter") struct PresentationInkWriterTests {
  /// Kleinstes gültiges PNG (1 × 1, transparent) als Ersatzbild.
  static let fallbackPNG = Data(
    base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

  /// Testmuster der Prüfung vom 2026-12-01: Rahmen (dicht abgetastet, 20 Schritte je Seite) und Diagonale (41 Punkte).
  static func pattern(x0: Double, y0: Double, x1: Double, y1: Double, color: String, width: Double) -> [InkStroke] {
    let corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]
    var frame: [InkPoint] = []
    for index in 0..<4 {
      let (ax, ay) = corners[index]
      let (bx, by) = corners[index + 1]
      for step in 0..<20 {
        let t = Double(step) / 20
        frame.append(InkPoint(x: ax + (bx - ax) * t, y: ay + (by - ay) * t, pressure: 0.5))
      }
    }
    frame.append(InkPoint(x: x0, y: y0, pressure: 0.5))
    let diagonal = (0...40).map { step in
      let t = Double(step) / 40
      return InkPoint(x: x0 + (x1 - x0) * t, y: y0 + (y1 - y0) * t, pressure: 0.5)
    }
    return [
      InkStroke(points: frame, colorHex: color, widthCM: width, isHighlighter: false),
      InkStroke(points: diagonal, colorHex: color, widthCM: width, isHighlighter: false),
    ]
  }

  static let blackPattern = pattern(x0: 3, y0: 4, x1: 13, y1: 9, color: "#000000", width: 0.05)
  static let redPattern = pattern(x0: 16, y0: 6, x1: 30, y1: 14, color: "#E8112D", width: 0.1)

  static func text(_ package: OPCPackage, _ part: String) throws -> String {
    String(decoding: try #require(try package.data(of: part)), as: UTF8.self)
  }

  /// Prüft, dass XML wohlgeformt ist (mit Namensräumen).
  static func isWellFormed(_ data: Data) -> Bool {
    let parser = XMLParser(data: data)
    parser.shouldProcessNamespaces = true
    return parser.parse()
  }

  @Test("Begrenzungsbox entspricht dem geprüften Muster")
  func boundingBoxMatchesVerifiedPattern() {
    let box = PresentationInkWriter.boundingBoxEMU(Self.blackPattern)
    #expect(box.x == 1_080_000)
    #expect(box.y == 1_440_000)
    #expect(box.width == 3_600_000)
    #expect(box.height == 1_800_000)
  }

  @Test("InkML hat den geprüften Kopf und je Strich eine Spur")
  func inkMLHasVerifiedHeaderAndTraces() throws {
    let strokes = [
      InkStroke(
        points: [InkPoint(x: 16, y: 6, pressure: 1), InkPoint(x: 16.5, y: 6.25, pressure: 0.5)],
        colorHex: "#E8112D", widthCM: 0.1, isHighlighter: false),
      InkStroke(
        points: [InkPoint(x: 1.234_56, y: 2, pressure: 0)], colorHex: "#FFEE00", widthCM: 0.5, isHighlighter: true),
    ]
    let data = PresentationInkWriter.inkML(strokes)
    #expect(Self.isWellFormed(data))
    let xml = String(decoding: data, as: UTF8.self)
    #expect(xml.hasPrefix("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<inkml:ink xmlns:inkml=\"http://www.w3.org/2003/InkML\">"))
    #expect(xml.contains("units=\"cm\""))
    #expect(xml.contains("<inkml:channel name=\"F\" type=\"integer\" max=\"32767\" units=\"dev\"/>"))
    #expect(xml.contains("<inkml:channelProperty channel=\"X\" name=\"resolution\" value=\"1000\" units=\"1/cm\"/>"))
    #expect(xml.contains("<inkml:channelProperty channel=\"Y\" name=\"resolution\" value=\"1000\" units=\"1/cm\"/>"))
    #expect(xml.contains("<inkml:brushProperty name=\"color\" value=\"#E8112D\"/>"))
    #expect(xml.contains("<inkml:brushProperty name=\"width\" value=\"0.1\" units=\"cm\"/>"))
    #expect(xml.contains("<inkml:brushProperty name=\"transparency\" value=\"128\"/>"))
    #expect(PresentationInkWriter.occurrences(of: "<inkml:brushProperty name=\"transparency\"", in: xml) == 1)
    #expect(xml.contains("<inkml:trace contextRef=\"#ctx0\" brushRef=\"#br0\">16000 6000 32767, 16500 6250 16384</inkml:trace>"))
    // Werte gerundet auf ganze 0,01 mm.
    #expect(xml.contains("<inkml:trace contextRef=\"#ctx0\" brushRef=\"#br1\">1235 2000 0</inkml:trace>"))
    #expect(PresentationInkWriter.occurrences(of: "<inkml:trace ", in: xml) == 2)
    #expect(xml.hasSuffix("</inkml:ink>\n"))
  }

  @Test("Anfügen schreibt Teile, Beziehungen, Inhaltstypen und den Folienblock")
  func addWritesPartsRelsContentTypesAndSlideBlock() throws {
    let original = try OPCPackage(data: OPCPackageTests.fixtureData())
    var package = original
    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)

    let ink = try #require(try package.data(of: "ppt/ink/ink1.xml"))
    #expect(ink == PresentationInkWriter.inkML(Self.blackPattern))
    let media = package.partNames.filter { $0.hasPrefix("ppt/media/") }
    #expect(media.count == 1)
    let mediaPart = try #require(media.first)
    #expect(mediaPart.hasSuffix(".png"))
    #expect(try package.data(of: mediaPart) == Self.fallbackPNG)

    let rels = try Self.text(package, "ppt/slides/_rels/slide1.xml.rels")
    #expect(Self.isWellFormed(Data(rels.utf8)))
    #expect(
      rels.contains(
        "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml\" Target=\"../ink/ink1.xml\"/>"
      ))
    let mediaName = String(mediaPart.dropFirst("ppt/media/".count))
    #expect(
      rels.contains(
        "<Relationship Id=\"rId3\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"../media/\(mediaName)\"/>"
      ))

    let types = try Self.text(package, "[Content_Types].xml")
    #expect(types.contains("<Override PartName=\"/ppt/ink/ink1.xml\" ContentType=\"application/inkml+xml\"/>"))
    #expect(types.contains("<Default Extension=\"png\" ContentType=\"image/png\"/>"))

    let slide = try Self.text(package, "ppt/slides/slide1.xml")
    #expect(Self.isWellFormed(Data(slide.utf8)))
    let blockStart = try #require(slide.range(of: "<mc:AlternateContent"))
    #expect(slide[blockStart.lowerBound...].hasPrefix(
      "<mc:AlternateContent xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\"><mc:Choice xmlns:p14=\"http://schemas.microsoft.com/office/powerpoint/2010/main\" Requires=\"p14\"><p:contentPart p14:bwMode=\"auto\" r:id=\"rId2\">"
    ))
    #expect(slide[blockStart.lowerBound...].contains("</mc:AlternateContent></p:spTree>"))
    #expect(slide.contains("<p14:xfrm><a:off x=\"1080000\" y=\"1440000\"/><a:ext cx=\"3600000\" cy=\"1800000\"/></p14:xfrm>"))
    #expect(slide.contains("<a:blip r:embed=\"rId3\"/>"))
    // Fixture-Folie 1 hat die Formen 1…3 → neue Form 4 („Ink 3“), in Choice und Fallback gleich.
    #expect(!String(decoding: try #require(try original.data(of: "ppt/slides/slide1.xml")), as: UTF8.self)
      .contains("id=\"4\""))
    #expect(slide.contains("<p14:cNvPr id=\"4\" name=\"Ink 3\"/>"))
    #expect(slide.contains("<p:nvPicPr><p:cNvPr id=\"4\" name=\"Ink 3\"/>"))
    // Alles vor dem Block ist unverändert.
    let before = String(decoding: try #require(try original.data(of: "ppt/slides/slide1.xml")), as: UTF8.self)
    #expect(String(slide[..<blockStart.lowerBound]) + "</p:spTree>" == String(before[..<before.range(of: "</p:spTree>")!.upperBound]))

    // Serialisiert und neu gelesen gültig; alle anderen Teile byte-gleich.
    let reread = try OPCPackage(data: package.serialized())
    let structure = try PresentationStructure.read(reread)
    #expect(structure.slides.map(\.slideID) == [256, 257, 258])
    let changed: Set<String> = [
      "ppt/slides/slide1.xml", "ppt/slides/_rels/slide1.xml.rels", "[Content_Types].xml", "ppt/ink/ink1.xml", mediaPart,
    ]
    #expect(Set(reread.partNames).subtracting(original.partNames) == ["ppt/ink/ink1.xml", mediaPart])
    for name in original.partNames where !changed.contains(name) {
      #expect(reread.compressedBytes(of: name) == original.compressedBytes(of: name), "Teil \(name)")
      #expect(reread.compressionMethod(of: name) == original.compressionMethod(of: name), "Teil \(name)")
    }
    for name in changed {
      #expect(try reread.data(of: name) == package.data(of: name), "Teil \(name)")
      #expect(reread.compressionMethod(of: name) == 0, "Teil \(name)")
    }
  }

  @Test("Zweites Anfügen nutzt die nächsten Nummern")
  func secondAddUsesNextNumbers() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    try PresentationInkWriter.add(Self.redPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)

    #expect(package.partNames.contains("ppt/ink/ink1.xml"))
    #expect(package.partNames.contains("ppt/ink/ink2.xml"))
    #expect(package.partNames.filter { $0.hasPrefix("ppt/media/") }.count == 2)
    let rels = try Self.text(package, "ppt/slides/_rels/slide1.xml.rels")
    #expect(rels.contains("Id=\"rId4\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml\" Target=\"../ink/ink2.xml\""))
    #expect(rels.contains("Id=\"rId5\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\""))
    let slide = try Self.text(package, "ppt/slides/slide1.xml")
    #expect(slide.contains("<p14:cNvPr id=\"5\" name=\"Ink 4\"/>"))
    #expect(slide.contains("<p:nvPicPr><p:cNvPr id=\"5\" name=\"Ink 4\"/>"))
    #expect(PresentationInkWriter.occurrences(of: "<mc:AlternateContent", in: slide) == 2)
    let types = try Self.text(package, "[Content_Types].xml")
    #expect(PresentationInkWriter.occurrences(of: "Extension=\"png\"", in: types) == 1)
    #expect(types.contains("<Override PartName=\"/ppt/ink/ink2.xml\" ContentType=\"application/inkml+xml\"/>"))
    #expect(Self.isWellFormed(Data(slide.utf8)))
    _ = try PresentationStructure.read(OPCPackage(data: package.serialized()))
  }

  @Test("ADR-0026: Schon angefügte Striche werden an ihrer Folie wiedererkannt, auch nach dem Packen")
  func containsFindsTheSameInkOnTheSameSlide() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    #expect(try !PresentationInkWriter.contains(Self.blackPattern, onSlideID: 256, in: package))

    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    package = try OPCPackage(data: package.serialized())

    #expect(try PresentationInkWriter.contains(Self.blackPattern, onSlideID: 256, in: package))
    // Andere Striche und andere Folien zählen nicht.
    #expect(try !PresentationInkWriter.contains(Self.redPattern, onSlideID: 256, in: package))
    #expect(try !PresentationInkWriter.contains(Self.blackPattern, onSlideID: 258, in: package))
    // Leere Striche (ohne Punkte) schreibt `add` nicht mit; sie ändern deshalb auch hier nichts.
    let empty = InkStroke(points: [], colorHex: "#000000", widthCM: 0.05, isHighlighter: false)
    #expect(try PresentationInkWriter.contains(Self.blackPattern + [empty], onSlideID: 256, in: package))
  }

  @Test("ADR-0026: In PowerPoint gelöschte Freihand gilt nicht als vorhanden, auch wenn der Teil noch im Paket liegt")
  func containsIgnoresPartsWithoutRelationship() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let relsPart = "ppt/slides/_rels/slide1.xml.rels"
    let relsBefore = try #require(try package.data(of: relsPart))
    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    package.set(relsBefore, for: relsPart)
    #expect(try !PresentationInkWriter.contains(Self.blackPattern, onSlideID: 256, in: package))
  }

  @Test("ADR-0026: Unbekannte Folie wirft wie beim Anfügen")
  func containsThrowsForUnknownSlide() throws {
    let package = try OPCPackage(data: OPCPackageTests.fixtureData())
    #expect(throws: PresentationInkError.slideNotFound(999)) {
      try PresentationInkWriter.contains(Self.blackPattern, onSlideID: 999, in: package)
    }
  }

  @Test("Beziehungen und Inhaltstypen in einfachen Anführungszeichen: keine doppelte rId, kein zweites png")
  func singleQuotedAttributesAreRecognized() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let relsPart = "ppt/slides/_rels/slide1.xml.rels"
    let rels = try Self.text(package, relsPart)
    #expect(rels.contains("Id=\"rId1\""))
    package.set(Data(rels.replacingOccurrences(of: "\"", with: "'").utf8), for: relsPart)
    let types = try Self.text(package, "[Content_Types].xml")
    #expect(!types.lowercased().contains("extension=\"png\""))
    package.set(
      Data(
        types.replacingOccurrences(
          of: "</Types>", with: "<Default Extension='PNG' ContentType='image/png'/></Types>"
        ).utf8),
      for: "[Content_Types].xml")

    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)

    let written = try Self.text(package, relsPart)
    #expect(Self.isWellFormed(Data(written.utf8)))
    #expect(written.contains("Id='rId1'"))
    #expect(written.contains("<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml\""))
    #expect(written.contains("<Relationship Id=\"rId3\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\""))
    let writtenTypes = try Self.text(package, "[Content_Types].xml")
    #expect(PresentationInkWriter.occurrences(of: "Extension='PNG'", in: writtenTypes) == 1)
    #expect(!writtenTypes.lowercased().contains("extension=\"png\""))
    #expect(Self.isWellFormed(Data(writtenTypes.utf8)))
    _ = try PresentationStructure.read(OPCPackage(data: package.serialized()))
  }

  @Test("Neue Teilnamen weichen auch Namen aus, die sich nur in Groß-/Kleinschreibung unterscheiden")
  func newPartNamesAvoidCaseOnlyCollisions() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    package.set(Data("x".utf8), for: "ppt/INK/Ink1.xml")
    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 258, fallbackPNG: Self.fallbackPNG, in: &package)
    #expect(package.partNames.contains("ppt/ink/ink2.xml"))
    #expect(!package.partNames.contains("ppt/ink/ink1.xml"))
  }

  @Test("Ausgeblendete Folie ist beschreibbar")
  func hiddenSlideStillWritable() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    try PresentationInkWriter.add(Self.redPattern, toSlideID: 257, fallbackPNG: Self.fallbackPNG, in: &package)
    let slide = try Self.text(package, "ppt/slides/slide2.xml")
    #expect(slide.contains("<p:contentPart p14:bwMode=\"auto\" r:id=\"rId2\">"))
    #expect(try PresentationStructure.read(OPCPackage(data: package.serialized())).slides[1].isHidden)
  }

  @Test("Fehlende Beziehungsdatei wird angelegt")
  func missingRelsPartIsCreated() throws {
    // Fixture-Folien haben alle eine Beziehungsdatei; eine Folie ohne wird über ein umgebautes Paket simuliert.
    let fixture = try OPCPackage(data: OPCPackageTests.fixtureData())
    var package = try OPCPackage(data: fixture.serialized())
    let slide = try #require(try package.data(of: "ppt/slides/slide3.xml"))
    package.set(slide, for: "ppt/slides/slide9.xml")
    var presentationRels = try Self.text(package, "ppt/_rels/presentation.xml.rels")
    presentationRels = presentationRels.replacingOccurrences(of: "slides/slide3.xml", with: "slides/slide9.xml")
    package.set(Data(presentationRels.utf8), for: "ppt/_rels/presentation.xml.rels")
    try PresentationInkWriter.add(Self.redPattern, toSlideID: 258, fallbackPNG: Self.fallbackPNG, in: &package)
    let rels = try Self.text(package, "ppt/slides/_rels/slide9.xml.rels")
    #expect(Self.isWellFormed(Data(rels.utf8)))
    #expect(rels.contains("Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml\" Target=\"../ink/ink1.xml\""))
    #expect(rels.contains("Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\""))
  }

  @Test("Unbekannte Folie wirft")
  func unknownSlideThrows() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    #expect(throws: PresentationInkError.slideNotFound(999)) {
      try PresentationInkWriter.add(Self.blackPattern, toSlideID: 999, fallbackPNG: Self.fallbackPNG, in: &package)
    }
  }

  @Test("Ohne Striche wirft")
  func emptyStrokesThrows() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    #expect(throws: PresentationInkError.noStrokes) {
      try PresentationInkWriter.add([], toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
    let pointless = [InkStroke(points: [], colorHex: "#000000", widthCM: 0.05, isHighlighter: false)]
    #expect(throws: PresentationInkError.noStrokes) {
      try PresentationInkWriter.add(pointless, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
  }

  @Test("Folie ohne p:spTree-Ende wirft und lässt das Paket unverändert")
  func slideWithoutSpTreeThrowsAndLeavesPackageUnchanged() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let empty = Data(
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?><p:sld xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><p:cSld><p:spTree/></p:cSld></p:sld>"
        .utf8)
    package.set(empty, for: "ppt/slides/slide1.xml")
    let before = try package.serialized()
    #expect(throws: PresentationInkError.self) {
      try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
    #expect(try package.serialized() == before)
  }

  @Test("Folie mit zwei p:spTree-Enden wirft")
  func slideWithTwoSpTreeEndsThrows() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    var slide = try Self.text(package, "ppt/slides/slide1.xml")
    slide = slide.replacingOccurrences(of: "</p:cSld>", with: "</p:cSld><!-- </p:spTree> -->")
    package.set(Data(slide.utf8), for: "ppt/slides/slide1.xml")
    let before = try package.serialized()
    #expect(throws: PresentationInkError.self) {
      try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
    #expect(try package.serialized() == before)
  }

  static func stroke(
    x: Double = 5, y: Double = 5, pressure: Double = 0.5, color: String = "#000000", width: Double = 0.05
  ) -> InkStroke {
    InkStroke(
      points: [InkPoint(x: 3, y: 4, pressure: 0.5), InkPoint(x: x, y: y, pressure: pressure)], colorHex: color,
      widthCM: width, isHighlighter: false)
  }

  @Test(
    "Nicht endliche Werte, negative Breite oder falsche Farbe werfen invalidStroke, Paket unverändert",
    arguments: [
      PresentationInkWriterTests.stroke(x: .nan),
      PresentationInkWriterTests.stroke(y: .infinity),
      PresentationInkWriterTests.stroke(x: -.infinity),
      PresentationInkWriterTests.stroke(pressure: .nan),
      PresentationInkWriterTests.stroke(pressure: .infinity),
      PresentationInkWriterTests.stroke(width: .nan),
      PresentationInkWriterTests.stroke(width: .infinity),
      PresentationInkWriterTests.stroke(width: -0.1),
      PresentationInkWriterTests.stroke(x: 1e300),
      PresentationInkWriterTests.stroke(color: "E8112D"),
      PresentationInkWriterTests.stroke(color: "#E8112"),
      PresentationInkWriterTests.stroke(color: "#GG112D"),
      PresentationInkWriterTests.stroke(color: "rot"),
      PresentationInkWriterTests.stroke(color: "#E8112D\" x=\""),
    ])
  func invalidStrokeThrowsAndLeavesPackageUnchanged(_ bad: InkStroke) throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    let before = try package.serialized()
    #expect(throws: PresentationInkError.invalidStroke) {
      try PresentationInkWriter.add(
        [Self.stroke(), bad], toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
    #expect(try package.serialized() == before)
  }

  @Test("inkML und Begrenzungsbox brechen bei nicht endlichen oder riesigen Werten nicht ab")
  func inkMLDoesNotTrapOnNonFiniteInput() {
    let strokes = [
      InkStroke(
        points: [InkPoint(x: .nan, y: .infinity, pressure: .nan), InkPoint(x: 1e300, y: -1e300, pressure: -.infinity)],
        colorHex: "kaputt", widthCM: .nan, isHighlighter: false)
    ]
    let xml = String(decoding: PresentationInkWriter.inkML(strokes), as: UTF8.self)
    #expect(xml.contains("brushRef=\"#br0\">0 0 0, 10000000 -10000000 0</inkml:trace>"))
    #expect(xml.contains("<inkml:brushProperty name=\"color\" value=\"#000000\"/>"))
    #expect(xml.contains("<inkml:brushProperty name=\"width\" value=\"0.01\" units=\"cm\"/>"))
    _ = PresentationInkWriter.boundingBoxEMU(strokes)
  }

  @Test("Breite 0 wird auf 0,01 cm angehoben, Farbe in Großbuchstaben geschrieben")
  func zeroWidthClampedAndColorNormalized() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    try PresentationInkWriter.add(
      [Self.stroke(color: "#e8112d", width: 0)], toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    let ink = try Self.text(package, "ppt/ink/ink1.xml")
    #expect(ink.contains("<inkml:brushProperty name=\"width\" value=\"0.01\" units=\"cm\"/>"))
    #expect(ink.contains("<inkml:brushProperty name=\"color\" value=\"#E8112D\"/>"))
  }

  @Test("Endet p:spTree mit p:extLst, kommt der Block davor")
  func blockGoesBeforeTrailingExtLstOfSpTree() throws {
    let extLst =
      "<p:extLst><p:ext uri=\"{00000000-0000-0000-0000-000000000001}\"><p:extLst><p:ext uri=\"{x}\"/></p:extLst></p:ext></p:extLst>"
    for trailing in [extLst, "<p:extLst/>", extLst + "\n  "] {
      var package = try OPCPackage(data: OPCPackageTests.fixtureData())
      var slide = try Self.text(package, "ppt/slides/slide1.xml")
      // Eine Form davor trägt ebenfalls ein p:extLst (darf nicht mit dem des spTree verwechselt werden).
      slide = slide.replacingOccurrences(of: "<p:nvPr/></p:nvSpPr>", with: "<p:nvPr><p:extLst/></p:nvPr></p:nvSpPr>")
      slide = slide.replacingOccurrences(of: "</p:spTree>", with: trailing + "</p:spTree>")
      package.set(Data(slide.utf8), for: "ppt/slides/slide1.xml")
      try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
      let written = try Self.text(package, "ppt/slides/slide1.xml")
      #expect(written.contains("</mc:AlternateContent>" + trailing + "</p:spTree>"), "Ende: \(trailing)")
      #expect(Self.isWellFormed(Data(written.utf8)))
      #expect(written.replacingOccurrences(of: #"<mc:AlternateContent.*</mc:AlternateContent>"#, with: "", options: .regularExpression) == slide)
    }
  }

  @Test("Nicht geschlossenes p:extLst am Ende von p:spTree wirft")
  func unbalancedTrailingExtLstThrows() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    var slide = try Self.text(package, "ppt/slides/slide1.xml")
    slide = slide.replacingOccurrences(of: "</p:spTree>", with: "</p:extLst></p:spTree>")
    package.set(Data(slide.utf8), for: "ppt/slides/slide1.xml")
    let before = try package.serialized()
    // Welcher Fehler kommt, hängt vom XML-Leser der Plattform ab: Unter Windows (FoundationXML) liest die Struktur die
    // kaputte Folie noch, und der Schreiber wirft `PresentationInkError`; unter macOS lehnt schon das Einlesen der
    // Struktur ab (`OPCError.corrupt`). Die App behandelt beide gleich (`InkCommitService`); entscheidend ist hier nur:
    // Es wird geworfen, und das Paket bleibt unverändert.
    let error = #expect(throws: (any Error).self) {
      try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    }
    #expect(error is PresentationInkError || error is OPCError)
    #expect(try package.serialized() == before)
  }

  /// Kein Verhaltenstest, sondern Werkzeug für die Gegenprobe außerhalb von Swift: schreibt bei jedem Lauf das
  /// Prüfmuster (Folie 1 schwarz, Folie 3 rot) nach `<temp>/FrontstageInkCrossCheck/Freihand-Test K aus dem Kern.pptx`,
  /// die dann von Hand mit Python (`zipfile`, `python-pptx`) und PowerPoint geöffnet wird. Nur im temporären Verzeichnis.
  @Test("Gegenprobe: Prüfdatei mit Freihand auf Folie 1 und 3 ins temporäre Verzeichnis schreiben")
  func crossCheckWritesFileToTemporaryDirectory() throws {
    var package = try OPCPackage(data: OPCPackageTests.fixtureData())
    try PresentationInkWriter.add(Self.blackPattern, toSlideID: 256, fallbackPNG: Self.fallbackPNG, in: &package)
    try PresentationInkWriter.add(Self.redPattern, toSlideID: 258, fallbackPNG: Self.fallbackPNG, in: &package)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FrontstageInkCrossCheck")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = directory.appendingPathComponent("Freihand-Test K aus dem Kern.pptx")
    let data = try package.serialized()
    try data.write(to: file)
    #expect(try OPCPackage(data: Data(contentsOf: file)).partNames.contains("ppt/ink/ink2.xml"))
  }
}
