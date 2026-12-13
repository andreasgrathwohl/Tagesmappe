import Foundation

/// Aussicht auf den nächsten unterrichtsfreien Zeitraum für die Mac-Übersicht (UI-29), etwa „Ferien in 7 Tagen“.
public enum NonTeachingOutlook {
  /// Der früheste Zeitraum, der heute oder später endet, und die Tage bis zu seinem Beginn.
  ///
  /// Liegt `today` im Zeitraum, ist `days == 0`. Die Reihenfolge von `periods` spielt keine Rolle; `nil`, wenn
  /// alle Zeiträume vorbei sind.
  public static func next(
    in periods: [NonTeachingPeriod], after today: CalendarDay
  ) -> (period: NonTeachingPeriod, days: Int)? {
    // Swift-Hinweis: `min(by:)` sucht das kleinste Element mit eigener Vergleichsregel; bei gleichem Beginn
    // entscheidet das frühere Ende, damit das Ergebnis nicht von der Reihenfolge der Eingabe abhängt.
    guard
      let period = periods.filter({ $0.to >= today }).min(by: { lhs, rhs in
        lhs.from != rhs.from ? lhs.from < rhs.from : lhs.to < rhs.to
      })
    else { return nil }
    return (period, max(0, period.from.dayNumber - today.dayNumber))
  }
}
