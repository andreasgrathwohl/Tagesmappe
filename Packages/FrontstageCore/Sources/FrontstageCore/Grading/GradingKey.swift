/// Punkteschritt; der Rohwert ist die Zahl der Schritte je Punkt.
public enum PointStep: Int, CaseIterable, Sendable {
  case whole = 1
  case half = 2
  case quarter = 4

  /// Viertelpunkte je Schritt: 4, 2, 1.
  public var quarterPoints: Int { 4 / rawValue }
}

/// Darstellung der Noten innerhalb einer Stufe.
public enum GradeFormat: String, CaseIterable, Sendable {
  case whole, tendencies, intermediate, decimal

  /// nil oder unbekannt → `.whole`.
  public init(raw: String?) {
    self = raw.flatMap { GradeFormat(rawValue: $0) } ?? .whole
  }
}

/// Zusatz zur ganzen Note einer Stufe.
public enum GradeMark: Hashable, Sendable {
  case plain
  case plus
  case minus
  /// Obere Hälfte der Stufe: „1-2“ bei Note 2.
  case between
  /// 23 = „2,3“.
  case decimal(tenths: Int)
}

public enum GradingKeyIssue: Equatable, Sendable {
  case maxPointsOutOfRange
  case maxPointsNotOnStep
  case thresholdCountMismatch
  case thresholdOutOfRange(index: Int)
  /// `thresholds[index] >= thresholds[index - 1]`.
  case thresholdsNotDescending(index: Int)
}

/// Eine Stufe der Schlüsseltabelle.
public struct GradeBand: Hashable, Sendable {
  /// Ganze Note der Stufe (1...6 bzw. 15...0); danach zählt der Notenspiegel.
  public let grade: Int
  public let mark: GradeMark
  /// nil = Stufe leer (nur bei `.plain`).
  public let minQuarterPoints: Int?
  public let maxQuarterPoints: Int?

  public init(grade: Int, mark: GradeMark, minQuarterPoints: Int?, maxQuarterPoints: Int?) {
    self.grade = grade
    self.mark = mark
    self.minQuarterPoints = minQuarterPoints
    self.maxQuarterPoints = maxQuarterPoints
  }

  /// "2", "2+", "2-", "1-2", "2,3", "13".
  public func label(decimalSeparator: String = ",") -> String {
    switch mark {
    case .plain: return "\(grade)"
    case .plus: return "\(grade)+"
    case .minus: return "\(grade)-"
    case .between: return "\(grade - 1)-\(grade)"
    case .decimal(let tenths): return PointsText.text(tenths: tenths, decimalSeparator: decimalSeparator)
    }
  }
}

/// Notenschlüssel eines Leistungsnachweises. Punkte in Viertelpunkten, Grenzen in Hundertstel Prozent.
public struct GradingKey: Hashable, Sendable {
  public var maxQuarterPoints: Int
  public var scheme: GradingScheme
  /// Hundertstel Prozent, absteigend.
  public var thresholds: [Int]
  public var step: PointStep
  public var format: GradeFormat

  public init(
    maxQuarterPoints: Int, scheme: GradingScheme, thresholds: [Int], step: PointStep, format: GradeFormat
  ) {
    self.maxQuarterPoints = maxQuarterPoints
    self.scheme = scheme
    self.thresholds = thresholds
    self.step = step
    self.format = format
  }

  /// Schritt `.half`, Format `.whole`; nil bei ungültigem `passPercent`.
  public static func standard(
    maxQuarterPoints: Int, scheme: GradingScheme = .ihk, passPercent: Int = 50
  ) -> GradingKey? {
    guard let thresholds = scheme.standardThresholds(passPercent: passPercent) else { return nil }
    return GradingKey(
      maxQuarterPoints: maxQuarterPoints, scheme: scheme, thresholds: thresholds, step: .half,
      format: .whole)
  }

  /// Nur bei `passMark`: die vierte Grenze in ganzen Prozent.
  public var passPercent: Int? {
    scheme == .passMark && thresholds.count > 3 ? thresholds[3] / 100 : nil
  }

  public func validate() -> GradingKeyIssue? {
    guard (1...4000).contains(maxQuarterPoints) else { return .maxPointsOutOfRange }
    guard maxQuarterPoints % step.quarterPoints == 0 else { return .maxPointsNotOnStep }
    guard thresholds.count == scheme.thresholdCount else { return .thresholdCountMismatch }
    for (index, value) in thresholds.enumerated() {
      guard (1...10000).contains(value) else { return .thresholdOutOfRange(index: index) }
      if index > 0, value >= thresholds[index - 1] { return .thresholdsNotDescending(index: index) }
    }
    return nil
  }

