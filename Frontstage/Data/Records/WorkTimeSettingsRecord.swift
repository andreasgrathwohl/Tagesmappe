import Foundation
import FrontstageCore
import SwiftData

/// Einstellungen der Arbeitszeit (FR-20.4): ein Datensatz für alle Geräte. Zwei Geräte, die offline je
/// einen anlegen, ergeben nach dem Abgleich zwei; `DataStore.mergeDuplicates()` führt sie zusammen
/// (gleiche Regel wie beim Erscheinungsbild).
@Model
final class WorkTimeSettingsRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  /// Wochensoll in Minuten (Vorgabe 41 h).
  var weeklyTargetMinutes: Int = 2460
  var daysOffPerYear: Int = 40
  var countsTeaching: Bool = true
  var updatedAt: Date = Date.now
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension WorkTimeSettingsPayload {
  func makeSettings() -> WorkTimeSettings {
    WorkTimeSettings(
      weeklyTargetMinutes: weeklyTargetMinutes, daysOffPerYear: daysOffPerYear,
      countsTeaching: countsTeaching)
  }

  /// Setzt die drei Felder; `updatedAt` bleibt Sache des Aufrufers.
  mutating func apply(_ settings: WorkTimeSettings) {
    weeklyTargetMinutes = settings.weeklyTargetMinutes
    daysOffPerYear = settings.daysOffPerYear
    countsTeaching = settings.countsTeaching
  }
}

extension WorkTimeSettingsRecord {
  func makeSettings() -> WorkTimeSettings { content.makeSettings() }
  func apply(_ settings: WorkTimeSettings) { content.apply(settings) }
}
