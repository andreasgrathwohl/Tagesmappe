import Testing
@testable import FrontstageCore

@Suite("WorkTimeBalance")
struct WorkTimeBalanceTests {
  private let schoolYear = SchoolYear(
    firstDay: d(2026, 9, 14), secondTermStart: d(2027, 2, 1), lastDay: d(2027, 7, 30))

  @Test("Jahressoll nach AK-74")
  func yearTargetMatchesAK74() {
    let target = WorkTimeBalance.yearTarget(for: schoolYear, settings: .standard)
    #expect(target.firstDay == d(2026, 9, 14))
    #expect(target.lastDay == d(2027, 9, 13))
    #expect(target.workdays == 261)
    #expect(target.targetMinutes == 108_732)
    #expect(WorkTimeBalance.accountingYear(for: schoolYear) == d(2026, 9, 14)...d(2027, 9, 13))
  }

  @Test("29. Februar als Beginn")
  func leapDayStart() {
    let year = SchoolYear(
      firstDay: d(2028, 2, 29), secondTermStart: d(2028, 9, 1), lastDay: d(2028, 12, 31))
    #expect(WorkTimeBalance.accountingYear(for: year).upperBound == d(2029, 2, 28))
  }

  @Test("Werktage zählen")
  func workdays() {
    #expect(WorkTimeBalance.workdays(from: d(2026, 11, 30), through: d(2026, 12, 6)) == 5)
    #expect(WorkTimeBalance.workdays(from: d(2026, 12, 6), through: d(2026, 12, 6)) == 0)
    #expect(WorkTimeBalance.workdays(from: d(2026, 12, 7), through: d(2026, 12, 6)) == 0)
  }

  @Test("Unterrichtswochen-Soll")
  func teachingWeekTarget() {
    let target = WorkTimeBalance.yearTarget(for: schoolYear, settings: .standard)
    #expect(WorkTimeBalance.teachingWeekTargetMinutes(year: target, teachingWeekCount: 39) == 2788)
    #expect(WorkTimeBalance.teachingWeekTargetMinutes(year: target, teachingWeekCount: 0) == nil)
  }

  @Test("Außerhalb des Bilanzjahrs gilt ein Fünftel des Wochensolls")
  func targetMinutesOutsideYearUsesWeeklyFifth() {
    let minutes = WorkTimeBalance.targetMinutes(
      from: d(2026, 11, 30), through: d(2026, 12, 6), year: nil, settings: .standard)
    #expect(minutes == 2460)
  }

  @Test("Im Bilanzjahr gilt das Jahressoll je Werktag")
  func targetMinutesInsideYear() {
    let target = WorkTimeBalance.yearTarget(for: schoolYear, settings: .standard)
    let perDay = 108_732.0 / 261.0
    let week = WorkTimeBalance.targetMinutes(
      from: d(2026, 11, 30), through: d(2026, 12, 6), year: target, settings: .standard)
    #expect(week == Int((perDay * 5).rounded()))
    // Fr 11.9. liegt vor dem Bilanzjahr (492), Mo 14.9. darin.
    let mixed = WorkTimeBalance.targetMinutes(
      from: d(2026, 9, 11), through: d(2026, 9, 14), year: target, settings: .standard)
    #expect(mixed == Int((492.0 + perDay).rounded()))
  }

  @Test("Hochrechnung")
  func projection() {
    let target = WorkTimeBalance.yearTarget(for: schoolYear, settings: .standard)
    #expect(
      WorkTimeBalance.projectionMinutes(actualMinutes: 30_000, elapsedWorkdays: 100, year: target)
        == 78_300)
    #expect(
      WorkTimeBalance.projectionMinutes(actualMinutes: 30_000, elapsedWorkdays: 0, year: target)
        == nil)
  }
}
