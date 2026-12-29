import Foundation
import Testing
@testable import FrontstageCore

@Suite("DayBand")
struct DayBandTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
  }()

  private let monday = CalendarDay(year: 2026, month: 11, day: 30)

  private func at(_ hour: Int, _ minute: Int = 0, day: Int = 30) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
  }

  private func time(_ h1: Int, _ m1: Int, _ h2: Int, _ m2: Int) -> ClosedRange<TimeOfDay> {
    TimeOfDay(hour: h1, minute: m1)...TimeOfDay(hour: h2, minute: m2)
  }

  private func entry(_ activity: WorkActivity, _ start: Date, _ end: Date?) -> WorkTimeEntry {
    WorkTimeEntry(start: start, end: end, activity: activity, createdAt: start)
  }

  private func make(
    entries: [WorkTimeEntry] = [], dismissed: DismissedGaps = DismissedGaps(), gapEnds: [String: Date] = [:],
    now: Date
  ) -> DayBand {
    let lessons = [("8b", time(8, 0, 8, 45)), ("8b", time(8, 50, 9, 35)), ("9c", time(11, 45, 12, 30))]
    let gaps = DayReview.gaps(
      on: monday, blocks: lessons.map(\.1), entries: entries, dismissed: dismissed, now: now, calendar: calendar)
    return DayBand.make(
      day: monday, lessons: lessons.map { (schoolClassText: $0.0, time: $0.1) }, entries: entries,
      dismissed: dismissed, gaps: gaps, gapEnds: gapEnds, now: now, calendar: calendar)
  }

  private func spans(_ band: DayBand) -> [ClosedRange<Date>] { band.segments.map { $0.start...$0.end } }

  @Test("Unterricht und Lücken stehen nacheinander; kurze Pausen bleiben leer")
  func ordersLessonsAndGaps() {
    let band = make(now: at(15))
    #expect(
      spans(band) == [
        at(8)...at(8, 45), at(8, 50)...at(9, 35), at(9, 35)...at(11, 45), at(11, 45)...at(12, 30),
        at(12, 30)...at(13, 30),
      ])
    #expect(band.segments[0].content == .lesson(schoolClassText: "8b", isOver: true))
    guard case .gap(let gap) = band.segments[2].content else {
      Issue.record("Lücke erwartet")
      return
    }
    #expect(gap.kind == .between)
  }

  @Test("Aus der Lücke wird ein Eintrag mit derselben Kennung")
  func filledGapKeepsIdentity() {
    let open = make(now: at(15))
    let grading = entry(.grading, at(9, 35), at(11, 45))
    let filled = make(entries: [grading], now: at(15))
    #expect(open.segments.map(\.id) == filled.segments.map(\.id))
    #expect(filled.segments[2].content == .entry(id: grading.id, activity: .grading, isRunning: false))
  }

  @Test("Kommende Stunden stehen da, sind aber noch nicht vorbei")
  func marksUpcomingLessons() {
    let band = make(now: at(9))
    let over = band.segments.map { segment -> Bool in
      if case .lesson(_, let isOver) = segment.content { return isOver }
      return false
    }
    #expect(over == [true, false, false])
  }

  @Test("Unterricht gewinnt vor dem Eintrag; der Rest des Eintrags bleibt in Stücken")
  func lessonsCoverEntries() {
    let long = entry(.supervision, at(9), at(12))
    let pieces = make(entries: [long], now: at(12, 40)).segments.filter {
      if case .entry = $0.content { return true }
      return false
    }
    #expect(pieces.map { $0.start...$0.end } == [at(9, 35)...at(11, 45)])
  }

  @Test("Überschneiden sich Einträge, überlappt nichts und jede Kennung ist eindeutig")
  func overlappingEntries() {
    let band = make(
      entries: [entry(.grading, at(13), at(15)), entry(.meetings, at(14), at(16)), entry(.other, at(13), at(14))],
      now: at(17))
    let ids = band.segments.map(\.id)
    #expect(Set(ids).count == ids.count)
    for (a, b) in zip(band.segments, band.segments.dropFirst()) { #expect(a.end <= b.start) }
    #expect(band.end == at(16))
  }

  @Test("Zwei Stücke in derselben Sekunde behalten eigene Kennungen")
  func distinctWithinOneSecond() {
    let start = at(13, 40)
    let band = make(
      entries: [
        entry(.grading, start, start.addingTimeInterval(0.4)),
        entry(.meetings, start.addingTimeInterval(0.4), at(14)),
      ], now: at(15))
    let ids = band.segments.map(\.id)
    #expect(Set(ids).count == ids.count)
  }

  @Test("„Frei“, laufende Erfassung und gewählte Dauer")
  func freeRunningAndChosenEnd() {
    var dismissed = DismissedGaps()
    let gaps = make(now: at(15)).segments.compactMap { segment -> DayGap? in
      if case .gap(let gap) = segment.content { return gap }
      return nil
    }
    dismissed.dismiss(gaps[0])
    let free = make(dismissed: dismissed, gapEnds: [gaps[1].id: at(14, 30)], now: at(15))
    #expect(free.segments[2].content == .free)
    #expect(free.end == at(14, 30))

    let running = make(entries: [entry(.grading, at(12, 30), nil)], now: at(13, 10))
    #expect(running.end == at(13, 10))
    if case .entry(_, _, let isRunning) = running.segments.last?.content {
      #expect(isRunning)
    } else {
      Issue.record("Laufende Erfassung erwartet")
    }
  }

  @Test("Ein Eintrag über Mitternacht zählt nur mit dem Teil des Tages")
  func clipsAtMidnight() {
    let band = make(entries: [entry(.events, at(22), at(2, 0, day: 31))], now: at(9, 0, day: 31))
    // Der 31. November ist der 1. Dezember.
    #expect(band.end == at(0, 0, day: 31))
  }

  @Test("Achse: volle Stunden innerhalb des Bandes, höchstens so viele wie gewünscht")
  func hourMarks() {
    let band = make(now: at(15))
    #expect(band.hourMarks(limit: 6, calendar: calendar) == [at(8), at(9), at(10), at(11), at(12), at(13)])
    #expect(band.hourMarks(limit: 4, calendar: calendar) == [at(8), at(10), at(12)])
    #expect(DayBand.empty.hourMarks(limit: 4, calendar: calendar).isEmpty)
    let late = DayBand(segments: [.init(start: at(8, 10), end: at(8, 50), content: .free)])
    #expect(late.hourMarks(limit: 4, calendar: calendar).isEmpty)
  }

  @Test("Lage auf dem Band bleibt zwischen 0 und 1")
  func fraction() {
    let band = make(now: at(15))
    #expect(band.fraction(of: at(8)) == 0)
    #expect(band.fraction(of: at(13, 30)) == 1)
    #expect(band.fraction(of: at(10, 45)) == 0.5)
    #expect(band.fraction(of: at(20)) == 1)
    #expect(DayBand.empty.fraction(of: at(8)) == 0)
  }
}