  /// Stufen, beste Note zuerst; leer bei ungültigem Schlüssel.
  public func bands() -> [GradeBand] {
    guard validate() == nil else { return [] }
    let perStep = step.quarterPoints
    let steps = maxQuarterPoints / perStep
    let effective: GradeFormat = scheme == .upperSecondary ? .whole : format
    var result: [GradeBand] = []

    // Swift-Hinweis: `make`, `split` und `close` sind lokale Funktionen innerhalb von `bands()`. Sie sehen die
    // Variablen der umgebenden Funktion (`perStep`, `result`, bei `close` auch `groupTenths` und `groupTop`)
    // und dürfen sie ändern – `split` und `close` hängen direkt an `result` an, ohne dass es übergeben wird.

    /// Schrittbereich → Viertelpunkte.
    func make(_ grade: Int, _ mark: GradeMark, _ range: ClosedRange<Int>?) -> GradeBand {
      GradeBand(
        grade: grade, mark: mark, minQuarterPoints: range.map { $0.lowerBound * perStep },
        maxQuarterPoints: range.map { $0.upperBound * perStep })
    }
    /// Teilt eine Stufe von oben nach unten in Teile mit den gegebenen Schrittzahlen.
    func split(_ grade: Int, _ range: ClosedRange<Int>, _ parts: [(GradeMark, Int)]) {
      var top = range.upperBound
      for (mark, count) in parts where count > 0 {
        result.append(make(grade, mark, (top - count + 1)...top))
        top -= count
      }
    }

    var upper = steps
    for index in 0...thresholds.count {
      let grade = scheme == .upperSecondary ? 15 - index : index + 1
      let minStep = index < thresholds.count ? (thresholds[index] * steps + 9999) / 10000 : 0
      let range: ClosedRange<Int>? = minStep <= upper ? minStep...upper : nil
      upper = Swift.min(upper, minStep - 1)

      guard let range else {
        if effective == .whole { result.append(make(grade, .plain, nil)) }
        continue
      }
      let n = range.count
      switch effective {
      case .whole:
        result.append(make(grade, .plain, range))
      case .tendencies:
        if grade == 6 {
          result.append(make(grade, .plain, range))
        } else {
          let base = n / 3
          let rest = n % 3
          let topCount = base + (rest == 2 ? 1 : 0)
          let midCount = base + (rest >= 1 ? 1 : 0)
          if grade == 1 {
            split(grade, range, [(.plain, topCount + midCount), (.minus, base)])
          } else {
            split(grade, range, [(.plus, topCount), (.plain, midCount), (.minus, base)])
          }
        }
      case .intermediate:
        if grade == 1 {
          result.append(make(grade, .plain, range))
        } else {
          split(grade, range, [(.between, n / 2), (.plain, n - n / 2)])
        }
      case .decimal:
        let best = grade == 1 ? 10 : 10 * grade - 5
        let worst = grade == 6 ? 60 : 10 * grade + 4
        var groupTenths: Int?
        var groupTop = range.upperBound
        // Swift-Hinweis: liest `groupTenths` und `groupTop` beim Aufruf, nicht beim Anlegen – sieht also
        // immer den aktuellen Stand der Schleife.
        func close(at bottom: Int) {
          if let t = groupTenths { result.append(make(grade, .decimal(tenths: t), bottom...groupTop)) }
        }
        for s in stride(from: range.upperBound, through: range.lowerBound, by: -1) {
          let tenths =
            n == 1
            ? grade * 10
            : best + (2 * (range.upperBound - s) * (worst - best) + (n - 1)) / (2 * (n - 1))
          if tenths != groupTenths {
            close(at: s + 1)
            groupTenths = tenths
            groupTop = s
          }
        }
        close(at: range.lowerBound)
      }
    }
    return result
  }

  /// nil außerhalb 0...`maxQuarterPoints` oder neben dem Schrittraster.
  public func band(forQuarterPoints points: Int) -> GradeBand? {
    guard validate() == nil, (0...maxQuarterPoints).contains(points), points % step.quarterPoints == 0
    else { return nil }
    return bands().first { band in
      guard let lo = band.minQuarterPoints, let hi = band.maxQuarterPoints else { return false }
      return (lo...hi).contains(points)
    }
  }

  /// "9200;8100;6700;5000;3000". Das Format ändert sich nie.
  public var thresholdsText: String { thresholds.map(String.init).joined(separator: ";") }

  /// nil, wenn `maxQuarterPoints`, `schemeRaw` oder `thresholdsText` fehlen, unlesbar sind oder
  /// `validate()` scheitert. `stepRaw` nil oder unbekannt → `.half`; `formatRaw` nil oder unbekannt → `.whole`.
  ///
  /// Swift-Hinweis: `init?` ist ein Initialisierer, der scheitern kann; `return nil` liefert dann statt eines
  /// Schlüssels `nil`. Er ruft zuerst den normalen `init` (`self.init(...)`) und prüft danach mit
  /// `validate()` – erst wenn der Wert vollständig gebaut ist, lässt er sich prüfen.
  public init?(
    maxQuarterPoints: Int?, schemeRaw: String?, thresholdsText: String?, stepRaw: Int?, formatRaw: String?
  ) {
    // Swift-Hinweis: `guard let maxQuarterPoints` ist die Kurzform von `guard let maxQuarterPoints =
    // maxQuarterPoints`: Sie packt den optionalen Parameter unter demselben Namen aus.
    guard let maxQuarterPoints, let schemeRaw, let scheme = GradingScheme(rawValue: schemeRaw),
      let thresholdsText
    else { return nil }
    let parts = thresholdsText.split(separator: ";", omittingEmptySubsequences: false)
    let values = parts.compactMap { Int($0) }
    guard !thresholdsText.isEmpty, values.count == parts.count else { return nil }
    self.init(
      maxQuarterPoints: maxQuarterPoints, scheme: scheme, thresholds: values,
      step: stepRaw.flatMap { PointStep(rawValue: $0) } ?? .half, format: GradeFormat(raw: formatRaw))
    guard validate() == nil else { return nil }
  }
}
