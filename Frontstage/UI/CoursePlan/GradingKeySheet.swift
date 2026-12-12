import FrontstageCore
import SwiftUI

/// Blatt „Notenschlüssel“ (FR-21, UI-21): oben die Eingaben, darunter die Schlüsseltabelle, dann
/// „Punkte → Note“ und zuletzt der eingeklappte Notenspiegel.
///
/// Zwei Einsätze: am Leistungsnachweis (`onSave` gesetzt; „Fertig“ speichert, „Schlüssel entfernen“
/// löscht) und als Rechner aus dem Jahresplan (`onSave` nil; nichts wird gespeichert).
/// Datenschutz: kein `@SceneStorage`, kein `@AppStorage` – der Notenspiegel lebt nur im Modell und ist
/// beim Schließen weg (FR-21.4).
struct GradingKeySheet: View {
  @State private var model: GradingKeyModel
  /// Schlüssel beim Öffnen; Wegwischen speichert nur, wenn er sich geändert hat.
  @State private var startKey: GradingKey?
  /// „Fertig“ oder „Schlüssel entfernen“ hat schon gehandelt; `onDisappear` tut dann nichts mehr.
  @State private var isHandled = false
  private let onSave: ((GradingKey) -> Void)?
  private let onRemove: (() -> Void)?
  @Environment(\.dismiss) private var dismiss

  /// `key` ist der gespeicherte Schlüssel des Leistungsnachweises (nil: noch keiner oder Rechner).
  /// `onRemove` nur übergeben, wenn es einen Schlüssel zu entfernen gibt.
  init(
    key: GradingKey?, onSave: ((GradingKey) -> Void)? = nil, onRemove: (() -> Void)? = nil
  ) {
    let model = GradingKeyModel(key: key)
    // Swift-Hinweis: `State(initialValue:)` gilt nur beim ersten Aufbau; baut SwiftUI die Struktur
    // erneut, bleibt das zuerst angelegte Modell erhalten.
    _model = State(initialValue: model)
    _startKey = State(initialValue: model.key)
    self.onSave = onSave
    self.onRemove = onRemove
  }

