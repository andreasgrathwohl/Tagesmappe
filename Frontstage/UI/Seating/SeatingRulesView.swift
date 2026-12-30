import FrontstageCore
import SwiftUI

/// Bearbeitungsbereich des Sitzplan-Editors (UI-24): gewählter Platz, Hinweise, „Ohne Platz“, Sitzregeln, Wünsche
/// und der Sitzplan selbst. Sitzregeln und Geschlecht erscheinen nur hier (FR-22.7).
struct SeatingRulesView: View {
  @Bindable var model: SeatingEditorModel
  @State private var addingRule: RuleDraft.Kind?
  @State private var showsTemplate = false
  @State private var name = ""
  @State private var roomName = ""
  @FocusState private var focusedField: PlanField?
  @Environment(\.themeStyle) private var theme

  private enum PlanField { case name, room }

  var body: some View {
    Form {
      if let seat = model.selection {
        selectedSeatSection(seat)
      }
      hintsSection
      if !model.unseated.isEmpty {
        unseatedSection
      }
      rulesSection
      wishesSection
      planSection
    }
    .formStyle(.grouped)
    .sheet(item: $addingRule) { kind in
      AddRuleSheet(model: model, kind: kind)
    }
    .sheet(isPresented: $showsTemplate) {
      SeatingTemplateSheet(model: model)
    }
    .onAppear {
      name = model.plan.name
      roomName = model.plan.roomName ?? ""
    }
    // Gespeichert wird beim Verlassen eines Felds, mit Return und beim Schließen des Bereichs. Danach zeigt das Feld
    // den gespeicherten Stand: Ein leerer Name bleibt der alte, ein zu langer wird gekürzt.
    .onChange(of: focusedField) { previous, _ in
      if previous == .name {
        model.rename(name)
        name = model.plan.name
      }
      if previous == .room {
        model.setRoomName(roomName)
        roomName = model.plan.roomName ?? ""
      }
    }
    // Neuer Stand (etwa vom anderen Gerät), solange das Feld nicht bearbeitet wird: übernehmen, damit das Schließen
    // des Bereichs ihn nicht mit dem alten Feldinhalt überschreibt.
    .onChange(of: model.plan.name) { _, stored in
      if focusedField != .name { name = stored }
    }
    .onChange(of: model.plan.roomName) { _, stored in
      if focusedField != .room { roomName = stored ?? "" }
    }
    .onDisappear {
      model.rename(name)
      model.setRoomName(roomName)
    }
  }

  private func selectedSeatSection(_ seat: SeatPosition) -> some View {
    Section {
      if let student = model.student(at: seat) {
        Text(verbatim: student.displayName)
        if model.isPinned(seat) {
          Button("seating.editor.unpin", systemImage: "pin.slash") { model.unpin(seat) }
        } else {
          Button("seating.editor.pin", systemImage: "pin") { model.pin(seat) }
        }
      } else {
        Text("seating.seat.free").foregroundStyle(.secondary)
      }
    } header: {
      Text("seating.cell.seat \(seat.row + 1) \(seat.column + 1)")
    } footer: {
      Text("seating.editor.swapHint")
    }
  }

  private var hintsSection: some View {
    Section("seating.editor.hints") {
      let problems = model.problems.map { model.problemText($0) }
      let violations = model.violations.map { model.ruleText($0) }
      let wishes = model.wishTexts
      if problems.isEmpty, violations.isEmpty, wishes.isEmpty {
        Text("seating.editor.hints.none").foregroundStyle(theme.text)
      }
      ForEach(Array(problems.enumerated()), id: \.offset) { _, text in
        hint(Text(verbatim: text))
      }
      ForEach(Array(violations.enumerated()), id: \.offset) { _, text in
        hint(Text("seating.editor.violation \(text)"))
      }
      ForEach(Array(wishes.enumerated()), id: \.offset) { _, text in
        Label { Text(verbatim: text) } icon: { Image(systemName: "info.circle").foregroundStyle(theme.text) }
      }
      if let key = model.errorKey {
        hint(Text(LocalizedStringKey(key)))
      }
    }
  }

