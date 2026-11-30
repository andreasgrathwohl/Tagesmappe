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
  /// Ohne laufende Erfassung: nichts (das andere Gerät hat schon gestoppt). Ende = max(at, Beginn).
  func stopWork(at: Date) throws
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

extension DataStore: WorkTimeStore {}
