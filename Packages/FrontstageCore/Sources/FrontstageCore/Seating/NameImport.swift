import Foundation

// Swift-Hinweis: Auf Linux und Windows liegt `XMLParser` in einem eigenen Modul; auf Apple-Plattformen in Foundation.
#if canImport(FoundationXML)
  import FoundationXML
#endif

/// Namen aus einer Datei für die Klassenliste (FR-22.9): Excel (`.xlsx`), CSV oder Textdatei werden zu einer Tabelle
/// aus Textzellen; daraus entstehen Anzeigenamen, eine Zeile je Person. Die Datei wird nur gelesen, nie gespeichert;
/// übernommen werden nur die Anzeigenamen (ADR-0021).
public enum NameImportError: Error, Equatable, Sendable {
  /// Die Datei ist zu groß für eine Namensliste.
  case tooLarge
  /// Weder lesbarer Text noch eine Excel-Arbeitsmappe.
  case unreadable
}

/// Eine Tabelle aus Textzellen; Zeilen dürfen verschieden lang sein. Leere Zeilen sind schon entfernt.
public struct NameTable: Equatable, Sendable {
  public var rows: [[String]]

  public init(rows: [[String]]) {
    self.rows = rows.filter { row in row.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
  }

  /// Zahl der Spalten (die längste Zeile).
  public var columnCount: Int { rows.map(\.count).max() ?? 0 }

  /// Zelle oder leerer Text, getrimmt.
  public func cell(_ row: Int, _ column: Int) -> String {
    guard rows.indices.contains(row), rows[row].indices.contains(column) else { return "" }
    return rows[row][column].trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

/// Wie aus Vor- und Nachname der Anzeigename entsteht (Platzhalter „Vorname und Anfangsbuchstabe“, FR-22.1).
public enum NameImportFormat: String, CaseIterable, Sendable {
  /// „Max M.“
  case firstNameInitial
  /// „Max Mustermann“
  case fullName
  /// „Max“
  case firstNameOnly
}

/// Welche Spalten was enthalten; `lastName` fehlt bei einer Liste mit nur einer Namensspalte.
public struct NameColumns: Equatable, Sendable {
  public var firstName: Int
  public var lastName: Int?
  /// Die erste Zeile ist eine Überschrift („Vorname“, „Name“) und wird übersprungen.
  public var hasHeader: Bool

  public init(firstName: Int, lastName: Int?, hasHeader: Bool) {
    self.firstName = firstName
    self.lastName = lastName
    self.hasHeader = hasHeader
  }
}

public enum NameImport {
  /// Obergrenze für die Dateigröße: Eine Namensliste ist klein; größere Dateien sind keine.
  public static let maxFileBytes = 5_000_000

  /// Liest `data` als Excel-Arbeitsmappe (erstes Blatt), sonst als CSV oder Text.
  public static func table(from data: Data) throws -> NameTable {
    guard data.count <= maxFileBytes else { throw NameImportError.tooLarge }
    // ZIP beginnt mit „PK\u{3}\u{4}“: dann nur als Arbeitsmappe, nie als Text.
    if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
      return try XLSXSheetReader.firstSheet(of: data)
    }
    guard let text = decodeText(data) else { throw NameImportError.unreadable }
    return delimitedTable(text)
  }

  // MARK: Text und CSV

  /// UTF-8 (mit oder ohne BOM), UTF-16 mit BOM, sonst Windows-1252 (CSV aus Excel unter Windows).
  static func decodeText(_ data: Data) -> String? {
    let bytes = [UInt8](data.prefix(3))
    if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { return String(data: data.dropFirst(3), encoding: .utf8) }
    if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) {
      return String(data: data, encoding: .utf16)
    }
    if let text = String(data: data, encoding: .utf8) { return text }
    return String(data: data, encoding: .windowsCP1252)
  }

  /// Trennzeichen aus der ersten nicht leeren Zeile: Tabulator, Semikolon oder Komma (das häufigste außerhalb von
  /// Anführungszeichen); ohne eines davon eine Spalte je Zeile (Textdatei). Eine Liste „Nachname, Vorname“ bleibt
  /// ebenfalls einspaltig, damit `splitFullName` sie zerlegt (siehe `isSurnameFirstList`).
  static func delimitedTable(_ text: String) -> NameTable {
    let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    let firstLine = normalized.split(separator: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    let candidates: [Character] = ["\t", ";", ","]
    var best: (Character, Int)?
    for candidate in candidates {
      let count = countOutsideQuotes(candidate, in: String(firstLine ?? ""))
      if count > 0, count > (best?.1 ?? 0) { best = (candidate, count) }
    }
    guard let delimiter = best?.0, !isSurnameFirstList(normalized) else {
      return NameTable(rows: normalized.split(separator: "\n", omittingEmptySubsequences: true).map { [String($0)] })
    }
    return NameTable(rows: parseDelimited(normalized, delimiter: delimiter))
  }

  /// Liste „Mustermann, Max“: kein Tabulator, Semikolon oder Anführungszeichen; jede Zeile mit Komma hat genau eines
  /// mit Leerzeichen dahinter (CSV-Exporte schreiben keines: `Max,Mustermann`), und die erste Zeile ist so eine Zeile
  /// ohne Spaltenüberschrift („Nachname, Vorname“ bleibt eine CSV).
  private static func isSurnameFirstList(_ text: String) -> Bool {
    guard !text.contains(where: { $0 == "\t" || $0 == ";" || $0 == "\"" }) else { return false }
    let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    guard let first = lines.first, first.contains(",") else { return false }
    let headers = first.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    guard !headers.contains(where: { firstNameHeaders.contains($0) || lastNameHeaders.contains($0) }) else {
      return false
    }
    return lines.allSatisfy { line in
      let parts = line.split(separator: ",", omittingEmptySubsequences: false)
      return parts.count == 1 || (parts.count == 2 && parts[1].first?.isWhitespace == true)
    }
  }

  private static func countOutsideQuotes(_ character: Character, in line: String) -> Int {
    var inQuotes = false
    var count = 0
    for current in line {
      if current == "\"" {
        inQuotes.toggle()
      } else if current == character, !inQuotes {
        count += 1
      }
    }
    return count
  }

  /// CSV nach RFC 4180: Felder in Anführungszeichen dürfen Trennzeichen und Zeilenumbrüche enthalten, `""` ist ein
  /// Anführungszeichen.
  private static func parseDelimited(_ text: String, delimiter: Character) -> [[String]] {
    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var inQuotes = false
    var iterator = text.makeIterator()
    var pending: Character? = iterator.next()
    while let current = pending {
      pending = iterator.next()
      if inQuotes {
        if current == "\"" {
          if pending == "\"" {
            field.append("\"")
            pending = iterator.next()
          } else {
            inQuotes = false
          }
        } else {
          field.append(current)
        }
      } else if current == "\"" {
        inQuotes = true
      } else if current == delimiter {
        row.append(field)
        field = ""
      } else if current == "\n" {
        row.append(field)
        rows.append(row)
        row = []
        field = ""
      } else {
        field.append(current)
      }
    }
    if !field.isEmpty || !row.isEmpty {
      row.append(field)
      rows.append(row)
    }
    return rows
  }

  // MARK: Spalten erkennen

  private static let firstNameHeaders = ["vorname", "vornamen", "rufname", "first name", "firstname", "given name"]
  private static let lastNameHeaders = [
    "nachname", "familienname", "zuname", "name", "last name", "lastname", "surname", "family name",
  ]

  /// Vorschlag aus der Überschrift: „Vorname“ und „Nachname“/„Name“; ohne erkennbare Überschrift die erste Spalte
  /// als Vorname und, bei mindestens zwei Spalten, die zweite als Nachname.
  public static func suggestedColumns(for table: NameTable) -> NameColumns {
    let header = (table.rows.first ?? []).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    let first = header.firstIndex { firstNameHeaders.contains($0) }
    let last = header.firstIndex { lastNameHeaders.contains($0) }
    if let first {
      return NameColumns(firstName: first, lastName: last == first ? nil : last, hasHeader: true)
    }
    if let last {
      // Nur eine Namensspalte mit Überschrift („Name“): sie trägt den ganzen Namen.
      return NameColumns(firstName: last, lastName: nil, hasHeader: true)
    }
    return NameColumns(firstName: 0, lastName: table.columnCount >= 2 ? 1 : nil, hasHeader: false)
  }

  // MARK: Anzeigenamen

  /// Eine Zeile je Person; leere Namen und doppelte Eingabezeilen (gleicher Vor- und Nachname) entfallen, Reihenfolge
  /// wie in der Datei. Zwei Personen mit gleichem gekürzten Anzeigenamen bleiben beide. Die Länge prüft erst das
  /// Hinzufügen (`Student.normalizedName`), damit die Lehrkraft zu lange Namen im Eingabefeld noch kürzen kann.
  public static func displayNames(
    from table: NameTable, columns: NameColumns, format: NameImportFormat
  ) -> [String] {
    // Schlüssel aus Vor- und Nachname, nicht aus dem gekürzten Anzeigenamen; er lebt nur während des Aufrufs.
    var seen = Set<[String]>()
    var names: [String] = []
    let start = columns.hasHeader ? 1 : 0
    guard start < table.rows.count else { return [] }
    for row in start..<table.rows.count {
      var first = collapse(table.cell(row, columns.firstName))
      var last = columns.lastName.map { collapse(table.cell(row, $0)) } ?? ""
      // Nur eine Namensspalte: der ganze Name steht in einer Zelle.
      if columns.lastName == nil { (first, last) = splitFullName(first) }
      guard let name = displayName(first: first, last: last, format: format), seen.insert([first, last]).inserted
      else {
        continue
      }
      names.append(name)
    }
    return names
  }

  static func displayName(first: String, last: String, format: NameImportFormat) -> String? {
    if first.isEmpty { return last.isEmpty ? nil : last }
    switch format {
    case .firstNameOnly:
      return first
    case .fullName:
      return last.isEmpty ? first : "\(first) \(last)"
    case .firstNameInitial:
      guard let initial = last.first else { return first }
      return "\(first) \(initial)."
    }
  }

  /// Ganzer Name in einer Zelle: „Mustermann, Max“ (Nachname zuerst, mit Komma) oder „Max Mustermann“ (das letzte
  /// Wort ist der Nachname). Ein einzelnes Wort ist der Vorname.
  static func splitFullName(_ name: String) -> (first: String, last: String) {
    if let comma = name.firstIndex(of: ",") {
      let last = collapse(String(name[..<comma]))
      let first = collapse(String(name[name.index(after: comma)...]))
      return first.isEmpty ? (last, "") : (first, last)
    }
    let words = name.split(separator: " ")
    guard words.count >= 2, let lastWord = words.last else { return (name, "") }
    return (words.dropLast().joined(separator: " "), String(lastWord))
  }

  /// Mehrfache Leerzeichen zu einem; getrimmt.
  private static func collapse(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }
}

/// Liest das erste Arbeitsblatt einer `.xlsx`-Datei als Textzellen: geteilte Texte, Text direkt in der Zelle und
/// Zahlen (als Text). Formeln zählen mit ihrem gespeicherten Ergebnis. Kein Fremdcode: der ZIP-Container über
/// `OPCPackage`, die XML-Teile über `XMLParser`.
enum XLSXSheetReader {
  static func firstSheet(of data: Data) throws -> NameTable {
    let package: OPCPackage
    do {
      package = try OPCPackage(data: data)
    } catch {
      throw NameImportError.unreadable
    }
    let sheetPart = try firstSheetPart(in: package)
    guard let sheetData = try? package.data(of: sheetPart) else { throw NameImportError.unreadable }
    let shared = (try? package.data(of: "xl/sharedStrings.xml")).map(sharedStrings) ?? []
    return try cells(sheetData, sharedStrings: shared)
  }

  /// Pfad des ersten Blatts laut `workbook.xml` und seinen Beziehungen; sonst das erste `xl/worksheets/*.xml`.
  static func firstSheetPart(in package: OPCPackage) throws -> String {
    if let workbook = try? package.data(of: "xl/workbook.xml"),
      let rels = try? package.data(of: "xl/_rels/workbook.xml.rels")
    {
      let sheets = WorkbookHandler()
      let relationships = RelationshipHandler()
      if parse(sheets, workbook), parse(relationships, rels), let id = sheets.firstRelationshipID,
        let target = relationships.targets[id]
      {
        let part = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
        if package.partNames.contains(part) { return part }
      }
    }
    let worksheets = package.partNames.filter { $0.hasPrefix("xl/worksheets/") && $0.hasSuffix(".xml") }.sorted()
    guard let first = worksheets.first else { throw NameImportError.unreadable }
    return first
  }

  static func sharedStrings(_ data: Data) -> [String] {
    let handler = SharedStringsHandler()
    return parse(handler, data) ? handler.strings : []
  }

  static func cells(_ data: Data, sharedStrings: [String]) throws -> NameTable {
    let handler = SheetHandler(sharedStrings: sharedStrings)
    guard parse(handler, data) else { throw NameImportError.unreadable }
    return NameTable(rows: handler.rows)
  }

  /// Spaltennummer aus einem Zellbezug: „A1“ → 0, „B7“ → 1, „AA3“ → 26.
  static func columnIndex(of reference: String) -> Int? {
    var index = 0
    var hasLetter = false
    for scalar in reference.unicodeScalars {
      guard scalar.value >= 65, scalar.value <= 90 else { break }
      index = index * 26 + Int(scalar.value - 64)
      hasLetter = true
    }
    return hasLetter ? index - 1 : nil
  }

  private static func parse(_ handler: XMLParserDelegate, _ data: Data) -> Bool {
    let parser = XMLParser(data: data)
    parser.shouldProcessNamespaces = true
    parser.delegate = handler
    return parser.parse()
  }

  /// Attribut nach lokalem Namen, unabhängig vom Präfix (`r:id`).
  private static func attribute(_ name: String, in attributes: [String: String]) -> String? {
    attributes.first { $0.key == name || $0.key.hasSuffix(":" + name) }?.value
  }

  private final class WorkbookHandler: NSObject, XMLParserDelegate {
    var firstRelationshipID: String?

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      guard elementName == "sheet", firstRelationshipID == nil else { return }
      // `r:id` verweist auf die Beziehung; `sheetId` ist eine andere Nummer.
      firstRelationshipID = attributeDict.first { $0.key.hasSuffix(":id") }?.value
    }
  }

  private final class RelationshipHandler: NSObject, XMLParserDelegate {
    var targets: [String: String] = [:]

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      guard elementName == "Relationship", let id = attributeDict["Id"], let target = attributeDict["Target"] else {
        return
      }
      targets[id] = target
    }
  }

