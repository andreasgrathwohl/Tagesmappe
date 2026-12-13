import FrontstageCore
import Foundation
import Observation

/// Die gerade laufende Unterrichtsstunde für die Menüleiste (UI-29.5, FR-4.3): Klasse, Restzeit und die Stunde danach.
///
/// Die Menüleiste ist eine eigene Szene neben dem Fenster und kennt weder `AppEnvironment` noch das Modell einer
/// Ansicht; deshalb gibt es eine gemeinsame Quelle, die der Datenspeicher beim Start (und nach einem Wechsel des
/// Datenorts) bindet – wie `WorkTimeSurfaces`. Sie liest nie die Uhr selbst: `refresh(now:)` bekommt den Zeitpunkt.
///
/// Swift-Hinweis: `@Observable` lässt SwiftUI-Ansichten nur auf die Eigenschaften reagieren, die sie wirklich lesen;
/// ändert `refresh` den Wert nicht, zeichnet sich nichts neu. Der Rückgabetyp von `current` ist ein benanntes Tupel
/// (`current?.label`), kein eigener Typ.
@MainActor @Observable final class LessonStatusSource {
  static let shared = LessonStatusSource()

  /// Die laufende Stunde; `nil` in Pausen, vor der ersten, nach der letzten, an freien Tagen und ohne Speicher.
  /// `label` ist die Klasse normalisiert („9c“), `subject` das Fach in Originalschreibweise, `next` „Klasse Fach“ der
  /// nächsten stattfindenden Stunde des Tages.
  private(set) var current: (label: String, remainingMinutes: Int, next: String?, subject: String, key: LessonKey)?

  /// Zählt jeden Wunsch „Stunde zeigen“ hoch; Ansichten reagieren darauf (wie `WorkTimeCommandCenter.requestID`).
  private(set) var stageRequestID = 0
  private var pendingStage: LessonKey?

  private var store: DataStore?

  init() {}

  /// Bindet den Speicher des aktuellen Datenorts; derselbe Speicher noch einmal ändert nichts. Rechnet gleich neu,
  /// damit die Menüleiste nicht bis zum nächsten Takt auf einen alten Stand schaut.
  func bind(store newStore: DataStore) {
    guard store !== newStore else { return }
    store = newStore
    refresh(now: Date())
  }

  /// Rechnet die laufende Stunde zum Zeitpunkt `now` neu.
  func refresh(now: Date, calendar: Calendar = .current) {
    guard let store,
      let lessons = try? store.lessons(on: CalendarDay(now, calendar: calendar))
    else {
      current = nil
      return
    }
    let time = TimeOfDay(now, calendar: calendar)
    guard let moment = LessonMoment.current(lessons: lessons, now: time),
      let remaining = moment.moment.remainingMinutes,
      let lesson = lessons.first(where: { $0.key == moment.key })
    else {
      current = nil
      return
    }
    current = (
      label: lesson.key.schoolClass.normalized, remainingMinutes: remaining,
      next: Self.next(after: lesson, in: lessons), subject: lesson.key.subject.display,
      key: lesson.key
    )
  }

  /// Nächste stattfindende Stunde mit Uhrzeit, die nach der laufenden beginnt („10a Deutsch“).
  private static func next(after lesson: Lesson, in lessons: [Lesson]) -> String? {
    guard let start = lesson.time?.lowerBound else { return nil }
    let following =
      lessons
      .filter { !$0.isCancelled && $0.key != lesson.key }
      .compactMap { other in other.time.map { (lesson: other, start: $0.lowerBound) } }
      .filter { $0.start > start }
      .min { $0.start < $1.start }
    guard let following else { return nil }
    return "\(following.lesson.key.schoolClass.normalized) \(following.lesson.key.subject.display)"
  }

  // MARK: „Stunde zeigen“

  /// Wunsch aus dem Menü der Menüleiste: die Bühne der laufenden Stunde zeigen. Ohne laufende Stunde tut er nichts
  /// (das Menü zeigt den Punkt dann auch nicht).
  func requestStage() {
    pendingStage = current?.key
    stageRequestID += 1
  }

  /// Ob ein Wunsch offen ist, ohne ihn herzugeben (damit `RootView` nur den Bereich wechselt).
  var hasPendingStage: Bool { pendingStage != nil }

  /// Gibt den offenen Wunsch genau einmal her; die Ansicht, die ihn erledigt, ruft das auf.
  func takePendingStage() -> LessonKey? {
    defer { pendingStage = nil }
    return pendingStage
  }
}
