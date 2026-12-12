import Testing

@testable import FrontstageCore

/// Punkte → Viertelpunkte.
private func q(_ points: Double) -> Int { Int((points * 4).rounded()) }

private func key(
  _ points: Double, _ scheme: GradingScheme = .ihk, step: PointStep = .half,
  format: GradeFormat = .whole, passPercent: Int = 50
) -> GradingKey {
  var k = GradingKey.standard(maxQuarterPoints: q(points), scheme: scheme, passPercent: passPercent)!
  k.step = step
  k.format = format
  return k
}

private func mins(_ k: GradingKey) -> [Double?] { k.bands().map { $0.minQuarterPoints.map { Double($0) / 4 } } }
private func maxs(_ k: GradingKey) -> [Double?] { k.bands().map { $0.maxQuarterPoints.map { Double($0) / 4 } } }
private func labels(_ k: GradingKey) -> [String] { k.bands().map { $0.label() } }

@Suite("Grading GradingKey") struct GradingKeyTests {
  @Test("Standardgrenzen der Schemata")
  func standardThresholds() {
    #expect(GradingScheme.ihk.standardThresholds() == [9200, 8100, 6700, 5000, 3000])
    #expect(GradingScheme.linear.standardThresholds() == [9000, 7000, 5000, 3000, 1000])
    #expect(GradingScheme.passMark.standardThresholds(passPercent: 50) == [8750, 7500, 6250, 5000, 2500])
    #expect(GradingScheme.passMark.standardThresholds(passPercent: 60) == [9000, 8000, 7000, 6000, 3000])
    #expect(GradingScheme.passMark.standardThresholds(passPercent: 55) == [8875, 7750, 6625, 5500, 2750])
    #expect(GradingScheme.passMark.standardThresholds(passPercent: 0) == nil)
    #expect(GradingScheme.passMark.standardThresholds(passPercent: 100) == nil)
    let upper = GradingScheme.upperSecondary.standardThresholds()!
    #expect(upper.count == 15 && upper.first == 9500 && upper.last == 2000)
    #expect(GradingScheme.upperSecondary.thresholdCount == 15 && GradingScheme.ihk.thresholdCount == 5)
    #expect(GradingScheme.custom.standardThresholds() == GradingScheme.ihk.standardThresholds())
  }

  @Test("IHK, 40 Punkte, Schritt 0,5")
  func ihkFortyPointsHalfSteps() {
    let k = key(40)
    #expect(mins(k) == [37, 32.5, 27, 20, 12, 0])
    #expect(maxs(k) == [40, 36.5, 32, 26.5, 19.5, 11.5])
  }

  @Test("IHK, 40 Punkte, Schritt 1")
  func ihkFortyPointsWholeSteps() {
    let k = key(40, step: .whole)
    #expect(mins(k) == [37, 33, 27, 20, 12, 0])
    #expect(maxs(k) == [40, 36, 32, 26, 19, 11])
  }

  @Test("linear, 20 Punkte")
  func linearTwentyPoints() {
    #expect(mins(key(20, .linear, step: .whole)) == [18, 14, 10, 6, 2, 0])
  }

  @Test("Bestehensgrenze 50 und 60")
  func passMark() {
    #expect(mins(key(20, .passMark, step: .whole)) == [18, 15, 13, 10, 5, 0])
    let sixty = key(20, .passMark, step: .whole, passPercent: 60)
    #expect(mins(sixty) == [18, 16, 14, 12, 6, 0])
    #expect(sixty.passPercent == 60)
    #expect(key(20).passPercent == nil)
  }

  @Test("Oberstufe, 60 Punkte, jedes Format gleich")
  func upperSecondarySixtyPoints() {
    let expected: [Double?] = [57, 54, 51, 48, 45, 42, 39, 36, 33, 30, 27, 24, 20, 17, 12, 0]
    for format in GradeFormat.allCases {
      let k = key(60, .upperSecondary, step: .whole, format: format)
      #expect(mins(k) == expected)
      #expect(k.bands().count == 16)
      #expect(k.bands().allSatisfy { $0.mark == .plain })
      #expect(k.bands().map(\.grade) == Array((0...15).reversed()))
    }
  }

