import Foundation
import FrontstageCore
import OSLog
import Observation

/// Logik des Blatts „Ferien übernehmen“ (FR-7.1, ADR-0023, UI-27): Bundesland, Schulart und Schuljahr wählen, Ferien
/// abrufen, Vorschau zeigen, übernehmen.
///
/// Abgerufen wird nur, wenn ein Bundesland gewählt ist und das Blatt `load()` ruft. Die Wahl liegt gerätelokal in
/// `UserDefaults` (keine Personendaten, kein Abgleich); das Ergebnis, die Zeiträume, gleicht der Datenort ab.
@MainActor @Observable final class HolidayImportModel {
  enum Phase: Equatable {
    /// Noch kein Bundesland gewählt; nichts wurde abgefragt.
    case idle
    case loading
    case loaded
    case failed(HolidayFetchError)
  }

  /// Schlüssel in `UserDefaults`.
  enum DefaultsKey {
    static let state = "holidays.stateRaw"
    static let group = "holidays.groupCode"
    static let includePublicHolidays = "holidays.includePublicHolidays"
  }

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "HolidayImport")

  private let environment: AppEnvironment
  private let source: any SchoolHolidaySource
  private let defaults: UserDefaults

  /// Laufendes und nächstes Schuljahr (1. August bis 31. Juli).
  let windows: [SchoolYearWindow]

  var state: GermanState?
  /// Gewählte Schulart; nur bei Ländern, deren Ferien Gruppen tragen. `nil` = die erste.
  var groupCode: String?
  var window: SchoolYearWindow
  var includePublicHolidays: Bool

  private(set) var phase: Phase = .idle
  /// Ungefilterte Ferien des zuletzt geladenen Lands und Schuljahrs.
  private(set) var fetched: [SchoolHoliday] = []
  /// Bundesland und Schuljahr, zu denen `fetched` gehört.
  private(set) var fetchedFor: (state: GermanState, window: SchoolYearWindow)?
  /// Schularten mit Namen; leer, solange das Land keine kennt oder der Abruf der Namen scheiterte.
  private(set) var groups: [HolidayGroup] = []
  /// Speichern beim Übernehmen gescheitert.
  var saveFailed = false
  /// Zählt die Abrufe; nur der zuletzt begonnene darf sein Ergebnis eintragen.
  private var loadGeneration = 0

  init(
    environment: AppEnvironment, source: any SchoolHolidaySource = OpenHolidaysClient(),
    defaults: UserDefaults = .standard
  ) {
    self.environment = environment
    self.source = source
    self.defaults = defaults
    let current = SchoolYearWindow.current(today: environment.today())
    windows = [current, SchoolYearWindow(startYear: current.startYear + 1)]
    window = current
    state = defaults.string(forKey: DefaultsKey.state).flatMap(GermanState.init(rawValue:))
    groupCode = defaults.string(forKey: DefaultsKey.group)
    includePublicHolidays = defaults.object(forKey: DefaultsKey.includePublicHolidays) as? Bool ?? true
  }

  // MARK: - Abgeleitet

  /// Schularten des geladenen Lands, nach Kennung sortiert.
  var groupCodes: [String] {
    guard let fetchedFor else { return [] }
    return HolidayImport.groupCodes(in: fetched, state: fetchedFor.state)
  }

  /// Die Schulart, nach der gefiltert wird: die gewählte, wenn es sie gibt, sonst die erste.
  var effectiveGroupCode: String? {
    let codes = groupCodes
    if let groupCode, codes.contains(groupCode) { return groupCode }
    return codes.first
  }

  /// Name einer Schulart; ohne geladene Namen die Kennung.
  func groupName(_ code: String) -> String {
    groups.first { $0.code == code }?.name ?? code
  }

  /// Gefilterte Ferien des geladenen Lands im Schuljahr; leer vor dem Laden.
  var schoolHolidays: [SchoolHoliday] {
    guard phase == .loaded, let fetchedFor else { return [] }
    return HolidayImport.schoolHolidays(
      fetched, state: fetchedFor.state, groupCode: effectiveGroupCode, window: fetchedFor.window)
  }

  /// Geladen, aber für Land und Schuljahr keine Ferien: Übernehmen ist gesperrt, damit ein leerer Abruf nichts
  /// entfernt (RISK-20).
  var hasNoSchoolHolidays: Bool { phase == .loaded && schoolHolidays.isEmpty }

  /// Vorschau gegen den aktuellen Bestand; `nil` vor dem Laden.
  var plan: HolidayImportPlan? {
    guard phase == .loaded, let fetchedFor else { return nil }
    let candidates = HolidayImport.candidates(
      schoolHolidays: schoolHolidays, state: fetchedFor.state, window: fetchedFor.window,
      includePublicHolidays: includePublicHolidays, publicHolidayTitle: { $0.title })
    let existing = (try? environment.store.nonTeachingPeriods()) ?? []
    return HolidayImport.plan(candidates: candidates, existing: existing, window: fetchedFor.window)
  }

  /// Übernehmen ist möglich: geladen, Ferien vorhanden, und es ändert sich etwas.
  var canApply: Bool {
    guard !hasNoSchoolHolidays, let plan else { return false }
    return !plan.isEmpty
  }

  // MARK: - Aktionen

  /// Ruft die Ferien für das gewählte Land und Schuljahr ab. Ohne Land geschieht nichts.
  ///
  /// Swift-Hinweis: Das Blatt ruft `load()` aus `.task(id:)`. Ändert sich die Wahl, bricht SwiftUI die alte Aufgabe ab;
  /// `Task.isCancelled` verhindert dann, dass ein spätes Ergebnis die neue Wahl überschreibt. „Erneut versuchen“ läuft
  /// aber in einer eigenen Aufgabe, die niemand abbricht: Deshalb gilt zusätzlich nur das Ergebnis des zuletzt
  /// begonnenen Abrufs (`loadGeneration`), sonst könnte die späte Antwort für ein anderes Land gewinnen.
  func load() async {
    loadGeneration += 1
    let generation = loadGeneration
    guard let state else {
      phase = .idle
      return
    }
    let window = self.window
    remember()
    phase = .loading
    // Swift-Hinweis: `do throws(…)` legt den Fehlertyp fest; ohne die Angabe wäre `error` im `catch` ein `any Error`.
    do throws(HolidayFetchError) {
      let holidays = try await source.schoolHolidays(state: state, window: window)
      if Task.isCancelled || generation != loadGeneration { return }
      var names = groups
      if !HolidayImport.groupCodes(in: holidays, state: state).isEmpty && names.isEmpty {
        // Namen der Schularten sind Beiwerk: Scheitert ihr Abruf, zeigt das Blatt die Kennung.
        names = (try? await source.groups()) ?? []
        if Task.isCancelled || generation != loadGeneration { return }
      }
      fetched = holidays
      fetchedFor = (state, window)
      groups = names
      phase = .loaded
    } catch {
      if Task.isCancelled || generation != loadGeneration { return }
      Self.logger.error("Ferien laden gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      fetched = []
      fetchedFor = nil
      phase = .failed(error)
    }
  }

  /// Übernimmt die Vorschau. `false`, wenn nichts zu übernehmen war oder das Speichern scheiterte.
  func apply() -> Bool {
    guard canApply, let plan else { return false }
    remember()
    do {
      try environment.store.applyHolidayImport(plan)
      return true
    } catch {
      Self.logger.error("Ferien übernehmen gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      saveFailed = true
      return false
    }
  }

  /// Merkt sich Land, Schulart und den Schalter für Feiertage auf diesem Gerät.
  private func remember() {
    defaults.set(state?.rawValue, forKey: DefaultsKey.state)
    defaults.set(groupCode, forKey: DefaultsKey.group)
    defaults.set(includePublicHolidays, forKey: DefaultsKey.includePublicHolidays)
  }
}
