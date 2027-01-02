import Foundation
import FrontstageCore

/// Schmale Sicht der Oberfläche auf die Ablage; die Signaturen sind die von `StorageService`
/// (Teilplan 03). Mit ihr lassen sich die View-Modelle gegen eine Attrappe testen.
@MainActor protocol MaterialStorage: AnyObject {
  var grants: [FolderGrant] { get }
  /// Schlüssel: `MaterialReference.locationKey`.
  var availability: [String: MaterialAvailability] { get }
  func suggestedGrantName(for folderURL: URL) -> GrantNameSuggestion
  func addGrant(folderURL: URL, name: String) async throws -> FolderGrant
  func removeGrant(id: UUID)
  func reference(forPickedFile url: URL) -> MaterialReference?
  /// Wie `reference(forPickedFile:)`, aber zuerst als OneDrive-Verweis wie aus dem Materialregal (FR-3.9).
  func assignableReference(forPickedFile url: URL) async -> MaterialReference?
  /// Lösung im Ordner des Blatts vorschlagen (FR-6.3).
  func suggestedSolution(for sheet: MaterialReference) -> MaterialReference?
  func relink(_ old: MaterialReference, toPickedFile url: URL) async -> RelinkResult
  func refreshAvailability(for references: [MaterialReference])
  func open(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome
  func openWithoutAutoSave(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome
  /// Wie bisher öffnen, ohne Anzeige der Folien-Fassung (FR-6.4, „In PowerPoint öffnen“).
  func openInPowerPoint(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome
  /// Öffnet ein Tipp diese Präsentation in der Anzeige (FR-6.4)?
  func presentationOpensInApp(_ reference: MaterialReference) -> Bool
  func offerOpenWithoutAutoSave(now: ContinuousClock.Instant) -> MaterialReference?
  func didAssign(_ references: [MaterialReference]) async
  func prepareForTeaching(
    today: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange]) async

  // Vorladen (FR-3.8)
  var preloadHorizon: PreloadHorizon { get set }
  var isPreloading: Bool { get }
  func material(for keys: [LessonKey]) -> [MaterialReference]
  func preload(_ references: [MaterialReference]) async
  func refreshPreloadStates(for references: [MaterialReference])
  func preloadSummary(for references: [MaterialReference]) -> PreloadSummary

  // Direkt aus OneDrive (FR-3.5, ADR-0022)
  /// Angemeldet: „Material hinzufügen“ bietet „Aus OneDrive“ an (UI-25).
  var isMicrosoftSignedIn: Bool { get }
  /// Graph-Zugang der OneDrive-Auswahl; `nil` ohne direkten Weg.
  var directOneDrive: (any DirectOneDriveAccessing)? { get }
  /// Neu verknüpfen auf einen in der OneDrive-Auswahl gewählten Verweis.
  func relink(_ old: MaterialReference, to new: MaterialReference) -> RelinkResult
  /// Nach dem Abmelden von Microsoft: Zwischenspeicher leeren, Zuordnungen bleiben.
  func didSignOutOfMicrosoft()
  /// Netz vorhanden? Die OneDrive-Auswahl meldet sonst „Keine Verbindung“.
  var isOnline: Bool { get }
  /// Fehlt still geprüft die Zustimmung zu `Files.ReadWrite` (Stiftnotizen neben dem Dokument)? Unklare Fehler
  /// (offline) gelten nicht als fehlend – die Auswahl soll nicht grundlos „Erlauben“ zeigen.
  func directWriteConsentMissing() async -> Bool
  /// Fragt die Zustimmung zu `Files.ReadWrite` interaktiv an; `true` bei Erfolg.
  func requestDirectWriteAccess(anchor: AuthPresentationAnchor) async -> Bool
}

extension StorageService: MaterialStorage {}
