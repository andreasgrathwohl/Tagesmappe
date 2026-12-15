import Foundation

/// Vorlage für einen Raumaufbau (FR-22): erzeugt Raster, Tische und „vorne bis Reihe n“ aus wenigen Zahlen.
/// Reihe 0 ist die Tafelseite.
///
/// Swift-Hinweis: Ein Enum mit zugeordneten Werten (`case rows(rowCount:tablesPerRow:)`) trägt die
/// Parameter der Vorlage direkt im Fall; `Hashable` macht sie vergleichbar.
public enum SeatingTemplate: Hashable, Sendable {
  case rows(rowCount: Int, tablesPerRow: Int)
  case uShape(backTables: Int, sideTables: Int)
  case uShapeWithInner(backTables: Int, sideTables: Int, innerRows: Int, innerTablesPerRow: Int)
  /// `seatsPerGroup` ist 4 oder 6.
  case groups(groupCount: Int, seatsPerGroup: Int)

  /// Der Aufbau der Vorlage; `nil`, wenn er nicht in `maxRows` × `maxColumns` passt, eine Zahl < 1 ist
  /// oder (bei Gruppen) `seatsPerGroup` nicht 4 oder 6 ist. Bei Gruppen wird `kind` ignoriert.
  public func layout(kind: TableKind) -> SeatingLayout? {
    switch self {
    case let .rows(rowCount, tablesPerRow):
      guard rowCount >= 1, tablesPerRow >= 1, kind != .group else { return nil }
      let width = Self.rowWidth(tables: tablesPerRow, kind: kind)
      var tables: [SeatingTable] = []
      for row in 0..<rowCount {
        tables += Self.rowTables(row: row, left: 0, tables: tablesPerRow, kind: kind)
      }
      return Self.build(rows: rowCount, columns: width, tables: tables, frontRows: nil)

    case let .uShape(backTables, sideTables):
      return Self.uShape(
        backTables: backTables, sideTables: sideTables, kind: kind, innerRows: 0, innerTablesPerRow: 0)

    case let .uShapeWithInner(backTables, sideTables, innerRows, innerTablesPerRow):
      guard innerRows >= 1, innerTablesPerRow >= 1 else { return nil }
      return Self.uShape(
        backTables: backTables, sideTables: sideTables, kind: kind, innerRows: innerRows,
        innerTablesPerRow: innerTablesPerRow)

    case let .groups(groupCount, seatsPerGroup):
      guard groupCount >= 1, seatsPerGroup == 4 || seatsPerGroup == 6 else { return nil }
      let groupColumns = seatsPerGroup / 2
      // Je Gruppe `groupColumns` Spalten plus eine Gangspalte dazwischen.
      let perLine = (SeatingLayout.maxColumns + 1) / (groupColumns + 1)
      let lineCount = (groupCount + perLine - 1) / perLine
      let width = min(groupCount, perLine) * (groupColumns + 1) - 1
      let height = lineCount * 3 - 1
      var tables: [SeatingTable] = []
      for index in 0..<groupCount {
        let top = (index / perLine) * 3
        let left = (index % perLine) * (groupColumns + 1)
        var seats: [SeatPosition] = []
        for row in top..<(top + 2) {
          for column in left..<(left + groupColumns) { seats.append(SeatPosition(row: row, column: column)) }
        }
        tables.append(SeatingTable(seats: seats, orientation: .horizontal, kind: .group))
      }
      return Self.build(rows: height, columns: width, tables: tables, frontRows: nil)
    }
  }

  /// Plätze von `layout(kind:)`; `nil`, wenn die Vorlage nicht passt.
  public func seatCount(kind: TableKind) -> Int? {
    layout(kind: kind)?.seats.count
  }

  // MARK: - Geometrie (intern)

  private static func seatsPerTable(_ kind: TableKind) -> Int {
    kind == .single ? 1 : 2
  }

  /// Breite einer Tischreihe: Doppeltische mit Gang zwischen je zwei Tischen, Einzeltische mit Gang nach jedem
  /// zweiten Tisch.
  private static func rowWidth(tables: Int, kind: TableKind) -> Int {
    let per = seatsPerTable(kind)
    let gaps = kind == .single ? (tables - 1) / 2 : tables - 1
    return tables * per + gaps
  }

  /// Die waagerechten Tische einer Reihe ab Spalte `left`, nach den Gangregeln von `rowWidth`.
  private static func rowTables(row: Int, left: Int, tables: Int, kind: TableKind) -> [SeatingTable] {
    let per = seatsPerTable(kind)
    var result: [SeatingTable] = []
    var column = left
    for index in 0..<tables {
      let seats = (0..<per).map { SeatPosition(row: row, column: column + $0) }
      result.append(SeatingTable(seats: seats, orientation: .horizontal, kind: kind))
      column += per
      // Gang nach jedem zweiten Einzeltisch bzw. nach jedem Doppeltisch (außer dem letzten).
      if index < tables - 1, kind != .single || index % 2 == 1 { column += 1 }
    }
    return result
  }

  private static func uShape(
    backTables: Int, sideTables: Int, kind: TableKind, innerRows: Int, innerTablesPerRow: Int
  ) -> SeatingLayout? {
    guard backTables >= 1, sideTables >= 1, kind != .group else { return nil }
    let per = seatsPerTable(kind)
    let width = backTables * per
    let sideLength = sideTables * per
    guard width >= 3 else { return nil }
    var tables: [SeatingTable] = []
    // Hinterreihe lückenlos.
    for index in 0..<backTables {
      let seats = (0..<per).map { SeatPosition(row: sideLength, column: index * per + $0) }
      tables.append(SeatingTable(seats: seats, orientation: .horizontal, kind: kind))
    }
    // Seiten: senkrechte Tische in der ersten und letzten Spalte.
    for column in [0, width - 1] {
      for index in 0..<sideTables {
        let seats = (0..<per).map { SeatPosition(row: index * per + $0, column: column) }
        tables.append(SeatingTable(seats: seats, orientation: .vertical, kind: kind))
      }
    }
    if innerRows > 0 {
      // Eine freie Reihe vor der Hinterreihe; die Innenreihen passen zwischen die Seiten (Spalten 2…Breite−3).
      let needed = rowWidth(tables: innerTablesPerRow, kind: kind)
      let available = width - 4
      guard innerRows <= sideLength - 1, needed <= available else { return nil }
      let left = 2 + (available - needed) / 2
      for row in 0..<innerRows {
        tables += rowTables(row: row, left: left, tables: innerTablesPerRow, kind: kind)
      }
    }
    return build(rows: sideLength + 1, columns: width, tables: tables, frontRows: (sideLength + 1) / 2)
  }

  /// Prüft die Rastergröße und legt den Aufbau an; `nil`, wenn er nicht in das Höchstraster passt.
  private static func build(rows: Int, columns: Int, tables: [SeatingTable], frontRows: Int?) -> SeatingLayout? {
    guard rows >= 1, rows <= SeatingLayout.maxRows, columns >= 1, columns <= SeatingLayout.maxColumns else {
      return nil
    }
    return SeatingLayout(rows: rows, columns: columns).withTables(tables, frontRows: frontRows)
  }
}
