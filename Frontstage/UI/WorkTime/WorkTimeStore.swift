import Foundation
import FrontstageCore

/// Fehler der Arbeitszeit, die die Oberfläche anzeigen kann.
enum WorkTimeError: Error, Equatable {
  /// Das Ende liegt vor dem Beginn; so ein Eintrag wird nicht gespeichert.
  case endBeforeStart
  /// Es gibt keinen Eintrag mit dieser id. Vorgesehen für die Oberfläche; `DataStore` wirft ihn derzeit
  /// nicht (Löschen eines schon gelöschten Eintrags ist kein Fehler, Speichern fügt neu ein).
  case entryMissing(UUID)
}

/// Schnittstelle der Arbeitszeit zwischen Oberfläche und Datenhaltung (FR-20, ADR-0017). Die Oberfläche
/// sieht nur Werte; so lässt sie sich mit einem Fake testen.
///
/// Swift-Hinweis: `AnyObject` beschränkt das Protokoll auf Klassen; so kann ein Modell den Store als
/// Referenz halten (`any WorkTimeStore`), ohne ihn zu kopieren.
@MainActor protocol WorkTimeStore: AnyObject {
  var revision: Int { get }
  /// Alle Einträge, nach Beginn absteigend.
  func workTimeEntries() throws -> [WorkTimeEntry]
  /// Die laufende Erfassung mit dem spätesten Beginn; `nil`, wenn keine läuft.
  func runningWorkTimeEntry() throws -> WorkTimeEntry?
  /// Beendet alle laufenden Erfassungen bei `at` (Ende = max(at, Beginn)) und startet eine neue
  /// (`origin = .timer`); ein einziges Speichern.
  @discardableResult
  func startWork(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?, at: Date) throws
    -> UUID
  /// Ende = max(at, Beginn). Ohne laufende Erfassung (das andere Gerät hat schon gestoppt): nichts, außer eine
  /// Pause ist offen – dann lässt sie sich nicht mehr fortsetzen.
  func stopWork(at: Date) throws
  /// Wie Stoppen, der Eintrag gilt aber als pausiert (FR-20.13). Ohne laufende Erfassung: nichts.
  func pauseWork(at: Date) throws
  /// Beendet nur die laufende Erfassung `id` (Ende = max(at, Beginn)); läuft sie nicht mehr: nichts.
  func stopWork(id: UUID, at: Date) throws
  /// Nach `id` einfügen oder ersetzen; Ende vor Beginn ergibt `endBeforeStart`. Ohne Ende: ein inzwischen
  /// beendeter Eintrag behält sein gespeichertes Ende, ein inzwischen gelöschter wird nicht neu angelegt.
  func saveWorkTimeEntry(_ entry: WorkTimeEntry) throws
  /// Unbekannte id: nichts.
  func removeWorkTimeEntry(id: UUID) throws
  /// „Rückgängig“ nach dem Löschen: legt `entry` mit derselben id wieder an; gibt es die id schon: nichts.
  /// Danach höchstens eine laufende Erfassung (Regel des Abgleichs, `WorkTimeReconciler`).
  func restoreWorkTimeEntry(_ entry: WorkTimeEntry) throws
  /// Ohne Datensatz `.standard`.
  func workTimeSettings() throws -> WorkTimeSettings
  /// Gleicher Inhalt wie gespeichert: nichts schreiben.
  func setWorkTimeSettings(_ settings: WorkTimeSettings) throws
  func timetable() throws -> Timetable?
  func nonTeachingPeriods() throws -> [NonTeachingPeriod]
  func scheduleChanges() throws -> [ScheduleChange]
  func schoolYears() throws -> [SchoolYear]
  /// Montage aller Leistungsnachweise, die einer Woche zugeordnet sind.
  func assessmentMondays() throws -> Set<CalendarDay>
  func timetableClasses() throws -> [SchoolClass]
  func timetableSubjects() throws -> [Subject]
}

extension WorkTimeStore {
  /// Die pausierte Erfassung, solange sie sich fortsetzen lässt (FR-20.13).
  func pausedWorkTimeEntry(now: Date) throws -> WorkTimeEntry? {
    WorkTimePause.paused(in: try workTimeEntries(), now: now)
  }

  /// Setzt die pausierte Erfassung mit einem neuen Eintrag fort. `nil`: es war nichts pausiert.
  @discardableResult
  func resumeWork(at: Date) throws -> UUID? {
    guard let paused = try pausedWorkTimeEntry(now: at) else { return nil }
    return try startWork(
      paused.activity, schoolClassText: paused.schoolClassText, subjectText: paused.subjectText,
      at: max(at, paused.end ?? at))
  }
}

extension DataStore: WorkTimeStore {}
