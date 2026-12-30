import Foundation
import FrontstageCore
import Observation

/// Fehler beim Teilen der Auswertung.
enum WorkTimeExportError: Error, Equatable {
  /// Ohne Zeitraum (Schuljahr gewählt, aber keines angelegt) gibt es nichts zu teilen.
  case noPeriod
}

/// Ob ein Start von außen (Kurzbefehl, Siri, Widget, Adresse, Menü) etwas tun darf.
enum WorkTimeStartCheck: Equatable {
  case allowed
  /// Dieselbe Tätigkeit läuft schon; ein neuer Start zerlegte den Eintrag nur.
  case alreadyRunning
  /// Unterricht zählt aus dem Stundenplan; ein Eintrag zählte ihn doppelt (FR-20.3, AK-73).
  case teachingCounted
}

/// Logik des Bereichs „Arbeitszeit“ (FR-20, UI-18): Uhr, Zeitraum, Auswertung, Einträge und Einstellungen.
/// Liest alles über `WorkTimeStore`; die Rechnungen stecken im Kern (`WorkTimeReport`, `WorkTimeBalance`).
@MainActor @Observable final class WorkTimeModel {
  private let store: any WorkTimeStore
  private let now: @MainActor () -> Date
  private let calendar: Calendar

  /// Gewählte Art des Zeitraums. Ein Wechsel springt auf den Zeitraum, der heute enthält.
  ///
  /// Swift-Hinweis: Eine berechnete Eigenschaft mit `set` lässt sich wie eine gespeicherte binden
  /// (`$model.periodKind` im Segment); beobachtet wird die gespeicherte `kind` dahinter.
  var periodKind: WorkTimePeriodKind {
    get { kind }
    set {
      guard newValue != kind else { return }
      kind = newValue
      period = nil
      reload()
    }
  }

  /// Der gezeigte Zeitraum; Schuljahr ohne angelegtes Schuljahr → `nil`.
  private(set) var period: WorkTimePeriod?
  /// Auswertung des Zeitraums; `nil` ohne Zeitraum.
  private(set) var report: WorkTimeReport?
  /// Die laufende Erfassung; `nil`, wenn keine läuft.
  private(set) var running: WorkTimeEntry?
  /// Die laufende oder pausierte Erfassung mit ihren früheren Teilen (FR-20.13); `nil`, wenn beides fehlt.
  private(set) var session: WorkTimeSession?
  /// Pausen nach Kennung des Eintrags davor.
  private(set) var pauses: [UUID: WorkTimePause.Interval] = [:]
  /// Die pausierte Erfassung; `nil`, wenn eine läuft oder keine pausiert.
  var paused: WorkTimeEntry? { running == nil ? session?.current : nil }
  private(set) var settings: WorkTimeSettings = .standard
  /// Soll im Zeitraum bis heute (anteilig); künftige Tage zählen nicht.
  private(set) var periodTargetMinutes: Int = 0
  /// Jahressoll des Bilanzjahrs, in dem der gezeigte Zeitraum beginnt (Soll-Linie im Verlauf); `nil` ohne Schuljahr.
  private(set) var periodYearTarget: WorkTimeYearTarget?
  /// Jahreskonto (Ist minus anteiliges Soll im laufenden Bilanzjahr); `nil` ohne Schuljahr.
  private(set) var yearBalanceMinutes: Int?
  /// Soll einer Unterrichtswoche (Ferienausgleich); `nil` ohne Schuljahr.
  private(set) var teachingWeekTargetMinutes: Int?
  /// Hochrechnung auf das Bilanzjahr; `nil` ohne Schuljahr oder vor dem ersten Werktag.
  private(set) var projectionMinutes: Int?
  /// Alle Einträge nach Tagen (des Beginns), der jüngste Tag zuerst. Die Minuten teilen Einträge über Mitternacht
  /// wie die Auswertung auf beide Tage; ein Tag kann so eine Summe ohne eigenen Eintrag haben.
  private(set) var entriesByDay: [(day: CalendarDay, entries: [WorkTimeEntry], minutes: Int)] = []
  /// Alle Einträge, nach Beginn absteigend (für den Überschneidungs-Hinweis im Blatt).
  private(set) var entries: [WorkTimeEntry] = []
  /// Vorschläge aus dem Stundenplan.
  private(set) var classSuggestions: [SchoolClass] = []
  private(set) var subjectSuggestions: [Subject] = []
  /// Schlüssel in `Localizable.xcstrings`; `nil` ohne Fehler.
  private(set) var errorMessageKey: String?
  /// Zuletzt gelöschter Eintrag, solange der Hinweis „Eintrag gelöscht“ ihn anbietet (UI-19); `nil` ohne Hinweis.
  private(set) var lastDeleted: WorkTimeEntry?

