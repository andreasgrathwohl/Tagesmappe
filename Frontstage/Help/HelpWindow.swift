#if os(macOS)
  import AppKit
  import FrontstageCore
  import SwiftUI

  /// Inhalt des Hilfefensters am Mac (UI-26): das Hilfecenter als eigenes Fenster, das neben der Arbeit offen bleiben
  /// kann, statt als Blatt, das das Hauptfenster sperrt. Das iPad behält das Blatt in `RootView`.
  ///
  /// Swift-Hinweis: `openWindow` und `dismissWindow` sprechen die Szene über ihre Kennung an; ein `Window` hat
  /// genau eine Instanz, ein zweites „Öffnen“ holt das vorhandene Fenster nach vorn.
  struct HelpWindowContent: View {
    let support: SupportCoordinator

    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
      HelpSheet(root: .center) { kind, _ in sendFeedback(kind) }
        .frame(minWidth: 420, minHeight: 480)
        // Die Rückmeldung beginnt erst, wenn das Fenster zu ist: Die Aufnahme des Fensters soll das Hauptfenster
        // zeigen, nicht die Hilfe (`WindowCapture` nimmt das Hauptfenster auf).
        .onDisappear { support.helpCenterDidDismiss() }
    }

    /// Wunsch aus dem Hilfecenter: Fenster schließen, die Rückmeldung öffnet sich als Blatt am Hauptfenster.
    private func sendFeedback(_ kind: FeedbackKind) {
      // Gibt es außer diesem Fenster kein Hauptfenster mehr, entsteht eins, damit das Blatt einen Ort hat.
      let others = NSApp.windows.filter { $0.isVisible && $0.canBecomeMain }.count
      if others <= 1 { openWindow(id: FrontstageApp.mainWindowID) }
      support.requestFeedbackFromHelpCenter(kind: kind)
      dismissWindow(id: FrontstageApp.helpWindowID)
    }
  }
#endif