  /// Aussage in Textfarbe, Signalfarbe nur im Symbol (UI-11).
  private func hint(_ text: Text) -> some View {
    Label {
      text
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.unavailableSymbol)
    }
  }

  private var unseatedSection: some View {
    Section {
      ForEach(model.unseated) { student in
        Button {
          model.selectUnseated(student.id)
        } label: {
          HStack {
            Text(verbatim: student.displayName)
            Spacer()
            if model.selectedUnseated == student.id {
              Image(systemName: "checkmark").foregroundStyle(theme.accent)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.selectedUnseated == student.id ? .isSelected : [])
      }
    } header: {
      Text("seating.editor.unseated \(model.unseated.count)")
    } footer: {
      Text("seating.editor.unseatedHint")
    }
  }

  private var rulesSection: some View {
    Section {
      ForEach(model.hardRules) { stored in
        Toggle(isOn: enabledBinding(stored)) {
          Text(verbatim: model.ruleText(stored.rule))
        }
        .swipeActions {
          Button("seating.editor.removeRule", role: .destructive) { model.removeRule(stored.id) }
        }
        .contextMenu {
          Button("seating.editor.removeRule", systemImage: "trash", role: .destructive) { model.removeRule(stored.id) }
        }
      }
      Menu("seating.editor.addRule", systemImage: "plus") {
        Button("seating.ruleKind.front") { addingRule = .front }
        Button("seating.ruleKind.alone") { addingRule = .alone }
        Button("seating.ruleKind.apart") { addingRule = .apart }
      }
      .disabled(model.students.isEmpty)
    } header: {
      Text("seating.editor.rules")
    } footer: {
      Text("seating.editor.rulesFooter")
    }
  }

  private var wishesSection: some View {
    Section {
      Toggle("seating.rule.alternateGender", isOn: Binding(get: { model.mixesGenders }, set: { model.setMixesGenders($0) }))
      ForEach(model.wishRules.filter { $0.rule != .alternateGender }) { stored in
        Toggle(isOn: enabledBinding(stored)) {
          Text(verbatim: model.ruleText(stored.rule))
        }
        .swipeActions {
          Button("seating.editor.removeRule", role: .destructive) { model.removeRule(stored.id) }
        }
        .contextMenu {
          Button("seating.editor.removeRule", systemImage: "trash", role: .destructive) { model.removeRule(stored.id) }
        }
      }
      Button("seating.editor.addPreferFront", systemImage: "plus") { addingRule = .preferFront }
        .disabled(model.students.isEmpty)
    } header: {
      Text("seating.editor.wishes")
    } footer: {
      Text("seating.editor.wishesFooter")
    }
  }

  private var planSection: some View {
    Section("seating.editor.plan") {
      TextField("seating.editor.planName", text: $name)
        .focused($focusedField, equals: .name)
        .onSubmit { model.rename(name) }
      TextField("seating.editor.roomName", text: $roomName)
        .focused($focusedField, equals: .room)
        .onSubmit { model.setRoomName(roomName) }
      if !model.otherPlans.isEmpty {
        Menu("seating.editor.copyLayout", systemImage: "square.on.square") {
          ForEach(model.otherPlans) { other in
            Button(other.name) { model.copyLayout(from: other) }
          }
        }
      }
      // Vorlage nur im „Aufbau“ (FR-22.10): sie ersetzt den Aufbau.
      if model.mode == .layout {
        Button("seating.template.open", systemImage: "square.grid.3x3") { showsTemplate = true }
          // UI-Rauchtest: Der Text endet auf ein Auslassungszeichen.
          .accessibilityIdentifier("seating.template.open")
      }
    }
  }

  private func enabledBinding(_ stored: StoredSeatingRule) -> Binding<Bool> {
    Binding(get: { stored.isEnabled }, set: { model.setRuleEnabled(stored.id, $0) })
  }
}

/// Auswahl für eine neue Regel. „Fester Platz“ entsteht über „Festhalten“ am Platz.
enum RuleDraft {
  enum Kind: String, Identifiable {
    case front, alone, apart, preferFront
    var id: String { rawValue }
  }
}

private struct AddRuleSheet: View {
  let model: SeatingEditorModel
  let kind: RuleDraft.Kind
  @State private var first: UUID?
  @State private var second: UUID?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Picker("seating.editor.person", selection: $first) {
          Text("seating.editor.choose").tag(UUID?.none)
          ForEach(model.students) { student in
            Text(verbatim: student.displayName).tag(UUID?.some(student.id))
          }
        }
        if kind == .apart {
          Picker("seating.editor.otherPerson", selection: $second) {
            Text("seating.editor.choose").tag(UUID?.none)
            ForEach(model.students.filter { $0.id != first }) { student in
              Text(verbatim: student.displayName).tag(UUID?.some(student.id))
            }
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text(title))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.editor.addRuleConfirm") {
            if let rule { model.addRule(rule) }
            dismiss()
          }
          .disabled(rule == nil)
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; ein `Form` möchte wenig (vgl. `SeatingPlanSheet`).
    #if os(macOS)
      .frame(minWidth: 380, idealWidth: 440, minHeight: 260, idealHeight: 320)
    #endif
    .containsPersonalData()
  }

  private var title: LocalizedStringKey {
    switch kind {
    case .front: "seating.ruleKind.front"
    case .alone: "seating.ruleKind.alone"
    case .apart: "seating.ruleKind.apart"
    case .preferFront: "seating.ruleKind.preferFront"
    }
  }

  private var rule: SeatingRule? {
    guard let first else { return nil }
    switch kind {
    case .front: return .front(student: first)
    case .alone: return .alone(student: first)
    case .preferFront: return .preferFront(student: first)
    case .apart:
      guard let second, second != first else { return nil }
      return .apart(first, second)
    }
  }
}