  private var kind: WorkTimePeriodKind = .week
  private var years: [SchoolYear] = []
  private var teachingSessions: [TeachingSession] = []
  /// „Heute“ beim letzten Lesen; erkennt den Tageswechsel.
  private var loadedDay: CalendarDay?

  init(
    store: any WorkTimeStore, now: @escaping @MainActor () -> Date = { Date() },
    calendar: Calendar = .current
  ) {
    self.store = store
    self.now = now
    self.calendar = calendar
    reload()
  }

  /// Kennung des Datenorts, in dem dieses Modell schreibt (für ⌘Z über `WorkTimeCommandCenter.restore`).
  var storeID: ObjectIdentifier { ObjectIdentifier(store) }

  /// Tätigkeiten der Uhr-Karte: ohne Unterricht, solange er aus dem Stundenplan gezählt wird (AK-73).
  var startableActivities: [WorkActivity] {
    Self.startableActivities(countsTeaching: settings.countsTeaching)
  }

  /// Meistgenutzte Tätigkeiten der letzten 30 Tage für die kompakte Uhr-Karte (UI-32), wie im Widget.
  func quickActivities(limit: Int) -> [WorkActivity] {
    WorkTimeQuickActivities.top(
      entries: entries, countsTeaching: settings.countsTeaching, now: now(), calendar: calendar, limit: limit)
  }

  /// Gemeinsame Regel für Uhr-Karte, Menü und Menüleiste (AK-73).
  nonisolated static func startableActivities(countsTeaching: Bool) -> [WorkActivity] {
    countsTeaching ? WorkActivity.allCases.filter { $0 != .teaching } : WorkActivity.allCases
  }

  /// Gemeinsame Prüfung für alle Starts ohne Uhr-Karte. Eine genannte, andere Klasse ist ein echter Wechsel.
  nonisolated static func startCheck(
    _ activity: WorkActivity, schoolClassText: String?, running: WorkTimeEntry?, countsTeaching: Bool
  ) -> WorkTimeStartCheck {
    guard startableActivities(countsTeaching: countsTeaching).contains(activity) else { return .teachingCounted }
    if let running, running.activity == activity {
      let schoolClass = cleaned(schoolClassText)
      if schoolClass == nil || schoolClass == running.schoolClassText { return .alreadyRunning }
    }
    return .allowed
  }

  /// Heute in der Zeitzone des Kalenders.
  var today: CalendarDay { CalendarDay(now(), calendar: calendar) }

  /// Ob es in Richtung `steps` einen weiteren Zeitraum gibt (Schuljahr: nur vorhandene).
  func canShift(by steps: Int) -> Bool {
    period?.shifted(by: steps, schoolYears: years, endsBeforeNextYear: true) != nil
  }

  // MARK: - Lesen

