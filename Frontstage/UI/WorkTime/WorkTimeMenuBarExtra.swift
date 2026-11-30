#if os(macOS)
  import AppKit
  import FrontstageCore
  import SwiftUI

  /// Uhr in der Menüleiste des Macs (FR-20.9, UI-19): bei laufender Erfassung Symbol mit laufender Dauer, sonst nur
  /// das Symbol; das Menü ist ein Systemmenü. Abschaltbar je Gerät („In der Menüleiste zeigen“).
  ///
  /// Swift-Hinweis: `MenuBarExtra` ist eine eigene Szene neben dem Fenster. Mit `isInserted:` blendet eine
  /// `Bool`-Bindung sie ein und aus; nimmt die Lehrkraft sie mit ⌘-Ziehen aus der Menüleiste, setzt das System die
  /// Bindung auf `false`. `.menuBarExtraStyle(.menu)` zeigt den Inhalt als gewöhnliches Menü statt als Fenster.
  ///
  /// Die Bindung kommt aus `FrontstageApp` (`@AppStorage` mit `WorkTimeDeviceSettings.menuBarEnabledKey`), wie im
  /// Muster aus Apples Dokumentation, wo die App den Schalter hält.
  struct WorkTimeMenuBarExtra: Scene {
    let isEnabled: Binding<Bool>

    var body: some Scene {
      MenuBarExtra(isInserted: isEnabled) {
        WorkTimeMenuBarContent(center: .shared)
      } label: {
        WorkTimeMenuBarLabel(center: .shared)
      }
      .menuBarExtraStyle(.menu)
    }
  }

  /// Beschriftung in der Menüleiste.
  private struct WorkTimeMenuBarLabel: View {
    let center: WorkTimeCommandCenter

    var body: some View {
      if let running = center.running {
        // Swift-Hinweis: `Text(timerInterval:countsDown:)` zählt selbst sekundengenau hoch; die Ansicht muss dafür
        // nicht neu berechnet werden. `Date.distantFuture` als Ende heißt: läuft, bis die Erfassung endet.
        Label {
          Text(timerInterval: running.start...Date.distantFuture, countsDown: false)
            .monospacedDigit()
        } icon: {
          Image(systemName: "clock")
        }
        .labelStyle(.titleAndIcon)
        // VoiceOver liest sonst nur die Zählzeit; so hört man Zustand, Tätigkeit und Beginn.
        .accessibilityLabel(
          Text("workTime.menuBar.runningAccessibility \(running.activity.titleText) \(WorkTimeFormat.time(running.start))"))
      } else {
        Image(systemName: "clock")
          .accessibilityLabel(Text("app.section.workTime"))
      }
    }
  }

  /// Inhalt des Menüs: Tätigkeit und Beginn, Stoppen, Wechseln zu, Starten, Arbeitszeit zeigen.
  private struct WorkTimeMenuBarContent: View {
    let center: WorkTimeCommandCenter
    // Swift-Hinweis: `openWindow` öffnet eine Szene nach ihrer Kennung; auch aus einem `MenuBarExtra` heraus.
    @Environment(\.openWindow) private var openWindow

    var body: some View {
      if let running = center.running {
        // Kopfzeile ohne Aktion: im Systemmenü ausgegraut, wie Statuszeilen anderer Menüleisten-Uhren.
        Text("workTime.clock.runningLabel \(running.activity.titleText) \(WorkTimeFormat.time(running.start))")
        Button("workTime.stop") { center.stop() }
        Menu("workTime.clock.switchTo") {
          activityButtons(excluding: running.activity)
        }
      } else {
        Menu("workTime.menu.start") {
          activityButtons(excluding: nil)
        }
        .disabled(center.startableActivities.isEmpty)
      }
      Divider()
      // Gleicher Wortlaut wie im Menü „Arbeitszeit“ („zeigen“, nicht „öffnen“).
      Button("workTime.menu.show") {
        // Swift-Hinweis: `NSApp` ist die laufende `NSApplication`; `activate()` (macOS 14) holt die App nach vorn,
        // sonst bliebe das Fenster hinter der gerade aktiven App.
        NSApp.activate()
        // Hauptfenster geschlossen (die App läuft für die Uhr weiter): neu öffnen. Ein `WindowGroup` öffnet bei
        // jedem Aufruf ein weiteres Fenster, deshalb nur, wenn keines sichtbar ist. Das neue Fenster erledigt den
        // Wunsch beim Erscheinen (`RootView`, `initial: true`).
        if !Self.hasVisibleMainWindow { openWindow(id: FrontstageApp.mainWindowID) }
        center.request(.showSection)
      }
    }

    /// Ein sichtbares Fenster, das Hauptfenster werden kann (das Menü der Uhr selbst kann es nicht).
    @MainActor private static var hasVisibleMainWindow: Bool {
      NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
    }

    @ViewBuilder private func activityButtons(excluding current: WorkActivity?) -> some View {
      ForEach(center.startableActivities.filter { $0 != current }, id: \.self) { activity in
        Button {
          center.start(activity)
        } label: {
          Label(activity.title, systemImage: activity.systemImage)
        }
      }
    }
  }
#endif
