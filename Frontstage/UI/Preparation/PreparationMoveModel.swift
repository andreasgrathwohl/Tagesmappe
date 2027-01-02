import Foundation
import FrontstageCore
import Observation

/// Verschieben der Vorbereitung im Vorbereiten-Bereich (FR-8.1, UI-57): offene Zielauswahl, letzter Schritt für „Rückgängig“.
/// Ziehen, Kontextmenü, Einzelheiten der Stunde und VoiceOver gehen alle durch `move(from:to:)`.
@MainActor @Observable final class PreparationMoveModel {
  /// Stunde, für die gerade ein Ziel gewählt wird (`sheet(item:)` braucht `Identifiable`).
  struct Request: Identifiable, Hashable {
    let source: LessonKey
    var id: String { source.storageText }
  }

  /// Stunden zur Auswahl.
  struct Targets {
    /// Gleiche Klasse, von der Vorwoche bis vier Wochen nach der Woche der Stunde.
    let sameClass: [Lesson]
    /// Übrige Stunden der angezeigten Woche.
    let others: [Lesson]
    /// Schon vorbereitet; dort wird getauscht.
    let prepared: Set<LessonKey>
  }

  var request: Request?
  /// Letztes Verschieben, solange der Hinweis mit „Rückgängig“ steht.
  private(set) var last: PreparationMove?

  @ObservationIgnored private let actions: LessonActions
  /// Schon zurückgenommene Schritte: Nach „Rückgängig“ im Hinweis steht derselbe Schritt noch für ⌘Z bereit.
  @ObservationIgnored private var undone: Set<UUID> = []
  /// Sichern offener Felder „Thema“, „Bereitlegen“, „Hausaufgabe“: Ungesicherter Text bliebe sonst an der alten Stunde.
  @ObservationIgnored private var openEditors: [LessonKey: @MainActor () -> Void] = [:]

  init(actions: LessonActions) {
    self.actions = actions
  }

  func editorOpened(for key: LessonKey, save: @escaping @MainActor () -> Void) { openEditors[key] = save }
  func editorClosed(for key: LessonKey) { openEditors[key] = nil }

  /// Ist an der Stunde etwas vorbereitet? Die Zeile kennt Material und Angaben; nach der Tafel fragt erst der Speicher.
  func canMove(_ row: LessonRow) -> Bool {
    if !row.materials.isEmpty || !row.info.isEmpty { return true }
    return (try? actions.store.hasPreparation(row.lesson.key)) == true
  }

  /// Verschiebt oder tauscht; liefert den Hinweis, wenn es nicht ging. Auf sich selbst gezogen geschieht nichts.
  func move(from source: LessonKey, to target: LessonKey) -> PreparationNotice? {
    for save in openEditors.values { save() }
    switch actions.movePreparation(from: source, to: target) {
    case .moved(let move):
      last = move
      return nil
    case .rejected(.sameLesson): return nil
    case .rejected(.nothingPrepared): return .nothingToMove
    case .rejected(.targetNotTakingPlace): return .moveTargetCancelled
    case nil: return .saveFailed
    }
  }

  /// Aus dem Hinweis oder mit ⌘Z; jeder Schritt nur einmal.
  func undo(_ move: PreparationMove) -> PreparationNotice? {
    guard !undone.contains(move.id) else { return nil }
    for save in openEditors.values { save() }
    if last?.id == move.id { last = nil }
    guard actions.undoPreparationMove(move) else { return .saveFailed }
    undone.insert(move.id)
    return nil
  }

  func dismissHint() { last = nil }

  func targets(for source: LessonKey, week: [Lesson]) -> Targets {
    let start = source.date.mondayOfWeek.adding(days: -7)
    let sameClass = ((try? actions.store.candidateLessons(for: source.schoolClass, from: start, maxDays: 42)) ?? [])
      .filter { $0.key != source }
    let others = week.filter { $0.key.schoolClass != source.schoolClass }
    return Targets(sameClass: sameClass, others: others, prepared: actions.preparedKeys(among: sameClass + others))
  }

  /// „8b · Englisch, Di. 17. Nov.“
  static func label(_ key: LessonKey) -> String {
    "\(key.schoolClass.normalized) · \(key.subject.display), \(PreparationFormat.shortDate(key.date))"
  }

  static func hint(for move: PreparationMove) -> String {
    let (source, target) = (label(move.source), label(move.target))
    return move.isSwap
      ? String(localized: "preparation.swapped \(source) \(target)")
      : String(localized: "preparation.moved \(source) \(target)")
  }
}

/// Ziel für ⌘Z. Der Rückgängig-Manager hält sein Ziel nicht fest; das Modell verschwindet mit dem Bereich, diese Zentrale
/// nicht (wie `WorkTimeCommandCenter`). Ist der Bereich zu, tut ⌘Z nichts.
@MainActor final class PreparationMoveUndoCenter {
  static let shared = PreparationMoveUndoCenter()
  weak var model: PreparationMoveModel?

  func undo(_ move: PreparationMove) { _ = model?.undo(move) }
}
