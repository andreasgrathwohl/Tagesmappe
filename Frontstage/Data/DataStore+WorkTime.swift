import Foundation
import FrontstageCore
import SwiftData

/// Arbeitszeit (FR-20.1, ADR-0017): Einträge, laufende Erfassung und Einstellungen. Nach außen gehen nur
/// Werte, nie SwiftData-Objekte. Jede Schreiboperation setzt `updatedAt = .now` und speichert genau
/// einmal über `saveAndBump()`.
///
/// Swift-Hinweis: Wie in den übrigen `DataStore`-Erweiterungen wird vollständig geladen und im Speicher
/// gefiltert (kleine Mengen); das erspart `#Predicate`-Ausdrücke.
extension DataStore {
  // MARK: - Einträge

  func workTimeEntries() throws -> [WorkTimeEntry] {
    // Swift-Hinweis: Tupel bis sechs Elemente lassen sich mit `<`/`>` vergleichen (lexikografisch);
    // der dritte Schlüssel macht die Reihenfolge eindeutig.
    try workTimeEntryRecords().map { $0.makeEntry() }.sorted {
      ($0.start, $0.createdAt, $0.id.uuidString) > ($1.start, $1.createdAt, $1.id.uuidString)
    }
  }

  /// Gleiche Ordnung wie `WorkTimeReconciler`: nach dem Zusammenführen läuft genau diese weiter.
  func runningWorkTimeEntry() throws -> WorkTimeEntry? {
    try workTimeEntryRecords().filter { $0.endedAt == nil }.map { $0.makeEntry() }.max {
      ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString)
    }
  }

  @discardableResult
  func startWork(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?, at: Date) throws
    -> UUID
  {
    let now = Date.now
    for record in try workTimeEntryRecords() where record.endedAt == nil {
      record.endedAt = max(at, record.startedAt)
      record.updatedAt = now
    }
    let record = WorkTimeEntryRecord()
    record.createdAt = now
    record.startedAt = at
    record.endedAt = nil
    record.activityRaw = activity.rawValue
    record.schoolClassText = schoolClassText
    record.subjectText = subjectText
    record.originRaw = WorkTimeOrigin.timer.rawValue
    record.updatedAt = now
    modelContext.insert(record)
    try saveAndBump()
    return record.id
  }

  func stopWork(at: Date) throws {
    let running = try workTimeEntryRecords().filter { $0.endedAt == nil }
    guard !running.isEmpty else { return }
    let now = Date.now
    for record in running {
      record.endedAt = max(at, record.startedAt)
      record.updatedAt = now
    }
    try saveAndBump()
  }

  func saveWorkTimeEntry(_ entry: WorkTimeEntry) throws {
    if let end = entry.end, end < entry.start { throw WorkTimeError.endBeforeStart }
    let record: WorkTimeEntryRecord
    if let existing = try workTimeEntryRecords().first(where: { $0.id == entry.id }) {
      record = existing
    } else {
      record = WorkTimeEntryRecord()
      record.id = entry.id
      record.createdAt = entry.createdAt
      modelContext.insert(record)
    }
    record.apply(entry)
    record.updatedAt = .now
    try saveAndBump()
  }

  func removeWorkTimeEntry(id: UUID) throws {
    let matches = try workTimeEntryRecords().filter { $0.id == id }
    guard !matches.isEmpty else { return }
    for record in matches { modelContext.delete(record) }
    try saveAndBump()
  }

  // MARK: - Einstellungen

  /// Kein Datensatz → `.standard`; mehrere (vor dem Zusammenführen) → der mit dem neuesten `updatedAt`.
  func workTimeSettings() throws -> WorkTimeSettings {
    try workTimeSettingsRecords().max { $0.updatedAt < $1.updatedAt }?.makeSettings() ?? .standard
  }

  /// Schreibt in den ältesten Datensatz (legt ihn bei Bedarf an), wie `setTheme(_:)`.
  /// Gleicher Inhalt wie gespeichert → nichts schreiben.
  func setWorkTimeSettings(_ settings: WorkTimeSettings) throws {
    let records = try workTimeSettingsRecords()
    if !records.isEmpty, try workTimeSettings() == settings { return }
    let record: WorkTimeSettingsRecord
    if let oldest = records.first {
      record = oldest
    } else {
      record = WorkTimeSettingsRecord()
      modelContext.insert(record)
    }
    record.apply(settings)
    record.updatedAt = .now
    try saveAndBump()
  }

  // MARK: - Leistungsnachweise

  /// Montage aller Leistungsnachweise mit zugeordneter Woche (für die Auffälligkeit „Korrekturspitze“).
  func assessmentMondays() throws -> Set<CalendarDay> {
    let records = try modelContext.fetch(FetchDescriptor<AssessmentRecord>())
    // Swift-Hinweis: `flatMap` auf einem Optional entpackt und wendet einen Optional-liefernden Init an;
    // `compactMap` lässt die `nil`-Ergebnisse (kein oder unlesbarer Montag) weg.
    return Set(records.compactMap { record in record.mondayText.flatMap { CalendarDay(storageText: $0) } })
  }

  // MARK: - Hilfen

  private func workTimeEntryRecords() throws -> [WorkTimeEntryRecord] {
    try modelContext.fetch(FetchDescriptor<WorkTimeEntryRecord>())
  }

  /// Sortiert nach (createdAt, id): der älteste zuerst, wie ihn das Zusammenführen behält.
  private func workTimeSettingsRecords() throws -> [WorkTimeSettingsRecord] {
    try modelContext.fetch(FetchDescriptor<WorkTimeSettingsRecord>()).sorted {
      ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString)
    }
  }
}
