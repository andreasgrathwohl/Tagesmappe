/// Notenspiegel: reine Anzahl je Note. Lebt nur im Speicher, wird nie gespeichert oder geteilt.
public struct GradeDistribution: Hashable, Sendable {
  /// Note → Anzahl; negative Werte zählen als 0.
  public var counts: [Int: Int]

  public init(counts: [Int: Int] = [:]) { self.counts = counts }

  public var total: Int { counts.values.reduce(0) { $0 + max($1, 0) } }

  /// Durchschnitt in Hundertsteln, kaufmännisch gerundet; nil bei `total` 0.
  public var averageHundredths: Int? {
    let n = total
    guard n > 0 else { return nil }
    let sum = counts.reduce(0) { $0 + $1.key * max($1.value, 0) }
    return (2 * sum * 100 + n) / (2 * n)
  }

  /// Anteil der Noten 5 und 6 in Zehntel Prozent; nil bei `total` 0 und bei `upperSecondary`.
  public func failingTenthsOfPercent(scheme: GradingScheme) -> Int? {
    let n = total
    guard n > 0, scheme != .upperSecondary else { return nil }
    let failing = max(counts[5] ?? 0, 0) + max(counts[6] ?? 0, 0)
    return (2 * failing * 1000 + n) / (2 * n)
  }
}