  func reload() {
    let current = now()
    let today = CalendarDay(current, calendar: calendar)
    settings = (try? store.workTimeSettings()) ?? .standard
    years = (try? store.schoolYears()) ?? []
    // Swift-Hinweis: `try?` auf eine Funktion mit optionalem Ergebnis liefert ein einfaches Optional (Swift 5+).
    running = try? store.runningWorkTimeEntry()
    entries = (try? store.workTimeEntries()) ?? []
    session = (running ?? WorkTimePause.paused(in: entries, now: current)).map {
      WorkTimeSession(current: $0, entries: entries)
    }
    pauses = WorkTimePause.intervals(in: entries, now: current)
    classSuggestions = (try? store.timetableClasses()) ?? []
    subjectSuggestions = (try? store.timetableSubjects()) ?? []
    entriesByDay = Self.group(entries, now: current, calendar: calendar)
    // Schon wieder da (⌘Z oder anderes Gerät): Der Hinweis hat nichts mehr anzubieten.
    if let deleted = lastDeleted, entries.contains(where: { $0.id == deleted.id }) { lastDeleted = nil }
    // Menü und Menüleisten-Uhr bekommen ihren Stand von `WorkTimeSurfaces` (gebunden beim App-Start), nicht von hier.

    // Neuer Tag seit dem letzten Lesen: Wer den damals laufenden Zeitraum ansah, sieht jetzt den heutigen; wer
    // zurückgeblättert hat, bleibt dort.
    if let last = loadedDay, last != today, let shown = period, shown.range.contains(last),
      !shown.range.contains(today)
    {
      period = nil
    }
    loadedDay = today

    // Zeitraum: beim ersten Mal oder nach einem Wechsel der Art der, der heute enthält; ein Schuljahr, das es
    // nicht mehr gibt, fällt ebenfalls darauf zurück.
    if let existing = period, existing.kind == kind,
      existing.kind != .schoolYear
        || years.contains(where: { WorkTimeBalance.accountingYear(for: $0, followingYears: years) == existing.range })
    {
      period = existing
    } else {
      period = WorkTimePeriod.containing(today, kind: kind, schoolYears: years, endsBeforeNextYear: true)
    }

    let timetable = settings.countsTeaching ? (try? store.timetable()) : nil
    let nonTeaching = (try? store.nonTeachingPeriods()) ?? []
    let changes = (try? store.scheduleChanges()) ?? []
    let mondays = (try? store.assessmentMondays()) ?? []
    let nowPair = (day: today, time: TimeOfDay(current, calendar: calendar))

    func sessions(_ range: ClosedRange<CalendarDay>) -> [TeachingSession] {
      Self.teachingSessions(
        range, timetable: timetable, nonTeaching: nonTeaching, changes: changes, now: nowPair)
    }
    func makeReport(_ range: ClosedRange<CalendarDay>, teaching: [TeachingSession]) -> WorkTimeReport {
      WorkTimeReport.make(
        WorkTimeReportInput(
          entries: entries, teaching: teaching, range: range, now: current, calendar: calendar,
          nonTeachingPeriods: nonTeaching, assessmentMondays: mondays))
    }

    if let period {
      teachingSessions = sessions(period.range)
      report = makeReport(period.range, teaching: teachingSessions)
      let yearTarget = schoolYear(containing: period.range.lowerBound).map {
        WorkTimeBalance.yearTarget(for: $0, settings: settings, followingYears: years)
      }
      periodTargetMinutes = WorkTimeBalance.targetMinutes(
        from: period.range.lowerBound, through: min(period.range.upperBound, today), year: yearTarget,
        settings: settings)
      periodYearTarget = yearTarget
    } else {
      periodYearTarget = nil
      teachingSessions = []
      report = nil
      periodTargetMinutes = 0
    }

    // Jahreskonto, Ferienausgleich und Hochrechnung: immer das Bilanzjahr, das heute enthält.
    if let year = schoolYear(containing: today) {
      let target = WorkTimeBalance.yearTarget(for: year, settings: settings, followingYears: years)
      let range = target.firstDay...target.lastDay
      let actual: Int
      if let period, period.range == range, let report {
        actual = report.totalMinutes
      } else {
        actual = makeReport(range, teaching: sessions(range)).totalMinutes
      }
      let proportional = WorkTimeBalance.targetMinutes(
        from: target.firstDay, through: min(today, target.lastDay), year: target, settings: settings)
      yearBalanceMinutes = actual - proportional
      let teachingWeeks = TeachingWeekCalculator.weeks(of: year, nonTeachingPeriods: nonTeaching).count
      teachingWeekTargetMinutes = WorkTimeBalance.teachingWeekTargetMinutes(
        year: target, teachingWeekCount: teachingWeeks)
      projectionMinutes = WorkTimeBalance.projectionMinutes(
        actualMinutes: actual,
        elapsedWorkdays: WorkTimeBalance.workdays(from: target.firstDay, through: min(today, target.lastDay)),
        year: target)
    } else {
      yearBalanceMinutes = nil
      teachingWeekTargetMinutes = nil
      projectionMinutes = nil
    }
  }

  /// Einen Zeitraum vor (`+1`) oder zurück (`-1`); ohne weiteren Zeitraum bleibt der jetzige.
  func shift(by steps: Int) {
    guard let next = period?.shifted(by: steps, schoolYears: years, endsBeforeNextYear: true) else { return }
    period = next
    reload()
  }

  // MARK: - Uhr

  /// Liefert die id der neuen Erfassung (für den Korrekturstapel); `nil`, wenn das Speichern scheitert.
  @discardableResult
  func start(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?) -> UUID? {
    var id: UUID?
    perform {
      id = try store.startWork(
        activity, schoolClassText: Self.cleaned(schoolClassText), subjectText: Self.cleaned(subjectText),
        at: now())
    }
    if id != nil { UsageRecorder.shared.record(.workTimeStartApp) }
    return id
  }

  func stop() { stop(at: now()) }

  /// Ohne laufende Erfassung im Speicher (das andere Gerät hat schon gestoppt) tut der Store nichts.
  func stop(at end: Date) {
    perform { try store.stopWork(at: end) }
  }

