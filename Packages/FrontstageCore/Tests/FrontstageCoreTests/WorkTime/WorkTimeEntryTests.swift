import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeEntry")
struct WorkTimeEntryTests {
  private let t = Date(timeIntervalSince1970: 1_800_000_000)

  private func entry(start: Date, end: Date?, id: UUID = UUID()) -> WorkTimeEntry {
    WorkTimeEntry(id: id, start: start, end: end, activity: .other, createdAt: start)
  }

  @Test("Unbekannte Tätigkeit wird zu „Sonstiges“")
  func activityFromUnknownRawIsOther() {
    #expect(WorkActivity(raw: "gardening") == .other)
    #expect(WorkActivity(raw: nil) == .other)
    #expect(WorkActivity(raw: "grading") == .grading)
  }

  @Test("Unbekannter Ursprung wird zu manuell")
  func originFromUnknownRawIsManual() {
    #expect(WorkTimeOrigin(raw: "x") == .manual)
    #expect(WorkTimeOrigin(raw: "timer") == .timer)
  }

  @Test("Dauer einer laufenden Erfassung nutzt jetzt")
  func durationOfRunningEntryUsesNow() {
    let e = entry(start: t, end: nil)
    #expect(e.isRunning)
    #expect(e.duration(now: t.addingTimeInterval(1800)) == 1800)
    #expect(e.duration(now: t.addingTimeInterval(-60)) == 0)
  }

  @Test("Klasse und Fach aus dem Text")
  func classAndSubjectFromText() {
    var e = entry(start: t, end: nil)
    e.schoolClassText = "8 b"
    e.subjectText = "Englisch"
    #expect(e.schoolClass?.normalized == "8b")
    #expect(e.subject?.normalized == "englisch")
    e.schoolClassText = "  "
    e.subjectText = nil
    #expect(e.schoolClass == nil)
    #expect(e.subject == nil)
  }

  @Test("Vergessen ab zehn Stunden Laufzeit")
  func forgottenAfterTenHours() {
    let running = entry(start: t, end: nil)
    #expect(!WorkTimeRules.isProbablyForgotten(running, now: t.addingTimeInterval(36_000)))
    #expect(WorkTimeRules.isProbablyForgotten(running, now: t.addingTimeInterval(36_060)))
    let done = entry(start: t, end: t.addingTimeInterval(100))
    #expect(!WorkTimeRules.isProbablyForgotten(done, now: t.addingTimeInterval(99_999)))
  }

  @Test("Gültigkeit von Beginn und Ende")
  func validity() {
    #expect(!WorkTimeRules.isValid(start: t, end: t))
    #expect(WorkTimeRules.isValid(start: t, end: t.addingTimeInterval(1)))
    #expect(WorkTimeRules.isValid(start: t, end: nil))
  }

  @Test("Überlappungen")
  func overlappingFindsOthers() {
    let h = 3600.0
    let a = entry(start: t, end: t.addingTimeInterval(h))
    let b = entry(start: t.addingTimeInterval(h / 2), end: t.addingTimeInterval(2 * h))
    let c = entry(start: t.addingTimeInterval(2 * h), end: t.addingTimeInterval(3 * h))
    let now = t.addingTimeInterval(10 * h)
    #expect(WorkTimeRules.overlapping(a, in: [a, b, c], now: now) == [b.id])
    #expect(WorkTimeRules.overlapping(c, in: [a, b, c], now: now).isEmpty)
  }
}
