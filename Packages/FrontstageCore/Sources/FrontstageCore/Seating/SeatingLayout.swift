import Foundation

/// Ein Platz im Raster des Raumaufbaus (Glossar „Platz“). Reihe 0 ist vorne an der Tafel, beide ab 0.
///
/// Swift-Hinweis: `Comparable` mit eigenem `<` ordnet nach Reihe, dann Spalte; `sorted()` liefert so die
/// feste Reihenfolge, die der Generator für Wiederholbarkeit braucht.
public struct SeatPosition: Hashable, Comparable, Sendable {
  public let row: Int
  public let column: Int

  public init(row: Int, column: Int) {
    self.row = row
    self.column = column
  }

  public static func < (lhs: SeatPosition, rhs: SeatPosition) -> Bool {
    (lhs.row, lhs.column) < (rhs.row, rhs.column)
  }
}

/// Raumaufbau (Glossar): Reihen von vorne nach hinten, je Zelle Platz oder kein Platz (FR-22.2).
///
/// Textformat (Teil des Dateiformats, ändert sich nie, ADR-0020): Reihen getrennt durch `/`, je Zelle `x`
/// (Platz) oder `.` (kein Platz), alle Reihen gleich lang. Beispiel `xx.xx.xx/xx.xx.xx`.
public struct SeatingLayout: Hashable, Sendable {
  public static let maxRows = 10
  public static let maxColumns = 14

  /// `cells[row][column]`: `true` = Platz.
  private var cells: [[Bool]]

  /// `nil` bei fremden Zeichen, ungleich langen Reihen, leerem Text oder mehr als `maxRows` × `maxColumns`.
  public init?(text: String) {
    let rows = text.split(separator: "/", omittingEmptySubsequences: false)
    guard !rows.isEmpty, rows.count <= Self.maxRows else { return nil }
    var cells: [[Bool]] = []
    for row in rows {
      var line: [Bool] = []
      for character in row {
        switch character {
        case "x": line.append(true)
        case ".": line.append(false)
        default: return nil
        }
      }
      cells.append(line)
    }
    let columns = cells[0].count
    guard columns >= 1, columns <= Self.maxColumns, cells.allSatisfy({ $0.count == columns }) else {
      return nil
    }
    self.cells = cells
  }

  /// Raster ohne Plätze; Reihen und Spalten werden auf 1 bis zur Höchstzahl begrenzt.
  public init(rows: Int, columns: Int) {
    let rowCount = min(max(rows, 1), Self.maxRows)
    let columnCount = min(max(columns, 1), Self.maxColumns)
    cells = Array(repeating: Array(repeating: false, count: columnCount), count: rowCount)
  }

  public var text: String {
    cells.map { row in row.map { $0 ? "x" : "." }.joined() }.joined(separator: "/")
  }

  public var rowCount: Int { cells.count }
  public var columnCount: Int { cells.first?.count ?? 0 }

  /// Alle Plätze, sortiert nach Reihe und Spalte.
  public var seats: [SeatPosition] {
    var result: [SeatPosition] = []
    for (row, line) in cells.enumerated() {
      for (column, isSeat) in line.enumerated() where isSeat {
        result.append(SeatPosition(row: row, column: column))
      }
    }
    return result
  }

  public func hasSeat(at position: SeatPosition) -> Bool {
    guard position.row >= 0, position.row < rowCount, position.column >= 0, position.column < columnCount
    else { return false }
    return cells[position.row][position.column]
  }

  /// „vorne“ (Glossar): die erste Reihe mit mindestens einem Platz; `nil` ohne Plätze.
  public var frontRow: Int? {
    cells.firstIndex { $0.contains(true) }
  }

  /// „neben“ (Glossar): Plätze derselben Reihe in direkt benachbarten Spalten, links zuerst. Ein Gang trennt.
  public func neighbors(of position: SeatPosition) -> [SeatPosition] {
    [position.column - 1, position.column + 1]
      .map { SeatPosition(row: position.row, column: $0) }
      .filter { hasSeat(at: $0) }
  }

  /// Tische (Glossar): lückenlose waagerechte Läufe von Plätzen, sortiert nach Reihe und Spalte.
  public func tables() -> [[SeatPosition]] {
    var result: [[SeatPosition]] = []
    for (row, line) in cells.enumerated() {
      var run: [SeatPosition] = []
      for (column, isSeat) in line.enumerated() {
        if isSeat {
          run.append(SeatPosition(row: row, column: column))
        } else if !run.isEmpty {
          result.append(run)
          run = []
        }
      }
      if !run.isEmpty { result.append(run) }
    }
    return result
  }

  /// Platz an oder aus; eine Position außerhalb des Rasters lässt den Aufbau unverändert.
  public func toggled(at position: SeatPosition) -> SeatingLayout {
    guard position.row >= 0, position.row < rowCount, position.column >= 0, position.column < columnCount
    else { return self }
    var copy = self
    copy.cells[position.row][position.column].toggle()
    return copy
  }

  /// Um 180 Grad gedreht: die Sicht der Klasse (vorne und hinten, links und rechts getauscht; UI-24.1).
  public func rotated() -> SeatingLayout {
    var copy = self
    copy.cells = cells.reversed().map { $0.reversed() }
    return copy
  }

  /// Die Position eines Platzes im gedrehten Aufbau.
  public func rotated(_ position: SeatPosition) -> SeatPosition {
    SeatPosition(row: rowCount - 1 - position.row, column: columnCount - 1 - position.column)
  }
}
