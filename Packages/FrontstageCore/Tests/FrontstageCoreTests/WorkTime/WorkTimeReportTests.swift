import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeReport")
struct WorkTimeReportTests {
  private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
  }

  private func day(_ y: Int, _ m: Int, _ d: Int) -> CalendarDay {
    CalendarDay(year: y, month: m, day: d)
  }

  private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
  }

  private func entry(
    _ activity: WorkActivity, from: Date, to: Date?, schoolClass: String? = nil
  ) -> WorkTimeEntry {
    WorkTimeEntry(
      start: from, end: to, activity: activity, schoolClassText: schoolClass,
      createdAt: from)
  }

  private func session(
    _ d: CalendarDay, _ startHour: Int?, _ minutes: Int = 45, _ schoolClass: String = "8b"
  ) -> TeachingSession {
    let time = startHour.map {
      TimeOfDay(hour: $0, minute: 0)...TimeOfDay(hour: $0, minute: minutes)
    }
    return TeachingSession(
      day: d, time: time, minutes: minutes, schoolClass: SchoolClass(schoolClass),
      subject: Subject("Mathe"))
  }

  private func input(
    entries: [WorkTimeEntry] = [], teaching: [TeachingSession] = [],
    range: ClosedRange<CalendarDay>? = nil, now: Date? = nil,
    periods: [NonTeachingPeriod] = [], assessments: Set<CalendarDay> = []
  ) -> WorkTimeReportInput {
    WorkTimeReportInput(
      entries: entries, teaching: teaching,
      range: range ?? day(2026, 11, 30)...day(2026, 12, 6),
      now: now ?? date(2026, 12, 20, 12), calendar: cal, nonTeachingPeriods: periods,
      assessmentMondays: assessments)
  }

  @Test("Woche wie in AK-75")
  func weekReportMatchesAK75() {
    let monday = day(2026, 11, 30)
    var sessions: [TeachingSession] = []
    for offset in 0..<5 {
      sessions.append(session(monday.adding(days: offset), 8, 45, "8b"))
      sessions.append(session(monday.adding(days: offset), 9, 45, "9c"))
    }
    let entries = [
      entry(.grading, from: date(2026, 11, 30, 19), to: date(2026, 11, 30, 21), schoolClass: "9c"),
      entry(.preparation, from: date(2026, 12, 5, 10), to: date(2026, 12, 5, 12), schoolClass: "8b"),
    ]
    let report = WorkTimeReport.make(input(entries: entries, teaching: sessions))
    #expect(report.totalMinutes == 690)
    #expect(report.eveningMinutes == 120)
    #expect(report.weekendMinutes == 120)
    #expect(report.prepMinutesPerLesson == 24)
    #expect(report.days.count == 7)
    for (weekday, hour) in [(Weekday.monday, 19), (.monday, 20), (.saturday, 10), (.saturday, 11)] {
      #expect(report.heatmap.contains(WorkTimeHeatCell(weekday: weekday, hour: hour, minutes: 60)))
    }
  }

  @Test("Laufender Eintrag zählt bis jetzt")
  func runningEntryCountsUntilNow() {
    let running = entry(.preparation, from: date(2026, 12, 1, 9), to: nil)
    let report = WorkTimeReport.make(input(entries: [running], now: date(2026, 12, 1, 9, 30)))
    #expect(report.totalMinutes == 30)
  }

  @Test("Eintrag über Mitternacht verteilt sich auf zwei Tage")
  func midnightEntrySplitsOntoDays() {
    let late = entry(.grading, from: date(2026, 11, 30, 23), to: date(2026, 12, 1, 1))
    let report = WorkTimeReport.make(input(entries: [late]))
    #expect(report.days[0].totalMinutes == 60)
    #expect(report.days[1].totalMinutes == 60)
    #expect(report.totalMinutes == 120)
  }

  @Test("Unterricht ohne Zeit fehlt im Raster")
  func untimedTeachingNotInHeatmap() {
    let report = WorkTimeReport.make(
      input(teaching: [session(day(2026, 12, 5), nil)]))
    #expect(report.totalMinutes == 45)
    #expect(report.heatmap.isEmpty)
    #expect(report.weekendMinutes == 0)
  }

  @Test("Klassen absteigend, 8 B und 8b in einer Zeile")
  func classesSortedDescending() {
    let entries = [
      entry(.preparation, from: date(2026, 12, 1, 16), to: date(2026, 12, 1, 17), schoolClass: "8 B"),
      entry(.grading, from: date(2026, 12, 2, 16), to: date(2026, 12, 2, 16, 30), schoolClass: "9c"),
    ]
    let teaching = [session(day(2026, 12, 1), 8, 45, "8b"), session(day(2026, 12, 2), 8, 45, "6c")]
    let report = WorkTimeReport.make(input(entries: entries, teaching: teaching))
    #expect(report.classes.count == 3)
    #expect(report.classes[0].displayName == "8 B")
    #expect(report.classes[0].teachingMinutes == 45)
    #expect(report.classes[0].otherMinutes == 60)
    #expect(report.classes[1].schoolClass == SchoolClass("6c"))
    #expect(report.classes[2].schoolClass == SchoolClass("9c"))
  }

  @Test("Höchstens drei Auffälligkeiten in fester Reihenfolge")
  func findingsAtMostThreeInOrder() {
    // Zeitraum: drei Wochen ab 30.11.; Woche 14.–20.12. ist Ferienwoche.
    let range = day(2026, 11, 30)...day(2026, 12, 20)
    let entries = [
      entry(.preparation, from: date(2026, 12, 1, 8), to: date(2026, 12, 1, 19)),  // 11 h
      entry(.grading, from: date(2026, 12, 2, 15), to: date(2026, 12, 2, 16)),  // 60
      entry(.grading, from: date(2026, 12, 8, 15), to: date(2026, 12, 8, 16)),  // 60
      entry(.grading, from: date(2026, 12, 14, 8), to: date(2026, 12, 14, 12)),  // 240, Ferien
    ]
    let holiday = NonTeachingPeriod(
      from: day(2026, 12, 14), to: day(2026, 12, 20), title: "Ferien")
    let report = WorkTimeReport.make(
      input(
        entries: entries, range: range, periods: [holiday],
        assessments: [day(2026, 12, 14)]))
    #expect(
      report.findings == [
        .longDays(count: 1), .holidayWork(weeks: 1, minutes: 240),
        .gradingPeak(monday: day(2026, 12, 14), minutes: 240),
      ])
  }

  @Test("Längster Tag erst ab zwei Arbeitstagen")
  func longestDayNeedsTwoDays() {
    let one = entry(.preparation, from: date(2026, 12, 1, 8), to: date(2026, 12, 1, 9))
    #expect(WorkTimeReport.make(input(entries: [one])).findings.isEmpty)
    let two = entry(.preparation, from: date(2026, 12, 2, 8), to: date(2026, 12, 2, 10))
    #expect(
      WorkTimeReport.make(input(entries: [one, two])).findings == [
        .longestDay(day(2026, 12, 2), minutes: 120)
      ])
  }

  @Test("Leere Auswertung")
  func emptyReport() {
    let report = WorkTimeReport.make(input())
    #expect(report.totalMinutes == 0)
    #expect(report.averagePerWorkedDayMinutes == nil)
    #expect(report.prepMinutesPerLesson == nil)
    #expect(report.findings.isEmpty)
    #expect(report.days.count == 7)
    #expect(report.weeks.count == 1)
  }

  @Test("Abends ab 18:00 Mo–Fr; Samstagabend ist Wochenende, nicht abends")
  func eveningBoundaryAndWeekend() {
    let entries = [
      entry(.preparation, from: date(2026, 11, 30, 17), to: date(2026, 11, 30, 17, 59)),  // 0
      entry(.preparation, from: date(2026, 12, 1, 18), to: date(2026, 12, 1, 18, 30)),  // 30
      entry(.preparation, from: date(2026, 12, 5, 18), to: date(2026, 12, 5, 19)),  // Sa
    ]
    let report = WorkTimeReport.make(input(entries: entries))
    #expect(report.eveningMinutes == 30)
    #expect(report.weekendMinutes == 60)
    // Ein Eintrag über die Grenze zählt nur mit dem Teil ab 18:00.
    let across = entry(.preparation, from: date(2026, 12, 2, 17, 30), to: date(2026, 12, 2, 18, 30))
    #expect(WorkTimeReport.make(input(entries: [across])).eveningMinutes == 30)
  }

  @Test("Unterricht mit Zeit steht im Raster und in abends/Wochenende")
  func timedTeachingInHeatmapAndSums() {
    let sessions = [session(day(2026, 11, 30), 18), session(day(2026, 12, 5), 10)]
    let report = WorkTimeReport.make(input(teaching: sessions))
    #expect(report.heatmap.contains(WorkTimeHeatCell(weekday: .monday, hour: 18, minutes: 45)))
    #expect(report.heatmap.contains(WorkTimeHeatCell(weekday: .saturday, hour: 10, minutes: 45)))
    #expect(report.eveningMinutes == 45)
    #expect(report.weekendMinutes == 45)
  }

  private func gradingWeeks(thirdWeekMinutes: Int, assessments: Set<CalendarDay>)
    -> [WorkTimeFinding]
  {
    let entries = [
      entry(.grading, from: date(2026, 12, 1, 15), to: date(2026, 12, 1, 16)),
      entry(.grading, from: date(2026, 12, 8, 15), to: date(2026, 12, 8, 16)),
      entry(
        .grading, from: date(2026, 12, 15, 15),
        to: date(2026, 12, 15, 15).addingTimeInterval(Double(thirdWeekMinutes) * 60)),
    ]
    let report = WorkTimeReport.make(
      input(entries: entries, range: day(2026, 11, 30)...day(2026, 12, 20), assessments: assessments)
    )
    return report.findings.filter {
      if case .gradingPeak = $0 { return true } else { return false }
    }
  }

  @Test("Korrekturspitze: Schwelle 1,5 × Durchschnitt")
  func gradingPeakThreshold() {
    let third = day(2026, 12, 14)
    // 60, 60, 120: Durchschnitt 80, Schwelle 120 → genau an der Schwelle zählt.
    #expect(gradingWeeks(thirdWeekMinutes: 120, assessments: [third]) == [
      .gradingPeak(monday: third, minutes: 120)
    ])
    // 60, 60, 119: Durchschnitt 79,67, Schwelle 119,5 → knapp darunter.
    #expect(gradingWeeks(thirdWeekMinutes: 119, assessments: [third]).isEmpty)
  }

  @Test("Korrekturspitze nur in Wochen mit Klassenarbeit")
  func gradingPeakNeedsAssessmentWeek() {
    #expect(gradingWeeks(thirdWeekMinutes: 240, assessments: []).isEmpty)
    // Klassenarbeit in einer anderen Woche: die Spitzenwoche zählt nicht.
    #expect(gradingWeeks(thirdWeekMinutes: 240, assessments: [day(2026, 12, 7)]).isEmpty)
  }

  @Test("Teilweise unterrichtsfreie Woche ist keine Ferienwoche")
  func partialHolidayWeekIsNoHolidayWeek() {
    let range = day(2026, 12, 14)...day(2026, 12, 20)
    let work = [entry(.preparation, from: date(2026, 12, 14, 9), to: date(2026, 12, 14, 11))]
    let partial = NonTeachingPeriod(from: day(2026, 12, 14), to: day(2026, 12, 17), title: "Frei")
    let r1 = WorkTimeReport.make(input(entries: work, range: range, periods: [partial]))
    #expect(r1.weeks[0].isHolidayWeek == false)
    #expect(r1.findings.isEmpty)
    let full = NonTeachingPeriod(from: day(2026, 12, 14), to: day(2026, 12, 18), title: "Ferien")
    let r2 = WorkTimeReport.make(input(entries: work, range: range, periods: [full]))
    #expect(r2.weeks[0].isHolidayWeek)
    #expect(r2.findings == [.holidayWork(weeks: 1, minutes: 120)])
  }

  @Test("Überlappende Einträge zählen beide")
  func overlappingEntriesBothCounted() {
    let a = entry(.preparation, from: date(2026, 12, 1, 9), to: date(2026, 12, 1, 10))
    let b = entry(.grading, from: date(2026, 12, 1, 9), to: date(2026, 12, 1, 10))
    #expect(WorkTimeReport.make(input(entries: [a, b])).totalMinutes == 120)
  }
}
