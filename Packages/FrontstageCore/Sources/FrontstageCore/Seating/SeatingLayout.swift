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

  /// Ausdrücklich gesetzte Tische, nach erstem Platz sortiert; `nil` = keine Tischangaben (Läufe, waagerecht).
  private var explicitTables: [SeatingTable]?

  /// „vorne bis Reihe n“: die ersten `frontRows` Reihen zählen als vorne; `nil` = erste Reihe mit Platz.
  public private(set) var frontRows: Int?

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

  /// Wie `init(text:)`, dazu optional Tische und „vorne bis Reihe n“. Der Aufbau muss gültig sein (sonst `nil`);
  /// ungültige Tischangaben oder `frontRows` werden verworfen (Rückfall auf „ohne Tischangaben“), nie `nil`.
  ///
  /// Swift-Hinweis: Ein fehlschlagender `self.init(text:)` lässt auch diesen Initialisierer `nil` liefern.
  public init?(text: String, tablesText: String?, frontRows: Int?) {
    self.init(text: text)
    if let tablesText, let parsed = Self.parseTables(tablesText, cells: cells) {
      explicitTables = parsed
    }
    if let frontRows, frontRows >= 1, frontRows <= rowCount {
      self.frontRows = frontRows
    }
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

  /// Letzte Reihe, die noch als „vorne“ gilt (passend zu `isFront`); Abstand für den Wunsch „möglichst vorne“.
  var lastFrontRow: Int {
    if let frontRows { return frontRows - 1 }
    return frontRow ?? 0
  }

  /// „vorne“ (Glossar): mit `frontRows` alle Plätze in den ersten Reihen, sonst die erste Reihe mit Platz.
  public func isFront(_ seat: SeatPosition) -> Bool {
    if let frontRows { return seat.row < frontRows }
    return seat.row == frontRow
  }

  /// „neben“ (Glossar). Ohne Tischangaben: Plätze derselben Reihe in direkt benachbarten Spalten, links zuerst;
  /// ein Gang trennt. Mit Tischangaben: am selben Gruppentisch alle; sonst direkt angrenzende Plätze (orthogonal)
  /// desselben Tisches, oder verschiedener Tische, wenn die Richtung des Angrenzens der Ausrichtung mindestens
  /// eines der beiden Tische entspricht. Ergebnis sortiert.
  public func neighbors(of position: SeatPosition) -> [SeatPosition] {
    guard let tables = explicitTables else {
      return [position.column - 1, position.column + 1]
        .map { SeatPosition(row: position.row, column: $0) }
        .filter { hasSeat(at: $0) }
    }
    guard let own = tables.first(where: { $0.seats.contains(position) }) else { return [] }
    var result = Set<SeatPosition>()
    if own.kind == .group { result.formUnion(own.seats) }
    // (Zeilenschritt, Spaltenschritt); Zeilenschritt 0 = waagerechtes Angrenzen.
    for (dr, dc) in [(0, -1), (0, 1), (-1, 0), (1, 0)] {
      let other = SeatPosition(row: position.row + dr, column: position.column + dc)
      guard hasSeat(at: other), let table = tables.first(where: { $0.seats.contains(other) }) else { continue }
      if table == own {
        result.insert(other)
      } else {
        let direction: TableOrientation = dr == 0 ? .horizontal : .vertical
        if own.orientation == direction || table.orientation == direction { result.insert(other) }
      }
    }
    result.remove(position)
    return result.sorted()
  }

  /// Tische mit Art und Ausrichtung. Ohne Tischangaben die lückenlosen waagerechten Läufe
  /// (Länge 1 = Einzeltisch, sonst Doppeltisch), sortiert nach Reihe und Spalte.
  public var tableList: [SeatingTable] {
    if let explicitTables { return explicitTables }
    return runs().map {
      SeatingTable(seats: $0, orientation: .horizontal, kind: $0.count == 1 ? .single : .double)
    }
  }

  /// Maschinenlesbar: Tische getrennt durch `;`, je Tisch `<Art><Ausrichtung>:<Plätze>` mit Art `s`/`d`/`g`,
  /// Ausrichtung `h`/`v`, Plätze `reihe.spalte` getrennt durch `,`. Beispiel `dh:0.0,0.1;sv:2.0`.
  /// `nil` ohne ausdrückliche Tische.
  public var tablesText: String? {
    guard let explicitTables else { return nil }
    return explicitTables.map { table in
      let kind: String
      switch table.kind {
      case .single: kind = "s"
      case .double: kind = "d"
      case .group: kind = "g"
      }
      let orientation = table.orientation == .horizontal ? "h" : "v"
      return kind + orientation + ":" + table.seats.map { "\($0.row).\($0.column)" }.joined(separator: ",")
    }.joined(separator: ";")
  }

  /// Für Vorlagen: dieselbe Rastergröße, Plätze = Vereinigung der Tischplätze, dazu „vorne bis Reihe n“
  /// (außerhalb von 1 bis Reihenzahl verworfen).
  public func withTables(_ tables: [SeatingTable], frontRows: Int?) -> SeatingLayout {
    var copy = SeatingLayout(rows: rowCount, columns: columnCount)
    for table in tables {
      for seat in table.seats
      where seat.row >= 0 && seat.row < copy.rowCount && seat.column >= 0 && seat.column < copy.columnCount {
        copy.cells[seat.row][seat.column] = true
      }
    }
    // Gleiche Prüfung wie beim Laden: nur gültige Tische (Plätze im Raster, ohne Überlappung, zusammenhängend,
    // nicht leer) bleiben; sonst Rückfall auf „ohne Tischangaben“.
    let candidate = Self.sortedTables(tables)
    copy.explicitTables = candidate
    if let text = copy.tablesText, let parsed = Self.parseTables(text, cells: copy.cells), parsed == candidate {
      copy.explicitTables = parsed
    } else {
      copy.explicitTables = nil
    }
    if let frontRows, frontRows >= 1, frontRows <= copy.rowCount { copy.frontRows = frontRows }
    return copy
  }

  /// Tische (Glossar): die Plätze von `tableList`, sortiert nach Reihe und Spalte.
  public func tables() -> [[SeatPosition]] {
    tableList.map(\.seats)
  }

  /// Lückenlose waagerechte Läufe von Plätzen, sortiert nach Reihe und Spalte.
  private func runs() -> [[SeatPosition]] {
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
  /// Mit Tischangaben: ein neuer Platz wird ein waagerechter Einzeltisch; ein ausgeschalteter verlässt seinen
  /// Tisch, zerfällt der Tisch, behalten Teile mit mindestens 2 Plätzen Art und Ausrichtung, einzelne Plätze
  /// werden Einzeltische.
  public func toggled(at position: SeatPosition) -> SeatingLayout {
    guard position.row >= 0, position.row < rowCount, position.column >= 0, position.column < columnCount
    else { return self }
    var copy = self
    let wasSeat = cells[position.row][position.column]
    copy.cells[position.row][position.column].toggle()
    guard let tables = explicitTables else { return copy }
    var result: [SeatingTable] = []
    if wasSeat {
      for table in tables {
        guard table.seats.contains(position) else {
          result.append(table)
          continue
        }
        let rest = table.seats.filter { $0 != position }
        for part in Self.connectedParts(of: rest) {
          result.append(
            part.count >= 2
              ? SeatingTable(seats: part, orientation: table.orientation, kind: table.kind)
              : SeatingTable(seats: part, orientation: table.orientation, kind: .single))
        }
      }
    } else {
      result = tables + [SeatingTable(seats: [position], orientation: .horizontal, kind: .single)]
    }
    copy.explicitTables = Self.sortedTables(result)
    return copy
  }

  /// Um 180 Grad gedreht: die Sicht der Klasse (vorne und hinten, links und rechts getauscht; UI-24.1).
  /// Tische drehen mit; „vorne bis Reihe n“ entfällt, weil die gedrehte Sicht reine Darstellung ist.
  public func rotated() -> SeatingLayout {
    var copy = self
    copy.cells = cells.reversed().map { $0.reversed() }
    if let explicitTables {
      copy.explicitTables = Self.sortedTables(
        explicitTables.map {
          SeatingTable(seats: $0.seats.map { rotated($0) }, orientation: $0.orientation, kind: $0.kind)
        })
    }
    copy.frontRows = nil
    return copy
  }

  /// Die Position eines Platzes im gedrehten Aufbau.
  public func rotated(_ position: SeatPosition) -> SeatPosition {
    SeatPosition(row: rowCount - 1 - position.row, column: columnCount - 1 - position.column)
  }

  // MARK: - Tischangaben (intern)

  private static func sortedTables(_ tables: [SeatingTable]) -> [SeatingTable] {
    // Leere Tische sortieren nach hinten; die Prüfung beim Laden lehnt sie ohnehin ab.
    tables.sorted {
      guard let lhs = $0.seats.first else { return false }
      guard let rhs = $1.seats.first else { return true }
      return lhs < rhs
    }
  }

  /// Zerlegt Plätze in orthogonal zusammenhängende Teile (Flutfüllung), jeder Teil sortiert.
  private static func connectedParts(of seats: [SeatPosition]) -> [[SeatPosition]] {
    var remaining = Set(seats)
    var parts: [[SeatPosition]] = []
    while let start = remaining.min() {
      var part: [SeatPosition] = []
      var stack = [start]
      remaining.remove(start)
      while let current = stack.popLast() {
        part.append(current)
        for (dr, dc) in [(0, -1), (0, 1), (-1, 0), (1, 0)] {
          let next = SeatPosition(row: current.row + dr, column: current.column + dc)
          if remaining.remove(next) != nil { stack.append(next) }
        }
      }
      parts.append(part.sorted())
    }
    return parts
  }

  /// Liest `tablesText`; `nil`, wenn der Text unlesbar ist oder nicht genau zu den Plätzen passt
  /// (jeder Platz in genau einem Tisch, kein leerer oder fremder Platz, Tische zusammenhängend).
  private static func parseTables(_ text: String, cells: [[Bool]]) -> [SeatingTable]? {
    var tables: [SeatingTable] = []
    var used = Set<SeatPosition>()
    if !text.isEmpty {
      for part in text.split(separator: ";", omittingEmptySubsequences: false) {
        let halves = part.split(separator: ":", omittingEmptySubsequences: false)
        guard halves.count == 2, halves[0].count == 2 else { return nil }
        let head = Array(halves[0])
        let kind: TableKind
        switch head[0] {
        case "s": kind = .single
        case "d": kind = .double
        case "g": kind = .group
        default: return nil
        }
        let orientation: TableOrientation
        switch head[1] {
        case "h": orientation = .horizontal
        case "v": orientation = .vertical
        default: return nil
        }
        var seats: [SeatPosition] = []
        for item in halves[1].split(separator: ",", omittingEmptySubsequences: false) {
          let numbers = item.split(separator: ".", omittingEmptySubsequences: false)
          guard numbers.count == 2, let row = Int(numbers[0]), let column = Int(numbers[1]),
            row >= 0, row < cells.count, column >= 0, column < cells[row].count, cells[row][column]
          else { return nil }
          let seat = SeatPosition(row: row, column: column)
          guard used.insert(seat).inserted else { return nil }
          seats.append(seat)
        }
        guard !seats.isEmpty, connectedParts(of: seats).count == 1 else { return nil }
        tables.append(SeatingTable(seats: seats, orientation: orientation, kind: kind))
      }
    }
    let seatCount = cells.reduce(0) { $0 + $1.filter { $0 }.count }
    guard used.count == seatCount else { return nil }
    return sortedTables(tables)
  }
}
