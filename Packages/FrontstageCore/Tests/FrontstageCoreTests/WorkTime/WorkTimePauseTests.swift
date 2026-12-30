import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimePause")
struct WorkTimePauseTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

  private func entry(
    _ start: Double, _ end: Double?, _ origin: WorkTimeOrigin, _ activity: WorkActivity = .grading,
    schoolClass: String? = "8b"
  ) -> WorkTimeEntry {
    WorkTimeEntry(
      start: at(start), end: end.map(at), activity: activity, schoolClassText: schoolClass, origin: origin,
      createdAt: at(start))
  }

  @Test("Pausiert ist der letzte Eintrag der Uhr, solange nichts läuft und keine acht Stunden vergangen sind")
  func pausedEntry() {
    let part = entry(0, 30, .timerPaused)
    #expect(WorkTimePause.paused(in: [part], now: at(40)) == part)
    #expect(WorkTimePause.paused(in: [part], now: at(30 + 8 * 60)) == nil)
    #expect(WorkTimePause.paused(in: [entry(0, 30, .timer)], now: at(40)) == nil)
    #expect(WorkTimePause.paused(in: [part, entry(35, nil, .timer, .meetings)], now: at(40)) == nil)
    #expect(WorkTimePause.paused(in: [part, entry(35, 38, .timer, .meetings)], now: at(40)) == nil)
    // Nachtragen in der Pause beendet sie nicht.
    #expect(WorkTimePause.paused(in: [part, entry(32, 38, .manual, .meetings)], now: at(40)) == part)
  }

  @Test("Zwei Pausen: gearbeitete Zeit und Pausen zählen getrennt")
  func sessionAcrossTwoPauses() {
    let first = entry(0, 30, .timerPaused)
    let second = entry(45, 60, .timerPaused)
    let third = entry(70, nil, .timer)
    let session = WorkTimeSession(current: third, entries: [third, first, second])
    #expect(session.id == first.id)
    #expect(session.start == at(0))
    #expect(session.earlierSeconds == 45 * 60)
    #expect(session.pauseSeconds == 25 * 60)
    #expect(session.workedSeconds(now: at(80)) == 55 * 60)
  }

  @Test("Andere Klasse, andere Tätigkeit oder ein gewöhnlicher Stopp verbinden nichts")
  func unrelatedEntriesDoNotContinue() {
    let running = entry(45, nil, .timer)
    for part in [
      entry(0, 30, .timerPaused, schoolClass: "9c"), entry(0, 30, .timerPaused, .meetings), entry(0, 30, .timer),
    ] {
      let session = WorkTimeSession(current: running, entries: [part, running])
      #expect(session.id == running.id)
      #expect(session.earlierSeconds == 0)
      #expect(session.pauseSeconds == 0)
    }
  }

  @Test("Pausen: beendete mit Ende, die laufende ohne")
  func intervals() {
    let first = entry(0, 30, .timerPaused)
    let second = entry(45, 60, .timerPaused)
    let result = WorkTimePause.intervals(in: [second, first], now: at(65))
    #expect(result[first.id] == WorkTimePause.Interval(start: at(30), end: at(45)))
    #expect(result[second.id] == WorkTimePause.Interval(start: at(60), end: nil))
  }

  @Test("Schnappschuss: pausiert mit fester Dauer, fortgesetzt mit durchlaufender Uhr")
  func snapshot() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func make(_ entries: [WorkTimeEntry], now: Date) -> WorkTimeSnapshot {
      WorkTimeSnapshot.make(
        entries: entries, teaching: [], settings: .standard, year: nil, now: now, calendar: calendar)
    }
    let first = entry(0, 30, .timerPaused)
    let resting = make([first], now: at(40))
    #expect(resting.running == nil)
    #expect(resting.paused?.pausedMinutes == 30)
    #expect(resting.paused?.stableID == first.id)
    #expect(resting.paused(at: at(41)) != nil)
    #expect(resting.paused(at: at(30 + 8 * 60)) == nil)
    #expect(WorkTimeSnapshot.decoded(from: try resting.encoded()) == resting)

    let second = entry(45, nil, .timer)
    let going = make([first, second], now: at(50))
    #expect(going.paused == nil)
    #expect(going.running?.id == second.id)
    #expect(going.running?.stableID == first.id)
    #expect(going.running?.since == at(0))
    #expect(going.running?.clockStart == at(15))
  }

  @Test("Ältere Fassungen lesen eine Pause als beendeten Eintrag")
  func rawValue() {
    #expect(WorkTimeOrigin(raw: "timerPaused") == .timerPaused)
    #expect(WorkTimeOrigin.timerPaused.rawValue == "timerPaused")
  }

  @Test("Eine Pause zwischen zwei Stunden ist keine Lücke im Tagesrückblick")
  func pauseIsNoGap() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let day = CalendarDay(year: 2026, month: 11, day: 30)
    func time(_ hour: Int, _ minute: Int = 0) -> Date {
      calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: hour, minute: minute))!
    }
    func part(_ start: Date, _ end: Date, _ origin: WorkTimeOrigin) -> WorkTimeEntry {
      WorkTimeEntry(start: start, end: end, activity: .grading, origin: origin, createdAt: start)
    }
    let blocks = [
      TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 9, minute: 0),
      TimeOfDay(hour: 12, minute: 0)...TimeOfDay(hour: 13, minute: 0),
    ]
    func gaps(_ origin: WorkTimeOrigin) -> Int {
      DayReview.gaps(
        on: day, blocks: blocks,
        entries: [part(time(9), time(10), origin), part(time(11), time(12), .timer)],
        dismissed: DismissedGaps(), now: time(13), calendar: calendar
      ).count
    }
    #expect(gaps(.timer) == 1)
    #expect(gaps(.timerPaused) == 0)
  }
}
