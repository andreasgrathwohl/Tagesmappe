import Foundation
import FrontstageCore

/// Inhalt einer Zelle des Wochenrasters (UI-29.3).
enum WeekGridCell: Equatable {
  /// Eine Stunde. `isOpen`: findet statt und hat kein Material („Material fehlt“); `isRunning`: läuft gerade.
  case lesson(LessonRow, isOpen: Bool, isRunning: Bool)
  /// Keine Stunde an diesem Tag in dieser Stunde (auch an Tagen ohne Unterricht oder mit Lesefehler).
  case free
  /// Der Tag liegt in einem unterrichtsfreien Zeitraum (Ferien, Feiertag).
  case nonTeaching(title: String)
}

/// Ein Abschnitt der Spalten von links nach rechts: Tage mit Zellen oder zusammenhängende unterrichtsfreie Tage
/// mit demselben Namen, die als eine Fläche erscheinen (UI-29.3, AK-113).
enum WeekGridSegment: Equatable {
  case days([CalendarDay])
  case nonTeaching(title: String, days: [CalendarDay])
}

/// Logik des Wochenrasters am Mac (UI-29.3, FR-3.6): die Tage der Vorbereiten-Woche als Spalten, die Stunden als
/// Zeilen. Plattformneutral, damit die Tests im App-Testziel laufen; gezeigt wird es nur am Mac (`WeekGridView`).
///
/// Ein Werttyp ohne eigenen Zustand: Die Ansicht baut ihn bei jedem Zeichnen aus `PreparationViewModel.days` neu.
/// Das kostet wenig (eine Woche) und hält Raster und Woche ohne Abgleich auf demselben Stand.
struct WeekGridModel {
  /// Montag bis Freitag; Samstag und Sonntag nur, wenn `PreparationViewModel` sie liefert (Einträge am Wochenende).
  let columns: [CalendarDay]
  /// Alle Stunden von der frühesten bis zur spätesten der Woche, lückenlos: Eine Freistunde bleibt als Zeile stehen,
  /// sonst rückte die 5. Stunde optisch unter die 3.
  let periods: [Int]
  /// Stattfindende Stunden der Woche mit Material.
  let prepared: Int
  /// Stattfindende Stunden der Woche; ausgefallene zählen nicht (Review Focus 2).
  let total: Int
  /// Normalisierte Fachnamen der Woche, für die Fachfarbe (`SubjectTint.index(for:among:)`).
  let subjects: [String]
  /// Spaltenabschnitte für die Darstellung der Ferien als zusammenhängende Fläche.
  let segments: [WeekGridSegment]

  private let today: CalendarDay
  private let runningKey: LessonKey?
  private let lessonsByDay: [CalendarDay: [LessonRow]]
  private let nonTeachingTitles: [CalendarDay: String]

  init(days: [PreparationDay], today: CalendarDay, runningKey: LessonKey?) {
    self.today = today
    self.runningKey = runningKey
    columns = days.map(\.date)

    var lessonsByDay: [CalendarDay: [LessonRow]] = [:]
    var nonTeachingTitles: [CalendarDay: String] = [:]
    for day in days {
      switch day.content {
      case .rows(let rows):
        // Swift-Hinweis: `for case .lesson(let x) in …` durchläuft nur die Elemente, die auf das Muster passen.
        var lessons: [LessonRow] = []
        for case .lesson(let lesson) in rows { lessons.append(lesson) }
        lessonsByDay[day.date] = lessons
      case .nonTeachingDay(let title):
        nonTeachingTitles[day.date] = title
      case .noLessons, .loadFailed:
        break
      }
    }
    self.lessonsByDay = lessonsByDay
    self.nonTeachingTitles = nonTeachingTitles

    let allLessons = lessonsByDay.values.flatMap { $0 }
    let numbers = allLessons.map(\.lesson.period)
    if let first = numbers.min(), let last = numbers.max() {
      periods = Array(first...last)
    } else {
      periods = []
    }
    let held = allLessons.filter { !$0.lesson.isCancelled }
    total = held.count
    prepared = held.filter { !$0.materials.isEmpty }.count
    subjects = Array(Set(allLessons.map(\.lesson.key.subject.normalized))).sorted()
    segments = Self.makeSegments(columns: columns, titles: nonTeachingTitles)
  }

