import Testing
@testable import FrontstageCore

@Suite("WorkTimePeriod")
struct WorkTimePeriodTests {
  private func year(_ y: Int) -> SchoolYear {
    SchoolYear(firstDay: d(y, 9, 14), secondTermStart: d(y + 1, 2, 1), lastDay: d(y + 1, 7, 30))
  }

  @Test("Woche und Monat")
  func periodWeekAndMonth() {
    let day = d(2026, 12, 2)
    let week = WorkTimePeriod.containing(day, kind: .week, schoolYears: [])!
    #expect(week.range == d(2026, 11, 30)...d(2026, 12, 6))
    let month = WorkTimePeriod.containing(day, kind: .month, schoolYears: [])!
    #expect(month.range == d(2026, 12, 1)...d(2026, 12, 31))
    #expect(week.shifted(by: -1, schoolYears: [])!.range == d(2026, 11, 23)...d(2026, 11, 29))
    let january = WorkTimePeriod.containing(d(2027, 1, 15), kind: .month, schoolYears: [])!
    #expect(january.shifted(by: -1, schoolYears: [])!.range == d(2026, 12, 1)...d(2026, 12, 31))
    #expect(month.shifted(by: 2, schoolYears: [])!.range == d(2027, 2, 1)...d(2027, 2, 28))
  }

  @Test("Schuljahr ohne Schuljahr: nil")
  func periodSchoolYearNilWithoutYear() {
    #expect(WorkTimePeriod.containing(d(2026, 12, 2), kind: .schoolYear, schoolYears: []) == nil)
  }

  @Test("Schuljahr: Bilanzjahr, Wechsel zwischen Jahren")
  func periodSchoolYearShifts() {
    let years = [year(2026), year(2027)]
    let p = WorkTimePeriod.containing(d(2026, 12, 2), kind: .schoolYear, schoolYears: years)!
    #expect(p.range == d(2026, 9, 14)...d(2027, 9, 13))
    // Sommerferien liegen im Bilanzjahr, aber nicht im Schuljahr selbst.
    let summer = WorkTimePeriod.containing(d(2027, 8, 20), kind: .schoolYear, schoolYears: years)!
    #expect(summer.range == p.range)
    let next = p.shifted(by: 1, schoolYears: years)!
    #expect(next.range == d(2027, 9, 14)...d(2028, 9, 13))
    #expect(next.shifted(by: 1, schoolYears: years) == nil)
    #expect(next.shifted(by: -1, schoolYears: years) == p)
    #expect(p.shifted(by: -1, schoolYears: years) == nil)
  }

  @Test("Nächstes Schuljahr bekannt: das Bilanzjahr endet am Tag davor, ohne Lücke und Überlappung")
  func periodSchoolYearEndsBeforeNextYear() {
    for nextStart in [d(2027, 9, 16), d(2027, 9, 9)] {
      let following = SchoolYear(firstDay: nextStart, secondTermStart: d(2028, 2, 1), lastDay: d(2028, 7, 30))
      let years = [year(2026), following]
      let first = WorkTimePeriod.containing(
        d(2026, 12, 2), kind: .schoolYear, schoolYears: years, endsBeforeNextYear: true)!
      #expect(first.range == d(2026, 9, 14)...nextStart.adding(days: -1))
      let next = first.shifted(by: 1, schoolYears: years, endsBeforeNextYear: true)!
      #expect(next.range.lowerBound == nextStart)
      #expect(next.shifted(by: -1, schoolYears: years, endsBeforeNextYear: true) == first)
      let target = WorkTimeBalance.yearTarget(for: years[0], settings: .standard, followingYears: years)
      #expect(target.lastDay == first.range.upperBound)
    }
  }

  @Test("Ohne nächstes Schuljahr und als Vorgabe bleibt es bei zwölf Monaten")
  func periodSchoolYearKeepsTwelveMonths() {
    // Eine Lücke von einem Jahr ist kein Folgejahr.
    let years = [year(2026), year(2028)]
    let p = WorkTimePeriod.containing(
      d(2026, 12, 2), kind: .schoolYear, schoolYears: years, endsBeforeNextYear: true)!
    #expect(p.range == d(2026, 9, 14)...d(2027, 9, 13))
    #expect(
      WorkTimeBalance.accountingYear(for: years[0], followingYears: [])
        == d(2026, 9, 14)...d(2027, 9, 13))
  }
}
