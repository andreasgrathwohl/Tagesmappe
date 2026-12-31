import FrontstageCore
import SwiftUI

/// Menü „Arbeitszeit“ der Menüleiste (macOS) und Tastaturkürzel am iPad mit Tastatur (FR-20.8): Starten,
/// Pausieren oder Fortsetzen ⌥⌘P, Stoppen ⌥⌘., Nachtragen … ⌥⌘N, Einträge zeigen ⌥⌘E, Arbeitszeit zeigen ⌥⌘A. Wortlaut: Verb zuerst (UI-15),
/// Auslassungspunkte nur, wo noch eine Eingabe folgt (HIG Menüs).
///
/// Swift-Hinweis: `CommandMenu` legt ein eigenes Menü neben den Systemmenüs an. Sein Inhalt ist eine gewöhnliche
/// Ansicht (`WorkTimeMenuItems`); deren `body` beobachtet die Befehlszentrale zuverlässig, sodass „Stoppen“ sich
/// ein- und ausgraut, sobald eine Erfassung startet oder endet.
struct WorkTimeCommands: Commands {
  var body: some Commands {
    CommandMenu("workTime.menu.title") {
      WorkTimeMenuItems(center: .shared)
    }
  }
}

/// Einträge des Menüs „Arbeitszeit“.
private struct WorkTimeMenuItems: View {
  let center: WorkTimeCommandCenter

  #if os(macOS)
    // Swift-Hinweis: Auch Menüinhalte lesen die Umgebung; `openWindow` öffnet eine Szene nach ihrer Kennung.
    @Environment(\.openWindow) private var openWindow
  #endif

  var body: some View {
    Menu("workTime.menu.start") {
      ForEach(center.startableActivities, id: \.self) { activity in
        Button {
          center.start(activity)
        } label: {
          Label(activity.title, systemImage: activity.systemImage)
        }
        // Die laufende Tätigkeit noch einmal zu starten, wäre ein Wechsel auf sich selbst.
        .disabled(center.running?.activity == activity)
      }
    }
    // Ohne Datenspeicher (Fehler beim Öffnen) bindet `WorkTimeSurfaces` keinen Store; dann gibt es nichts zu starten.
    .disabled(center.startableActivities.isEmpty)
    if center.paused != nil {
      Button("workTime.resume") { center.resume() }
        .keyboardShortcut("p", modifiers: [.command, .option])
    } else {
      Button("workTime.pause") { center.pause() }
        .keyboardShortcut("p", modifiers: [.command, .option])
        .disabled(center.running == nil)
    }
    Button("workTime.stop") { center.stop() }
      .keyboardShortcut(".", modifiers: [.command, .option])
      .disabled(center.session == nil)
    Divider()
    Button("workTime.menu.add") { request(.addEntry) }
      .keyboardShortcut("n", modifiers: [.command, .option])
    Button("workTime.entries.show") { request(.showEntries) }
      .keyboardShortcut("e", modifiers: [.command, .option])
    Button("workTime.menu.show") { request(.showSection) }
      .keyboardShortcut("a", modifiers: [.command, .option])
  }

  /// Merkt den Wunsch vor; ohne Hauptfenster entsteht eins, sonst bliebe er bis zum nächsten Öffnen liegen.
  private func request(_ action: WorkTimeCommandCenter.PendingAction) {
    center.request(action)
    #if os(macOS)
      MacWindows.openMainWindowIfNeeded(openWindow)
    #endif
  }
}
