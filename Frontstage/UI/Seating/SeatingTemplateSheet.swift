import FrontstageCore
import SwiftUI

/// Eingaben des Vorlagenblatts: Anordnung, Tischart und die Zahlen aller Vorlagen. Die Zahlen jeder Anordnung bleiben
/// beim Umschalten erhalten, solange sie passen.
struct SeatingTemplateDraft: Equatable {
  enum Arrangement: String, CaseIterable, Identifiable {
    case rows, uShape, uShapeInner, groups
    var id: String { rawValue }
  }

  var arrangement: Arrangement = .rows
  /// Einzel- oder Doppeltische; bei Gruppen ohne Bedeutung.
  var kind: TableKind = .double
  var rowCount = 4
  var tablesPerRow = 4
  var backTables = 4
  var sideTables = 3
  var innerRows = 2
  var innerTablesPerRow = 2
  var groupCount = 6
  /// 4 oder 6.
  var seatsPerGroup = 4

  var template: SeatingTemplate {
    switch arrangement {
    case .rows: .rows(rowCount: rowCount, tablesPerRow: tablesPerRow)
    case .uShape: .uShape(backTables: backTables, sideTables: sideTables)
    case .uShapeInner:
      .uShapeWithInner(
        backTables: backTables, sideTables: sideTables, innerRows: innerRows, innerTablesPerRow: innerTablesPerRow)
    case .groups: .groups(groupCount: groupCount, seatsPerGroup: seatsPerGroup)
    }
  }

  /// Der erzeugte Aufbau; `nil`, wenn die Vorlage nicht in das Raster passt.
  var layout: SeatingLayout? { template.layout(kind: kind) }

  /// Wechsel der Anordnung, Tischart oder Gruppengröße: Passt die Vorlage danach nicht, werden ihre Zahlen
  /// angepasst (Gruppen: weniger Gruppen; sonst die Startwerte der Anordnung).
  mutating func fit() {
    guard layout == nil else { return }
    switch arrangement {
    case .rows:
      rowCount = 4
      tablesPerRow = 4
    case .uShape:
      backTables = 4
      sideTables = 3
    case .uShapeInner:
      // Die Innenreihen brauchen zwischen den Seiten Platz: bei Doppeltischen fünf, bei Einzeltischen acht hinten.
      backTables = kind == .single ? 8 : 5
      sideTables = 3
      innerRows = 2
      innerTablesPerRow = 2
    case .groups:
      while layout == nil, groupCount > 1 { groupCount -= 1 }
    }
  }
}

