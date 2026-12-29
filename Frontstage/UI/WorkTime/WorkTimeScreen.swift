import Combine
import FrontstageCore
import SwiftUI

/// Wurzel des Bereichs „Arbeitszeit“ (FR-20, UI-18): legt das Modell an; es entsteht je Datenort neu
/// (`ScopedAppContent`). Muster wie `CoursePlanScreen`.
struct WorkTimeScreen: View {
  /// Am iPhone steht die Uhr im Bereich „Heute“, hier nur die Auswertung (UI-32).
  var layout: WorkTimeView.Layout = .full

  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    WorkTimeHost(store: dataStore, now: environment.now, layout: layout)
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung von `WorkTimeScreen`.
private struct WorkTimeHost: View {
  let store: DataStore
  let now: @MainActor () -> Date
  let layout: WorkTimeView.Layout

  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    ModelHost { WorkTimeModel(store: store, now: now, calendar: .current) } content: { model in
      WorkTimeView(model: model, layout: layout)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: store.revision) { model.reload() }
        // Zurück im Vordergrund oder Tageswechsel bei offenem Fenster: „heute“ und die Woche neu rechnen.
        .onChange(of: scenePhase) { _, phase in
          if phase == .active { model.reload() }
        }
        // Swift-Hinweis: Die Meldung kommt auf einem beliebigen Thread; `receive(on:)` holt sie auf den Hauptthread.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) {
          _ in model.reload()
        }
    }
  }
}
