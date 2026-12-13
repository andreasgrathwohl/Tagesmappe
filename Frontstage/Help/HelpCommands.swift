import SwiftUI

/// Menü „Hilfe“ der Menüleiste (macOS) und Tastaturkürzel auf dem iPad mit Tastatur.
///
/// Swift-Hinweis: `CommandGroup(replacing: .help)` ersetzt den vom System angelegten Hilfe-Eintrag
/// (der sonst ein nicht vorhandenes Hilfebuch sucht).
struct HelpCommands: Commands {
  let support: SupportCoordinator

  #if os(macOS)
    // Swift-Hinweis: Auch eine `Commands`-Struktur liest die Umgebung; `openWindow` öffnet das Hilfefenster.
    @Environment(\.openWindow) private var openWindow
  #endif

  var body: some Commands {
    CommandGroup(replacing: .help) {
      Button("help.menu.helpCenter") { showHelpCenter() }
        .keyboardShortcut("?", modifiers: .command)
      Button("help.menu.feedback") { support.startFeedback() }
    }
  }

  /// Am Mac ein eigenes Fenster (UI-26), am iPad das Blatt. Wie das Blatt nicht über einer offenen Rückmeldung.
  private func showHelpCenter() {
    #if os(macOS)
      guard support.feedbackSession == nil else { return }
      openWindow(id: FrontstageApp.helpWindowID)
    #else
      support.showHelpCenter()
    #endif
  }
}
