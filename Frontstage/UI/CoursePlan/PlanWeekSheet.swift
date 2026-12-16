import FrontstageCore
import SwiftUI

/// Träger für `.sheet(item:)`: jedes Sheet bekommt einen frischen Editor und eine eigene Kennung.
struct PlanWeekSheetItem: Identifiable {
  let id = UUID()
  let editor: PlanWeekEditor
}

/// Eine Planwoche bearbeiten: Thema, Notizen und Leistungsnachweise (FR-15.2).
/// Systemstandard (`Form`, `Picker`, `TextField`); Gestaltung ist offen.
struct PlanWeekSheet: View {
  @Bindable var editor: PlanWeekEditor
  /// Leistungsnachweis, dessen Entfernen auf die Rückfrage wartet: Er nimmt seinen Notenschlüssel mit (UI-21).
  @State private var assessmentToRemove: Assessment?
  @Environment(\.dismiss) private var dismiss

  init(editor: PlanWeekEditor) {
    self.editor = editor
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("coursePlan.topic", text: $editor.topic, axis: .vertical)
          TextField("coursePlan.weekNotes", text: $editor.notes, axis: .vertical)
            .lineLimit(3...8)
        }
        Section {
          ForEach(editor.assessments, id: \.id) { assessment in
            AssessmentRow(
              assessment: assessment, days: editor.selectableDays,
              onCommit: { editor.updateAssessment($0) },
              onRemove: { assessmentToRemove = assessment })
            .swipeActions {
              Button("coursePlan.assessment.remove", role: .destructive) { assessmentToRemove = assessment }
            }
            // Am Mac ohne Wischgeste: Kontextmenü mit derselben Aktion (UI-26).
            .contextMenu {
              Button("coursePlan.assessment.remove", systemImage: "trash", role: .destructive) {
                assessmentToRemove = assessment
              }
            }
          }
          if editor.canAddAssessments {
            Button("coursePlan.assessment.add") {
              editor.addAssessment(kind: .test, title: "", day: nil)
            }
          } else {
            Text("coursePlan.assessment.needsWeek").foregroundStyle(.secondary)
          }
        } header: {
          Text("coursePlan.assessments")
        }
        if let key = editor.errorKey {
          Section { InlineErrorLabel(Text(LocalizedStringKey(key))) }
        }
      }
      .navigationTitle(title)
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("coursePlan.done") { dismiss() }
        }
      }
      // Entfernen fragt nach, wie schon „Schlüssel entfernen“ im Notenschlüssel (UI-21).
      .confirmationDialog(
        Text("coursePlan.assessment.removeConfirm"), isPresented: isConfirmingRemoval, titleVisibility: .visible,
        presenting: assessmentToRemove
      ) { assessment in
        Button("coursePlan.assessment.remove", role: .destructive) {
          assessmentToRemove = nil
          editor.removeAssessment(id: assessment.id)
        }
      } message: { assessment in
        if assessment.gradingKey != nil {
          Text("coursePlan.assessment.removeMessageWithKey")
        } else {
          Text("coursePlan.assessment.removeMessage")
        }
      }
    }
    // Gespeichert wird beim Schließen – ob über „Fertig“ oder durch Wegwischen des Sheets.
    .onDisappear { editor.save() }
    #if os(macOS)
      .frame(minWidth: 420, minHeight: 360)
    #endif
  }

  private var isConfirmingRemoval: Binding<Bool> {
    Binding(get: { assessmentToRemove != nil }, set: { if !$0 { assessmentToRemove = nil } })
  }

  private var title: Text {
    if let week = editor.week {
      Text(CoursePlanFormat.weekTitle(week))
    } else {
      Text("coursePlan.unassigned")
    }
  }
}

