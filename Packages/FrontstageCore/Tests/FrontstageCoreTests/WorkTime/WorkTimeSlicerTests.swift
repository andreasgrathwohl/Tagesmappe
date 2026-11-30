import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeSlicer")
struct WorkTimeSlicerTests {
  private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
  }

  private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
  }

  @Test("Aufteilen an Mitternacht")
  func splitsAcrossMidnight() {
    let slices = WorkTimeSlicer.slices(
      start: date(2026, 11, 10, 22, 30), end: date(2026, 11, 11, 1, 15), calendar: cal)
    #expect(slices.count == 2)
    #expect(slices[0].day == CalendarDay(year: 2026, month: 11, day: 10))
    #expect(slices[0].minutes == 90)
    #expect(slices[1].day == CalendarDay(year: 2026, month: 11, day: 11))
    #expect(slices[1].minutes == 75)
  }

  @Test("Sommerzeitwechsel: echte Dauer")
  func acrossDSTChange() {
    let slices = WorkTimeSlicer.slices(
      start: date(2026, 10, 25, 1, 0), end: date(2026, 10, 25, 4, 0), calendar: cal)
    #expect(slices.count == 1)
    #expect(slices[0].day == CalendarDay(year: 2026, month: 10, day: 25))
    #expect(slices[0].minutes == 240)
  }

  @Test("Ende vor oder gleich Beginn: keine Scheiben")
  func emptyWhenEndNotAfterStart() {
    let s = date(2026, 11, 10, 10, 0)
    #expect(WorkTimeSlicer.slices(start: s, end: s, calendar: cal).isEmpty)
    #expect(WorkTimeSlicer.slices(start: s, end: s.addingTimeInterval(-5), calendar: cal).isEmpty)
  }
}
