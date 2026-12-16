import Accessibility
import FrontstageCore
import SwiftUI

/// Legt das Modell des Sitzplan-Editors an; `planID == nil` beginnt einen neuen Sitzplan.
struct SeatingEditorScreen: View {
  let store: any SeatingStore
  let classYear: ClassYear
  let planID: UUID?

  var body: some View {
    SeatingEditorHost(store: store, classYear: classYear, planID: planID)
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung der Elternansicht.
private struct SeatingEditorHost: View {
  let store: any SeatingStore
  let classYear: ClassYear
  let planID: UUID?

  var body: some View {
    ModelHost { SeatingEditorModel(store: store, classYear: classYear, planID: planID) } content: { model in
      SeatingEditorView(model: model)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: store.revision) { model.refresh() }
    }
  }
}

/// Sitzplan-Editor (UI-24): Raster in Lehrersicht links, Bearbeitungsbereich als Inspector rechts (bei schmaler
/// Breite ein Blatt), Segment „Belegung/Aufbau“, „Erzeugen“ als Hauptknopf.
struct SeatingEditorView: View {
  @Bindable var model: SeatingEditorModel
  @State private var showsInspector = true
  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  var body: some View {
    SeatingGridView(
      layout: model.plan.layout, names: model.seatNames, showsEmptyCells: model.mode == .layout,
      selection: model.selection, flagged: model.flaggedSeats, onTap: { model.tap($0) }
    )
    .padding()
    .themedBackground()
    .navigationTitle(Text(verbatim: model.plan.name))
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker("seating.editor.mode", selection: modeBinding) {
          Text("seating.editor.mode.seating").tag(SeatingEditorModel.Mode.seating)
          Text("seating.editor.mode.layout").tag(SeatingEditorModel.Mode.layout)
        }
        .pickerStyle(.segmented)
        .fixedSize()
      }
      ToolbarItem(placement: .primaryAction) {
        Button("seating.editor.generate", systemImage: "shuffle") {
          model.generate()
          revealHints()
        }
        .help(Text("seating.editor.generate"))
        .disabled(model.students.isEmpty)
      }
      ToolbarItem {
        if model.isCurrent {
          Label("seating.editor.current", systemImage: "checkmark")
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.secondary)
        } else {
          Button("seating.editor.activate") { model.activate() }
        }
      }
      ToolbarItem {
        // Im Editor wird die Lehrersicht gedruckt (Tafel unten).
        SeatingPrintButton(jobName: printTitle) {
          SeatingPrintout.pdfData(
            title: printTitle, subtitle: SeatingPrintout.subtitle(roomName: model.plan.roomName),
            layout: model.plan.layout, names: model.seatNames, classView: false)
        }
      }
      ToolbarItem {
        Button("seating.editor.inspector", systemImage: "sidebar.right") { showsInspector.toggle() }
          .help(Text("seating.editor.inspector"))
      }
    }
    .inspector(isPresented: $showsInspector) {
      SeatingRulesView(model: model)
        .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
    }
    #if os(macOS)
      // Esc hebt die Auswahl auf (UI-24); am iPad ein zweiter Tipp auf denselben Platz.
      .onExitCommand { model.clearSelection() }
    #endif
    .onAppear {
      // Bei schmaler Breite wäre der Inspector ein Blatt über dem Raster; dann erst auf Wunsch (HIG).
      #if os(iOS)
        if horizontalSizeClass == .compact { showsInspector = false }
      #endif
    }
    .containsPersonalData()
  }

  /// Ein unerfüllbarer Auftrag ändert nichts am Raster (UI-24); damit er nicht unbemerkt bleibt, öffnet sich der
  /// Bereich mit den Hinweisen, und VoiceOver spricht den ersten Hinweis (kein Alert).
  private func revealHints() {
    let first = model.problems.first.map { model.problemText($0) }
      ?? model.errorKey.map { NSLocalizedString($0, comment: "") }
    guard let first else { return }
    showsInspector = true
    AccessibilityNotification.Announcement(first).post()
  }

  private var printTitle: String {
    SeatingPrintout.title(className: model.classYear.schoolClass.normalized, planName: model.plan.name)
  }

  private var modeBinding: Binding<SeatingEditorModel.Mode> {
    Binding(get: { model.mode }, set: { model.setMode($0) })
  }
}
