/// Verfahren, nach dem Prozentgrenzen für die Noten festgelegt werden.
public enum GradingScheme: String, CaseIterable, Sendable {
  /// IHK-Schlüssel: 92, 81, 67, 50, 30 Prozent.
  case ihk
  /// Note = 6 − 5 × Anteil, auf ganze Noten gerundet.
  case linear
  /// Linear mit Bestehensgrenze (Knick bei Note 4).
  case passMark
  /// Fünf eigene Grenzen.
  case custom
  /// Oberstufe: Punkte 15 bis 0.
  case upperSecondary

  /// Anzahl der Grenzen (Noten minus eins).
  public var thresholdCount: Int { self == .upperSecondary ? 15 : 5 }

  /// Grenzen in Hundertstel Prozent, absteigend. `passPercent` (ganze Prozent) zählt nur bei
  /// `passMark`; außerhalb 1...99 ist das Ergebnis nil. `custom` liefert die IHK-Grenzen als Startwert.
  public func standardThresholds(passPercent: Int = 50) -> [Int]? {
    switch self {
    case .ihk, .custom: return [9200, 8100, 6700, 5000, 3000]
    case .linear: return [9000, 7000, 5000, 3000, 1000]
    case .passMark:
      guard (1...99).contains(passPercent) else { return nil }
      let p = passPercent * 100
      let d = 10000 - p
      return [p + 3 * d / 4, p + d / 2, p + d / 4, p, p / 2]
    case .upperSecondary:
      return [9500, 9000, 8500, 8000, 7500, 7000, 6500, 6000, 5500, 5000, 4500, 4000, 3300, 2700, 2000]
    }
  }
}
