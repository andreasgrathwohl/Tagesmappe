import Foundation

/// Fehler beim Schreiben von Freihand in eine Folie (FR-6.6).
public enum PresentationInkError: Error, Equatable, Sendable {
  /// Keine Folie mit dieser `p:sldId/@id`.
  case slideNotFound(Int)
  /// Keine Striche oder keine Punkte.
  case noStrokes
  /// Folie, Beziehungs- oder Inhaltstyp-Teil hat nicht die erwartete Form; der Text nennt Teil und Grund.
  case malformedSlide(String)
  /// Ein Strich ist unbrauchbar: nicht endlicher Wert (NaN/±∞) in x, y, Druck oder Breite, negative Breite
  /// oder Farbe nicht `#RRGGBB`.
  case invalidStroke
}

/// Schreibt Striche als native PowerPoint-Freihand (InkML-Teil, `p:contentPart` mit Ersatzbild) in eine Folie (FR-6.6).
///
/// Aufbau und Werte folgen der Prüfung vom 2026-12-01 (PowerPoint für das Web öffnete die Datei ohne Reparatur,
/// siehe `docs/research/2026-12-01-pptx-freihand-und-graph-pdf.md`): Koordinaten in 0,01 mm (`resolution="1000"
/// units="1/cm"`), `p14:xfrm` = Begrenzungsbox der Spuren in EMU, Block am Ende von `p:spTree`. Die Folie wird per
/// Textoperation ergänzt, nicht neu serialisiert – alles außerhalb des eingefügten Blocks bleibt byte-gleich.
public enum PresentationInkWriter {
  /// InkML-Einheiten je cm (1 Einheit = 0,01 mm).
  static let unitsPerCM = 1000
  /// EMU je InkML-Einheit (360000 EMU je cm / 1000).
  static let emuPerUnit = 360
  /// Höchster Druckwert des Kanals F.
  static let maxPressure = 32767

  static let inkRelationshipType = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml"
  static let imageRelationshipType = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image"
  static let inkContentType = "application/inkml+xml"

  private static let namespaceP = "xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\""
  private static let namespaceA = "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\""
  private static let namespaceR = "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\""

  // MARK: - InkML

  /// InkML-Dokument (UTF-8), Werte gerundet auf ganze 0,01 mm; Textmarker: transparency 128.
  /// Gleiche Pinsel (Farbe, Breite, Textmarker) werden zusammengefasst, je Strich eine Spur.
  public static func inkML(_ strokes: [InkStroke]) -> Data {
    var brushes: [BrushKey] = []
    var traces: [String] = []
    for stroke in strokes {
      let key = BrushKey(
        color: normalizedColor(stroke.colorHex) ?? "#000000", widthUnits: widthUnits(stroke.widthCM),
        isHighlighter: stroke.isHighlighter)
      let index: Int
      if let existing = brushes.firstIndex(of: key) {
        index = existing
      } else {
        brushes.append(key)
        index = brushes.count - 1
      }
      let points = stroke.points.map { point in
        "\(units(point.x)) \(units(point.y)) \(pressure(point.pressure))"
      }
      traces.append(
        "  <inkml:trace contextRef=\"#ctx0\" brushRef=\"#br\(index)\">\(points.joined(separator: ", "))</inkml:trace>")
    }

    var xml = """
      <?xml version="1.0" encoding="UTF-8"?>
      <inkml:ink xmlns:inkml="http://www.w3.org/2003/InkML">
        <inkml:definitions>
          <inkml:context xml:id="ctx0">
            <inkml:inkSource xml:id="inkSrc0">
              <inkml:traceFormat>
                <inkml:channel name="X" type="integer" min="-2.14748E9" max="2.14748E9" units="cm"/>
                <inkml:channel name="Y" type="integer" min="-2.14748E9" max="2.14748E9" units="cm"/>
                <inkml:channel name="F" type="integer" max="32767" units="dev"/>
              </inkml:traceFormat>
              <inkml:channelProperties>
                <inkml:channelProperty channel="X" name="resolution" value="1000" units="1/cm"/>
                <inkml:channelProperty channel="Y" name="resolution" value="1000" units="1/cm"/>
                <inkml:channelProperty channel="F" name="resolution" value="0" units="1/dev"/>
              </inkml:channelProperties>
            </inkml:inkSource>
          </inkml:context>

      """
    for (index, brush) in brushes.enumerated() {
      let width = centimeters(brush.widthUnits)
      xml += "    <inkml:brush xml:id=\"br\(index)\">\n"
      xml += "      <inkml:brushProperty name=\"width\" value=\"\(width)\" units=\"cm\"/>\n"
      xml += "      <inkml:brushProperty name=\"height\" value=\"\(width)\" units=\"cm\"/>\n"
      xml += "      <inkml:brushProperty name=\"color\" value=\"\(escaped(brush.color))\"/>\n"
      if brush.isHighlighter {
        xml += "      <inkml:brushProperty name=\"transparency\" value=\"128\"/>\n"
      }
      xml += "    </inkml:brush>\n"
    }
    xml += "  </inkml:definitions>\n"
    for trace in traces { xml += trace + "\n" }
    xml += "</inkml:ink>\n"
    return Data(xml.utf8)
  }

