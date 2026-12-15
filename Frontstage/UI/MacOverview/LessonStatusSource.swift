import FrontstageCore
import Foundation
import Observation

/// Die gerade laufende Unterrichtsstunde für die Menüleiste (UI-29.4, FR-4.3): Klasse, Restzeit und die Stunde danach.
///
/// Die Menüleiste ist eine eigene Szene neben dem Fenster und kennt weder `AppEnvironment` noch das Modell einer
/// Ansicht; deshalb gibt es eine gemeinsame Quelle, die der Datenspeicher beim Start (und nach einem Wechsel des
/// Datenorts) bindet – wie `WorkTimeSurfaces`. Sie liest nie die Uhr selbst: `refresh(now:)` bekommt den Zeitpunkt.
///
/// Swift-Hinweis: `@Observable` lässt SwiftUI-Ansichten nur auf die Eigenschaften reagieren, die sie wirklich lesen –
/// meldet aber jede Zuweisung, auch mit gleichem Wert. `refresh` schreibt `current` deshalb nur bei einer echten
/// Änderung. Der Rückgabetyp von `current` ist ein benanntes Tupel (`current?.label`), kein eigener Typ.
@MainActor @Observable final class LessonStatusSource {
  static let shared = LessonStatusSource()

  /// Die laufende Stunde; `nil` in Pausen, vor der ersten, nach der letzten, an freien Tagen und ohne Speicher.
  /// `label` ist die Klasse normalisiert („9c“), `subject` das Fach in Originalschreibweise, `next` „Klasse Fach“ der
  /// nächsten stattfindenden Stunde des Tages.
  private(set) var current: (label: String, remainingMinutes: Int, next: String?, subject: String, key: LessonKey)?

  /// Setzt `current` nur, wenn sich etwas geändert hat (Tupel sind nicht `Equatable`, daher feldweise).
  private func setCurrent(
    _ new: (label: String, remainingMinutes: Int, next: String?, subject: String, key: LessonKey)?
  ) {
    switch (current, new) {
    case (nil, nil): return
    case let (old?, new?)
    where old.label == new.label && old.remainingMinutes == new.remainingMinutes && old.next == new.next
      && old.subject == new.subject && old.key == new.key:
      return
    default: current = new
    }
  }

  /// Zählt jeden Wunsch „Stunde zeigen“ hoch; Ansichten reagieren darauf (wie `WorkTimeCommandCenter.requestID`).
  private(set) var stageRequestID = 0
  /// Zwei getrennte Wünsche: Die TabView hält besuchte Bereiche am Leben, also sehen `RootView` und eine versteckte
  /// `DayView` denselben Zähler. Jeder verbraucht nur seinen eigenen Wunsch und liest oder löscht nie den anderen.
  private var pendingSection = false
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
      setCurrent(nil)
      return
    }
    let time = TimeOfDay(now, calendar: calendar)
    guard let moment = LessonMoment.current(lessons: lessons, now: time),
      let remaining = moment.moment.remainingMinutes,
      let lesson = lessons.first(where: { $0.key == moment.key })
    else {
      setCurrent(nil)
      return
    }
    setCurrent((
      label: lesson.key.schoolClass.normalized, remainingMinutes: remaining,
      next: Self.next(after: lesson, in: lessons), subject: lesson.key.subject.display,
      key: lesson.key
    ))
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
    guard let key = current?.key else { return }
    pendingSection = true
    pendingStage = key
    stageRequestID += 1
  }

  /// Nur `RootView`: gibt den offenen Bereichswunsch genau einmal her („wechsle nach Heute“).
  func takePendingSection() -> Bool {
    defer { pendingSection = false }
    return pendingSection
  }

  /// Nur `DayView`: gibt den offenen Bühnenwunsch genau einmal her. Ein Wunsch für einen anderen Tag als `today` ist
  /// veraltet (etwa über Nacht liegen geblieben) und wird verworfen, statt später eine alte Bühne zu öffnen.
  func takePendingStage(today: CalendarDay) -> LessonKey? {
    defer { pendingStage = nil }
    guard let key = pendingStage, key.date == today else { return nil }
    return key
  }
}