  @Test("Eigene Grenzen werden geprüft")
  func customThresholdsMustDescend() {
    func issue(_ t: [Int]) -> GradingKeyIssue? {
      GradingKey(maxQuarterPoints: 160, scheme: .custom, thresholds: t, step: .half, format: .whole).validate()
    }
    #expect(issue([9200, 8100, 8500, 5000, 3000]) == .thresholdsNotDescending(index: 2))
    #expect(issue([10100, 8100, 6700, 5000, 3000]) == .thresholdOutOfRange(index: 0))
    #expect(issue([9200, 8100, 6700, 5000]) == .thresholdCountMismatch)
    #expect(issue([9200, 8100, 6700, 5000, 3000]) == nil)
  }

  @Test("Höchstpunktzahl wird geprüft")
  func maxPointsValidation() {
    let t = GradingScheme.ihk.standardThresholds()!
    func issue(_ m: Int, _ s: PointStep = .half) -> GradingKeyIssue? {
      GradingKey(maxQuarterPoints: m, scheme: .ihk, thresholds: t, step: s, format: .whole).validate()
    }
    #expect(issue(0) == .maxPointsOutOfRange)
    #expect(issue(4001) == .maxPointsOutOfRange)
    #expect(issue(q(37.5), .whole) == .maxPointsNotOnStep)
    #expect(issue(4000) == nil)
    var bad = key(40)
    bad.maxQuarterPoints = 0
    #expect(bad.bands().isEmpty)
  }

  @Test("Kleine Höchstpunktzahl lässt Stufen leer")
  func smallMaximumCollapsesBands() {
    let k = key(4, step: .whole)
    #expect(mins(k) == [4, nil, 3, 2, nil, 0])
    #expect(maxs(k) == [4, nil, 3, 2, nil, 1])
    #expect([0, 1, 2, 3, 4].map { k.band(forQuarterPoints: $0 * 4)?.grade } == [6, 6, 4, 3, 1])
  }

  @Test("Viertelpunkte exakt")
  func quarterStepsExact() {
    let k = key(37.5, step: .quarter)
    #expect(mins(k) == [34.5, 30.5, 25.25, 18.75, 11.25, 0])
    #expect(maxs(k) == [37.5, 34.25, 30.25, 25, 18.5, 11])
  }

  @Test("Tendenzen in Dritteln")
  func tendenciesThirds() {
    let k = key(40, format: .tendencies)
    #expect(labels(k) == ["1", "1-", "2+", "2", "2-", "3+", "3", "3-", "4+", "4", "4-", "5+", "5", "5-", "6"])
    #expect(mins(k) == [38, 37, 35.5, 34, 32.5, 30.5, 28.5, 27, 24.5, 22, 20, 17.5, 14.5, 12, 0])
    #expect(maxs(k) == [40, 37.5, 36.5, 35, 33.5, 32, 30, 28, 26.5, 24, 21.5, 19.5, 17, 14, 11.5])
  }

  @Test("Tendenzen: Stufe aus einem Schritt ist glatt")
  func tendencySingleStepIsPlainGrade() {
    let k = key(4, step: .whole, format: .tendencies)
    let three = k.band(forQuarterPoints: 12)!
    #expect(three.label() == "3" && three.minQuarterPoints == 12 && three.maxQuarterPoints == 12)
    #expect(!labels(k).contains("3+") && !labels(k).contains("3-"))
  }

  @Test("Zwischennoten in Hälften")
  func intermediateHalves() {
    let k = key(40, format: .intermediate)
    #expect(labels(k) == ["1", "1-2", "2", "2-3", "3", "3-4", "4", "4-5", "5", "5-6", "6"])
    #expect(mins(k) == [37, 35, 32.5, 30, 27, 23.5, 20, 16, 12, 6, 0])
    #expect(maxs(k) == [40, 36.5, 34.5, 32, 29.5, 26.5, 23, 19.5, 15.5, 11.5, 5.5])
    #expect(k.bands()[1].grade == 2)
  }

  @Test("Zwischennoten: Stufe aus einem Schritt ist glatt")
  func intermediateSingleStepIsPlainGrade() {
    let k = key(4, step: .whole, format: .intermediate)
    #expect(labels(k) == ["1", "3", "4", "5-6", "6"])
    #expect(k.band(forQuarterPoints: 4)?.label() == "5-6")
    #expect(k.band(forQuarterPoints: 0)?.label() == "6")
  }