  /// Pausiert die laufende Erfassung (FR-20.13); `stop()` beendet auch eine Pause endgültig.
  func pause() {
    // Das andere Gerät kann schon gestoppt haben; dann tut der Store nichts, und nichts zählt.
    let isRunning = (try? store.runningWorkTimeEntry()) != nil
    perform { try store.pauseWork(at: now()) }
    if isRunning, errorMessageKey == nil { UsageRecorder.shared.record(.workTimePause) }
  }

  /// Setzt die pausierte Erfassung fort; ist inzwischen nichts mehr pausiert, geschieht nichts.
  func resume() {
    perform { try store.resumeWork(at: now()) }
  }

  /// Beendet nur die Erfassung `id` („Ende festlegen …“); eine neuere, per Abgleich gekommene bleibt laufen.
  func stop(id: UUID, at end: Date) {
    perform { try store.stopWork(id: id, at: end) }
  }

  // MARK: - Einträge und Einstellungen

  func save(_ entry: WorkTimeEntry) {
    perform { try store.saveWorkTimeEntry(entry) }
  }

  /// Löscht sofort, ohne Rückfrage, und merkt sich den Eintrag für „Rückgängig“ (UI-19).
  func remove(id: UUID) {
    let entry = entries.first { $0.id == id }
    perform { try store.removeWorkTimeEntry(id: id) }
    if errorMessageKey == nil { lastDeleted = entry }
  }

  /// „Rückgängig“ im Hinweis: stellt den zuletzt gelöschten Eintrag wieder her; ohne Hinweis nichts.
  func undoDelete() {
    guard let entry = lastDeleted else { return }
    restore(entry)
  }

  /// Stellt `entry` mit derselben id wieder her (auch über ⌘Z, nachdem der Hinweis verschwunden ist). Läuft
  /// inzwischen eine andere Erfassung, gilt die Regel des Abgleichs (`WorkTimeReconciler`).
  func restore(_ entry: WorkTimeEntry) {
    if lastDeleted?.id == entry.id { lastDeleted = nil }
    perform { try store.restoreWorkTimeEntry(entry) }
  }

  /// Hinweis schließen (nach 6 s oder von Hand); der Eintrag bleibt gelöscht.
  func dismissUndo() { lastDeleted = nil }

  func updateSettings(_ settings: WorkTimeSettings) {
    perform { try store.setWorkTimeSettings(settings) }
  }

  func clearError() { errorMessageKey = nil }

  // MARK: - Teilen

  /// Schreibt die CSV des Zeitraums (`Arbeitszeit <Zeitraum>.csv`) in einen frischen Unterordner des temporären
  /// Ordners, damit der Dateiname erhalten bleibt.
  func exportCSV() throws -> URL {
    let job = try csvJob()
    return try Self.writeCSV(job)
  }

  /// Wie `exportCSV()`, rechnet und schreibt die Datei aber abseits des Haupt-Threads – für den Teilen-Knopf am iPad,
  /// der solange „Wird vorbereitet …“ zeigt. Gelesen wird auf dem Haupt-Thread, nur das Ergebnis wandert hinüber.
  ///
  /// Swift-Hinweis: `Task.detached` läuft nicht auf dem Akteur des Aufrufers (hier dem Hauptakteur); `.value` wartet
  /// auf das Ergebnis, ohne den Haupt-Thread zu blockieren.
  func exportCSVInBackground() async throws -> URL {
    let job = try csvJob()
    return try await Task.detached(priority: .userInitiated) { try Self.writeCSV(job) }.value
  }

  /// Alles, was die CSV braucht, als unveränderliche Werte (darf den Thread wechseln).
  struct CSVJob: Sendable {
    let entries: [WorkTimeEntry]
    let teaching: [TeachingSession]
    let range: ClosedRange<CalendarDay>
    let calendar: Calendar
    let labels: WorkTimeCSVLabels
    let fileName: String
  }

  private func csvJob() throws -> CSVJob {
    guard let period else { throw WorkTimeExportError.noPeriod }
    var titles: [WorkActivity: String] = [:]
    for activity in WorkActivity.allCases { titles[activity] = activity.titleText }
    let labels = WorkTimeCSVLabels(
      activity: titles, timer: String(localized: "workTime.csv.timer"),
      manual: String(localized: "workTime.csv.manual"), timetable: String(localized: "workTime.csv.timetable"))
    let name = String(localized: "workTime.export.fileName \(Self.fileTitle(period))")
    let safe = String(name.map { "/:\\".contains($0) ? "-" : $0 })
    return CSVJob(
      entries: entries, teaching: teachingSessions, range: period.range, calendar: calendar, labels: labels,
      fileName: safe + ".csv")
  }

