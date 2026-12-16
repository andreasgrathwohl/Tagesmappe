import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeSnapshot")
struct WorkTimeSnapshotTests {
  private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
  }

  private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
  }

  private func entry(_ activity: WorkActivity, from: Date, to: Date?) -> WorkTimeEntry {
    WorkTimeEntry(start: from, end: to, activity: activity, createdAt: from)
  }

  private var lesson: TeachingSession {
    TeachingSession(
      day: CalendarDay(year: 2026, month: 11, day: 30),
      time: TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 8, minute: 45), minutes: 45,
      schoolClass: SchoolClass("8b"), subject: Subject("Mathe"))
  }

  @Test func snapshotCountsTodayAndWeekWithoutRunning() {
    let now = date(2026, 11, 30, 10, 30)
    let entries = [
      entry(.grading, from: date(2026, 11, 30, 8), to: date(2026, 11, 30, 9)),
      entry(.preparation, from: date(2026, 11, 30, 10), to: nil),
      entry(.meetings, from: date(2026, 11, 29, 10), to: date(2026, 11, 29, 12)),
    ]
    let snapshot = WorkTimeSnapshot.make(
      entries: entries, teaching: [lesson], settings: .standard, year: nil, now: now,
      calendar: cal)
    #expect(snapshot.todayMinutes == 105)
    #expect(snapshot.weekMinutes == 105)
    #expect(snapshot.running?.activityRaw == "preparation")
    #expect(snapshot.running?.start == date(2026, 11, 30, 10))
    #expect(snapshot.updatedAt == now)
  }

  @Test func weekTargetUsesBalance() {
    let snapshot = WorkTimeSnapshot.make(
      entries: [], teaching: [], settings: .standard, year: nil, now: date(2026, 11, 30, 10),
      calendar: cal)
    #expect(snapshot.weekTargetMinutes == 2460)
    #expect(snapshot.running == nil)
  }

  @Test func quickActivitiesRankByMinutesAndFill() {
    let now = date(2026, 11, 30, 10)
    let entries = [
      entry(.meetings, from: date(2026, 11, 25, 10), to: date(2026, 11, 25, 11)),
      entry(.grading, from: date(2026, 11, 26, 10), to: date(2026, 11, 26, 12)),
      entry(.administration, from: date(2026, 10, 30, 10), to: date(2026, 10, 30, 14)),
    ]
    let on = WorkTimeQuickActivities.top(
      entries: entries, countsTeaching: true, now: now, calendar: cal, limit: 4)
    #expect(on == [.grading, .meetings, .preparation, .conversations])
    let off = WorkTimeQuickActivities.top(
      entries: [], countsTeaching: false, now: now, calendar: cal, limit: 4)
    #expect(off == [.teaching, .preparation, .grading, .meetings])
  }

  @Test func teachingNotCountedWhenSwitchedOff() {
    let now = date(2026, 11, 30, 10, 30)
    let entries = [entry(.grading, from: date(2026, 11, 30, 8), to: date(2026, 11, 30, 9))]
    let off = WorkTimeSettings(weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: false)
    let snapshot = WorkTimeSnapshot.make(
      entries: entries, teaching: [lesson], settings: off, year: nil, now: now, calendar: cal)
    // Nur die Korrektur; die Unterrichtsstunde (45 Min.) bleibt draußen.
    #expect(snapshot.todayMinutes == 60)
    #expect(snapshot.weekMinutes == 60)
  }

  @Test func quickActivitiesInSnapshotExcludeTeachingOnlyWhenCounted() {
    let now = date(2026, 11, 30, 10)
    // Unterricht als eingetragene Arbeit ist die meistgenutzte Tätigkeit.
    let entries = [
      entry(.teaching, from: date(2026, 11, 25, 8), to: date(2026, 11, 25, 13)),
      entry(.grading, from: date(2026, 11, 26, 10), to: date(2026, 11, 26, 11)),
    ]
    let counted = WorkTimeSnapshot.make(
      entries: entries, teaching: [], settings: .standard, year: nil, now: now, calendar: cal)
    #expect(!counted.quickActivities.contains("teaching"))
    #expect(counted.quickActivities.first == "grading")

    let off = WorkTimeSettings(weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: false)
    let manual = WorkTimeSnapshot.make(
      entries: entries, teaching: [], settings: off, year: nil, now: now, calendar: cal)
    #expect(manual.quickActivities.first == "teaching")
  }

  @Test func severalRunningShowsLatestStarted() {
    let now = date(2026, 11, 30, 11)
    let entries = [
      entry(.grading, from: date(2026, 11, 30, 9), to: nil),
      entry(.meetings, from: date(2026, 11, 30, 10), to: nil),
      entry(.preparation, from: date(2026, 11, 30, 8), to: nil),
    ]
    let snapshot = WorkTimeSnapshot.make(
      entries: entries, teaching: [], settings: .standard, year: nil, now: now, calendar: cal)
    #expect(snapshot.running?.activityRaw == "meetings")
    #expect(snapshot.running?.start == date(2026, 11, 30, 10))
    #expect(snapshot.todayMinutes == 0)  // laufende zählen nicht mit
  }

  @Test("Gleicher Beginn: wie die App entscheidet die Anlagezeit, dann die Kennung")
  func runningTieUsesCreatedAtThenID() {
    let now = date(2026, 11, 30, 11)
    let start = date(2026, 11, 30, 10)
    func running(_ activity: WorkActivity, _ n: Int, createdAt: Date) -> WorkTimeEntry {
      WorkTimeEntry(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(n)")!, start: start,
        activity: activity, createdAt: createdAt)
    }
    func shown(_ entries: [WorkTimeEntry]) -> String? {
      WorkTimeSnapshot.make(
        entries: entries, teaching: [], settings: .standard, year: nil, now: now, calendar: cal
      ).running?.activityRaw
    }
    let older = running(.grading, 2, createdAt: start)
    let younger = running(.meetings, 1, createdAt: start.addingTimeInterval(5))
    #expect(shown([older, younger]) == "meetings")
    #expect(shown([younger, older]) == "meetings")
    let twin = running(.preparation, 3, createdAt: start)
    #expect(shown([older, twin]) == "preparation")
    #expect(shown([twin, older]) == "preparation")
  }

  @Test func decodesNilAndGarbageAsNil() {
    #expect(WorkTimeSnapshot.decoded(from: nil) == nil)
    #expect(WorkTimeSnapshot.decoded(from: Data("kaputt".utf8)) == nil)
  }

  @Test func roundTripEncoded() throws {
    let snapshot = WorkTimeSnapshot(
      running: .init(
        id: UUID(), activityRaw: "grading", start: date(2026, 11, 30, 9), schoolClassText: "8b"),
      todayMinutes: 30, weekMinutes: 90, weekTargetMinutes: 2460,
      quickActivities: ["grading"], updatedAt: date(2026, 11, 30, 10))
    #expect(WorkTimeSnapshot.decoded(from: try snapshot.encoded()) == snapshot)
    #expect(WorkTimeSnapshot.defaultsKey == "workTime.snapshot")
  }
}
