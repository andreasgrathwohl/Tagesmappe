import Foundation

// Swift-Hinweis: Auf Linux und Windows liegt `XMLParser` in einem eigenen Modul; auf Apple-Plattformen
// steckt er in Foundation.
#if canImport(FoundationXML)
  import FoundationXML
#endif

/// Foliengröße in EMU (English Metric Units, 914400 je Zoll).
public struct SlideSize: Hashable, Codable, Sendable {
  public let width: Int
  public let height: Int

  public init(width: Int, height: Int) {
    self.width = width
    self.height = height
  }
}

/// Eine Folie einer Präsentation (Glossar „Slide“).
public struct PresentationSlide: Hashable, Codable, Sendable {
  /// `p:sldId/@id` – bleibt beim Umsortieren, Einfügen und Löschen anderer Folien gleich.
  public let slideID: Int
  /// Teilname im Paket, z. B. `ppt/slides/slide2.xml`.
  public let partName: String
  public let isHidden: Bool
  /// Text der Notizfolie, Absätze mit „\n“; ohne Text `nil` (Glossar „SpeakerNote“).
  public let speakerNote: String?

  public init(slideID: Int, partName: String, isHidden: Bool, speakerNote: String?) {
    self.slideID = slideID
    self.partName = partName
    self.isHidden = isHidden
    self.speakerNote = speakerNote
  }
}

/// Folienfolge und -größe einer Präsentation, gelesen aus dem OPC-Paket (FR-6.5). `Codable`, damit die App sie
/// zusammen mit der Folien-Fassung desselben Stands zwischenspeichern kann.
public struct PresentationStructure: Hashable, Codable, Sendable {
  public let slides: [PresentationSlide]
  public let slideSize: SlideSize

  public init(slides: [PresentationSlide], slideSize: SlideSize) {
    self.slides = slides
    self.slideSize = slideSize
  }

  private static let slideRelationship = "/relationships/slide"
  private static let notesRelationship = "/relationships/notesSlide"

  /// Liest `ppt/presentation.xml`, deren Beziehungen, jede Folie und – falls vorhanden – ihre Notizfolie.
  /// Wirft `OPCError.partMissing`, wenn ein Pflichtteil fehlt, und `OPCError.corrupt` bei kaputtem XML.
  public static func read(_ package: OPCPackage) throws -> PresentationStructure {
    let presentationPart = "ppt/presentation.xml"
    guard let presentationData = try package.data(of: presentationPart) else {
      throw OPCError.partMissing(presentationPart)
    }
    let presentation = try parse(PresentationHandler(), presentationData, presentationPart)
    guard let size = presentation.size else { throw OPCError.corrupt("p:sldSz fehlt in \(presentationPart)") }

    let relationships = try readRelationships(package, ofPart: presentationPart)
    var slides: [PresentationSlide] = []
    for entry in presentation.slideEntries {
      guard let relationship = relationships.first(where: { $0.id == entry.relationshipID }),
        relationship.type.hasSuffix(slideRelationship)
      else { throw OPCError.corrupt("Beziehung \(entry.relationshipID) der Folie \(entry.id) fehlt") }
      let partName = resolve(relationship.target, from: presentationPart)
      guard let slideData = try package.data(of: partName) else { throw OPCError.partMissing(partName) }
      let slide = try parse(SlideHandler(), slideData, partName)

      var note: String?
      let slideRelationships = try readRelationships(package, ofPart: partName)
      if let notes = slideRelationships.first(where: { $0.type.hasSuffix(notesRelationship) }) {
        let notesPart = resolve(notes.target, from: partName)
        if let notesData = try package.data(of: notesPart) {
          note = try parse(NotesHandler(), notesData, notesPart).text
        }
      }
      slides.append(
        PresentationSlide(slideID: entry.id, partName: partName, isHidden: slide.isHidden, speakerNote: note))
    }
    return PresentationStructure(slides: slides, slideSize: SlideSize(width: size.width, height: size.height))
  }

  // MARK: - Beziehungen

  struct Relationship {
    var id: String
    var type: String
    var target: String
  }

  /// Beziehungen eines Teils aus `<ordner>/_rels/<name>.rels`; ohne Datei leer.
  static func readRelationships(_ package: OPCPackage, ofPart part: String) throws -> [Relationship] {
    let slash = part.lastIndex(of: "/")
    let directory = slash.map { String(part[..<$0]) + "/" } ?? ""
    let name = slash.map { String(part[part.index(after: $0)...]) } ?? part
    let relsPart = "\(directory)_rels/\(name).rels"
    guard let data = try package.data(of: relsPart) else { return [] }
    return try parse(RelationshipsHandler(), data, relsPart).relationships
  }

