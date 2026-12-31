#if os(iOS)
  import SwiftUI

  /// Bindeglied an der Wurzel (`RootView`, nur iPad): Wünsche aus dem Schnellzugriff wechseln den Bereich, ⌘K öffnet
  /// ihn mit dem Suchfeld (FR-23).
  struct QuickAccessNavigation: ViewModifier {
    @Binding var selection: AppSection

    func body(content: Content) -> some View {
      content
        // Swift-Hinweis: Ein Tastaturkürzel hängt immer an einem Bedienelement. Der Knopf steht unsichtbar hinter der
        // Leiste; ist ein Vollbild offen (Anzeige, Tafel), liegt er nicht mehr im aktiven Baum, und ⌘K tut nichts.
        // In der Regieansicht (UI-52) wechselt ⌘K den Bereich; Tafel und Anzeige sichern dabei beim Verschwinden.
        .background {
          Button("app.section.quickAccess") { QuickAccessRouter.shared.startSearch() }
            .keyboardShortcut("k", modifiers: .command)
            .opacity(0)
            .accessibilityHidden(true)
        }
        // `initial: true` wie bei den übrigen Wünschen der Wurzel: Ein offener Wunsch gilt auch beim Erscheinen.
        .onChange(of: QuickAccessRouter.shared.requestID, initial: true) { _, _ in
          if let section = QuickAccessRouter.shared.takePendingSection() { selection = section }
        }
    }
  }
#endif
