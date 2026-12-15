import FrontstageCore
import SwiftUI

/// Wurzel des Bereichs „Arbeitszeit“ (FR-20, UI-18): legt das Modell an; es entsteht je Datenort neu
/// (`ScopedAppContent`). Muster wie `CoursePlanScreen`.
struct WorkTimeScreen: View {
  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    WorkTimeHost(store: dataStore, now: environment.now)
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung von `WorkTimeScreen`.
private struct WorkTimeHost: View {
  let store: DataStore
  let now: @MainActor () -> Date

  var body: some View {
    ModelHost { WorkTimeModel(store: store, now: now, calendar: .current) } content: { model in
      WorkTimeView(model: model)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: store.revision) { model.reload() }
    }
  }
}