/// Blatt „Vorlage“ im Sitzplan-Editor (FR-22.10, iPad und Mac gleich): Anordnung, Tischart und Zahlen wählen, den
/// Aufbau in der Vorschau sehen und übernehmen. Ist schon etwas belegt oder fehlen feste Plätze, fragt „Übernehmen“
/// vorher nach. Die Vorschau zeigt keine Namen.
struct SeatingTemplateSheet: View {
  let model: SeatingEditorModel
  @State private var draft = SeatingTemplateDraft()
  @State private var isConfirming = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        arrangementSection
        numbersSection
        previewSection
      }
      .formStyle(.grouped)
      .navigationTitle(Text("seating.template.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.template.apply") { confirmOrApply() }
            .disabled(draft.layout == nil)
            // UI-Rauchtest: „Übernehmen“ heißt auch der Knopf der Rückfrage.
            .accessibilityIdentifier("seating.template.apply")
        }
      }
      .confirmationDialog(
        Text("seating.template.confirmTitle"), isPresented: $isConfirming, titleVisibility: .visible
      ) {
        Button("seating.template.apply") { apply() }
        Button("seating.cancel", role: .cancel) {}
      } message: {
        Text(verbatim: impactText)
      }
    }
    #if os(macOS)
      .frame(minWidth: 480, idealWidth: 560, minHeight: 560, idealHeight: 680)
    #endif
  }

  // MARK: - Abschnitte

  private var arrangementSection: some View {
    Section {
      Picker("seating.template.arrangement", selection: arrangementBinding) {
        Text("seating.template.rows").tag(SeatingTemplateDraft.Arrangement.rows)
        Text("seating.template.uShape").tag(SeatingTemplateDraft.Arrangement.uShape)
        Text("seating.template.uShapeInner").tag(SeatingTemplateDraft.Arrangement.uShapeInner)
        Text("seating.template.groups").tag(SeatingTemplateDraft.Arrangement.groups)
      }
      // UI-Rauchtest: öffnet das Menü der Anordnungen.
      .accessibilityIdentifier("seating.template.arrangement")
      if draft.arrangement != .groups {
        Picker("seating.template.kind", selection: kindBinding) {
          Text("seating.template.kind.single").tag(TableKind.single)
          Text("seating.template.kind.double").tag(TableKind.double)
        }
        .pickerStyle(.segmented)
      }
    }
  }

  @ViewBuilder private var numbersSection: some View {
    Section {
      switch draft.arrangement {
      case .rows:
        stepper(Text("seating.template.rowCount \(draft.rowCount)"), \.rowCount)
        stepper(Text("seating.template.tablesPerRow \(draft.tablesPerRow)"), \.tablesPerRow)
      case .uShape:
        stepper(Text("seating.template.backTables \(draft.backTables)"), \.backTables)
        stepper(Text("seating.template.sideTables \(draft.sideTables)"), \.sideTables)
      case .uShapeInner:
        stepper(Text("seating.template.backTables \(draft.backTables)"), \.backTables)
        stepper(Text("seating.template.sideTables \(draft.sideTables)"), \.sideTables)
        stepper(Text("seating.template.innerRows \(draft.innerRows)"), \.innerRows)
        stepper(Text("seating.template.innerTablesPerRow \(draft.innerTablesPerRow)"), \.innerTablesPerRow)
      case .groups:
        stepper(Text("seating.template.groupCount \(draft.groupCount)"), \.groupCount)
        Picker("seating.template.seatsPerGroup", selection: seatsPerGroupBinding) {
          Text(verbatim: "4").tag(4)
          Text(verbatim: "6").tag(6)
        }
        .pickerStyle(.segmented)
      }
    }
  }

  private var previewSection: some View {
    Section {
      if let layout = draft.layout {
        SeatingGridView(layout: layout, names: [:])
          .frame(height: 260)
          // 32 einzelne „frei“-Plätze wären für VoiceOver nur Lärm; die Vorschau spricht als ein Element.
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text("seating.template.previewLabel \(layout.seats.count)"))
        Text("seating.template.seatCount \(layout.seats.count) \(model.students.count)")
      } else {
        Text("seating.template.tooLarge").foregroundStyle(.secondary)
      }
    } header: {
      Text("seating.template.preview")
    }
  }

  // MARK: - Bedienelemente

  /// Ein Stepper, dessen „+“ bzw. „−“ nur aktiv ist, wenn die Vorlage danach noch passt.
  private func stepper(_ label: Text, _ keyPath: WritableKeyPath<SeatingTemplateDraft, Int>) -> some View {
    // Swift-Hinweis: `nil` statt einer Aktion schaltet den jeweiligen Knopf des Steppers aus.
    Stepper(label: { label }, onIncrement: step(keyPath, by: 1), onDecrement: step(keyPath, by: -1))
  }

  private func step(_ keyPath: WritableKeyPath<SeatingTemplateDraft, Int>, by delta: Int) -> (() -> Void)? {
    var candidate = draft
    candidate[keyPath: keyPath] += delta
    guard candidate.layout != nil else { return nil }
    return { draft[keyPath: keyPath] += delta }
  }

  private var arrangementBinding: Binding<SeatingTemplateDraft.Arrangement> {
    Binding(
      get: { draft.arrangement },
      set: { value in
        draft.arrangement = value
        draft.fit()
      })
  }

  private var kindBinding: Binding<TableKind> {
    Binding(
      get: { draft.kind },
      set: { value in
        draft.kind = value
        draft.fit()
      })
  }

  private var seatsPerGroupBinding: Binding<Int> {
    Binding(
      get: { draft.seatsPerGroup },
      set: { value in
        draft.seatsPerGroup = value
        draft.fit()
      })
  }

  // MARK: - Übernehmen

  private var impact: SeatingEditorModel.TemplateImpact? {
    draft.layout.map { model.templateImpact(of: $0) }
  }

  private var impactText: String {
    guard let impact else { return "" }
    var sentences: [String] = []
    if impact.clearsAssignments { sentences.append(String(localized: "seating.template.clearsAssignments")) }
    if impact.fixedSeatsWithoutSeat > 0 {
      sentences.append(String(localized: "seating.template.lostFixedSeats \(impact.fixedSeatsWithoutSeat)"))
    }
    return sentences.joined(separator: " ")
  }

  private func confirmOrApply() {
    guard let impact else { return }
    if impact.isEmpty {
      apply()
    } else {
      isConfirming = true
    }
  }

  private func apply() {
    guard let layout = draft.layout else { return }
    model.applyTemplate(layout)
    dismiss()
  }
}
