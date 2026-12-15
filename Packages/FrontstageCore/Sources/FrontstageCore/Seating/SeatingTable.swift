import Foundation

/// Tischart (Glossar „Tischart“): Einzeltisch, Doppeltisch oder Gruppentisch.
///
/// Swift-Hinweis: `String` als Rohwert macht den Enum kodierbar; `CaseIterable` liefert `allCases` für Auswahllisten.
public enum TableKind: String, CaseIterable, Hashable, Sendable {
  case single, double, group
}

/// Ausrichtung eines Tisches: in welcher Richtung seine Plätze nebeneinander sitzen.
public enum TableOrientation: String, Hashable, Sendable {
  case horizontal, vertical
}

/// Ein Tisch im Raumaufbau: seine Plätze (sortiert), Ausrichtung und Art.
public struct SeatingTable: Hashable, Sendable {
  public let seats: [SeatPosition]
  public let orientation: TableOrientation
  public let kind: TableKind

  /// Sortiert die Plätze, damit gleiche Tische immer gleich sind (und gleich kodiert werden).
  public init(seats: [SeatPosition], orientation: TableOrientation, kind: TableKind) {
    self.seats = seats.sorted()
    self.orientation = orientation
    self.kind = kind
  }
}