  /// Löst ein Beziehungsziel relativ zum Quellteil auf („../“ und „./“ werden gekürzt);
  /// ein führender „/“ ist absolut vom Paketstamm.
  static func resolve(_ target: String, from sourcePart: String) -> String {
    if target.hasPrefix("/") { return String(target.dropFirst()) }
    var components = sourcePart.split(separator: "/", omittingEmptySubsequences: true).dropLast().map(String.init)
    for piece in target.split(separator: "/", omittingEmptySubsequences: true) {
      switch piece {
      case ".": continue
      case "..": if !components.isEmpty { components.removeLast() }
      default: components.append(String(piece))
      }
    }
    return components.joined(separator: "/")
  }

  // MARK: - XML

  /// Swift-Hinweis: `XMLParser` ist ein Delegate-Parser (ObjC-Erbe). Mit `shouldProcessNamespaces`
  /// liefert er `elementName` als lokalen Namen ohne Präfix; Attribute behalten ihr Präfix (`r:id`),
  /// das je Datei anders heißen kann – darum vergleichen die Handler nur das Namensende.
  private static func parse<Handler: XMLParserDelegate>(_ handler: Handler, _ data: Data, _ part: String) throws
    -> Handler
  {
    let parser = XMLParser(data: data)
    parser.shouldProcessNamespaces = true
    parser.delegate = handler
    guard parser.parse() else {
      throw OPCError.corrupt("XML nicht lesbar: \(part)")
    }
    return handler
  }

  /// Attributwert zu einem lokalen Namen, unabhängig vom Präfix. Mit `prefixed` nur Attribute mit Präfix.
  fileprivate static func attribute(_ name: String, in attributes: [String: String], prefixed: Bool = false)
    -> String?
  {
    for (key, value) in attributes {
      if prefixed {
        if key.hasSuffix(":" + name) { return value }
      } else if key == name {
        return value
      }
    }
    return nil
  }

  private final class PresentationHandler: NSObject, XMLParserDelegate {
    var slideEntries: [(id: Int, relationshipID: String)] = []
    var size: (width: Int, height: Int)?

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      switch elementName {
      case "sldId":
        if let id = attribute("id", in: attributeDict).flatMap({ Int($0) }),
          let rid = attribute("id", in: attributeDict, prefixed: true)
        {
          slideEntries.append((id, rid))
        }
      case "sldSz":
        if let width = attribute("cx", in: attributeDict).flatMap({ Int($0) }),
          let height = attribute("cy", in: attributeDict).flatMap({ Int($0) })
        {
          size = (width, height)
        }
      default: break
      }
    }
  }

  private final class SlideHandler: NSObject, XMLParserDelegate {
    var isHidden = false
    private var depth = 0

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      depth += 1
      if depth == 1, elementName == "sld", let show = attribute("show", in: attributeDict) {
        isHidden = show == "0" || show.lowercased() == "false"
      }
    }

    func parser(
      _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?
    ) {
      depth -= 1
    }
  }

  private final class RelationshipsHandler: NSObject, XMLParserDelegate {
    var relationships: [Relationship] = []

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      guard elementName == "Relationship", let id = attribute("Id", in: attributeDict),
        let type = attribute("Type", in: attributeDict), let target = attribute("Target", in: attributeDict)
      else { return }
      // Extern verlinkte Ziele (Hyperlinks) sind keine Teile des Pakets.
      if attribute("TargetMode", in: attributeDict) == "External" { return }
      relationships.append(Relationship(id: id, type: type, target: target))
    }
  }

  /// Sammelt den Text aller `a:t` in Formen mit `p:ph type="body"`; je `a:p` eine Zeile.
  private final class NotesHandler: NSObject, XMLParserDelegate {
    private var inShape = false
    private var isBody = false
    private var paragraphs: [String] = []
    private var currentParagraph: String?
    private var inText = false
    private var collected: [String] = []

    var text: String? {
      let joined = collected.joined(separator: "\n")
      return joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : joined
    }

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      switch elementName {
      case "sp":
        inShape = true
        isBody = false
        paragraphs = []
      case "ph" where inShape:
        if attribute("type", in: attributeDict) == "body" { isBody = true }
      case "p" where inShape:
        currentParagraph = ""
      case "t" where currentParagraph != nil:
        inText = true
      default: break
      }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
      if inText { currentParagraph? += string }
    }

    func parser(
      _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?
    ) {
      switch elementName {
      case "t": inText = false
      case "p":
        if let paragraph = currentParagraph {
          paragraphs.append(paragraph)
          currentParagraph = nil
        }
      case "sp":
        if isBody { collected.append(contentsOf: paragraphs) }
        inShape = false
        isBody = false
      default: break
      }
    }
  }
}
