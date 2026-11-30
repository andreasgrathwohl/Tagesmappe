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

  #if FRONTSTAGE_APP
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      let started = activity.workActivity
      try WorkTimeIntentBridge.shared.start(started, schoolClassText: schoolClass)
      return .result(dialog: "workTime.intent.start.dialog \(started.titleText)")
    }
  #else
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
      if try WorkTimeIntentBridge.shared.stop() {
        return .result(dialog: "workTime.intent.stop.dialog")
      }
      return .result(dialog: "workTime.intent.stop.nothingRunning")
    }
  #else
    func perform() async throws -> some IntentResult {
      .result()
    }
  #endif
}

#if os(iOS)
  // Swift-Hinweis: `LiveActivityIntent` verlangt nichts Zusätzliches; die Übernahme in einer Erweiterung hält sie
  // auf iOS beschränkt, ohne die Intents selbst zu verdoppeln.
  extension StartWorkTimeIntent: LiveActivityIntent {}
  extension StopWorkTimeIntent: LiveActivityIntent {}
#endif
