import FrontstageCore
import Foundation
import Observation
import OSLog

/// Logik der Tagesansicht (FR-4, FR-7, FR-8, FR-9, FR-11.1): baut aus Stundenplan, Abweichungen und
/// Zuordnungen die Zeilen eines Tages. Kennt die Stundenplan-Quelle nicht (dafür `SourceStatusBar`).
///
/// Swift-Hinweis: `@Observable` macht jede gespeicherte Eigenschaft beobachtbar; SwiftUI zeichnet eine
/// Ansicht neu, die beim Lesen von `content` o. Ä. in ihrem `body` steht. `private(set)` hält das
/// Schreiben beim View-Modell.
@MainActor @Observable final class DayViewModel {
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "DayViewModel")

  private let environment: AppEnvironment

  var day: CalendarDay
  private(set) var content: DayContent = .noLessons
  /// Zuordnungen des Tages, deren Stunde es heute nicht gibt (z. B. Ferien, Plan geändert).
  private(set) var materialsWithoutLesson: [MaterialLinkItem] = []
  /// Zuordnungen, deren Öffnen gerade läuft (`StorageService.open` wartet bis 120 s auf das
  /// Herunterladen) – Ladezustand der Zeile.
  private(set) var openingLinkIDs: Set<UUID> = []
  let actions: LessonActions
  /// Auswahl der Stunde: Automatik, bis die Lehrkraft von Hand wählt (UI-3, UI-12).
  private(set) var selectionState = DaySelection()
  /// Die Stunde, die gerade läuft („Jetzt“); nur am heutigen Tag und nur während einer Stunde ohne Ausfall.
  private(set) var runningLessonKey: LessonKey?
  /// Jetzt-Moment des Tages (UI-28.1): die laufende Stunde mit Restzeit und Fortschritt, in der Pause die nächste
  /// mit „beginnt in“. Ändert sich im Takt auf die Minute; nur am heutigen Tag.
  private(set) var currentMoment: LessonMoment.Current?
  /// Erste stattfindende Stunde nach dem angezeigten Tag (UI-28.10), nur für Ferientage und Tage ohne Unterricht;
  /// sonst `nil`.
  private(set) var nextLessonAfterDay: Lesson?
  /// Kalendertag der letzten Aktivierung der Szene – erkennt einen Tageswechsel über Nacht.
  private var lastActiveDay: CalendarDay

  init(environment: AppEnvironment) {
    self.environment = environment
    self.day = environment.today()
    self.lastActiveDay = environment.today()
    self.actions = LessonActions(environment: environment)
    reload()
  }

  // MARK: Auswahl

  /// Gewählte Stunde. Das Setzen ist eine Handauswahl; sie bleibt über Minutentakt und `reload()` stehen,
  /// solange es die Stunde gibt. Für `List(selection:)`.
  var selection: LessonKey? {
    get { selectionState.selected }
    set { selectionState.select(newValue, lessons: lessons, now: nowTime) }
  }

  /// Die Zeile der gewählten Stunde.
  var selectedRow: LessonRow? {
    guard let key = selectionState.selected else { return nil }
    return lessonRows.first { $0.lesson.key == key }
  }

  /// Minutentakt: Automatik und „Jetzt“ nachführen. Ist inzwischen ein neuer Kalendertag angebrochen (App über
  /// Mitternacht im Vordergrund), wie beim Aktivwerden zurück zu heute und zur Automatik.
  func tick() {
    let today = environment.today()
    if today != lastActiveDay {
      lastActiveDay = today
      showToday()
    } else {
      updateSelection()
    }
  }

  /// Die Szene wird aktiv: Ist seit der letzten Aktivierung ein neuer Kalendertag angebrochen, zurück zu
  /// heute und zur Automatik; sonst nur der Zeittakt (beides erledigt `tick()`).
  func sceneDidBecomeActive() {
    tick()
  }

  private var lessonRows: [LessonRow] {
    guard case .rows(let rows) = content else { return [] }
    return rows.compactMap { row in
      if case .lesson(let lesson) = row { return lesson }
      return nil
    }
  }

  private var lessons: [Lesson] { lessonRows.map(\.lesson) }

  /// Uhrzeit „jetzt“, nur am heutigen Tag; an anderen Tagen `nil` (keine Automatik nach der Uhr).
  private var nowTime: TimeOfDay? {
    guard day == environment.today() else { return nil }
    return TimeOfDay(environment.now(), calendar: .current)
  }

  /// Fächer des Stundenplans, unter denen die Fachfarbe vergeben wird (UI-43).
  private(set) var subjects: [String] = []

  /// Uhrzeit „jetzt“ für den Zeitstrahl und „Danach“ der Bühne; nur am angezeigten heutigen Tag, sonst `nil`.
  var currentTime: TimeOfDay? { nowTime }

  /// Die nächste nicht ausgefallene Stunde des Tages nach `key` (für „Danach“); `nil`, wenn keine mehr folgt.
  /// „Nach“ heißt später in der Zeilenreihenfolge des Tages (Stunde, dann Kern-Reihenfolge), nicht nach der Uhr –
  /// so geht es auch ohne Glockenzeiten. Freistunden und Ausfälle werden übersprungen.
  func nextRow(after key: LessonKey) -> LessonRow? {
    let rows = lessonRows
    guard let index = rows.firstIndex(where: { $0.lesson.key == key }) else { return nil }
    return rows[(index + 1)...].first { !$0.lesson.isCancelled }
  }

  private func updateSelection() {
    let lessons = lessons
    let now = nowTime
    selectionState.update(lessons: lessons, now: now)
    runningLessonKey = now.flatMap { DaySelection.runningLesson(lessons: lessons, now: $0) }
    currentMoment = now.flatMap { LessonMoment.current(lessons: lessons, now: $0) }
  }

  // MARK: Tageswechsel

  func showPreviousDay() {
    day = day.adding(days: -1)
    selectionState.reset()
    reload()
  }

  func showNextDay() {
    day = day.adding(days: 1)
    selectionState.reset()
    reload()
  }

  func showToday() {
    show(environment.today())
  }

  /// Springt zu einem Tag, z. B. „Nächste Stunde: …“ im leeren Zustand (UI-28.10).
  func show(_ target: CalendarDay) {
    day = target
    selectionState.reset()
    reload()
  }

  /// Unterrichtsstunden der nächsten `days` Tage (ohne Ausfälle) – Auswahl für „Material ohne Stunde zuordnen“
  /// (FR-7); es gibt kein automatisches Ziel. Gezählt wird ab dem angezeigten Tag, aber nie vor heute: Vergangene
  /// Stunden sind kein Ziel, wie in Vorbereiten (`PreparationViewModel.upcomingLessons`).
  func assignableLessons(days: Int = 14) -> [Lesson] {
    let start = max(day, environment.today())
    var result: [Lesson] = []
    for offset in 0..<max(days, 0) {
      let lessons = (try? environment.store.lessons(on: start.adding(days: offset))) ?? []
      result += lessons.filter { !$0.isCancelled }
    }
    return result
  }

  // MARK: Zeilenbau

  /// Baut `content` und `materialsWithoutLesson` neu und liest die Verfügbarkeit des Materials dieses Tages.
  func reload() {
    subjects = SubjectTint.subjects(in: environment.store)
    let result = Self.content(for: day, store: environment.store, storage: environment.storage)
    content = result.content
    materialsWithoutLesson = result.orphans
    nextLessonAfterDay = Self.nextLesson(after: day, content: result.content, store: environment.store)
    updateSelection()
  }

  /// Nur wenn der Tag leer ist (Ferien, keine Stunde): einmal je Neuaufbau gerechnet, nicht bei jedem Zeichnen.
  /// Ein Lesefehler ergibt `nil` – der leere Zustand steht dann ohne Zeile „wie es weitergeht“.
  private static func nextLesson(
    after day: CalendarDay, content: DayContent, store: any PreparationStore
  ) -> Lesson? {
    switch content {
    case .nonTeachingDay, .noLessons:
      guard let timetable = try? store.timetable(), !timetable.entries.isEmpty,
        let periods = try? store.nonTeachingPeriods(), let changes = try? store.scheduleChanges()
      else { return nil }
      return TimetableCalculator.firstLesson(
        after: day, timetable: timetable, nonTeachingPeriods: periods, changes: changes)
    case .rows, .loadFailed:
      return nil
    }
  }

  /// Zeilenbau eines Tages – gemeinsam für Tagesansicht und Vorbereiten-Woche (kein doppelter Bau).
  /// Liest dabei die Verfügbarkeit des Materials (`storage.refreshAvailability`). Bei einem Datenfehler:
  /// `.loadFailed` und keine Zuordnungen ohne Stunde.
  static func content(
    for day: CalendarDay, store: any PreparationStore, storage: any MaterialStorage
  ) -> (content: DayContent, orphans: [MaterialLinkItem]) {
    do {
      let orphans = try store.orphanedLinkItems(on: day)

      if let period = try store.nonTeachingPeriods().first(where: { $0.contains(day) }) {
        storage.refreshAvailability(for: MaterialLinkItem.files(orphans))
        return (.nonTeachingDay(title: period.title), orphans)
      }

      let lessons = try store.lessons(on: day)
      guard !lessons.isEmpty else {
        storage.refreshAvailability(for: MaterialLinkItem.files(orphans))
        return (.noLessons, orphans)
      }

      let bell = try store.timetable()?.bellSchedule.periods ?? [:]
      var itemsByLesson: [String: [MaterialLinkItem]] = [:]
      var references = MaterialLinkItem.files(orphans)
      for lesson in lessons {
        let items = try store.materialLinkItems(for: lesson.key)
        itemsByLesson[lesson.key.storageText] = items
        references += MaterialLinkItem.files(items)
        // Lösungen (FR-6.3) ebenso, damit die Anzeige ihren Stand kennt.
        references += items.compactMap(\.solution)
      }
      // Erst lesen lassen, dann `availability` auswerten: Die Zeilen zeigen den frischen Stand.
      storage.refreshAvailability(for: references)

      var rows: [DayRow] = []
      let byPeriod = Dictionary(grouping: lessons, by: \.period)
      guard let first = byPeriod.keys.min(), let last = byPeriod.keys.max() else {
        return (.noLessons, orphans)
      }
      for period in first...last {
        // Gruppierung behält die Reihenfolge von `lessons(on:)` (Kern-Reihenfolge).
        guard let inPeriod = byPeriod[period] else {
          rows.append(.noLesson(period: period, time: bell[period]))
          continue
        }
        for lesson in inPeriod {
          let materials = (itemsByLesson[lesson.key.storageText] ?? []).map {
            MaterialRow(item: $0, availability: storage.availability[$0.reference.locationKey])
          }
          rows.append(
            .lesson(
              LessonRow(
                lesson: lesson, status: status(of: lesson), materials: materials,
                info: try store.lessonInfo(for: lesson.key),
                planHint: try store.lessonPlanHint(for: lesson))))
        }
      }
      return (.rows(rows), orphans)
    } catch {
      logger.error("Tag laden gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      return (.loadFailed, [])
    }
  }

  private static func status(of lesson: Lesson) -> LessonStatus {
    if lesson.isCancelled { return .cancelled(lesson.cancellationOrigin ?? .manual) }
    return lesson.isSubstituteLesson ? .substitute : .regular
  }

  // MARK: Öffnen

  /// Was ein Tipp auf die Zeile auslöst.
  func openAction(for row: MaterialRow) -> MaterialOpenAction {
    if let link = row.item.webLink {
      return environment.viewerAvailable && environment.playsVideo(row.item) ? .viewer(row.item) : .browse(link.url)
    }
    if case .unavailable? = row.availability { return .unavailable(row.item.reference) }
    if environment.viewerAvailable && row.item.reference.fileKind.opensInApp {
      return .viewer(row.item)
    }
    return .open(row.item.reference)
  }

  /// Nur für `.open`: übergibt an `StorageService.open`; die Ansicht zeigt das Ergebnis an. Während des
  /// Wartens steht die Zuordnung in `openingLinkIDs`. Ein zweiter Tipp ruft `open` erneut (03 liefert dann
  /// sofort `.waitingForDownload`) und entfernt den Ladezustand des ersten nicht.
  func open(_ row: MaterialRow, anchor: HandOffAnchor) async -> OpenOutcome {
    let inserted = openingLinkIDs.insert(row.id).inserted
    let outcome = await environment.storage.open(row.item.reference, anchor: anchor)
    if inserted { openingLinkIDs.remove(row.id) }
    return outcome
  }
}