/// Zeile eines Leistungsnachweises. Der Entwurf liegt lokal und wird bei jeder Änderung von Art, Tag und
/// Notenschlüssel zurückgeschrieben, der Titel beim Verlassen des Felds und beim Verschwinden der Zeile – so geht ein
/// getippter Titel auch beim Wegwischen des Sheets nicht verloren.
/// Löschen geht per Wischgeste (iOS) und über den Papierkorb-Knopf (auch Mac, wo `swipeActions` fehlt).
private struct AssessmentRow: View {
  let days: [CalendarDay]
  let onCommit: (Assessment) -> Void
  let onRemove: () -> Void
  @State private var draft: Assessment
  @State private var showsGradingKey = false
  /// Der Titel wird beim Verlassen des Felds, mit Return und beim Verschwinden der Zeile gespeichert, nicht bei
  /// jedem Tastendruck: Jeder Schreibvorgang lädt den ganzen Jahresplan neu und gleicht ab.
  @FocusState private var isTitleFocused: Bool
  /// Zuletzt gespeicherter Titel; ein unveränderter Titel wird nicht erneut geschrieben.
  @State private var committedTitle: String

  init(
    assessment: Assessment, days: [CalendarDay],
    onCommit: @escaping (Assessment) -> Void, onRemove: @escaping () -> Void
  ) {
    self.days = days
    self.onCommit = onCommit
    self.onRemove = onRemove
    _draft = State(initialValue: assessment)
    _committedTitle = State(initialValue: assessment.title)
  }

  var body: some View {
    VStack(alignment: .leading) {
      Picker("coursePlan.assessment.kind", selection: $draft.kind) {
        ForEach(AssessmentKind.allCases, id: \.self) { kind in
          Text(CoursePlanFormat.kindKey(kind)).tag(kind)
        }
      }
      TextField("coursePlan.assessment.title", text: $draft.title)
        .focused($isTitleFocused)
        .onSubmit { commitTitle() }
      if !days.isEmpty {
        Picker("coursePlan.assessment.day", selection: $draft.day) {
          Text("coursePlan.assessment.noDay").tag(CalendarDay?.none)
          ForEach(days, id: \.self) { day in
            Text(verbatim: PreparationFormat.shortDate(day)).tag(Optional(day))
          }
        }
      }
      // Swift-Hinweis: `.borderless` hält die Knöpfe einer Formularzeile getrennt; ohne ihn löst ein
      // Tippen irgendwo in der Zeile alle Knöpfe der Zeile aus.
      Button {
        showsGradingKey = true
      } label: {
        gradingKeyLabel
      }
      .buttonStyle(.borderless)
      Button(role: .destructive, action: onRemove) {
        Label("coursePlan.assessment.remove", systemImage: "trash")
      }
      .buttonStyle(.borderless)
    }
    .onChange(of: draft.kind) { commit() }
    .onChange(of: isTitleFocused) { if !isTitleFocused { commitTitle() } }
    // Wegwischen des Blatts beim Tippen: Der Titel geht nicht verloren (ein entfernter Nachweis entsteht dabei nicht
    // neu, siehe `PlanWeekEditor.updateAssessment`).
    .onDisappear { commitTitle() }
    .onChange(of: draft.day) { commit() }
    .onChange(of: draft.gradingKey) { commit() }
    .sheet(isPresented: $showsGradingKey) {
      GradingKeySheet(
        key: draft.gradingKey,
        onSave: { draft.gradingKey = $0 }, onRemove: removeGradingKey)
    }
  }

  private func commit() {
    committedTitle = draft.title
    onCommit(draft)
  }

  private func commitTitle() {
    guard draft.title != committedTitle else { return }
    commit()
  }

  /// „Schlüssel entfernen“ gibt es nur, wenn ein Schlüssel gespeichert ist.
  private var removeGradingKey: (() -> Void)? {
    guard draft.gradingKey != nil else { return nil }
    return { draft.gradingKey = nil }
  }

  /// „Notenschlüssel“ bzw. mit Schlüssel „Notenschlüssel · 40 P.“ (FR-21.2); VoiceOver liest die
  /// Abkürzung „P.“ nicht gut vor und bekommt „Notenschlüssel, 40 Punkte“.
  @ViewBuilder private var gradingKeyLabel: some View {
    if let key = draft.gradingKey {
      let points = PointsText.text(
        quarterPoints: key.maxQuarterPoints, decimalSeparator: Locale.current.decimalSeparator ?? ",")
      Label("grading.assessment.withKey \(points)", systemImage: "list.number")
        .accessibilityLabel(Text("grading.assessment.withKey.accessibility \(points)"))
    } else {
      Label("grading.assessment.button", systemImage: "list.number")
    }
  }
}