  /// `<si>` mit `<t>` oder mehreren `<r><t>` (formatierte Abschnitte); `<rPh>` (Lautschrift) zählt nicht mit.
  private final class SharedStringsHandler: NSObject, XMLParserDelegate {
    var strings: [String] = []
    private var current: String?
    private var inText = false
    private var phoneticDepth = 0

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      switch elementName {
      case "si": current = ""
      case "rPh": phoneticDepth += 1
      case "t": inText = phoneticDepth == 0
      default: break
      }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
      if inText { current?.append(string) }
    }

    func parser(
      _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?
    ) {
      switch elementName {
      case "si":
        strings.append(current ?? "")
        current = nil
      case "rPh": phoneticDepth -= 1
      case "t": inText = false
      default: break
      }
    }
  }

  private final class SheetHandler: NSObject, XMLParserDelegate {
    let sharedStrings: [String]
    var rows: [[String]] = []
    private var row: [String]?
    private var column = 0
    private var type: String?
    private var value = ""
    private var collecting = false

    /// Höchstens so viele Spalten je Zeile (schützt vor Zellbezügen wie „XFD1“).
    private static let columnLimit = 64

    init(sharedStrings: [String]) {
      self.sharedStrings = sharedStrings
    }

    func parser(
      _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
      qualifiedName qName: String?, attributes attributeDict: [String: String]
    ) {
      switch elementName {
      case "row":
        row = []
      case "c":
        column = attributeDict["r"].flatMap(XLSXSheetReader.columnIndex(of:)) ?? (row?.count ?? 0)
        type = attributeDict["t"]
        value = ""
      case "v", "t":
        collecting = true
      default: break
      }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
      if collecting { value.append(string) }
    }

    func parser(
      _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?
    ) {
      switch elementName {
      case "v", "t":
        collecting = false
      case "c":
        guard var current = row, column < Self.columnLimit else { return }
        let text: String
        if type == "s" {
          text = Int(value.trimmingCharacters(in: .whitespaces)).flatMap {
            sharedStrings.indices.contains($0) ? sharedStrings[$0] : nil
          } ?? ""
        } else {
          text = value
        }
        while current.count < column { current.append("") }
        if current.count == column { current.append(text) } else { current[column] = text }
        row = current
      case "row":
        if let row { rows.append(row) }
        row = nil
      default: break
      }
    }
  }
}
