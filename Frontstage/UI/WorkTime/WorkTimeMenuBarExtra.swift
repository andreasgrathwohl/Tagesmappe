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

  /// Beschriftung in der Menüleiste: die Uhr, bei laufender Stunde zusätzlich „9c · 23 Min.“ (UI-29.5).
  ///
  /// Swift-Hinweis: Die Menüleiste zeichnet das Label als Vorlagenbild in der Systemfarbe; Hintergründe und Farben
  /// einer `View` gehen dabei verloren. Die Kapsel ist deshalb schlichter Text, kein gelb hinterlegtes Feld.
  /// `.task` läuft, solange das Label in der Menüleiste steht; nimmt die Lehrkraft die Uhr heraus, endet es.
  private struct WorkTimeMenuBarLabel: View {
    let center: WorkTimeCommandCenter
    private let lessonStatus = LessonStatusSource.shared

    var body: some View {
      HStack(spacing: 4) {
        clock
        if let lesson = lessonStatus.current {
          Text("menuBar.lesson \(lesson.label) \(lesson.remainingMinutes)")
            .monospacedDigit()
            .accessibilityLabel(
              Text("menuBar.lesson.accessibility \(lesson.label) \(lesson.remainingMinutes)"))
        }
      }
      // Takt 30 s wie die Tagesansicht; beim Einblenden sofort rechnen.
      .task {
        while !Task.isCancelled {
          lessonStatus.refresh(now: Date())
          try? await Task.sleep(for: .seconds(30))
        }
      }
    }

    @ViewBuilder private var clock: some View {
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

  /// Inhalt des Menüs: laufende Stunde (Kopf, Danach, Stunde zeigen), Tätigkeit und Beginn, Stoppen, Wechseln zu,
  /// Starten, Arbeitszeit zeigen.
  private struct WorkTimeMenuBarContent: View {
    let center: WorkTimeCommandCenter
    // Swift-Hinweis: `openWindow` öffnet eine Szene nach ihrer Kennung; auch aus einem `MenuBarExtra` heraus.
    @Environment(\.openWindow) private var openWindow

    private let lessonStatus = LessonStatusSource.shared

    var body: some View {
      if let lesson = lessonStatus.current {
        // Kopfzeilen ohne Aktion: im Systemmenü ausgegraut, wie die Statuszeile der Uhr darunter.
        let title = "\(lesson.label) \(lesson.subject)"
        Text("menuBar.lesson.running \(title) \(lesson.remainingMinutes)")
        if let next = lesson.next { Text("menuBar.lesson.next \(next)") }
        // Wie „Arbeitszeit zeigen“: Hauptfenster nach vorn oder neu öffnen, dann Heute mit der Bühne der Stunde.
        Button("menuBar.lesson.show") {
          showMainWindow()
          lessonStatus.requestStage()
        }
        Divider()
      }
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
        showMainWindow()
        center.request(.showSection)
      }
    }

    /// Holt die App nach vorn und öffnet das Hauptfenster, falls keines sichtbar ist.
    @MainActor private func showMainWindow() {
      // Swift-Hinweis: `NSApp` ist die laufende `NSApplication`; `activate()` (macOS 14) holt die App nach vorn,
      // sonst bliebe das Fenster hinter der gerade aktiven App.
      NSApp.activate()
      // Hauptfenster geschlossen (die App läuft für die Uhr weiter): neu öffnen. Ein `WindowGroup` öffnet bei
      // jedem Aufruf ein weiteres Fenster, deshalb nur, wenn keines sichtbar ist. Das neue Fenster erledigt den
      // Wunsch beim Erscheinen (`RootView`, `initial: true`).
      if !Self.hasVisibleMainWindow { openWindow(id: FrontstageApp.mainWindowID) }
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
