import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Blatt „Notenschlüssel“ (FR-21, UI-21). Jeder Test hat eine eigene `UserDefaults`-Suite, die er
/// am Ende wieder löscht.
@MainActor @Suite struct GradingKeyModelTests {
  /// Frische Suite; `body` bekommt sie und ihren Namen.
  private func withDefaults(_ body: (UserDefaults, String) throws -> Void) throws {
    let name = "grading-key-model-test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults, name)
  }

  private func makeModel(_ defaults: UserDefaults, key: GradingKey? = nil) -> GradingKeyModel {
    GradingKeyModel(key: key, defaults: defaults, decimalSeparator: ",")
  }

  @Test("Neues Blatt startet mit Schema und Schritt des zuletzt gespeicherten Schlüssels")
  func defaultsToLastUsedScheme() throws {
    try withDefaults { defaults, _ in
      let first = makeModel(defaults)
      #expect(first.scheme == .ihk)
      #expect(first.step == .half)
      first.scheme = .linear
      first.step = .whole
      #expect(first.commit() != nil)

      let second = makeModel(defaults)
      #expect(second.scheme == .linear)
      #expect(second.step == .whole)
    }
  }

  @Test("Ungültige Höchstpunktzahl verhindert das Speichern")
  func invalidMaxPointsBlocksCommit() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      model.maxPointsText = "abc"
      #expect(model.hasInvalidInput)
      #expect(model.commit() == nil)
      #expect(model.bands.isEmpty)
      #expect(model.key == nil)

      model.step = .whole
      model.maxPointsText = "37,5"
      #expect(!model.hasInvalidInput)
      #expect(model.issue == .maxPointsNotOnStep)
      #expect(model.commit() == nil)
    }
  }

  @Test("Punkte → Note findet die Stufe")
  func lookupFindsBand() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      #expect(model.maxPointsText == "40")
      model.lookupText = "32,5"
      #expect(model.lookupBand?.grade == 2)
      model.lookupText = "41"
      #expect(model.lookupBand == nil)
    }
  }

  @Test("Wechsel des Schemas setzt dessen Grenzen")
  func schemeChangeResetsThresholds() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      model.scheme = .custom
      model.customPercentTexts = ["95", "85", "70", "55", "35"]
      #expect(model.key?.thresholds == [9500, 8500, 7000, 5500, 3500])
      model.scheme = .ihk
      #expect(model.key?.thresholds == [9200, 8100, 6700, 5000, 3000])
    }
  }

  @Test("Notenformat ändert die Tabelle und das Ergebnis von Punkte → Note")
  func formatChangesTable() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      model.lookupText = "36,5"
      let expected: [(GradeFormat, Int, String)] = [
        (.whole, 6, "2"), (.tendencies, 15, "2+"), (.intermediate, 11, "1-2"), (.decimal, 50, "1,5"),
      ]
      for (format, rows, label) in expected {
        model.format = format
        #expect(model.bands.count == rows, "\(format)")
        let band = try #require(model.lookupBand, "\(format)")
        #expect(model.label(band) == label, "\(format)")
      }
    }
  }

  @Test("Oberstufe übergeht das Notenformat")
  func formatIgnoredForUpperSecondary() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      model.scheme = .upperSecondary
      model.format = .decimal
      #expect(model.bands.count == 16)
    }
  }

  @Test("Geteilt wird nur die Schlüsseltabelle, nie der Notenspiegel")
  func tableTextHasNoDistribution() throws {
    try withDefaults { defaults, _ in
      let model = makeModel(defaults)
      model.distributionCounts = [1: 3, 2: 5, 3: 7, 4: 11]
      #expect(model.distribution.total == 26)
      let text = model.tableText()
      #expect(text.contains("ab 37"))
      #expect(!text.contains("Durchschnitt"))
      let lines = text.split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
      for count in ["3", "5", "7", "11", "26"] {
        #expect(!lines.contains(count), "Anzahl \(count) als eigene Zeile")
      }
    }
  }

  @Test("Der Notenspiegel wird nicht gespeichert")
  func distributionIsNotPersisted() throws {
    try withDefaults { defaults, name in
      let model = makeModel(defaults)
      model.distributionCounts = [2: 4, 5: 1]
      let key = try #require(model.commit())

      let reopened = makeModel(defaults, key: key)
      #expect(reopened.distribution.total == 0)
      #expect(reopened.key == key)
      let stored = Set((defaults.persistentDomain(forName: name) ?? [:]).keys)
      #expect(stored == ["grading.lastSchemeRaw", "grading.lastStepRaw"])
    }
  }
}