  /// Ist `day` heute (Spaltenkopf im Akzent)?
  func isToday(_ day: CalendarDay) -> Bool { day == today }

  /// Name des unterrichtsfreien Zeitraums an `day`, sonst `nil`.
  func nonTeachingTitle(day: CalendarDay) -> String? { nonTeachingTitles[day] }

  /// Glockenzeit der Stunde aus der ersten Stunde der Woche mit dieser Nummer (Zeilenkopf); `nil` ohne Zeitraster
  /// oder ohne Stunde mit dieser Nummer (Freistunde in jeder Spalte).
  func time(period: Int) -> ClosedRange<TimeOfDay>? {
    for day in columns {
      if let time = lessonsByDay[day]?.first(where: { $0.lesson.period == period })?.lesson.time { return time }
    }
    return nil
  }

  /// Alle Stunden einer Zelle, die stattfindenden zuerst. Mehrere gibt es bei Ausfall und Vertretung in derselben
  /// Stunde; beide bleiben sichtbar und anklickbar (wie die Spuren im Zeitstrahl).
  func cells(day: CalendarDay, period: Int) -> [WeekGridCell] {
    if let title = nonTeachingTitles[day] { return [.nonTeaching(title: title)] }
    let inPeriod = (lessonsByDay[day] ?? []).filter { $0.lesson.period == period }
    guard !inPeriod.isEmpty else { return [.free] }
    // Zweimal `filter` statt `sorted`: Innerhalb beider Gruppen bleibt die Reihenfolge der Tageszeilen erhalten.
    let ordered = inPeriod.filter { !$0.lesson.isCancelled } + inPeriod.filter { $0.lesson.isCancelled }
    return ordered.map { row -> WeekGridCell in
      .lesson(
        row, isOpen: !row.lesson.isCancelled && row.materials.isEmpty,
        isRunning: row.lesson.key == runningKey)
    }
  }

  /// Die Zelle mit ihrer ersten Stunde (die stattfindende vor der ausgefallenen).
  func cell(day: CalendarDay, period: Int) -> WeekGridCell {
    cells(day: day, period: period).first ?? .free
  }

  /// Stattfindende Stunden der Woche in der Reihenfolge der Tage und Stunden: Ziele für „Zuordnen zu“ im
  /// Materialregal (Zuordnen ohne Ziehen). Ausfälle fehlen; Ferientage und Tage ohne Unterricht liefern nichts.
  static func assignTargets(in days: [PreparationDay]) -> [Lesson] {
    var result: [Lesson] = []
    for day in days {
      guard case .rows(let rows) = day.content else { continue }
      for case .lesson(let row) in rows where !row.lesson.isCancelled { result.append(row.lesson) }
    }
    return result
  }

  /// Die gerade laufende Stunde, wenn heute in `days` liegt; Ausfälle und Stunden ohne Glockenzeit laufen nie
  /// (`ClassScreenCalculator`). In der Pause und am Ende der Stunde `nil`.
  static func runningKey(in days: [PreparationDay], today: CalendarDay, now: TimeOfDay) -> LessonKey? {
    guard let day = days.first(where: { $0.date == today }), case .rows(let rows) = day.content else { return nil }
    var lessons: [Lesson] = []
    for case .lesson(let row) in rows { lessons.append(row.lesson) }
    switch ClassScreenCalculator.phase(now: now, lessons: lessons) {
    case .inLesson(let lesson), .finalMinutes(let lesson): return lesson.key
    case .upcoming, .noMoreLessons: return nil
    }
  }

  /// Fasst benachbarte Ferientage mit demselben Namen zu einer Fläche zusammen; die übrigen Tage bilden Läufe.
  private static func makeSegments(columns: [CalendarDay], titles: [CalendarDay: String]) -> [WeekGridSegment] {
    var result: [WeekGridSegment] = []
    for day in columns {
      if let title = titles[day] {
        if case .nonTeaching(let lastTitle, let lastDays)? = result.last, lastTitle == title {
          result[result.count - 1] = .nonTeaching(title: title, days: lastDays + [day])
        } else {
          result.append(.nonTeaching(title: title, days: [day]))
        }
      } else if case .days(let lastDays)? = result.last {
        result[result.count - 1] = .days(lastDays + [day])
      } else {
        result.append(.days([day]))
      }
    }
    return result
  }
}
