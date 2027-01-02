import FrontstageCore
import Foundation
import Observation

/// Ein Tag der Vorbereiten-Woche: dieselben Zeilen wie in der Tagesansicht.
struct PreparationDay: Identifiable, Hashable {
  let date: CalendarDay
  let content: DayContent
  /// Zuordnungen dieses Tages, deren Stunde es nicht (mehr) gibt.
  let materialsWithoutLesson: [MaterialLinkItem]
  var id: CalendarDay { date }
}

/// Logik der Vorbereiten-Ansicht (FR-3, FR-7): eine Woche Montag bis Freitag, Samstag und Sonntag nur
/// bei Einträgen. Den Zeilenbau teilt sie sich mit der Tagesansicht (`DayViewModel.content`).
@MainActor @Observable final class PreparationViewModel {
  private let environment: AppEnvironment

  /// Immer ein Montag.
  private(set) var weekStart: CalendarDay
  private(set) var days: [PreparationDay] = []
  /// Leistungsnachweise der Woche aus den Jahresplänen (FR-15.6).
  private(set) var weekAssessments: [PlannedAssessment] = []
  /// Hat die Woche keine einzige Stunde (Ferien, leerer Plan): die erste Stunde danach, für „Unterricht wieder ab …“
  /// (UI-28.10); sonst `nil`.
  private(set) var nextLessonAfterWeek: Lesson?
  /// Material der angezeigten Woche ab heute, für „Woche vorladen“ (FR-3.8). Vergangene Stunden und Ausfälle fehlen.
  private(set) var weekMaterial: [MaterialReference] = []
  /// Die gerade zum Bearbeiten gewählte Stunde (Stundenangaben, Zuordnungen).
  var selection: LessonKey? {
    didSet { isAutomaticSelection = false }
  }
  /// Die Auswahl stammt aus `preselect`, nicht von der Lehrkraft.
  @ObservationIgnored private var isAutomaticSelection = false
  let actions: LessonActions
  /// Vorbereitung auf eine andere Stunde verschieben (FR-8.1).
  let moves: PreparationMoveModel

  init(environment: AppEnvironment) {
    self.environment = environment
    self.weekStart = environment.today().mondayOfWeek
    let actions = LessonActions(environment: environment)
    self.actions = actions
    self.moves = PreparationMoveModel(actions: actions)
    reload()
  }

  // MARK: Vorauswahl (UI-35)

  /// Wählt eine Stunde, wenn keine gewählt ist: in der laufenden Woche die laufende, sonst die nächste, in einer anderen
  /// Woche die erste. Eine Wahl der Lehrkraft bleibt immer stehen. `reload()` ruft das nicht auf: Ob vorausgewählt
  /// wird, entscheidet die Ansicht – bei schmaler Breite öffnete die Auswahl ungefragt das Detail, am Mac im
  /// Wochenraster (`WeekGridView`) das Bearbeiten.
  /// - Parameter updatingAutomatic: Auch eine frühere Vorauswahl nachführen (beim Erscheinen des Bereichs).
  func preselect(updatingAutomatic: Bool = false) {
    guard selection == nil || (updatingAutomatic && isAutomaticSelection) else { return }
    let lessons = days.flatMap { day -> [Lesson] in
      guard case .rows(let rows) = day.content else { return [] }
      return rows.compactMap { row in
        if case .lesson(let lesson) = row { return lesson.lesson }
        return nil
      }
    }
    let target = UpcomingLessons.weekTarget(
      lessons: lessons, today: environment.today(), now: TimeOfDay(environment.now(), calendar: .current))
    if selection != target { selection = target }
    isAutomaticSelection = target != nil
  }

  // MARK: Wochenwechsel

  func showPreviousWeek() {
    weekStart = weekStart.adding(days: -7)
    reload()
  }

  func showNextWeek() {
    weekStart = weekStart.adding(days: 7)
    reload()
  }

