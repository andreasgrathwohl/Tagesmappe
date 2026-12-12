import Foundation
import Testing

@testable import FrontstageCore

@Suite("Seating ClassYear") struct ClassYearTests {
  private let year2026 = SchoolYear(firstDay: d(2026, 9, 7), secondTermStart: d(2027, 2, 1), lastDay: d(2027, 7, 30))

  @Test func startYearFromSchoolYearOrCalendar() {
    #expect(ClassYear.startYear(for: d(2026, 12, 8), schoolYears: [year2026]) == 2026)
    #expect(ClassYear.startYear(for: d(2026, 8, 20), schoolYears: [year2026]) == 2026)
    #expect(ClassYear.startYear(for: d(2027, 8, 15), schoolYears: []) == 2027)
    #expect(ClassYear.startYear(for: d(2027, 8, 15), schoolYears: [year2026]) == 2027)
    #expect(ClassYear.startYear(for: d(2026, 3, 10), schoolYears: []) == 2025)
    #expect(ClassYear.startYear(for: d(2027, 5, 3), schoolYears: [year2026]) == 2026)
  }

  @Test func expiredListsBeforeCurrentYear() {
    let old = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2025)
    let current = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026)
    let older = ClassYear(schoolClass: SchoolClass("9c"), startYear: 2024)
    let sameYearOther = ClassYear(schoolClass: SchoolClass("7a"), startYear: 2025)
    #expect(ClassYear.expired([current, old], today: d(2026, 12, 8), schoolYears: [year2026]) == [old])
    #expect(
      ClassYear.expired([old, current, older, sameYearOther], today: d(2026, 12, 8), schoolYears: [year2026])
        == [older, sameYearOther, old])
  }

  @Test func classYearNormalizesClass() {
    #expect(
      ClassYear(schoolClass: SchoolClass("8 B"), startYear: 2026) == ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026))
  }
}
