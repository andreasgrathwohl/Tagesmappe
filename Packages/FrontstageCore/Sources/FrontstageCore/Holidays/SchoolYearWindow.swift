/// Ein Schuljahr als Zeitfenster für das Übernehmen der Ferien (FR-7.1): 1. August bis 31. Juli.
///
/// Nicht zu verwechseln mit `SchoolYear` aus dem Jahresplan: Das reicht vom ersten bis zum letzten Schultag und
/// legt die Lehrkraft selbst fest. Hier geht es um den rechtlichen Rahmen, in dem die Länder ihre Ferien angeben.
public struct SchoolYearWindow: Hashable, Sendable {
  /// Kalenderjahr des Beginns, z. B. 2026 für 2026/27.
  public let startYear: Int

  public init(startYear: Int) {
    self.startYear = startYear
  }

  /// 1. August des Beginnjahrs.
  public var from: CalendarDay { CalendarDay(year: startYear, month: 8, day: 1) }

  /// 31. Juli des Folgejahrs.
  public var to: CalendarDay { CalendarDay(year: startYear + 1, month: 7, day: 31) }

  /// Anzeigetitel, z. B. „2026/27“ (ohne Formatierer, damit er unter jeder Region gleich aussieht).
  public var title: String {
    let next = (startYear + 1) % 100
    return "\(startYear)/\(next < 10 ? "0" : "")\(next)"
  }

  /// Wahr, wenn der Zeitraum `from…to` (beide eingeschlossen) mindestens einen Tag des Fensters enthält.
  public func overlaps(_ from: CalendarDay, _ to: CalendarDay) -> Bool {
    from <= self.to && to >= self.from
  }

  /// Das laufende Schuljahr: ab dem 1. August das des Kalenderjahrs, davor das des Vorjahrs.
  public static func current(today: CalendarDay) -> SchoolYearWindow {
    SchoolYearWindow(startYear: today.month >= 8 ? today.year : today.year - 1)
  }
}