  func showThisWeek() {
    weekStart = environment.today().mondayOfWeek
    reload()
  }

  /// Montag der heutigen Woche – Richtung für „Diese Woche“ (UI-28.11).
  var weekStartForToday: CalendarDay { environment.today().mondayOfWeek }

  /// Vorbelegtes Datum für eine neue Vertretungsstunde (FR-9): in der laufenden Woche heute, sonst der Montag der
  /// angezeigten Woche. Sonst stünde mittwochs der Montag im Blatt und die Vertretung landete am falschen Tag.
  var substituteDefaultDay: CalendarDay {
    let today = environment.today()
    return today.mondayOfWeek == weekStart ? today : weekStart
  }

  /// Springt in die Woche, die `day` enthält (UI-28.10).
  func showWeek(containing day: CalendarDay) {
    weekStart = day.mondayOfWeek
    reload()
  }

  /// Baut die Tage der Woche neu. Samstag und Sonntag erscheinen nur, wenn sie Stunden oder
  /// Zuordnungen ohne Stunde tragen; ein bloßer Ferieneintrag am Wochenende genügt nicht.
  func reload() {
    var result: [PreparationDay] = []
    for offset in 0..<7 {
      let date = weekStart.adding(days: offset)
      let built = DayViewModel.content(
        for: date, store: environment.store, storage: environment.storage)
      if offset >= 5 {
        var hasEntries = !built.orphans.isEmpty
        if case .rows = built.content { hasEntries = true }
        if !hasEntries { continue }
      }
      result.append(
        PreparationDay(date: date, content: built.content, materialsWithoutLesson: built.orphans))
    }
    days = result
    weekAssessments = (try? environment.store.plannedAssessments(inWeekOf: weekStart)) ?? []
    nextLessonAfterWeek = nextLessonIfWeekIsEmpty(result)
    weekMaterial = environment.storage.material(for: remainingLessonKeys(in: result))
    environment.storage.refreshPreloadStates(for: weekMaterial)
  }

  private func remainingLessonKeys(in days: [PreparationDay]) -> [LessonKey] {
    let today = environment.today()
    return days.filter { $0.date >= today }.flatMap { day -> [LessonKey] in
      guard case .rows(let rows) = day.content else { return [] }
      return rows.compactMap { row in
        guard case .lesson(let lesson) = row, !lesson.lesson.isCancelled else { return nil }
        return lesson.lesson.key
      }
    }
  }

  /// „Woche vorladen“: lädt Fehlendes und vergleicht Vorhandenes mit der Ablage.
  func preloadWeek() async {
    await environment.storage.preload(weekMaterial)
  }

  /// Nur wenn kein Tag der Woche Zeilen hat; gesucht wird ab dem Sonntag der Woche. Ein Lesefehler ergibt `nil`.
  private func nextLessonIfWeekIsEmpty(_ days: [PreparationDay]) -> Lesson? {
    let hasLessons = days.contains { day in
      if case .rows = day.content { return true }
      return false
    }
    guard !hasLessons, let timetable = try? environment.store.timetable(), !timetable.entries.isEmpty,
      let periods = try? environment.store.nonTeachingPeriods(),
      let changes = try? environment.store.scheduleChanges()
    else { return nil }
    return TimetableCalculator.firstLesson(
      after: weekStart.adding(days: 6), timetable: timetable, nonTeachingPeriods: periods, changes: changes)
  }

  /// Unterrichtsstunden der nächsten `days` Tage ab heute (ohne Ausfälle) – Ziele für „Material ohne
  /// Stunde zuordnen“ (FR-7); es gibt kein automatisches Ziel.
  func upcomingLessons(days: Int) -> [Lesson] {
    let today = environment.today()
    var result: [Lesson] = []
    for offset in 0..<max(days, 0) {
      let lessons = (try? environment.store.lessons(on: today.adding(days: offset))) ?? []
      result += lessons.filter { !$0.isCancelled }
    }
    return result
  }
}
