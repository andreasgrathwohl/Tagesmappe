import SwiftUI

/// Schicht über allen Inhalten des Zweitbildschirms außer „Dunkel“: die Timer-Anzeige (FR-11.2).
/// Ohne Kauf bleibt sie leer (FR-13).
struct ClassScreenOverlay: View {
  /// Der Klassenbildschirm steht darunter: Die Restzeit erscheint groß (UI-50).
  let isProminent: Bool

  @Environment(Unlock.self) private var unlock

  init(isProminent: Bool) {
    self.isProminent = isProminent
  }

  var body: some View {
    if unlock.isUnlocked {
      PhaseTimerOverlay(isProminent: isProminent)
    }
  }
}
