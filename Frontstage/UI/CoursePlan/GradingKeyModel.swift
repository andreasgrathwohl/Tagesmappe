import Foundation
import FrontstageCore
import Observation

/// Logik des Blatts „Notenschlüssel“ (FR-21, UI-21): Eingaben als Text, daraus Schlüssel und
/// Schlüsseltabelle, dazu „Punkte → Note“ und der Notenspiegel.
///
/// Datenschutz (Vorgabe, FR-21.4): Der Notenspiegel (`distributionCounts`) lebt nur in diesem Modell,
/// also im Speicher des offenen Blatts. Er geht nie in `UserDefaults`, nie in `tableText()` und nie in
/// den Schlüssel. Gerätelokal gemerkt werden nur Schema und Schritt des zuletzt gespeicherten Schlüssels.
///
/// Swift-Hinweis: `@Observable` ersetzt `ObservableObject`; die Ansicht liest die Eigenschaften direkt.
/// `didSet` an einer beobachteten Eigenschaft funktioniert weiter und rechnet hier Schlüssel und Tabelle
/// neu. Im `init` laufen die `didSet` nicht – deshalb ruft er `recompute()` am Ende selbst auf.
@MainActor @Observable final class GradingKeyModel {
  /// Schlüssel in `UserDefaults` (keine Personendaten, kein Abgleich).
  static let lastSchemeKey = "grading.lastSchemeRaw"
  static let lastStepKey = "grading.lastStepRaw"
  /// Höchstpunktzahl eines neuen Schlüssels: 40 Punkte.
  static let defaultMaxQuarterPoints = 160
  /// Bestehensgrenze eines neuen Schlüssels in ganzen Prozent.
  static let defaultPassPercent = 50

  /// Eingabe der Höchstpunktzahl („40“, „37,5“); unlesbar → `hasInvalidInput`.
  var maxPointsText: String = "" { didSet { recompute() } }
  /// Ein Wechsel setzt die Grenzen des Schemas: eigene Grenzen und Bestehensgrenze beginnen neu.
  var scheme: GradingScheme = .ihk {
    didSet {
      guard scheme != oldValue else { return }
      storedThresholds = nil
      // Oberstufe zählt 15 bis 0 statt 1 bis 6: die Anzahlen gehören dann zu anderen Noten.
      if (scheme == .upperSecondary) != (oldValue == .upperSecondary) { distributionCounts = [:] }
      passPercent = Self.defaultPassPercent
      customPercentTexts = Self.percentTexts(Self.customStart, separator: decimalSeparator)
      recompute()
    }
  }
  /// Nur bei `passMark`: Grenze der Note 4 in ganzen Prozent (1 bis 99).
  var passPercent: Int = 50 {
    didSet {
      guard passPercent != oldValue else { return }
      storedThresholds = nil
      recompute()
    }
  }
  /// Nur bei `custom`: fünf Grenzen in Prozent als Text („92“, „87,5“), Note 1 zuerst.
  var customPercentTexts: [String] = [] { didSet { recompute() } }
  var step: PointStep = .half { didSet { recompute() } }
  /// Bei `upperSecondary` ohne Wirkung; die Ansicht blendet die Auswahl dort aus.
  var format: GradeFormat = .whole { didSet { recompute() } }

  /// nil, solange die Eingabe ungültig ist.
  private(set) var key: GradingKey?
  /// Schlüsseltabelle, beste Note zuerst; leer bei ungültiger Eingabe.
  private(set) var bands: [GradeBand] = []
  /// Befund des Kerns zu lesbaren, aber unpassenden Werten.
  private(set) var issue: GradingKeyIssue?
  /// Ein Text (Höchstpunktzahl oder eigene Grenze) ist keine lesbare Zahl.
  private(set) var hasInvalidInput = false

  /// „Punkte → Note“: ein Rechner ohne Namen, wird nicht gespeichert.
  var lookupText = ""
  /// Notenspiegel: ganze Note → Anzahl. Nur im Speicher (siehe oben).
  var distributionCounts: [Int: Int] = [:]

  /// Grenzen des gespeicherten Schlüssels (außer bei `custom`, das seine Grenzen als Text führt). Sie gelten,
  /// bis Schema oder Bestehensgrenze geändert werden: Ändert sich später die Formel eines Schemas, zeigt
  /// und speichert das Blatt trotzdem den Schlüssel, wie er gespeichert wurde.
  @ObservationIgnored private var storedThresholds: [Int]?
  /// Eingaben beim Öffnen; danach vergleicht `isInputChanged` dagegen.
  @ObservationIgnored private var startInput: Input?

