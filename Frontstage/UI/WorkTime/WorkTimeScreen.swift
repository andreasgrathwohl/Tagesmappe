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

private struct WorkTimeHost: View {
  @State private var model: WorkTimeModel
  private let store: DataStore

  init(store: DataStore, now: @escaping @MainActor () -> Date) {
    self.store = store
    _model = State(initialValue: WorkTimeModel(store: store, now: now, calendar: .current))
  }

  var body: some View {
    WorkTimeView(model: model)
      // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
      .onChange(of: store.revision) { model.reload() }
  }
}