  var body: some View {
    NavigationStack {
      Form {
        inputSection
        tableSection
        lookupSection
        distributionSection
      }
      .navigationTitle(Text("grading.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar { toolbar }
    }
    // Gespeichert wird beim Schließen wie im Planwochen-Blatt – über „Fertig“ oder durch Wegwischen.
    .onDisappear { saveOnClose() }
    #if os(macOS)
      .frame(minWidth: 420, minHeight: 520)
    #endif
  }

  // MARK: - Eingaben

  private var inputSection: some View {
    Section {
      LabeledContent("grading.maxPoints") {
        numberField("grading.maxPoints", text: $model.maxPointsText)
      }
      LabeledContent("grading.step") {
        Picker("grading.step", selection: $model.step) {
          ForEach(PointStep.allCases, id: \.self) { step in
            Text(verbatim: model.points(step.quarterPoints)).tag(step)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
      }
      Picker("grading.scheme", selection: $model.scheme) {
        ForEach(GradingScheme.allCases, id: \.self) { scheme in
          Text(schemeName(scheme)).tag(scheme)
        }
      }
      .pickerStyle(.menu)
      if model.scheme == .passMark {
        Stepper(value: $model.passPercent, in: 1...99) {
          LabeledContent("grading.passPercent") {
            Text(Double(model.passPercent) / 100, format: .percent)
              .monospacedDigit()
          }
        }
      }
      if model.scheme == .custom {
        // Swift-Hinweis: `$model.customPercentTexts[index]` ist eine Bindung an ein Element des Felds;
        // jede Eingabe läuft über `didSet` im Modell und rechnet die Tabelle neu.
        ForEach(model.customPercentTexts.indices, id: \.self) { index in
          LabeledContent {
            HStack(spacing: 4) {
              numberField("grading.custom.threshold \(index + 1)", text: $model.customPercentTexts[index])
              Text(verbatim: "%")
            }
          } label: {
            Text("grading.custom.threshold \(index + 1)")
          }
        }
      }
      if model.scheme != .upperSecondary {
        Picker("grading.format", selection: $model.format) {
          ForEach(GradeFormat.allCases, id: \.self) { format in
            Text(formatName(format)).tag(format)
          }
        }
        .pickerStyle(.menu)
      }
    }
  }

  /// Zahlenfeld rechtsbündig, am iPad mit Zifferntastatur samt Komma.
  private func numberField(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
    TextField(title, text: text)
      .labelsHidden()
      .multilineTextAlignment(.trailing)
      .monospacedDigit()
      #if os(iOS)
        .keyboardType(.decimalPad)
      #endif
  }

  // MARK: - Tabelle

  private var tableSection: some View {
    Section {
      if model.bands.isEmpty {
        emptyStatement
      } else {
        // Swift-Hinweis: `Grid` richtet die Spalten über alle Zeilen aus; `gridColumnAlignment` in der
        // ersten Zeile gilt für die ganze Spalte. Die Tabelle scrollt mit dem Formular (bis 51 Zeilen).
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
          GridRow {
            Text("grading.table.grade")
              .font(.footnote)
              .accessibilityAddTraits(.isHeader)
            Text("grading.table.points")
              .font(.footnote)
              .gridColumnAlignment(.trailing)
              .accessibilityAddTraits(.isHeader)
          }
          ForEach(model.bands, id: \.self) { band in
            GridRow {
              Text(verbatim: model.label(band))
              Text(verbatim: model.rangeText(band))
            }
          }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    } header: {
      Text("grading.table")
    }
  }

  /// Leerer Schlüssel: sagt, was fehlt (UI-13, UI-21). Text in Textfarbe (UI-11).
  @ViewBuilder private var emptyStatement: some View {
    if model.maxPointsText.trimmingCharacters(in: .whitespaces).isEmpty {
      Text("grading.empty")
    } else if model.hasInvalidInput {
      Text("grading.invalidInput")
    } else if let issue = model.issue {
      issueText(issue)
    }
  }

  private func issueText(_ issue: GradingKeyIssue) -> Text {
    switch issue {
    case .maxPointsOutOfRange: Text("grading.issue.maxPointsOutOfRange")
    case .maxPointsNotOnStep: Text("grading.issue.maxPointsNotOnStep")
    case .thresholdCountMismatch: Text("grading.issue.thresholdCount")
    case .thresholdOutOfRange(let index): Text("grading.issue.thresholdOutOfRange \(index + 1)")
    case .thresholdsNotDescending(let index):
      Text("grading.issue.thresholdsNotDescending \(index + 1) \(index)")
    }
  }

  // MARK: - Punkte → Note

  private var lookupSection: some View {
    Section {
      LabeledContent("grading.lookup.points") {
        numberField("grading.lookup.points", text: $model.lookupText)
      }
      if let band = model.lookupBand {
        Text("grading.lookup.result \(model.label(band))")
          .monospacedDigit()
      } else if model.key != nil, !model.lookupText.trimmingCharacters(in: .whitespaces).isEmpty {
        Text("grading.lookup.none")
      }
    } header: {
      Text("grading.lookup")
    }
  }

  // MARK: - Notenspiegel

  private var distributionSection: some View {
    Section {
      // Swift-Hinweis: `DisclosureGroup` merkt sich selbst, ob er offen ist, und beginnt eingeklappt.
      DisclosureGroup("grading.distribution") {
        ForEach(model.distributionGrades, id: \.self) { grade in
          Stepper(value: countBinding(grade), in: 0...999) {
            Text("grading.distribution.row \(grade) \(model.distributionCounts[grade] ?? 0)")
          }
        }
        LabeledContent("grading.distribution.total") {
          Text(model.distribution.total, format: .number)
        }
        if let average = model.distribution.averageHundredths {
          LabeledContent("grading.distribution.average") {
            Text(Double(average) / 100, format: .number.precision(.fractionLength(2)))
          }
        }
        if let failing = model.distribution.failingTenthsOfPercent(scheme: model.scheme) {
          LabeledContent("grading.distribution.failing") {
            Text(Double(failing) / 1000, format: .percent.precision(.fractionLength(1)))
          }
        }
      }
      .monospacedDigit()
    } footer: {
      Text("grading.distribution.notSaved")
    }
  }

  /// Bindung an die Anzahl einer Note; nur im Speicher des Modells.
  private func countBinding(_ grade: Int) -> Binding<Int> {
    Binding(
      get: { model.distributionCounts[grade] ?? 0 },
      set: { model.distributionCounts[grade] = $0 })
  }

  // MARK: - Leiste

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .confirmationAction) {
      if onSave != nil {
        Button("grading.done") { save() }
          .disabled(model.key == nil)
      } else {
        Button("grading.done") { dismiss() }
      }
    }
    if onRemove != nil {
      ToolbarItem(placement: .destructiveAction) {
        Button("grading.remove", role: .destructive) { remove() }
      }
    }
    ToolbarItem(placement: .primaryAction) {
      // Teilt nur die Schlüsseltabelle als Text, nie den Notenspiegel.
      ShareLink(item: model.tableText()) {
        Label("grading.share", systemImage: "square.and.arrow.up")
      }
      .disabled(model.key == nil)
    }
    ToolbarItem(placement: .primaryAction) { HelpButton(topic: .gradingKey) }
  }

  private func save() {
    if let key = model.commit() { onSave?(key) }
    isHandled = true
    dismiss()
  }

  private func remove() {
    onRemove?()
    isHandled = true
    dismiss()
  }

  /// Wegwischen speichert wie „Fertig“, aber nur bei geändertem, gültigem Schlüssel – sonst legte schon
  /// das bloße Ansehen eines Leistungsnachweises ohne Schlüssel einen an.
  private func saveOnClose() {
    guard !isHandled, let onSave, model.key != startKey, let key = model.commit() else { return }
    onSave(key)
  }

  // MARK: - Namen

  private func schemeName(_ scheme: GradingScheme) -> LocalizedStringKey {
    switch scheme {
    case .ihk: "grading.scheme.ihk"
    case .linear: "grading.scheme.linear"
    case .passMark: "grading.scheme.passMark"
    case .custom: "grading.scheme.custom"
    case .upperSecondary: "grading.scheme.upperSecondary"
    }
  }

  private func formatName(_ format: GradeFormat) -> LocalizedStringKey {
    switch format {
    case .whole: "grading.format.whole"
    case .tendencies: "grading.format.tendencies"
    case .intermediate: "grading.format.intermediate"
    case .decimal: "grading.format.decimal"
    }
  }
}