  private let defaults: UserDefaults
  private let decimalSeparator: String

  /// `key` nil → Schema und Schritt aus `defaults` (sonst IHK und 0,5), Höchstpunktzahl 40.
  init(
    key: GradingKey?, defaults: UserDefaults = .standard,
    decimalSeparator: String = Locale.current.decimalSeparator ?? ","
  ) {
    self.defaults = defaults
    self.decimalSeparator = decimalSeparator
    if let key {
      maxPointsText = PointsText.text(quarterPoints: key.maxQuarterPoints, decimalSeparator: decimalSeparator)
      scheme = key.scheme
      passPercent = key.passPercent ?? Self.defaultPassPercent
      customPercentTexts = Self.percentTexts(
        key.scheme == .custom ? key.thresholds : Self.customStart, separator: decimalSeparator)
      step = key.step
      format = key.format
      if key.scheme != .custom { storedThresholds = key.thresholds }
    } else {
      maxPointsText = PointsText.text(
        quarterPoints: Self.defaultMaxQuarterPoints, decimalSeparator: decimalSeparator)
      scheme = defaults.string(forKey: Self.lastSchemeKey).flatMap(GradingScheme.init(rawValue:)) ?? .ihk
      passPercent = Self.defaultPassPercent
      customPercentTexts = Self.percentTexts(Self.customStart, separator: decimalSeparator)
      // Swift-Hinweis: `object(forKey:) as? Int` statt `integer(forKey:)`, das bei fehlendem Wert 0 liefert.
      step = (defaults.object(forKey: Self.lastStepKey) as? Int).flatMap(PointStep.init(rawValue:)) ?? .half
      format = .whole
    }
    recompute()
    startInput = input
  }

  /// Eine Eingabe weicht vom Stand beim Öffnen ab (Höchstpunktzahl, Schritt, Schema, Grenzen, Format).
  /// „Punkte → Note“ und der Notenspiegel zählen nicht dazu.
  var isInputChanged: Bool { input != startInput }

  /// Stufe zu „Punkte → Note“ im gewählten Format; nil bei leerer, unlesbarer oder unpassender Eingabe.
  /// Sucht in der schon berechneten Tabelle, statt sie je Tastendruck neu aufzubauen.
  var lookupBand: GradeBand? {
    guard let key, let points = PointsText.quarterPoints(from: lookupText),
      (0...key.maxQuarterPoints).contains(points), points % key.step.quarterPoints == 0
    else { return nil }
    return bands.first { band in
      guard let low = band.minQuarterPoints, let high = band.maxQuarterPoints else { return false }
      return (low...high).contains(points)
    }
  }

  var distribution: GradeDistribution { GradeDistribution(counts: distributionCounts) }

  /// Noten des Notenspiegels: 1 bis 6, in der Oberstufe 15 bis 0.
  var distributionGrades: [Int] {
    scheme == .upperSecondary ? Array((0...15).reversed()) : Array(1...6)
  }

  /// „2+“, „1-2“, „2,3“ mit dem Trennzeichen des Geräts.
  func label(_ band: GradeBand) -> String { band.label(decimalSeparator: decimalSeparator) }

  /// „32,5 – 36,5“; eine Stufe aus einem Punktwert nur „36,5“; leere Stufe „–“.
  func rangeText(_ band: GradeBand) -> String {
    guard let low = band.minQuarterPoints, let high = band.maxQuarterPoints else { return "–" }
    let lowText = points(low)
    return low == high ? lowText : "\(lowText) – \(points(high))"
  }

  /// Punkte als Text mit dem Trennzeichen des Geräts.
  func points(_ quarterPoints: Int) -> String {
    PointsText.text(quarterPoints: quarterPoints, decimalSeparator: decimalSeparator)
  }

  /// Gibt den gültigen Schlüssel zurück und merkt Schema und Schritt als Vorgabe für das nächste Blatt;
  /// nil bei ungültiger Eingabe (dann wird nichts gemerkt).
  func commit() -> GradingKey? {
    guard let key else { return nil }
    defaults.set(key.scheme.rawValue, forKey: Self.lastSchemeKey)
    defaults.set(key.step.rawValue, forKey: Self.lastStepKey)
    return key
  }

