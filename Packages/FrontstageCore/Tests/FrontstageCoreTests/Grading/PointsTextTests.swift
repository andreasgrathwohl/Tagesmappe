import Testing

@testable import FrontstageCore

@Suite("Grading PointsText") struct PointsTextTests {
  @Test("Eingabe lesen")
  func parse() {
    #expect(PointsText.quarterPoints(from: "37,5") == 150)
    #expect(PointsText.quarterPoints(from: "37.5") == 150)
    #expect(PointsText.quarterPoints(from: "40") == 160)
    #expect(PointsText.quarterPoints(from: "25,25") == 101)
    #expect(PointsText.quarterPoints(from: " 12 ") == 48)
    for bad in ["", "-3", "12,3", "abc", "12,", ",5", "1,2,3", "99999999999999999999"] {
      #expect(PointsText.quarterPoints(from: bad) == nil, "\(bad)")
    }
  }

  @Test("Ausgabe formatieren")
  func format() {
    #expect(PointsText.text(quarterPoints: 150) == "37,5")
    #expect(PointsText.text(quarterPoints: 101) == "25,25")
    #expect(PointsText.text(quarterPoints: 160) == "40")
    #expect(PointsText.text(quarterPoints: 150, decimalSeparator: ".") == "37.5")
    #expect(PointsText.text(hundredths: 300) == "3,00")
    #expect(PointsText.text(tenths: 125) == "12,5")
  }
}
