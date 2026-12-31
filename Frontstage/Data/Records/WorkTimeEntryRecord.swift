import Foundation
import FrontstageCore
import SwiftData

/// Ein Arbeitszeit-Eintrag (FR-20.1, ADR-0017). Ohne `endedAt` läuft die Erfassung noch; sie steht
/// damit im Datenort, damit ein anderes Gerät sie stoppen kann.
///
/// Swift-Hinweis: Alle Eigenschaften haben einen Vorgabewert oder sind optional (iCloud-Regeln,
/// ADR-0002); SwiftData legt den Datensatz sonst nicht an.
@Model
final class WorkTimeEntryRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  var startedAt: Date = Date.now
  /// `nil` = läuft noch.
  var endedAt: Date?
  /// `WorkActivity.rawValue`.
  var activityRaw: String = "other"
  var schoolClassText: String?
  var subjectText: String?
  var note: String?
  /// `WorkTimeOrigin.rawValue`.
  var originRaw: String = "manual"
  var updatedAt: Date = Date.now
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension WorkTimeEntryPayload {
  /// Unbekannte Rohwerte ergeben `.other` bzw. `.manual` (etwa aus einer neueren App-Version).
  func makeEntry(id: UUID) -> WorkTimeEntry {
    WorkTimeEntry(
      id: id, start: startedAt, end: endedAt, activity: WorkActivity(raw: activityRaw),
      schoolClassText: schoolClassText, subjectText: subjectText, note: note,
      origin: WorkTimeOrigin(raw: originRaw), createdAt: createdAt)
  }

  /// Setzt den Inhalt; `id`, `createdAt` und `updatedAt` bleiben Sache des Aufrufers.
  mutating func apply(_ entry: WorkTimeEntry) {
    startedAt = entry.start
    endedAt = entry.end
    activityRaw = entry.activity.rawValue
    schoolClassText = entry.schoolClassText
    subjectText = entry.subjectText
    note = entry.note
    originRaw = entry.origin.rawValue
  }
}

extension WorkTimeEntryRecord {
  func makeEntry() -> WorkTimeEntry { content.makeEntry(id: id) }
  func apply(_ entry: WorkTimeEntry) { content.apply(entry) }
}
