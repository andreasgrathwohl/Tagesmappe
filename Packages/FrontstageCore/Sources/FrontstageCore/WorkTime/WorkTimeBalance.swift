import Foundation

/// Jahressoll eines Bilanzjahrs.
public struct WorkTimeYearTarget: Hashable, Sendable {
  public let firstDay: CalendarDay
  public let lastDay: CalendarDay
  public let workdays: Int
  public let targetMinutes: Int

  public init(firstDay: CalendarDay, lastDay: CalendarDay, workdays: Int, targetMinutes: Int) {
    self.firstDay = firstDay
    self.lastDay = lastDay
    self.workdays = workdays
    self.targetMinutes = targetMinutes
  }
}

/// Soll und Jahreskonto (FR-20.4).
public enum WorkTimeBalance {
  /// Bilanzjahr: vom ersten Schultag bis zum gleichen Kalendertag ein Jahr später minus 1 Tag
  /// (29.2. → 1.3. des Folgejahrs minus 1 Tag). Steht in `followingYears` das nächste Schuljahr (erster Schultag
  /// im Folgejahr), endet das Bilanzjahr am Tag davor, damit kein Tag in keinem oder in zwei Bilanzjahren liegt.
  /// Alle Aufrufer eines Vorgangs müssen dieselbe Liste übergeben, sonst passen die Zeiträume nicht zusammen.
  public static func accountingYear(for year: SchoolYear, followingYears: [SchoolYear] = [])
    -> ClosedRange<CalendarDay>
  {
    let first = year.firstDay
    let next = followingYears.map(\.firstDay).filter { $0.year == first.year + 1 }.min()
    if let next { return first...next.adding(days: -1) }
    let sameDayNextYear =
      CalendarDay(storageText: String(format: "%04d-%02d-%02d", first.year + 1, first.month, first.day))
      ?? CalendarDay(year: first.year + 1, month: 3, day: 1)
    return first...sameDayNextYear.adding(days: -1)
  }

  /// Jahressoll: (Werktage − freie Arbeitstage) × Wochensoll / 5, auf ganze Minuten gerundet.
  public static func yearTarget(
    for year: SchoolYear, settings: WorkTimeSettings, followingYears: [SchoolYear] = []
  ) -> WorkTimeYearTarget {
    let range = accountingYear(for: year, followingYears: followingYears)
    let days = workdays(from: range.lowerBound, through: range.upperBound)
    let perDay = Double(settings.weeklyTargetMinutes) / 5
    let net = max(0, days - settings.daysOffPerYear)
    return WorkTimeYearTarget(
      firstDay: range.lowerBound, lastDay: range.upperBound, workdays: days,
      targetMinutes: Int((perDay * Double(net)).rounded()))
  }

  /// Werktage Mo–Fr, einschließlich beider Grenzen; `from > through` ergibt 0.
  public static func workdays(from: CalendarDay, through: CalendarDay) -> Int {
    guard from <= through else { return 0 }
    var count = 0
    var day = from
    while day <= through {
      if day.weekday.rawValue <= 5 { count += 1 }
      day = day.adding(days: 1)
    }
    return count
  }

  /// Je Werktag: im Bilanzjahr `targetMinutes/workdays`, sonst `weeklyTargetMinutes/5`;
  /// als Double summiert, am Ende gerundet.
  public static func targetMinutes(
    from: CalendarDay, through: CalendarDay, year: WorkTimeYearTarget?, settings: WorkTimeSettings
  ) -> Int {
    let fifth = Double(settings.weeklyTargetMinutes) / 5
    var sum = 0.0
    var day = from
    while day <= through {
      if day.weekday.rawValue <= 5 {
        if let year, year.workdays > 0, day >= year.firstDay, day <= year.lastDay {
          sum += Double(year.targetMinutes) / Double(year.workdays)
        } else {
          sum += fifth
        }
      }
      day = day.adding(days: 1)
    }
    return Int(sum.rounded())
  }

  /// Soll einer Unterrichtswoche; ohne Unterrichtswochen `nil`.
  public static func teachingWeekTargetMinutes(year: WorkTimeYearTarget, teachingWeekCount: Int)
    -> Int?
  {
    guard teachingWeekCount > 0 else { return nil }
    return Int((Double(year.targetMinutes) / Double(teachingWeekCount)).rounded())
  }

  /// Hochrechnung auf das Jahr; ohne vergangene Werktage `nil`.
  public static func projectionMinutes(
    actualMinutes: Int, elapsedWorkdays: Int, year: WorkTimeYearTarget
  ) -> Int? {
    guard elapsedWorkdays > 0 else { return nil }
    return Int((Double(actualMinutes) / Double(elapsedWorkdays) * Double(year.workdays)).rounded())
  }
}
