import SwiftUI

/// Fragt den Kaufstand neu ab, wenn die App aktiv wird und wenn der Zweitbildschirm getrennt wird: Der Ablauf eines Abos
/// meldet sich nicht von selbst, und während etwas gezeigt wird, sperrt er nichts (FR-13).
///
/// Swift-Hinweis: Ein `ViewModifier` fasst Modifikatoren samt eigenem Zustand zusammen; `RootView` bleibt so für den
/// Compiler klein genug.
struct UnlockRefresh: ViewModifier {
  @Environment(\.scenePhase) private var scenePhase
  #if DEBUG
    @State private var showsOffer = false
  #endif

  func body(content: Content) -> some View {
    content
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { refresh() }
      }
      .onChange(of: SecondScreenState.shared.isConnected) { _, isConnected in
        if !isConnected { refresh() }
      }
      #if DEBUG
        .background { Color.clear.sheet(isPresented: $showsOffer) { PurchaseOfferSheet() } }
        .task {
          guard DebugLaunch.purchaseOffer else { return }
          // Erst wenn das Fenster steht: Beim Start verwirft SwiftUI ein Blatt still.
          try? await Task.sleep(for: .seconds(4))
          showsOffer = true
        }
      #endif
  }

  private func refresh() {
    Task { await ClassroomServices.shared.unlock.refresh() }
  }
}
