import Foundation
import FrontstageCore
import Observation

/// Was die Kachel „Jetzt“ der Übersicht trägt (UI-29.1).
enum OverviewFocus: Equatable {
  /// Die Stunde läuft; Restzeit und Fortschritt wie `LessonMoment`.
  case running(LessonRow, remainingMinutes: Int, progress: Double)
  /// Die nächste Stunde des Tages; `startsInMinutes` nur im Fenster von `LessonMoment.upcomingWindow`, sonst `nil`
  /// (die Ansicht zeigt dann die Uhrzeit).
  case upcoming(LessonRow, startsInMinutes: Int?)

  /// Die Zeile hinter dem Fokus.
  var row: LessonRow {
    switch self {
    case .running(let row, _, _), .upcoming(let row, _): row
    }
  }
}

/// Ein Balken der Kachel „Arbeitszeit · diese Woche“: Wochentag und erfasste Minuten.
struct OverviewWorkDay: Equatable {
  let weekday: Weekday
  let minutes: Int
}

/// Logik der Mac-Übersicht (UI-29.1, FR-4.1): „Jetzt“ und „Danach“ des heutigen Tages, Stunden der nächsten
/// Schultage ohne Material, Arbeitszeit der Woche und die nächsten Ferien. Plattformneutral, damit die Tests im
/// App-Testziel laufen; gezeigt wird sie nur am Mac.
///
/// Baut auf vorhandener Logik auf: Zeilen aus `DayViewModel.content(for:store:storage:)`, „Jetzt“ aus
/// `ClassScreenCalculator`/`LessonMoment`, Arbeitszeit aus `WorkTimeModel`.
@MainActor @Observable final class OverviewModel {
  /// Wie viele Schultage „Offen“ vorausschaut (UI-29.1).
  static let openLessonSchoolDays = 5
  /// Längste Suche nach Schultagen; deckt Ferien von bis zu vier Wochen. Längere Ferien zeigen in „Offen“ nur, was
  /// in diesem Fenster liegt – dort ist ohnehin nichts vorzubereiten.
  static let openLessonSearchDays = 28

  private let environment: AppEnvironment
  private let workTimeStore: any WorkTimeStore

  private(set) var today: CalendarDay
  private(set) var rows: [DayRow] = []
  private(set) var content: DayContent = .noLessons
  /// Laufende Stunde, sonst die nächste des Tages, sonst `nil` (auch an Tagen ohne Unterricht und bei Stunden ohne
  /// Glockenzeit – ohne Uhrzeit lässt sich „jetzt“ nicht bestimmen).
  private(set) var focus: OverviewFocus?
  var isLessonRunning: Bool {
    if case .running = focus { return true }
    return false
  }
  /// Die Stunde nach `focus` („Danach“); Ausfälle übersprungen.
  private(set) var nextLesson: LessonRow?
  /// Stunden der nächsten fünf Schultage ab morgen ohne Material, ohne Ausfälle, chronologisch.
  private(set) var openLessons: [LessonRow] = []
  /// Arbeitszeit der laufenden Woche: Balken Montag bis Freitag, Samstag und Sonntag nur, wenn der Stundenplan
  /// dort Unterricht hat oder Zeit erfasst ist. Die Summe zählt die ganze Woche (Montag bis Sonntag) wie Widget und
  /// Bereich Arbeitszeit; dazu das Wochensoll aus den Einstellungen.
  ///
  /// Swift-Hinweis: Ein Tupel mit Namen (`(days: …, totalMinutes: …)`) ist ein leichter Werttyp ohne eigene
  /// Deklaration; gelesen wird es wie eine Struktur (`workWeek.totalMinutes`).
  private(set) var workWeek: (days: [OverviewWorkDay], totalMinutes: Int, targetMinutes: Int) = (
    days: [], totalMinutes: 0, targetMinutes: 0)
  /// Der nächste unterrichtsfreie Zeitraum mit den Tagen bis zu seinem Beginn (0: heute frei); `nil` ohne Ferien.
  private(set) var holiday: (title: String, days: Int)?

  /// Fächer des Stundenplans, unter denen die Fachfarbe vergeben wird (UI-43).
  private(set) var subjects: [String] = []
  /// Uhrzeit des letzten Takts, für „vorbei“ in der Tagesliste.
  private(set) var now = TimeOfDay(hour: 0, minute: 0)

  init(environment: AppEnvironment, workTime: any WorkTimeStore) {
    self.environment = environment
    self.workTimeStore = workTime
    self.today = environment.today()
    reload()
  }

  /// Liest alles neu: Tag, offene Stunden, Arbeitswoche, Ferien.
  func reload() {
    today = environment.today()
    let store = environment.store
    let storage = environment.storage
    subjects = SubjectTint.subjects(in: store)

    content = DayViewModel.content(for: today, store: store, storage: storage).content
    if case .rows(let dayRows) = content { rows = dayRows } else { rows = [] }

    openLessons = Self.collectOpenLessons(after: today, store: store, storage: storage)
    // Ein Lesefehler ergibt keine Ferienkachel statt einer falschen.
    let periods = (try? store.nonTeachingPeriods()) ?? []
    holiday = NonTeachingOutlook.next(in: periods, after: today).map {
      (title: $0.period.title, days: $0.days)
    }
    // Ein Lesefehler zeigt nur Montag bis Freitag; die Summe bleibt richtig.
    let timetableWeekdays = Set(((try? store.timetable())?.entries ?? []).map(\.weekday))
    workWeek = Self.readWorkWeek(store: workTimeStore, now: environment.now, timetableWeekdays: timetableWeekdays)
    updateFocus()
  }