  @Test("Kommanoten")
  func decimalInterpolation() {
    let k = key(40, format: .decimal)
    let bands = k.bands()
    #expect(bands.count == 50)
    func tenths(_ p: Double) -> Int? {
      if case .decimal(let t) = k.band(forQuarterPoints: q(p))?.mark { return t }
      return nil
    }
    let samples: [(Double, Int)] = [
      (40, 10), (39.5, 11), (39, 11), (37, 14), (36.5, 15), (35, 18), (34.5, 20), (32.5, 24), (32, 25),
      (27, 34), (26.5, 35), (20, 44), (19.5, 45), (12, 54), (11.5, 55), (10.5, 55), (1, 60), (0, 60),
    ]
    for (p, t) in samples { #expect(tenths(p) == t, "Punkte \(p)") }
    #expect(!bands.contains { $0.mark == .decimal(tenths: 19) })
    let b55 = k.band(forQuarterPoints: q(11))!
    #expect(b55.minQuarterPoints == q(10.5) && b55.maxQuarterPoints == q(11.5))
    let b60 = k.band(forQuarterPoints: q(0.5))!
    #expect(b60.minQuarterPoints == 0 && b60.maxQuarterPoints == q(1))
    for band in bands {
      guard case .decimal(let t) = band.mark else { Issue.record("keine Kommanote"); continue }
      #expect((2 * t + 10) / 20 == band.grade)
    }
    for i in 1..<bands.count {
      #expect(bands[i].maxQuarterPoints! + 2 == bands[i - 1].minQuarterPoints!)
    }
    #expect(bands.first?.maxQuarterPoints == q(40) && bands.last?.minQuarterPoints == 0)
  }

  @Test("Kommanoten: Stufe aus einem Schritt")
  func decimalSingleStepBand() {
    let k = key(4, step: .whole, format: .decimal)
    #expect(k.bands().count == 5)
    #expect(labels(k) == ["1,0", "3,0", "4,0", "5,5", "6,0"])
    #expect([4, 3, 2, 1, 0].map { k.band(forQuarterPoints: $0 * 4)?.label() } == ["1,0", "3,0", "4,0", "5,5", "6,0"])
  }

  @Test("Bezeichnungen")
  func bandLabels() {
    func band(_ m: GradeMark) -> GradeBand { GradeBand(grade: 2, mark: m, minQuarterPoints: 0, maxQuarterPoints: 1) }
    #expect(band(.plain).label() == "2")
    #expect(band(.plus).label() == "2+")
    #expect(band(.minus).label() == "2-")
    #expect(band(.between).label() == "1-2")
    #expect(band(.decimal(tenths: 23)).label() == "2,3")
    #expect(band(.decimal(tenths: 23)).label(decimalSeparator: ".") == "2.3")
  }

  @Test("Stufe zu Punktzahl")
  func bandLookup() {
    let k = key(40)
    #expect(k.band(forQuarterPoints: q(32.5))?.grade == 2)
    #expect(k.band(forQuarterPoints: q(32))?.grade == 3)
    #expect(k.band(forQuarterPoints: q(40.5)) == nil)
    #expect(k.band(forQuarterPoints: q(32.25)) == nil)
    #expect(k.band(forQuarterPoints: -2) == nil)
  }

  @Test("Speicherform und Rückweg")
  func storageRoundTrip() {
    let k = key(37.5, .passMark, step: .quarter, format: .tendencies, passPercent: 55)
    #expect(k.thresholdsText == "8875;7750;6625;5500;2750")
    let back = GradingKey(
      maxQuarterPoints: k.maxQuarterPoints, schemeRaw: k.scheme.rawValue, thresholdsText: k.thresholdsText,
      stepRaw: k.step.rawValue, formatRaw: k.format.rawValue)
    #expect(back == k)
    func make(scheme: String? = "ihk", text: String? = "9200;8100;6700;5000;3000", step: Int? = nil, format: String? = nil)
      -> GradingKey?
    {
      GradingKey(maxQuarterPoints: 160, schemeRaw: scheme, thresholdsText: text, stepRaw: step, formatRaw: format)
    }
    #expect(make(scheme: "bavarian") == nil)
    #expect(make(text: "92;x") == nil)
    #expect(make(text: nil) == nil)
    #expect(make(text: "9200;8100;8500;5000;3000") == nil)
    #expect(make()?.step == .half)
    #expect(make()?.format == .whole)
    #expect(make(format: "stars")?.format == .whole)
    #expect(make(format: "decimal")?.format == .decimal)
    #expect(make(step: 99)?.step == .half)
    #expect(GradingKey(maxQuarterPoints: nil, schemeRaw: "ihk", thresholdsText: "9200;8100;6700;5000;3000", stepRaw: nil, formatRaw: nil) == nil)
  }
}
