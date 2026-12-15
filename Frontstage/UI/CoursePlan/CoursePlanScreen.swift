import FrontstageCore
import SwiftUI

/// Wurzel des Bereichs „Jahresplan“ (FR-15): legt das Listenmodell an; es entsteht je Datenort neu
/// (`ScopedAppContent`). Muster wie `PreparationScreen`.
struct CoursePlanScreen: View {
  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    CoursePlanHost(store: dataStore, today: environment.today())
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung von `CoursePlanScreen`.
private struct CoursePlanHost: View {
  let store: DataStore
  let today: CalendarDay

  var body: some View {
    ModelHost { CoursePlanListModel(store: store, today: today) } content: { model in
      CoursePlanView(model: model, store: store)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: store.revision) { model.reload() }
    }
  }
}
