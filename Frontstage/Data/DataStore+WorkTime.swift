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
    try workTimeEntryRecords().filter { $0.content.endedAt == nil }.map { $0.makeEntry() }.max {
      ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString)
    }
  }

  @discardableResult
  func startWork(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?, at: Date) throws
    -> UUID
  {
    let now = Date.now
    for record in try workTimeEntryRecords() where record.content.endedAt == nil {
      record.content.endedAt = max(at, record.content.startedAt)
      record.updatedAt = now
    }
    let record = WorkTimeEntryRecord()
    modelContext.insert(record)
    record.content = WorkTimeEntryPayload(
      createdAt: now, startedAt: at, endedAt: nil, activityRaw: activity.rawValue, schoolClassText: schoolClassText,
      subjectText: subjectText, note: nil, originRaw: WorkTimeOrigin.timer.rawValue, updatedAt: now)
    try saveAndBump()
    return record.id
  }

  func stopWork(at: Date) throws {
    let records = try workTimeEntryRecords()
    let running = records.filter { $0.content.endedAt == nil }
    let now = Date.now
    if running.isEmpty {
      // In der Pause heißt „Stoppen“: nicht mehr fortsetzen. Zeiten ändern sich nicht (ADR-0028).
      guard let paused = WorkTimePause.paused(in: records.map { $0.makeEntry() }, now: at) else { return }
      for record in records where record.id == paused.id {
        record.content.originRaw = WorkTimeOrigin.timer.rawValue
        record.updatedAt = now
      }
    }
    for record in running {
      record.content.endedAt = max(at, record.content.startedAt)
      record.updatedAt = now
    }
    try saveAndBump()
  }

  /// Wie `stopWork(at:)`, kennzeichnet den Eintrag aber als pausiert (FR-20.13, ADR-0028).
  func pauseWork(at: Date) throws {
    let running = try workTimeEntryRecords().filter { $0.content.endedAt == nil }
    guard !running.isEmpty else { return }
    let now = Date.now
    for record in running {
      record.content.endedAt = max(at, record.content.startedAt)
      record.content.originRaw = WorkTimeOrigin.timerPaused.rawValue
      record.updatedAt = now
    }
    try saveAndBump()
  }

  /// Beendet nur die Erfassung `id` – etwa „Ende festlegen …“ für genau die vergessene. Läuft sie nicht mehr
  /// oder gibt es sie nicht (anderes Gerät hat gestoppt oder gelöscht): nichts. Eine inzwischen per Abgleich
  /// gekommene neuere Erfassung bleibt unberührt.
  func stopWork(id: UUID, at: Date) throws {
    let running = try workTimeEntryRecords().filter { $0.id == id && $0.content.endedAt == nil }
    guard !running.isEmpty else { return }
    let now = Date.now
    for record in running {
      record.content.endedAt = max(at, record.content.startedAt)
      record.updatedAt = now
    }
    try saveAndBump()
  }

  /// Sichern öffnet nie einen beendeten Eintrag und belebt keinen gelöschten laufenden: Das Blatt hält einen
  /// Schnappschuss, der Speicher den frischen Stand. Kommt `entry` ohne Ende, gilt deshalb:
  /// - der gespeicherte Eintrag ist inzwischen beendet → sein Ende bleibt (nur die übrigen Felder ändern sich);
  /// - es gibt ihn nicht mehr (anderes Gerät hat gelöscht) → nichts speichern.
  /// Die Oberfläche legt nie einen neuen Eintrag ohne Ende an, es geht also kein gültiger Weg verloren.
  func saveWorkTimeEntry(_ entry: WorkTimeEntry) throws {
    if let end = entry.end, end < entry.start { throw WorkTimeError.endBeforeStart }
    let existing = try workTimeEntryRecords().first(where: { $0.id == entry.id })
    if entry.end == nil, existing == nil { return }
    let storedEnd = entry.end == nil ? existing?.content.endedAt : nil
    if let storedEnd, storedEnd < entry.start { throw WorkTimeError.endBeforeStart }
    let record: WorkTimeEntryRecord
    if let existing {
      record = existing
    } else {
      record = WorkTimeEntryRecord()
      record.id = entry.id
      record.createdAt = entry.createdAt
      modelContext.insert(record)
    }
    record.apply(entry)
    if let storedEnd { record.content.endedAt = storedEnd }
    record.updatedAt = .now
    try saveAndBump()
  }

  func removeWorkTimeEntry(id: UUID) throws {
    let matches = try workTimeEntryRecords().filter { $0.id == id }
    guard !matches.isEmpty else { return }
    for record in matches { modelContext.delete(record) }
    try saveAndBump()
  }

  /// Rückgängig nach dem Löschen (UI-19): gleiche id, gleiche Felder, gleiches `createdAt`. Läuft inzwischen eine
  /// andere Erfassung, entscheidet dieselbe Regel wie nach dem Abgleich, welche weiterläuft – die ältere endet beim
  /// Beginn der jüngeren. Ein einziges Speichern.
  func restoreWorkTimeEntry(_ entry: WorkTimeEntry) throws {
    if let end = entry.end, end < entry.start { throw WorkTimeError.endBeforeStart }
    let records = try workTimeEntryRecords()
    guard !records.contains(where: { $0.id == entry.id }) else { return }
    let record = WorkTimeEntryRecord()
    record.id = entry.id
    record.createdAt = entry.createdAt
    modelContext.insert(record)
    record.apply(entry)
    record.updatedAt = .now
    let all = records + [record]
    applyWorkTimeEndings(Self.workTimeEndings(for: all), to: all, now: .now)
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
    let records = try modelContext.fetchReadable(FetchDescriptor<AssessmentRecord>())
    // Swift-Hinweis: `flatMap` auf einem Optional entpackt und wendet einen Optional-liefernden Init an;
    // `compactMap` lässt die `nil`-Ergebnisse (kein oder unlesbarer Montag) weg.
    return Set(records.compactMap { record in record.content.mondayText.flatMap { CalendarDay(storageText: $0) } })
  }

  // MARK: - Höchstens eine laufende Erfassung

  /// id → neues Ende für jede ältere laufende Erfassung (ADR-0017, `WorkTimeReconciler`); leer bei höchstens einer.
  /// Gemeinsam für das Zusammenführen und das Wiederherstellen.
  static func workTimeEndings(for records: [WorkTimeEntryRecord]) -> [UUID: Date] {
    WorkTimeReconciler.endings(
      for: records.filter { $0.content.endedAt == nil }.map {
        RunningEntryCandidate(id: $0.id, start: $0.content.startedAt, createdAt: $0.createdAt)
      })
  }

  /// Wendet `endings` an, ohne zu speichern. Endet eine Erfassung bei ihrem eigenen Beginn (gleicher Beginn wie die
  /// nächstjüngere), wird sie gelöscht statt als Eintrag ohne Dauer gespeichert.
  func applyWorkTimeEndings(_ endings: [UUID: Date], to records: [WorkTimeEntryRecord], now: Date) {
    guard !endings.isEmpty else { return }
    // Doppelte ids dürfte es nicht geben; falls doch, gewinnt der erste Treffer, statt abzustürzen.
    let byID = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    // Swift-Hinweis: Ein Wörterbuch liefert beim Durchlaufen Paare (Schlüssel, Wert); die Reihenfolge ist
    // beliebig, hier aber gleichgültig.
    for (id, end) in endings {
      guard let record = byID[id] else { continue }
      if end <= record.content.startedAt {
        modelContext.delete(record)
      } else {
        record.content.endedAt = end
        record.updatedAt = now
      }
    }
  }

  // MARK: - Hilfen

  private func workTimeEntryRecords() throws -> [WorkTimeEntryRecord] {
    try modelContext.fetchReadable(FetchDescriptor<WorkTimeEntryRecord>())
  }

  /// Sortiert nach (createdAt, id): der älteste zuerst, wie ihn das Zusammenführen behält.
  private func workTimeSettingsRecords() throws -> [WorkTimeSettingsRecord] {
    try modelContext.fetchReadable(FetchDescriptor<WorkTimeSettingsRecord>()).sorted {
      ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString)
    }
  }
}
