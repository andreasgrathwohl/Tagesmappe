#if os(macOS)
  import SwiftUI

  /// Blättern in der Zeit für die Menüleiste: Tag (Tagesansicht) oder Woche (Vorbereiten). Die Ansicht, die gerade
  /// zeigt, veröffentlicht sie; das Menü ruft nur die Closures auf (UI-26).
  struct TimeNavigation {
    var previousTitle: LocalizedStringKey
    var todayTitle: LocalizedStringKey
    var nextTitle: LocalizedStringKey
    var previous: () -> Void
    var today: () -> Void
    var next: () -> Void
  }

  // Swift-Hinweis: `@Entry` legt einen Schlüssel für `FocusedValues` an. Fokuswerte sind immer optional: Ohne
  // Fenster, das sie veröffentlicht, ist der Wert `nil` – daran erkennt das Menü, dass ein Befehl nicht greift.
  extension FocusedValues {
    /// Auswahl des Bereichs im Hauptfenster (`RootView`).
    @Entry var appSection: Binding<AppSection>?
    /// Tag zurück/vor – nur, solange die Tagesansicht im Fenster steht.
    @Entry var dayNavigation: TimeNavigation?
    /// Woche zurück/vor – nur, solange Vorbereiten im Fenster steht.
    @Entry var weekNavigation: TimeNavigation?
  }

  /// Einträge im Menü „Darstellung“ (UI-26): zuerst der Schnellzugriff (⌘K, UI-40) und „Klassenbildschirm
  /// zeigen“ (⇧⌘K, UI-61), dann die sechs Bereiche mit ⌘1
  /// bis ⌘6 in der Reihenfolge von `AppSection.allCases` (Sitzpläne ⌘5, Einrichten ⌘6; UI-31), darunter Heute (⌘T) und
  /// Blättern (⌘←, ⌘→). Höchstens neun Bereiche passen auf die Zifferntasten. Nicht greifende Befehle sind ausgegraut, nicht versteckt (HIG Menüs).
  ///
  /// Swift-Hinweis: `CommandGroup(after: .sidebar)` hängt die Einträge an das vom System angelegte Menü
  /// „Darstellung“ an, statt ein zweites Menü zu eröffnen. `@FocusedBinding` und `@FocusedValue` lesen, was das
  /// gerade aktive Fenster mit `focusedSceneValue` veröffentlicht – bei mehreren Fenstern gilt das vordere.
  struct NavigationCommands: Commands {
    @FocusedBinding(\.appSection) private var section: AppSection?
    @FocusedValue(\.dayNavigation) private var dayNavigation: TimeNavigation?
    @FocusedValue(\.weekNavigation) private var weekNavigation: TimeNavigation?
    @FocusedValue(\.quickAccess) private var quickAccess: QuickAccessPresenter?

    /// Die Ansicht, die zum gewählten Bereich gehört; die anderen Werte gelten nicht, auch wenn ihre Ansicht
    /// noch im Speicher steht.
    private var navigation: TimeNavigation? {
      // Bei offenem Schnellzugriff gehören ⌘← und ⌘→ der Schreibmarke im Suchfeld.
      if quickAccess?.isPresented == true { return nil }
      return switch section {
      case .dayView: dayNavigation
      case .preparation: weekNavigation
      default: nil
      }
    }

    var body: some Commands {
      CommandGroup(after: .sidebar) {
        Divider()
        Button("app.section.quickAccess") { quickAccess?.toggle() }
          .keyboardShortcut("k", modifiers: .command)
          .disabled(quickAccess == nil)
        ClassScreenMenuItem(secondScreen: .shared)
        Divider()
        ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, candidate in
          // Ein `Toggle` zeigt im Menü den Haken am gewählten Bereich.
          Toggle(
            candidate.titleKey,
            isOn: Binding(
              get: { section == candidate },
              set: { if $0 { section = candidate } })
          )
          .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
          .disabled(section == nil)
        }
        Divider()
        Button(navigation?.todayTitle ?? "dayView.today") { navigation?.today() }
          .keyboardShortcut("t", modifiers: .command)
          .disabled(navigation == nil)
        Button(navigation?.previousTitle ?? "dayView.previous") { navigation?.previous() }
          .keyboardShortcut(.leftArrow, modifiers: .command)
          .disabled(navigation == nil)
        Button(navigation?.nextTitle ?? "dayView.next") { navigation?.next() }
          .keyboardShortcut(.rightArrow, modifiers: .command)
          .disabled(navigation == nil)
        Divider()
      }
    }
  }

  /// „Klassenbildschirm zeigen“ oder „ausblenden“ (FR-11.11), auch ohne offene Stunde und ohne Hauptfenster.
  ///
  /// Swift-Hinweis: eigene Ansicht statt Knopf im `Commands`-Block – ihr `body` beobachtet `SecondScreenState`
  /// zuverlässig, sodass Wortlaut und Sperre dem Bildschirm folgen (wie `WorkTimeMenuItems`).
  private struct ClassScreenMenuItem: View {
    let secondScreen: SecondScreenState

    private var title: LocalizedStringKey { secondScreen.isConnected ? "secondScreen.hide" : "quickAccess.classScreen" }

    var body: some View {
      Button(title) {
        MacExternalDisplayController.shared.setShown(!secondScreen.isConnected)
      }
      .keyboardShortcut("k", modifiers: [.command, .shift])
      .disabled(!secondScreen.isConnected && !secondScreen.isStandby)
    }
  }
#endif
