import Foundation

/// Schlüssel einer Klassenliste (Glossar): Klasse (normalisiert, ADR-0005) und Schuljahr (`startYear`).
/// „8b“ im Schuljahr 2026/27 ist eine andere Klassenliste als „8b“ im Schuljahr 2027/28.
public struct ClassYear: Hashable, Sendable {
  public let schoolClass: SchoolClass
  public let startYear: Int

  public init(schoolClass: SchoolClass, startYear: Int) {
    self.schoolClass = schoolClass
    self.startYear = startYear
  }

  /// Das eingerichtete Schuljahr, das `day` enthält; sonst ab August das Kalenderjahr von `day`, davor das vorige.
  public static func startYear(for day: CalendarDay, schoolYears: [SchoolYear]) -> Int {
    if let year = schoolYears.first(where: { $0.contains(day) }) { return year.startYear }
    return day.month >= 8 ? day.year : day.year - 1
  }

  /// Klassenlisten, deren Schuljahr vor dem von `today` liegt, sortiert nach Startjahr und Klasse
  /// (Löschangebot, FR-22.7).
  public static func expired(_ lists: [ClassYear], today: CalendarDay, schoolYears: [SchoolYear]) -> [ClassYear] {
    let current = startYear(for: today, schoolYears: schoolYears)
    return lists.filter { $0.startYear < current }.sorted {
      $0.startYear != $1.startYear ? $0.startYear < $1.startYear : $0.schoolClass.normalized < $1.schoolClass.normalized
    }
  }
}
