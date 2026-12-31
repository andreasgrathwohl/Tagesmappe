import AppIntents
import Foundation

/// Arbeitszeit starten (FR-20.7): aus Kurzbefehlen, Siri, Widget und Live-Aktivität. Läuft schon eine Erfassung,
/// endet sie beim Beginn der neuen (Wechsel).
///
/// Geschrieben wird nur im App-Prozess (ADR-0018). Die Erweiterung übersetzt diese Datei mit, damit ihre Knöpfe den
/// Intent kennen; dort ist `perform()` ein Platzhalter (Kompilierbedingung `FRONTSTAGE_APP` nur in den App-Zielen).
///
/// Swift-Hinweis: Unter iOS übernimmt der Intent zusätzlich `LiveActivityIntent` (Erweiterung unten). Dann führt das
/// System ihn im Prozess der App aus, auch wenn der Knopf im Widget oder in der Live-Aktivität sitzt, und die App
/// darf aus dem Hintergrund eine Live-Aktivität starten. Am Mac gibt es `LiveActivityIntent` nicht (Apple: iOS und
/// iPadOS 17+); dort sind die Widget-Knöpfe Links (`WorkTimeURL`), Kurzbefehle und Siri laufen ohnehin in der App.
struct StartWorkTimeIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.start.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.start.description") }

  @Parameter(title: "workTime.intent.start.activity")
  var activity: WorkActivityAppEnum

  @Parameter(title: "workTime.intent.start.schoolClass")
  var schoolClass: String?

  init() {}

  /// Für Widget-Knöpfe: eine bestimmte Tätigkeit ohne Klasse.
  init(activity: WorkActivityAppEnum) {
    self.activity = activity
  }

  // Swift-Hinweis: Die Zusammenfassung zeigt die Kurzbefehle-App als Satz mit antippbarem Parameter; der Block nennt
  // die weiteren Parameter darunter. Wörtlich deutsch wie die Sätze in `FrontstageShortcuts` (Entwicklungssprache).
  static var parameterSummary: some ParameterSummary {
    Summary("Starte \(\.$activity)") {
      \.$schoolClass
    }
  }

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      let started = activity.workActivity
      let didStart = try await WorkTimeIntentBridge.shared.start(started, schoolClassText: schoolClass)
      // Swift-Hinweis: Beide Zweige müssen denselben Ergebnistyp liefern, deshalb wählt nur der Text.
      let dialog: IntentDialog =
        didStart
        ? "workTime.intent.start.dialog \(started.shortTitleText)"
        : "workTime.intent.start.alreadyRunning \(started.shortTitleText)"
      return .result(dialog: dialog)
    }
  #else
    // Swift-Hinweis: Die Kopie in der Erweiterung schreibt nicht; damit Kurzbefehle, Siri und Spotlight sie nicht
    // als zweite, wirkungslose Aktion anbieten, ist sie dort unsichtbar. Widget-Knöpfe dürfen sie weiter auslösen.
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

/// Arbeitszeit stoppen (FR-20.7). Läuft nichts, sagt Siri das und es passiert nichts.
struct StopWorkTimeIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.stop.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.stop.description") }

  init() {}

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      if let minutes = try await WorkTimeIntentBridge.shared.stop() {
        return .result(dialog: "workTime.intent.stop.dialogDuration \(WorkTimeFormat.duration(minutes: minutes))")
      }
      return .result(dialog: "workTime.intent.stop.nothingRunning")
    }
  #else
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

/// Arbeitszeit pausieren (FR-20.13). Läuft nichts, sagt Siri das und es passiert nichts.
struct PauseWorkTimeIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.pause.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.pause.description") }

  init() {}

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      if let minutes = try await WorkTimeIntentBridge.shared.pause() {
        return .result(dialog: "workTime.intent.pause.dialog \(WorkTimeFormat.duration(minutes: minutes))")
      }
      return .result(dialog: "workTime.intent.stop.nothingRunning")
    }
  #else
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

/// Pausierte Arbeitszeit fortsetzen (FR-20.13).
struct ResumeWorkTimeIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.resume.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.resume.description") }

  init() {}

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      if let activity = try await WorkTimeIntentBridge.shared.resume() {
        return .result(dialog: "workTime.intent.resume.dialog \(activity.shortTitleText)")
      }
      return .result(dialog: "workTime.intent.resume.nothingPaused")
    }
  #else
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

/// Arbeitszeit umschalten (FR-20.12): Läuft etwas, wird gestoppt, eine Pause wird fortgesetzt, sonst startet die meistgenutzte Tätigkeit. Ohne
/// Parameter, damit ein einziger NFC-Aufkleber oder die Aktionstaste über die Kurzbefehle-App genügt.
struct ToggleWorkTimeIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.toggle.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.toggle.description") }

  init() {}

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      let dialog: IntentDialog
      switch try await WorkTimeIntentBridge.shared.toggle() {
      case .started(let activity):
        dialog = "workTime.intent.start.dialog \(activity.shortTitleText)"
      case .stopped(let minutes):
        dialog = "workTime.intent.stop.dialogDuration \(WorkTimeFormat.duration(minutes: minutes))"
      }
      return .result(dialog: dialog)
    }
  #else
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

#if os(iOS)
  /// Aktion des Steuerelements „Arbeitszeit“ (FR-20.12): `value` ist der gewünschte Zustand. Nur für das Steuerelement,
  /// in der Kurzbefehle-App steht dafür `ToggleWorkTimeIntent`.
  struct SetWorkTimeRunningIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "workTime.intent.toggle.title"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "workTime.control.running")
    var value: Bool

    init() {}

    #if FRONTSTAGE_APP
      @MainActor
      func perform() async throws -> some IntentResult {
        try await WorkTimeIntentBridge.shared.setRunning(value)
        return .result()
      }
    #else
      func perform() async throws -> some IntentResult {
        .result()
      }
    #endif
  }

  /// „Heft fertig“ (FR-20.11) für den Korrekturstapel der laufenden Erfassung: Knopf der Live-Aktivität, dazu in der
  /// Kurzbefehle-App. Ohne laufenden Stapel geschieht nichts.
  struct MarkGradedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "stack.markDone"
    static var description: IntentDescription? { IntentDescription("stack.intent.description") }

    init() {}

    #if FRONTSTAGE_APP
      @MainActor
      func perform() async throws -> some IntentResult {
        try await WorkTimeIntentBridge.shared.markGraded()
        return .result()
      }
    #else
      static var isDiscoverable: Bool { false }

      func perform() async throws -> some IntentResult {
        .result()
      }
    #endif
  }
#endif

/// Ob dieser Code im App-Ziel übersetzt wurde (`FRONTSTAGE_APP`). Ein App-Test prüft das: Fehlte die Bedingung, wären
/// die Intents still Platzhalter und schrieben nichts.
enum WorkTimeBuildFlags {
  #if FRONTSTAGE_APP
    static let isAppTarget = true
  #else
    static let isAppTarget = false
  #endif
}

#if os(iOS)
  // Swift-Hinweis: `LiveActivityIntent` verlangt nichts Zusätzliches; die Übernahme in einer Erweiterung hält sie
  // auf iOS beschränkt, ohne die Intents selbst zu verdoppeln.
  extension StartWorkTimeIntent: LiveActivityIntent {}
  extension StopWorkTimeIntent: LiveActivityIntent {}
  extension PauseWorkTimeIntent: LiveActivityIntent {}
  extension ResumeWorkTimeIntent: LiveActivityIntent {}
  extension ToggleWorkTimeIntent: LiveActivityIntent {}
#endif
