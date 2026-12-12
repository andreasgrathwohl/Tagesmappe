import Testing
@testable import FrontstageCore

@Suite("SchoolYearWindow")
struct SchoolYearWindowTests {
  private func d(_ y: Int, _ m: Int, _ day: Int) -> CalendarDay { CalendarDay(year: y, month: m, day: day) }

  @Test("Schuljahr 2026/27 reicht vom 1. August bis zum 31. Juli")
  func bounds() {
    let window = SchoolYearWindow(startYear: 2026)
    #expect(window.from == d(2026, 8, 1))
    #expect(window.to == d(2027, 7, 31))
    #expect(window.title == "2026/27")
    #expect(SchoolYearWindow(startYear: 2099).title == "2099/00")
  }

  @Test("Laufendes Schuljahr: ab August das Kalenderjahr, sonst das Vorjahr")
  func current() {
    #expect(SchoolYearWindow.current(today: d(2026, 12, 12)).startYear == 2026)
    #expect(SchoolYearWindow.current(today: d(2027, 7, 31)).startYear == 2026)
    #expect(SchoolYearWindow.current(today: d(2027, 8, 1)).startYear == 2027)
    #expect(SchoolYearWindow.current(today: d(2027, 1, 1)).startYear == 2026)
  }

  @Test("Überschneidung mit dem Fenster, beide Enden eingeschlossen")
  func overlaps() {
    let window = SchoolYearWindow(startYear: 2026)
    #expect(window.overlaps(d(2026, 7, 4), d(2026, 8, 14)))
    #expect(window.overlaps(d(2026, 7, 4), d(2026, 8, 1)))
    #expect(!window.overlaps(d(2026, 7, 4), d(2026, 7, 31)))
    #expect(window.overlaps(d(2027, 7, 31), d(2027, 8, 20)))
    #expect(!window.overlaps(d(2027, 8, 1), d(2027, 8, 20)))
  }
}
