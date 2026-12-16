import Foundation
import Testing

@testable import FrontstageCore

/// FR-22.9: Namen aus Excel, CSV oder Textdatei. Alle Namen erfunden.
@Suite("Name Import") struct NameImportTests {
  // MARK: Text und CSV

  @Test("Textdatei: eine Spalte je Zeile, leere Zeilen entfallen")
  func plainText() throws {
    let table = try NameImport.table(from: Data("Max M.\n\nLena K.\r\nTom B.\n".utf8))
    #expect(table.rows == [["Max M."], ["Lena K."], ["Tom B."]])
  }

  @Test("CSV mit Semikolon und Überschrift: Vorname und Nachname werden erkannt")
  func semicolonCSVWithHeader() throws {
    let csv = "Nachname;Vorname;Klasse\nMustermann;Max;8b\nKurz;Lena;8b\n"
    let table = try NameImport.table(from: Data(csv.utf8))
    let columns = NameImport.suggestedColumns(for: table)
    #expect(columns == NameColumns(firstName: 1, lastName: 0, hasHeader: true))
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial) == ["Max M.", "Lena K."])
    #expect(
      NameImport.displayNames(from: table, columns: columns, format: .fullName) == ["Max Mustermann", "Lena Kurz"])
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameOnly) == ["Max", "Lena"])
  }

  @Test("CSV: Anführungszeichen mit Trennzeichen und doppeltem Anführungszeichen im Feld")
  func quotedFields() {
    let table = NameImport.delimitedTable("\"Max, der Erste\",\"A\"\"B\"\nLena,K\n")
    #expect(table.rows == [["Max, der Erste", "A\"B"], ["Lena", "K"]])
  }

  @Test("Tabulator (aus Excel kopiert) schlägt Komma in derselben Zeile")
  func tabSeparated() {
    let table = NameImport.delimitedTable("Vorname\tName\nMax\tMustermann, jun.\n")
    #expect(table.rows == [["Vorname", "Name"], ["Max", "Mustermann, jun."]])
  }

  @Test("Windows-1252 (CSV aus Excel unter Windows) und UTF-8 mit BOM werden gelesen")
  func encodings() throws {
    let cp1252 = Data([0x4A, 0xFC, 0x72, 0x67, 0x65, 0x6E])  // „Jürgen“
    #expect(try NameImport.table(from: cp1252).rows == [["Jürgen"]])
    let bom = Data([0xEF, 0xBB, 0xBF]) + Data("Ömer".utf8)
    #expect(try NameImport.table(from: bom).rows == [["Ömer"]])
  }

  @Test("Ohne Überschrift: erste Spalte Vorname, zweite Nachname")
  func noHeader() throws {
    let table = try NameImport.table(from: Data("Max,Mustermann\nLena,Kurz\n".utf8))
    let columns = NameImport.suggestedColumns(for: table)
    #expect(columns == NameColumns(firstName: 0, lastName: 1, hasHeader: false))
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial) == ["Max M.", "Lena K."])
  }

  @Test("Eine Namensspalte: „Max Mustermann“ und „Mustermann, Max“ werden zerlegt")
  func singleColumnFullNames() {
    let table = NameTable(rows: [["Name"], ["Max Mustermann"], ["Kurz, Lena"], ["Tom"], ["Anna Maria Beck"]])
    let columns = NameImport.suggestedColumns(for: table)
    #expect(columns == NameColumns(firstName: 0, lastName: nil, hasHeader: true))
    #expect(
      NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial)
        == ["Max M.", "Lena K.", "Tom", "Anna Maria B."])
    #expect(
      NameImport.displayNames(from: table, columns: columns, format: .fullName)
        == ["Max Mustermann", "Lena Kurz", "Tom", "Anna Maria Beck"])
  }

  @Test("Doppelte Zeilen und leere Namen entfallen; fehlt der Vorname, zählt der Nachname")
  func duplicatesAndGaps() {
    let table = NameTable(
      rows: [["Max", "Mustermann"], ["Max ", " Mustermann"], ["", "Kurz"], ["", "Kurz"], ["", ""]])
    let columns = NameColumns(firstName: 0, lastName: 1, hasHeader: false)
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial) == ["Max M.", "Kurz"])
  }

  @Test("Zwei Personen mit gleichem gekürzten Anzeigenamen bleiben beide erhalten")
  func samePersonsInitialStaysTwice() {
    let table = NameTable(rows: [["Max", "Mustermann"], ["Max", "Muster"]])
    let columns = NameColumns(firstName: 0, lastName: 1, hasHeader: false)
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial) == ["Max M.", "Max M."])
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameOnly) == ["Max", "Max"])
  }

  @Test("Textliste „Nachname, Vorname“ bleibt eine Spalte und wird nicht vertauscht")
  func lastNameCommaFirstNameList() throws {
    let table = try NameImport.table(from: Data("Mustermann, Max\nBeispiel, Lena\nTom\n".utf8))
    #expect(table.columnCount == 1)
    let columns = NameImport.suggestedColumns(for: table)
    #expect(
      NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial)
        == ["Max M.", "Lena B.", "Tom"])
  }

  @Test("Komma mit Leerzeichen und Überschrift bleibt eine CSV mit zwei Spalten")
  func commaSpaceWithHeaderStaysCSV() throws {
    let table = try NameImport.table(from: Data("Nachname, Vorname\nMustermann, Max\n".utf8))
    let columns = NameImport.suggestedColumns(for: table)
    #expect(columns == NameColumns(firstName: 1, lastName: 0, hasHeader: true))
    #expect(NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial) == ["Max M."])
  }

  @Test("Zu große Datei und Binärdaten ohne ZIP werden abgewiesen")
  func rejects() {
    #expect(throws: NameImportError.tooLarge) {
      try NameImport.table(from: Data(count: NameImport.maxFileBytes + 1))
    }
    #expect(throws: NameImportError.unreadable) {
      try NameImport.table(from: Data([0x50, 0x4B, 0x03, 0x04, 0x00]))
    }
  }

  // MARK: Excel

  @Test("Excel: erstes Blatt laut Arbeitsmappe, geteilte und direkte Texte, Lücken in Zeilen")
  func xlsxFirstSheet() throws {
    let table = try NameImport.table(from: try Self.workbook())
    #expect(table.rows == [["Vorname", "Nachname"], ["Max", "Mustermann"], ["Lena", "", "8b"], ["Tom", "Beck"]])
    let columns = NameImport.suggestedColumns(for: table)
    #expect(
      NameImport.displayNames(from: table, columns: columns, format: .firstNameInitial)
        == ["Max M.", "Lena", "Tom B."])
  }

  @Test("Excel: Spaltenbuchstaben werden zu Nummern")
  func columnIndex() {
    #expect(XLSXSheetReader.columnIndex(of: "A1") == 0)
    #expect(XLSXSheetReader.columnIndex(of: "C12") == 2)
    #expect(XLSXSheetReader.columnIndex(of: "AA3") == 26)
    #expect(XLSXSheetReader.columnIndex(of: "7") == nil)
  }

  /// Kleine Arbeitsmappe mit zwei Blättern; das erste laut `workbook.xml` liegt bewusst in `sheet2.xml`.
  static func workbook() throws -> Data {
    // Leeres ZIP: nur das Ende des Zentralverzeichnisses (22 Byte).
    var package = try OPCPackage(data: Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)))
    let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    package.set(
      Data(
        """
        <workbook xmlns="\(main)" xmlns:r="\(rel)"><sheets>
        <sheet name="Klasse" sheetId="1" r:id="rId7"/><sheet name="Alt" sheetId="2" r:id="rId8"/>
        </sheets></workbook>
        """.utf8), for: "xl/workbook.xml")
    package.set(
      Data(
        """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId8" Type="ws" Target="worksheets/sheet1.xml"/>
        <Relationship Id="rId7" Type="ws" Target="worksheets/sheet2.xml"/>
        </Relationships>
        """.utf8), for: "xl/_rels/workbook.xml.rels")
    package.set(
      Data(
        """
        <sst xmlns="\(main)"><si><t>Vorname</t></si><si><t>Nachname</t></si>
        <si><r><t>Ma</t></r><r><t>x</t></r></si><si><t>Mustermann</t></si></sst>
        """.utf8), for: "xl/sharedStrings.xml")
    package.set(
      Data(
        """
        <worksheet xmlns="\(main)"><sheetData>
        <row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>
        <row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2" t="s"><v>3</v></c></row>
        <row r="3"><c r="A3" t="inlineStr"><is><t>Lena</t></is></c><c r="C3" t="str"><v>8b</v></c></row>
        <row r="4"/>
        <row r="5"><c r="A5" t="inlineStr"><is><t>Tom</t></is></c><c r="B5" t="inlineStr"><is><t>Beck</t></is></c></row>
        </sheetData></worksheet>
        """.utf8), for: "xl/worksheets/sheet2.xml")
    package.set(
      Data("<worksheet xmlns=\"\(main)\"><sheetData><row><c t=\"inlineStr\"><is><t>Falsch</t></is></c></row></sheetData></worksheet>".utf8),
      for: "xl/worksheets/sheet1.xml")
    return try package.serialized()
  }
}
