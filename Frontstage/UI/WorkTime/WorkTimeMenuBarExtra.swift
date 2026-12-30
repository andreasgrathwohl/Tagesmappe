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

  /// Die gelbe Kapsel der laufenden Stunde (UI-29.4): dunkler Text auf der Füllung „jetzt“ (UI-28.1, Gelb nie als
  /// Textfarbe). Feste helle Variante, weil das gerenderte Bild nicht mit dem Erscheinungsbild der Menüleiste wechselt;
  /// Gelb mit dunklem Text steht auf heller und dunkler Menüleiste.
  private struct MenuBarLessonCapsule: View {
    let text: Text
    @Environment(\.themeStyle) private var style

    var body: some View {
      text
        .font(.system(size: 12, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(style.nowText)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(style.nowFill))
        .environment(\.colorScheme, .light)
    }
  }

  /// Beschriftung in der Menüleiste: die Uhr, bei laufender Stunde zusätzlich „9c · 23 Min.“ (UI-29.4).
  ///
  /// Swift-Hinweis: Die Menüleiste zeichnet das Label als Vorlagenbild in der Systemfarbe; Hintergründe und Farben
  /// einer `View` gehen dabei verloren. Die gelbe Kapsel wird deshalb mit `ImageRenderer` zu einem fertigen Bild
  /// gerendert und als Nicht-Vorlage (`isTemplate = false`) eingesetzt; so behält sie ihre Farben (UI-29.4).
  /// `.task` läuft, solange das Label in der Menüleiste steht; nimmt die Lehrkraft die Uhr heraus, endet es.
  private struct WorkTimeMenuBarLabel: View {
    let center: WorkTimeCommandCenter
    private let lessonStatus = LessonStatusSource.shared
    /// Zeitpunkt, zu dem die Dauer zuletzt gerechnet wurde; der Takt unten setzt ihn.
    @State private var now = Date()

    var body: some View {
      HStack(spacing: 4) {
        clock
        if let lesson = lessonStatus.current {
          capsule(Text("menuBar.lesson \(lesson.label) \(lesson.remainingMinutes)"))
            .accessibilityLabel(
              Text("menuBar.lesson.accessibility \(lesson.label) \(lesson.remainingMinutes)"))
        }
      }
      // Takt höchstens 30 s wie die Tagesansicht, bei laufender Erfassung zur nächsten vollen Minute der Dauer;
      // beim Einblenden und bei Start oder Ende einer Erfassung sofort rechnen.
      // Swift-Hinweis: `.task(id:)` bricht die laufende Aufgabe ab und startet neu, sobald sich `id` ändert.
      .task(id: clockStart) {
        while !Task.isCancelled {
          let date = Date()
          now = date
          lessonStatus.refresh(now: date)
          try? await Task.sleep(for: .seconds(Self.secondsUntilNextTick(running: clockStart, now: date)))
        }
      }
    }

    /// Gedachter Beginn der laufenden Erfassung ohne Pausen; `nil`, wenn nichts läuft.
    private var clockStart: Date? {
      center.running.map { $0.start.addingTimeInterval(-(center.session?.earlierSeconds ?? 0)) }
    }

    /// Gelbe Kapsel „9c · 23 Min.“ als farbiges Bild; fällt auf schlichten Text zurück, wenn das Rendern scheitert.
    @ViewBuilder private func capsule(_ text: Text) -> some View {
      if let image = Self.render(MenuBarLessonCapsule(text: text)) {
        Image(nsImage: image)
      } else {
        text.monospacedDigit()
      }
    }

    /// Rendert die Kapsel in Bildschirmauflösung; die Bildgröße in Punkten bleibt die der Ansicht.
    @MainActor private static func render(_ view: MenuBarLessonCapsule) -> NSImage? {
      let scale = NSScreen.main?.backingScaleFactor ?? 2
      let renderer = ImageRenderer(content: view)
      renderer.scale = scale
      guard let cgImage = renderer.cgImage else { return nil }
      let image = NSImage(
        cgImage: cgImage,
        size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale))
      image.isTemplate = false
      return image
    }

    /// Sekunden bis zum nächsten Takt: höchstens 30, bei laufender Erfassung bis zur nächsten vollen Minute der Dauer.
    static func secondsUntilNextTick(running start: Date?, now: Date) -> Double {
      guard let start else { return 30 }
      let elapsed = max(0, now.timeIntervalSince(start))
      let untilMinute = 60 - elapsed.truncatingRemainder(dividingBy: 60)
      return min(30, max(1, untilMinute))
    }

    /// Laufende Dauer minutengenau als „1:23“ (Stunden:Minuten).
    static func elapsedText(seconds: TimeInterval) -> String {
      let minutes = max(0, Int(seconds / 60))
      return Duration.seconds(minutes * 60).formatted(.time(pattern: .hourMinute))
    }

    @ViewBuilder private var clock: some View {
      if let session = center.session, let paused = center.paused {
        Label {
          Text(verbatim: Self.elapsedText(seconds: session.workedSeconds(now: now)))
            .monospacedDigit()
        } icon: {
          Image(systemName: "pause.circle")
        }
        .labelStyle(.titleAndIcon)
        .accessibilityLabel(
          Text(
            "workTime.clock.pausedLabel \(paused.activity.titleText) \(WorkTimeFormat.time(paused.end ?? paused.start))"))
      } else if let running = center.running {
        // Kein `Text(timerInterval:)`: In der Menüleiste fordert SwiftUI damit nach jedem Zeichnen sofort das nächste an,
        // die App kommt nicht mehr zum Bedienen (Mitschnitt vom 2026-12-15, `MenuBarExtraHost.requestUpdate`, 98 % der
        // Stichproben). Die Dauer steht deshalb minutengenau als fester Text, der Takt der `.task` rechnet sie neu.
        Label {
          Text(verbatim: Self.elapsedText(
              seconds: center.session?.workedSeconds(now: now) ?? running.duration(now: now)))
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
        // Wie „Arbeitszeit zeigen“: Hauptfenster nach vorn oder neu öffnen, dann Heute mit der Bühne der Stunde. Ein neues
        // Fenster erledigt den Wunsch beim Erscheinen (`RootView`, `initial: true`).
        Button("menuBar.lesson.show") {
          MacWindows.openMainWindowIfNeeded(openWindow)
          lessonStatus.requestStage()
        }
        Divider()
      }
      if let running = center.running {
        // Kopfzeile ohne Aktion: im Systemmenü ausgegraut, wie Statuszeilen anderer Menüleisten-Uhren.
        Text("workTime.clock.runningLabel \(running.activity.titleText) \(WorkTimeFormat.time(running.start))")
        Button("workTime.pause") { center.pause() }
        Button("workTime.stop") { center.stop() }
        Menu("workTime.clock.switchTo") {
          activityButtons(excluding: running.activity)
        }
      } else if let paused = center.paused {
        Text(
          "workTime.clock.pausedLabel \(paused.activity.titleText) \(WorkTimeFormat.time(paused.end ?? paused.start))")
        Button("workTime.resume") { center.resume() }
        Button("workTime.stop") { center.stop() }
        Menu("workTime.clock.switchTo") {
          activityButtons(excluding: paused.activity)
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
        MacWindows.openMainWindowIfNeeded(openWindow)
        center.request(.showSection)
      }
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
