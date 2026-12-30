import AppIntents

/// App-Kurzbefehle der Arbeitszeit (FR-20.7): ohne Einrichtung in Kurzbefehle, Spotlight und Siri verfügbar.
///
/// Swift-Hinweis: Jeder Satz muss `\(.applicationName)` enthalten, damit Siri ihn der App zuordnet; `\(\.$activity)`
/// steht für den Parameter und funktioniert nur mit `AppEnum`- oder `AppEntity`-Typen. Die Sätze sind deutsch, weil
/// die Entwicklungssprache Deutsch ist; Siri gleicht ähnliche Formulierungen selbst an.
struct FrontstageShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartWorkTimeIntent(),
      phrases: [
        "Starte \(\.$activity) in \(.applicationName)",
        "Arbeitszeit starten in \(.applicationName)",
      ],
      shortTitle: "workTime.intent.start.title",
      systemImageName: "play.circle")
    AppShortcut(
      intent: StopWorkTimeIntent(),
      phrases: ["Arbeitszeit stoppen in \(.applicationName)"],
      shortTitle: "workTime.intent.stop.title",
      systemImageName: "stop.circle")
    AppShortcut(
      intent: PauseWorkTimeIntent(),
      phrases: ["Arbeitszeit pausieren in \(.applicationName)"],
      shortTitle: "workTime.intent.pause.title",
      systemImageName: "pause.circle")
    AppShortcut(
      intent: ResumeWorkTimeIntent(),
      phrases: ["Arbeitszeit fortsetzen in \(.applicationName)"],
      shortTitle: "workTime.intent.resume.title",
      systemImageName: "play.circle.fill")
    AppShortcut(
      intent: ToggleWorkTimeIntent(),
      phrases: ["Arbeitszeit umschalten in \(.applicationName)"],
      shortTitle: "workTime.intent.toggle.title",
      systemImageName: "playpause.circle")
    AppShortcut(
      intent: WorkTimeTodayIntent(),
      phrases: ["Arbeitszeit heute in \(.applicationName)"],
      shortTitle: "workTime.intent.today.title",
      systemImageName: "clock")
  }
}