  /// Nur die Schlüsseltabelle als Text zum Teilen („2: ab 32,5 Punkten“, „1: ab 1 Punkt“), ohne
  /// Notenspiegel. Die schlechteste Note steht als „ab 0 Punkten“ da (UI-21, Changes 2026-12-12).
  func tableText() -> String {
    guard let key else { return "" }
    var lines = [String(localized: "grading.share.title \(points(key.maxQuarterPoints))")]
    for band in bands {
      let bandLabel = label(band)
      if let low = band.minQuarterPoints {
        lines.append(
          low == Self.onePoint
            ? String(localized: "grading.share.line.one \(bandLabel)")
            : String(localized: "grading.share.line \(bandLabel) \(points(low))"))
      } else {
        lines.append(String(localized: "grading.share.empty \(bandLabel)"))
      }
    }
    return lines.joined(separator: "\n")
  }

  /// VoiceOver-Text einer Tabellenzeile: „Note 2, 32,5 bis 36,5 Punkte“, „Note 1, 40 Punkte“,
  /// „Note 6, keine Punkte“. Genau ein Punkt steht in der Einzahl.
  func accessibilityRowText(_ band: GradeBand) -> String {
    let bandLabel = label(band)
    guard let low = band.minQuarterPoints, let high = band.maxQuarterPoints else {
      return String(localized: "grading.table.row.empty \(bandLabel)")
    }
    if low == high {
      return high == Self.onePoint
        ? String(localized: "grading.table.row.single.one \(bandLabel)")
        : String(localized: "grading.table.row.single \(bandLabel) \(points(low))")
    }
    return high == Self.onePoint
      ? String(localized: "grading.table.row.range.toOne \(bandLabel) \(points(low))")
      : String(localized: "grading.table.row.range \(bandLabel) \(points(low)) \(points(high))")
  }

  /// Ein Punkt in Viertelpunkten; nur dafür steht „Punkt“ in der Einzahl.
  private static let onePoint = 4

  // MARK: - Rechnen

  /// Alle Eingaben, aus denen der Schlüssel entsteht.
  private struct Input: Equatable {
    var maxPointsText: String
    var scheme: GradingScheme
    var passPercent: Int
    var customPercentTexts: [String]
    var step: PointStep
    var format: GradeFormat
  }

  private var input: Input {
    Input(
      maxPointsText: maxPointsText, scheme: scheme, passPercent: passPercent,
      customPercentTexts: customPercentTexts, step: step, format: format)
  }

  /// Startwerte der eigenen Grenzen (IHK).
  private static var customStart: [Int] { GradingScheme.custom.standardThresholds() ?? [] }

  private func recompute() {
    let maxQuarterPoints = PointsText.quarterPoints(from: maxPointsText)
    let thresholds: [Int]?
    if scheme == .custom {
      let parsed = customPercentTexts.map(Self.hundredths(from:))
      thresholds = parsed.contains(nil) ? nil : parsed.compactMap { $0 }
    } else {
      thresholds = storedThresholds ?? scheme.standardThresholds(passPercent: passPercent)
    }
    guard let maxQuarterPoints, let thresholds else {
      hasInvalidInput = true
      issue = nil
      key = nil
      bands = []
      return
    }
    hasInvalidInput = false
    let candidate = GradingKey(
      maxQuarterPoints: maxQuarterPoints, scheme: scheme, thresholds: thresholds, step: step, format: format)
    issue = candidate.validate()
    if issue == nil {
      key = candidate
      bands = candidate.bands()
    } else {
      key = nil
      bands = []
    }
  }

  /// Hundertstel Prozent → „92“, „87,5“, „87,25“.
  private static func percentTexts(_ thresholds: [Int], separator: String) -> [String] {
    thresholds.map { value in
      let whole = value / 100
      let fraction = value % 100
      if fraction == 0 { return "\(whole)" }
      if fraction % 10 == 0 { return "\(whole)\(separator)\(fraction / 10)" }
      return "\(whole)\(separator)\(fraction < 10 ? "0" : "")\(fraction)"
    }
  }

  /// „92“, „87,5“, „87.25“ → 9200, 8750, 8725; nil bei leer, Buchstaben oder mehr als zwei
  /// Nachkommastellen. Den Bereich prüft `GradingKey.validate()`.
  private static func hundredths(from text: String) -> Int? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = trimmed.split(
      omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "." })
    guard (1...2).contains(parts.count), let whole = parts.first, isDigits(whole), whole.count <= 3,
      let wholeValue = Int(whole)
    else { return nil }
    guard parts.count == 2 else { return wholeValue * 100 }
    let fraction = parts[1]
    guard isDigits(fraction), fraction.count <= 2, let fractionValue = Int(fraction) else { return nil }
    return wholeValue * 100 + (fraction.count == 1 ? fractionValue * 10 : fractionValue)
  }

  private static func isDigits(_ text: Substring) -> Bool {
    !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
  }
}