  /// Rechnet die CSV und schreibt sie in einen frischen Unterordner des temporären Ordners.
  nonisolated private static func writeCSV(_ job: CSVJob) throws -> URL {
    let data = WorkTimeCSV.make(
      entries: job.entries, teaching: job.teaching, range: job.range, calendar: job.calendar, labels: job.labels)
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(job.fileName)
    try data.write(to: url, options: .atomic)
    return url
  }

  /// Zeitraum für den Dateinamen: „KW 48 2026“, „November 2026“, „Schuljahr 2026-27“.
  static func fileTitle(_ period: WorkTimePeriod) -> String {
    let first = period.range.lowerBound
    switch period.kind {
    case .week:
      let week = first.isoWeek
      return String(localized: "workTime.period.weekFile \(week.week) \(String(week.year))")
    case .month:
      return WorkTimeFormat.date(first).formatted(.dateTime.month(.wide).year())
    case .schoolYear:
      let text = String(format: "%d-%02d", first.year, (first.year + 1) % 100)
      return String(localized: "workTime.period.schoolYearTitle \(text)")
    }
  }

  // MARK: - Hilfen

  /// Führt eine Schreiboperation aus, liest danach neu und merkt sich einen Fehler als Text.
  private func perform(_ action: () throws -> Void) {
    do {
      try action()
      errorMessageKey = nil
    } catch WorkTimeError.endBeforeStart {
      errorMessageKey = "workTime.error.endBeforeStart"
    } catch {
      errorMessageKey = "workTime.error.save"
    }
    reload()
  }

  /// Schuljahr, dessen Bilanzjahr `day` enthält; wie `WorkTimePeriod.containing` zuerst das Schuljahr selbst.
  private func schoolYear(containing day: CalendarDay) -> SchoolYear? {
    Self.schoolYear(containing: day, in: years)
  }

  /// Gemeinsam mit `WorkTimeSurfaces` (Schnappschuss): Schuljahr, dessen Bilanzjahr `day` enthält.
  /// Das Bilanzjahr endet vor dem nächsten Schuljahr aus `years` – dieselbe Liste wie bei Zeitraum und Soll (F4).
  nonisolated static func schoolYear(containing day: CalendarDay, in years: [SchoolYear]) -> SchoolYear? {
    let sorted = years.sorted { $0.firstDay < $1.firstDay }
    return sorted.first { $0.contains(day) }
      ?? sorted.first { WorkTimeBalance.accountingYear(for: $0, followingYears: years).contains(day) }
  }

  /// Gemeinsam mit `WorkTimeSurfaces` (Schnappschuss): Unterrichtsstunden in `range` bis `now`; ohne Stundenplan
  /// (Unterricht wird nicht gezählt) keine.
  nonisolated static func teachingSessions(
    _ range: ClosedRange<CalendarDay>, timetable: Timetable?, nonTeaching: [NonTeachingPeriod],
    changes: [ScheduleChange], now: (day: CalendarDay, time: TimeOfDay)
  ) -> [TeachingSession] {
    guard let timetable else { return [] }
    return TeachingTimeCalculator.sessions(
      from: range.lowerBound, through: range.upperBound, now: now, timetable: timetable,
      nonTeachingPeriods: nonTeaching, changes: changes)
  }

  /// Leerer Text oder reiner Leerraum → `nil`. Auch für `WorkTimeIntentBridge`.
  nonisolated static func cleaned(_ text: String?) -> String? {
    guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }

  private static func group(_ entries: [WorkTimeEntry], now: Date, calendar: Calendar)
    -> [(day: CalendarDay, entries: [WorkTimeEntry], minutes: Int)]
  {
    let byDay = Dictionary(grouping: entries) { CalendarDay($0.start, calendar: calendar) }
    // Tagessummen aus denselben Scheiben und derselben Rundung wie `WorkTimeReport`.
    var minutes: [CalendarDay: Int] = [:]
    for entry in entries {
      for slice in WorkTimeSlicer.slices(start: entry.start, end: entry.end ?? now, calendar: calendar) {
        let rounded = Int(slice.minutes.rounded())
        if rounded > 0 { minutes[slice.day, default: 0] += rounded }
      }
    }
    return Set(byDay.keys).union(minutes.keys).sorted(by: >).map { day in
      let items = (byDay[day] ?? []).sorted { $0.start > $1.start }
      return (day: day, entries: items, minutes: minutes[day] ?? 0)
    }
  }
}
