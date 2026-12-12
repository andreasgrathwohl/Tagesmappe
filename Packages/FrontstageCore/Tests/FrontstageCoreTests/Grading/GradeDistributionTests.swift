import Testing

@testable import FrontstageCore

@Suite("Grading GradeDistribution") struct GradeDistributionTests {
  @Test("Durchschnitt und Anteil 5 und 6")
  func averageAndFailingShare() {
    let d = GradeDistribution(counts: [1: 3, 2: 5, 3: 8, 4: 5, 5: 3, 6: 0])
    #expect(d.total == 24)
    #expect(d.averageHundredths == 300)
    #expect(d.failingTenthsOfPercent(scheme: .ihk) == 125)
  }

  @Test("Durchschnitt rundet kaufmännisch")
  func averageRoundsHalfUp() {
    #expect(GradeDistribution(counts: [1: 1, 2: 2]).averageHundredths == 167)
  }

  @Test("Leer und Oberstufe")
  func emptyAndUpperSecondary() {
    let empty = GradeDistribution()
    #expect(empty.averageHundredths == nil && empty.failingTenthsOfPercent(scheme: .ihk) == nil)
    let upper = GradeDistribution(counts: [12: 2, 8: 2])
    #expect(upper.averageHundredths == 1000)
    #expect(upper.failingTenthsOfPercent(scheme: .upperSecondary) == nil)
  }

  @Test("Negative Anzahlen zählen als 0")
  func negativeCounts() {
    #expect(GradeDistribution(counts: [1: -4, 2: 2]).total == 2)
  }
}
