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
