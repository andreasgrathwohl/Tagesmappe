import Foundation
import FrontstageCore
import OSLog

// MARK: - Vorbereitung verschieben (FR-8.1)

extension LessonActions {
  private static let moveLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "PreparationMove")

  /// Verschiebt oder tauscht die ganze Vorbereitung; `nil` = Speichern gescheitert, nichts geändert.
  func movePreparation(from source: LessonKey, to target: LessonKey) -> PreparationMoveResult? {
    do {
      let result = try store.movePreparation(from: source, to: target)
      if case .moved(let move) = result {
        reportNotes(from: source, to: target, there: move.moved, back: move.returned)
      }
      return result
    } catch {
      Self.moveLogger.error("Vorbereitung verschieben gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      return nil
    }
  }

  /// `false` = Speichern gescheitert, nichts geändert.
  func undoPreparationMove(_ move: PreparationMove) -> Bool {
    do {
      let undone = try store.undoPreparationMove(move)
      reportNotes(from: move.target, to: move.source, there: undone.toSource, back: undone.toTarget)
      return true
    } catch {
      Self.moveLogger.error("Zurücknehmen gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      return false
    }
  }

  /// Stunden, an denen schon etwas vorbereitet ist (Zielauswahl).
  func preparedKeys(among lessons: [Lesson]) -> Set<LessonKey> {
    Set(lessons.map(\.key).filter { (try? store.hasPreparation($0)) == true })
  }

  /// Meldet den Umzug der Notiz-Dateien (ADR-0011). Links haben keine.
  ///
  /// Hängt dieselbe Datei an beiden Stunden, würde der erste Umzug auf die Notizen der anderen Stunde treffen und die Striche
  /// mischen. Dann wandern die Notizen über einen Zwischenschlüssel, den keine Stunde trägt. Die Aufträge laufen in dieser
  /// Reihenfolge und überstehen einen Neustart (`PendingPenNoteMoves`).
  private func reportNotes(
    from source: LessonKey, to target: LessonKey, there: [MaterialLinkItem], back: [MaterialLinkItem]
  ) {
    let outgoing = MaterialLinkItem.files(there)
    let incoming = MaterialLinkItem.files(back)
    let shared = Set(outgoing.map(\.locationKey)).intersection(incoming.map(\.locationKey))
    let parked = LessonKey(
      date: source.date, schoolClass: source.schoolClass, subject: source.subject, ordinal: source.ordinal + 1000)
    var moves: [PenNoteMove] = []
    for file in outgoing {
      moves.append(
        PenNoteMove(reference: file, from: source, to: shared.contains(file.locationKey) ? parked : target))
    }
    for file in incoming { moves.append(PenNoteMove(reference: file, from: target, to: source)) }
    for file in outgoing where shared.contains(file.locationKey) {
      moves.append(PenNoteMove(reference: file, from: parked, to: target))
    }
    if !moves.isEmpty { penNotes.linksMoved(moves) }
  }
}
