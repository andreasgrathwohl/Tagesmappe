import FrontstageCore
import SwiftUI

/// Oberfläche der nicht bedienbaren Szene des Zweitbildschirms: zeigt nur an, nimmt keine Eingabe an.
struct SecondScreenRootView: View {
  let state: SecondScreenState
  @Environment(DataStore.self) private var store: DataStore?
  @Environment(LessonSessionState.self) private var session

  var body: some View {
    ZStack {
      content
      if state.content != .dark {
        ClassScreenOverlay()
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .background { lessonReporter }
  }

  /// Meldet die laufende Stunde jede Minute, solange ein Bildschirm verbunden ist – auch bei Sitzplan und „Dunkel“, wo
  /// kein Klassenbildschirm sie meldet. So schließt ein Stundenwechsel den Sitzplan der vorigen Klasse auch dann, wenn
  /// am Tablet keine Smartboard-Leiste offen ist (FR-22.6).
  ///
  /// Swift-Hinweis: wie in `ClassroomControls` – `TimelineView(.everyMinute)` zeichnet zu jeder vollen Minute neu,
  /// `.onChange(…, initial: true)` läuft außerhalb des Zeichnens und darf daher Zustand ändern.
  private var lessonReporter: some View {
    TimelineView(.everyMinute) { context in
      Color.clear
        .onChange(of: runningKey(at: context.date), initial: true) { _, key in
          session.lessonDidChange(to: key)
        }
    }
    .accessibilityHidden(true)
  }

  private func runningKey(at date: Date) -> LessonKey? {
    store.flatMap { RunningLesson.key(in: $0, at: date) }
  }

  @ViewBuilder private var content: some View {
    switch state.content {
    case .classScreen:
      ClassScreenView()
    case .material:
      // Ohne Material nie eine leere Fläche: dann der Klassenbildschirm.
      if let material = state.material {
        PDFDisplayView(
          documentData: material.documentData, pageIndex: material.pageIndex,
          drawing: material.drawings[material.pageIndex], visibleRect: material.visibleRect)
      } else {
        ClassScreenView()
      }
    case .board:
      BoardView()
    case .seatingPlan:
      SeatingPlanScreenView(display: state.seatingDisplay)
    case .dark:
      Color.black
    }
  }
}