  /// Begrenzungsbox in EMU (off/ext) aus allen Punkten, gerechnet aus den gerundeten InkML-Werten.
  /// Eine Ausdehnung von 0 (Punkt, waagrechte oder senkrechte Linie) wird auf eine Einheit (360 EMU) gesetzt,
  /// wie PowerPoint es bei einem einzelnen Punkt schreibt – sonst hätte die Abbildung keinen Maßstab.
  public static func boundingBoxEMU(_ strokes: [InkStroke]) -> (x: Int, y: Int, width: Int, height: Int) {
    let points = strokes.flatMap(\.points)
    guard !points.isEmpty else { return (0, 0, 0, 0) }
    let xs = points.map { units($0.x) }
    let ys = points.map { units($0.y) }
    // Swift-Hinweis: `min()`/`max()` liefern Optionals; die Liste ist hier nicht leer, daher `!`.
    let minX = xs.min()!
    let minY = ys.min()!
    return (
      minX * emuPerUnit, minY * emuPerUnit,
      max(xs.max()! - minX, 1) * emuPerUnit, max(ys.max()! - minY, 1) * emuPerUnit
    )
  }

  // MARK: - In die Folie schreiben

  /// Fügt einen Freihand-Teil mit Ersatzbild an die Folie an (neue Teilnamen ohne Kollision: nächste freie Nummer).
  ///
  /// Alles wird zuerst vorbereitet und geprüft; erst wenn kein Fehler auftrat, wird das Paket geändert –
  /// bei einem Fehler bleibt `package` unverändert.
  public static func add(_ strokes: [InkStroke], toSlideID slideID: Int, fallbackPNG: Data, in package: inout OPCPackage)
    throws
  {
    guard strokes.contains(where: { !$0.points.isEmpty }) else { throw PresentationInkError.noStrokes }
    let drawn = strokes.filter { !$0.points.isEmpty }
    try validate(drawn)

    let structure = try PresentationStructure.read(package)
    guard let slidePart = structure.slides.first(where: { $0.slideID == slideID })?.partName else {
      throw PresentationInkError.slideNotFound(slideID)
    }

    // Folie: genau ein `</p:spTree>`, die Präfixe p, a und r an der Wurzel deklariert.
    guard let slideData = try package.data(of: slidePart) else { throw OPCError.partMissing(slidePart) }
    let slide = String(decoding: slideData, as: UTF8.self)
    let spTreeEnd = "</p:spTree>"
    guard occurrences(of: spTreeEnd, in: slide) == 1 else {
      throw PresentationInkError.malformedSlide("\(slidePart): nicht genau ein \(spTreeEnd)")
    }
    for namespace in [namespaceP, namespaceA, namespaceR] where !slide.contains(namespace) {
      throw PresentationInkError.malformedSlide("\(slidePart): \(namespace) fehlt")
    }

    // Beziehungen der Folie (fehlt die Datei, wird sie angelegt).
    let relsPart = relationshipsPart(of: slidePart)
    let relsClose = "</Relationships>"
    var rels: String
    if let relsData = try package.data(of: relsPart) {
      rels = String(decoding: relsData, as: UTF8.self)
      guard occurrences(of: relsClose, in: rels) == 1 else {
        throw PresentationInkError.malformedSlide("\(relsPart): nicht genau ein \(relsClose)")
      }
    } else {
      rels =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"></Relationships>"
    }

    let typesPart = "[Content_Types].xml"
    guard let typesData = try package.data(of: typesPart) else { throw OPCError.partMissing(typesPart) }
    var types = String(decoding: typesData, as: UTF8.self)
    let typesClose = "</Types>"
    guard occurrences(of: typesClose, in: types) == 1 else {
      throw PresentationInkError.malformedSlide("\(typesPart): nicht genau ein \(typesClose)")
    }

    // Neue Namen und Kennungen.
    let taken = Set(package.partNames.map { $0.lowercased() })
    let inkPart = freePartName(prefix: "ppt/ink/ink", suffix: ".xml", taken: taken)
    let imagePart = freePartName(prefix: "ppt/media/inkfallback", suffix: ".png", taken: taken)
    // Attribute dürfen in XML in einfachen oder doppelten Anführungszeichen stehen (Final Review Minor 5).
    let nextRelationship = (numbers(matching: #"\bId\s*=\s*["']rId(\d+)["']"#, in: rels).max() ?? 0) + 1
    let inkRelationshipID = "rId\(nextRelationship)"
    let imageRelationshipID = "rId\(nextRelationship + 1)"
    let shapeID =
      (numbers(matching: #"<(?:[A-Za-z_][\w.-]*:)?cNvPr\b[^>]*?\sid\s*=\s*["'](\d+)["']"#, in: slide).max() ?? 1) + 1
    let name = "Ink \(shapeID - 1)"
    let box = boundingBoxEMU(drawn)
    let transform =
      "<a:off x=\"\(box.x)\" y=\"\(box.y)\"/><a:ext cx=\"\(box.width)\" cy=\"\(box.height)\"/>"

    // Block wie in der geprüften Datei: Choice mit dem Freihand-Teil, Fallback mit dem Ersatzbild.
    let block =
      "<mc:AlternateContent xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\">"
      + "<mc:Choice xmlns:p14=\"http://schemas.microsoft.com/office/powerpoint/2010/main\" Requires=\"p14\">"
      + "<p:contentPart p14:bwMode=\"auto\" r:id=\"\(inkRelationshipID)\"><p14:nvContentPartPr><p14:cNvPr id=\"\(shapeID)\" name=\"\(name)\"/>"
      + "<p14:cNvContentPartPr/><p14:nvPr/></p14:nvContentPartPr><p14:xfrm>\(transform)</p14:xfrm>"
      + "</p:contentPart></mc:Choice>"
      + "<mc:Fallback><p:pic><p:nvPicPr><p:cNvPr id=\"\(shapeID)\" name=\"\(name)\"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>"
      + "<p:blipFill><a:blip r:embed=\"\(imageRelationshipID)\"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>"
      + "<p:spPr><a:xfrm>\(transform)</a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></p:spPr></p:pic></mc:Fallback>"
      + "</mc:AlternateContent>"
    // Swift-Hinweis: `insertionIndex` ist ein `String.Index`; `insert(contentsOf:at:)` fügt dort Text ein.
    var newSlide = slide
    newSlide.insert(contentsOf: block, at: try insertionIndex(in: slide, part: slidePart))

    rels = rels.replacingOccurrences(
      of: relsClose,
      with:
        "<Relationship Id=\"\(inkRelationshipID)\" Type=\"\(inkRelationshipType)\" Target=\"\(relativeTarget(from: slidePart, to: inkPart))\"/>"
        + "<Relationship Id=\"\(imageRelationshipID)\" Type=\"\(imageRelationshipType)\" Target=\"\(relativeTarget(from: slidePart, to: imagePart))\"/>"
        + relsClose)

    var typeAdditions = "<Override PartName=\"/\(inkPart)\" ContentType=\"\(inkContentType)\"/>"
    // Erweiterungen vergleicht OPC ohne Rücksicht auf Groß-/Kleinschreibung.
    if !matches(#"\bExtension\s*=\s*["']png["']"#, in: types, caseInsensitive: true) {
      typeAdditions += "<Default Extension=\"png\" ContentType=\"image/png\"/>"
    }
    types = types.replacingOccurrences(of: typesClose, with: typeAdditions + typesClose)

    // Ab hier wird nur noch geschrieben.
    package.set(Data(newSlide.utf8), for: slidePart)
    package.set(Data(rels.utf8), for: relsPart)
    package.set(Data(types.utf8), for: typesPart)
    package.set(inkML(drawn), for: inkPart)
    package.set(fallbackPNG, for: imagePart)
  }

  /// Hängt genau diese Freihand schon an der Folie (ADR-0026)? Geht die Antwort auf ein Hochladen verloren, versucht
  /// das direkte Speichern es erneut; ohne diese Prüfung stünden dieselben Striche dann zweimal da. Verglichen werden
  /// die Bytes der InkML-Teile, auf die die Folie verweist: `inkML` liefert für dieselben Striche immer dieselben.
  public static func contains(_ strokes: [InkStroke], onSlideID slideID: Int, in package: OPCPackage) throws -> Bool {
    let structure = try PresentationStructure.read(package)
    guard let slidePart = structure.slides.first(where: { $0.slideID == slideID })?.partName else {
      throw PresentationInkError.slideNotFound(slideID)
    }
    guard let relsData = try package.data(of: relationshipsPart(of: slidePart)) else { return false }
    let rels = String(decoding: relsData, as: UTF8.self)
    let wanted = inkML(strokes.filter { !$0.points.isEmpty })
    for part in package.partNames where part.hasPrefix("ppt/ink/") {
      let target = relativeTarget(from: slidePart, to: part)
      guard rels.contains("\"\(target)\"") || rels.contains("'\(target)'") || rels.contains("\"/\(part)\"") else {
        continue
      }
      if try package.data(of: part) == wanted { return true }
    }
    return false
  }

  // MARK: - Hilfen

  private struct BrushKey: Equatable {
    var color: String
    var widthUnits: Int
    var isHighlighter: Bool
  }

  /// Größter zulässiger Betrag einer Koordinate oder Breite in cm (100 m). Größere Werte sind kein Folieninhalt;
  /// die Grenze hält außerdem jede Umrechnung in `Int` und EMU weit im darstellbaren Bereich.
  static let maxMagnitudeCM = 10_000.0
  /// Kleinste geschriebene Strichbreite: 0,01 cm (10 Einheiten). Breite 0 wird darauf angehoben.
  static let minWidthUnits = 10

  /// Prüft alle Striche vor dem Schreiben: endliche Werte im Bereich ±`maxMagnitudeCM`, Breite nicht negativ,
  /// Farbe `#RRGGBB`. Breite 0 ist erlaubt und wird beim Schreiben auf `minWidthUnits` angehoben.
  static func validate(_ strokes: [InkStroke]) throws {
    func usable(_ value: Double) -> Bool { value.isFinite && abs(value) <= maxMagnitudeCM }
    for stroke in strokes {
      guard usable(stroke.widthCM), stroke.widthCM >= 0, normalizedColor(stroke.colorHex) != nil,
        stroke.points.allSatisfy({ usable($0.x) && usable($0.y) && $0.pressure.isFinite })
      else { throw PresentationInkError.invalidStroke }
    }
  }

  /// Farbe als `#RRGGBB` in Großbuchstaben; `nil`, wenn die Form nicht passt (Groß-/Kleinschreibung egal).
  static func normalizedColor(_ value: String) -> String? {
    let hex = value.dropFirst()
    guard value.hasPrefix("#"), hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
    return "#" + hex.uppercased()
  }

  /// cm → ganze InkML-Einheiten (0,01 mm). Fängt nie ab: nicht endliche Werte werden 0, zu große begrenzt
  /// (`add` lehnt beides vorher mit `invalidStroke` ab; das hier schützt nur den direkten Aufruf von `inkML`).
  static func units(_ centimeters: Double) -> Int {
    // Swift-Hinweis: `Int(_: Double)` bricht das Programm bei NaN, ±∞ oder Überlauf ab – daher vorher begrenzen.
    guard centimeters.isFinite else { return 0 }
    let bounded = min(max(centimeters, -maxMagnitudeCM), maxMagnitudeCM)
    return Int((bounded * Double(unitsPerCM)).rounded())
  }

  /// Strichbreite in Einheiten, mindestens `minWidthUnits` (auch bei 0, negativ oder nicht endlich).
  static func widthUnits(_ centimeters: Double) -> Int {
    max(units(centimeters), minWidthUnits)
  }

  /// Druck 0…1 → 0…32767, begrenzt; nicht endlich → 0.
  static func pressure(_ value: Double) -> Int {
    guard value.isFinite else { return 0 }
    return Int((min(max(value, 0), 1) * Double(maxPressure)).rounded())
  }

  /// Stelle, an der der Freihand-Block in die Folie kommt: direkt vor dem einzigen `</p:spTree>` – oder, wenn
  /// `p:spTree` mit einem `p:extLst` endet, davor (Schema CT_GroupShape: Formen…, dann `extLst?`).
  static func insertionIndex(in slide: String, part: String) throws -> String.Index {
    guard let end = slide.range(of: "</p:spTree>")?.lowerBound else {
      throw PresentationInkError.malformedSlide("\(part): </p:spTree> fehlt")
    }
    // Leerraum vor dem Ende überspringen.
    var tail = end
    while tail > slide.startIndex, slide[slide.index(before: tail)].isWhitespace { tail = slide.index(before: tail) }
    let head = slide[..<tail]
    if head.hasSuffix("<p:extLst/>") {
      return slide.index(tail, offsetBy: -"<p:extLst/>".count)
    }
    guard head.hasSuffix("</p:extLst>") else { return end }
    // Passendes öffnendes `<p:extLst>` rückwärts suchen (verschachtelte zählen mit).
    var depth = 0
    var cursor = tail
    while let open = slide.range(of: "<p:extLst", options: .backwards, range: slide.startIndex..<cursor) {
      let close = slide.range(of: "</p:extLst>", options: .backwards, range: slide.startIndex..<cursor)
      // Swift-Hinweis: `if let close, …` entpackt das Optional unter gleichem Namen (Swift 5.7).
      if let close, close.lowerBound > open.lowerBound {
        depth += 1
        cursor = close.lowerBound
      } else {
        // `<p:extLst` muss ein Element öffnen, nicht `<p:extLstX` sein.
        let next = slide[open.upperBound...].first
        cursor = open.lowerBound
        guard next == ">" || next == " " || next == "/" else { continue }
        if next == "/" { continue }  // selbstschließend innerhalb: ändert die Tiefe nicht
        depth -= 1
        if depth == 0 { return open.lowerBound }
      }
    }
    throw PresentationInkError.malformedSlide("\(part): p:extLst in p:spTree nicht geschlossen")
  }

  /// Ganze 0,01 mm als Dezimalzahl in cm ohne nachgestellte Nullen (5 → „0.005“, 100 → „0.1“, 1000 → „1“).
  static func centimeters(_ units: Int) -> String {
    let whole = units / unitsPerCM
    var fraction = String(units % unitsPerCM)
    fraction = String(repeating: "0", count: 3 - fraction.count) + fraction
    while fraction.hasSuffix("0") { fraction.removeLast() }
    return fraction.isEmpty ? "\(whole)" : "\(whole).\(fraction)"
  }

  static func escaped(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
  }

  static func occurrences(of needle: String, in haystack: String) -> Int {
    haystack.components(separatedBy: needle).count - 1
  }

  /// Kommt das Muster im Text vor?
  static func matches(_ pattern: String, in text: String, caseInsensitive: Bool = false) -> Bool {
    let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
    guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return false }
    return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

  /// Erste Gruppe jedes Treffers als Zahl.
  static func numbers(matching pattern: String, in text: String) -> [Int] {
    // Swift-Hinweis: `NSRegularExpression` arbeitet auf UTF-16-Bereichen (`NSRange`); `Range(_:in:)` übersetzt
    // sie zurück in String-Indizes.
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
      Range(match.range(at: 1), in: text).flatMap { Int(text[$0]) }
    }
  }

  /// Kleinste Nummer ab 1, deren Teilname – ohne Rücksicht auf Groß-/Kleinschreibung – noch nicht vergeben ist.
  static func freePartName(prefix: String, suffix: String, taken: Set<String>) -> String {
    var number = 1
    while taken.contains("\(prefix)\(number)\(suffix)".lowercased()) { number += 1 }
    return "\(prefix)\(number)\(suffix)"
  }

  /// `<ordner>/_rels/<name>.rels` zu einem Teil.
  static func relationshipsPart(of part: String) -> String {
    guard let slash = part.lastIndex(of: "/") else { return "_rels/\(part).rels" }
    return "\(part[..<slash])/_rels/\(part[part.index(after: slash)...]).rels"
  }

  /// Relatives Beziehungsziel vom Ordner des Quellteils zum Zielteil (`ppt/slides/slide1.xml` → `../ink/ink1.xml`).
  static func relativeTarget(from source: String, to target: String) -> String {
    let sourceDirectory = source.split(separator: "/").dropLast()
    let targetComponents = target.split(separator: "/")
    var common = 0
    while common < sourceDirectory.count, common < targetComponents.count - 1,
      sourceDirectory[sourceDirectory.startIndex + common] == targetComponents[common]
    {
      common += 1
    }
    let up = Array(repeating: "..", count: sourceDirectory.count - common)
    return (up + targetComponents[common...].map(String.init)).joined(separator: "/")
  }
}