  /// Zeittakt (30 s wie die Tagesansicht): „Jetzt“ nachführen; nach Mitternacht alles neu lesen.
  func tick() {
    if environment.today() != today {
      reload()
    } else {
      updateFocus()
    }
  }

  /// Die Stunde von heute ist zu Ende; ohne Glockenzeit immer `false`.
  func isPast(_ lesson: Lesson) -> Bool {
    guard let time = lesson.time else { return false }
    return time.upperBound <= now
  }

  // MARK: Jetzt und Danach

  private var lessonRows: [LessonRow] {
    rows.compactMap { row in
      if case .lesson(let lesson) = row { return lesson }
      return nil
    }
  }

  private func updateFocus() {
    let rows = lessonRows
    now = TimeOfDay(environment.now(), calendar: .current)
    focus = Self.makeFocus(rows: rows, now: now)
    nextLesson = focus.flatMap { Self.lesson(after: $0.row, in: rows) }
  }

  /// Folgt `ClassScreenCalculator` (Ausfälle und Stunden ohne Uhrzeit zählen nicht) und `LessonMoment` für Restzeit
  /// und „beginnt in“. Anders als `LessonMoment.current` gibt es die nächste Stunde auch außerhalb des Fensters.
  private static func makeFocus(rows: [LessonRow], now: TimeOfDay) -> OverviewFocus? {
    let phase = ClassScreenCalculator.phase(now: now, lessons: rows.map(\.lesson))
    switch phase {
    case .inLesson(let lesson), .finalMinutes(let lesson):
      guard let row = rows.first(where: { $0.lesson.key == lesson.key }),
        case .running(let remaining, let progress)? = LessonMoment.make(for: lesson, now: now)
      else { return nil }
      return .running(row, remainingMinutes: remaining, progress: progress)
    case .upcoming(let lesson):
      guard let row = rows.first(where: { $0.lesson.key == lesson.key }) else { return nil }
      var startsIn: Int?
      if case .startsIn(let minutes)? = LessonMoment.make(for: lesson, now: now) { startsIn = minutes }
      return .upcoming(row, startsInMinutes: startsIn)
    case .noMoreLessons:
      return nil
    }
  }

  /// Die erste stattfindende Stunde hinter `row` in der Reihenfolge der Tageszeilen (nach Stunde).
  private static func lesson(after row: LessonRow, in rows: [LessonRow]) -> LessonRow? {
    guard let index = rows.firstIndex(where: { $0.lesson.key == row.lesson.key }) else { return nil }
    return rows[(index + 1)...].first { !$0.lesson.isCancelled }
  }

  // MARK: Offen

  /// Schultag = Tag mit Stundenzeilen (`DayContent.rows`); Ferien, leere Tage und Lesefehler zählen nicht.
  private static func collectOpenLessons(
    after today: CalendarDay, store: any PreparationStore, storage: any MaterialStorage
  ) -> [LessonRow] {
    var result: [LessonRow] = []
    var schoolDays = 0
    for offset in 1...openLessonSearchDays {
      guard schoolDays < openLessonSchoolDays else { break }
      let day = today.adding(days: offset)
      guard case .rows(let dayRows) = DayViewModel.content(for: day, store: store, storage: storage).content
      else { continue }
      schoolDays += 1
      for case .lesson(let row) in dayRows where !row.lesson.isCancelled && row.materials.isEmpty {
        result.append(row)
      }
    }
    return result
  }

  // MARK: Arbeitswoche

  /// Liest die Woche über ein frisches `WorkTimeModel` (Zeitraum `.week`, die Woche von heute). Frisch, weil ein
  /// gehaltenes Modell seinen Zeitraum über Mitternacht behielte.
  ///
  /// `timetableWeekdays`: Wochentage mit Unterricht im Stundenplan; Samstag oder Sonntag bekommen damit einen Balken.
  private static func readWorkWeek(
    store: any WorkTimeStore, now: @escaping @MainActor () -> Date, timetableWeekdays: Set<Weekday>
  ) -> (days: [OverviewWorkDay], totalMinutes: Int, targetMinutes: Int) {
    let model = WorkTimeModel(store: store, now: now, calendar: .current)
    let all = model.report?.days ?? []
    let days =
      all
      .filter { total in
        let weekday = total.day.weekday
        return weekday.rawValue <= Weekday.friday.rawValue || timetableWeekdays.contains(weekday)
          || total.totalMinutes > 0
      }
      .map { OverviewWorkDay(weekday: $0.day.weekday, minutes: $0.totalMinutes) }
    return (
      days: days, totalMinutes: all.map(\.totalMinutes).reduce(0, +),
      targetMinutes: model.settings.weeklyTargetMinutes)
  }
}
