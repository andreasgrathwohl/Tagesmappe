/// Laufende oder nächste stattfindende Unterrichtsstunde für Schnellzugriff (FR-23.1) und Vorauswahl (UI-35).
/// Liest nie die Uhr; Phase und Tagesliste kommen aus `ClassScreenCalculator` und `TimetableCalculator`.
public enum UpcomingLessons {
  /// Unter den Stunden **eines** Tages die laufende, sonst die nächste. Hat keine stattfindende Stunde eine Uhrzeit,
  /// zählt die erste; sind alle vorbei, `nil`.
  public static func currentOrNext(in lessons: [Lesson], now: TimeOfDay) -> Lesson? {
    switch ClassScreenCalculator.phase(now: now, lessons: lessons) {
    case .inLesson(let lesson), .finalMinutes(let lesson), .upcoming(let lesson):
      return lesson
    case .noMoreLessons:
      let active = lessons.filter { !$0.isCancelled }
      return active.contains { $0.time != nil } ? nil : active.first
    }
  }

  /// Heute die laufende, sonst die nächste Stunde; ist der Tag vorbei oder frei, die erste des nächsten
  /// Unterrichtstags.
  public static func currentOrNext(
    from today: CalendarDay, now: TimeOfDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange]
  ) -> Lesson? {
    let lessons = TimetableCalculator.lessons(
      on: today, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
    return currentOrNext(in: lessons, now: now)
      ?? TimetableCalculator.firstLesson(
        after: today, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
  }

  /// Je Klasse des Stundenplans ihre laufende oder nächste Stunde, nach Tag und Stunde geordnet. Eine Klasse ohne
  /// Stunde in den nächsten `maxDays` Tagen fehlt; die Vorgabe reicht über die Sommerferien.
  public static func nextPerClass(
    from today: CalendarDay, now: TimeOfDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange], maxDays: Int = 60
  ) -> [Lesson] {
    var open = Set(timetable.entries.map(\.schoolClass))
    var result: [Lesson] = []
    for offset in 0...max(maxDays, 0) where !open.isEmpty {
      let lessons = TimetableCalculator.lessons(
        on: today.adding(days: offset), timetable: timetable, nonTeachingPeriods: nonTeachingPeriods,
        changes: changes)
      var found: [Lesson] = []
      for schoolClass in open {
        let own = lessons.filter { $0.key.schoolClass == schoolClass }
        let next = offset == 0 ? currentOrNext(in: own, now: now) : own.first { !$0.isCancelled }
        if let next { found.append(next) }
      }
      open.subtract(found.map(\.key.schoolClass))
      result += found.sorted {
        ($0.period, $0.key.schoolClass.normalized) < ($1.period, $1.key.schoolClass.normalized)
      }
    }
    return result
  }

  /// Vorauswahl einer Woche im Vorbereiten (UI-35). `lessons` sind alle Stunden der Woche, nach Tag und Stunde.
  /// Laufende Woche: die laufende, sonst die nächste stattfindende Stunde; ist die Woche vorbei, ihre letzte. Andere
  /// Woche: die erste stattfindende. Nur Ausfälle: die erste. Keine Stunden: `nil`.
  public static func weekTarget(lessons: [Lesson], today: CalendarDay, now: TimeOfDay) -> LessonKey? {
    let active = lessons.filter { !$0.isCancelled }
    guard let first = active.first else { return lessons.first?.key }
    guard first.key.date.mondayOfWeek == today.mondayOfWeek else { return first.key }
    let onToday = active.filter { $0.key.date == today }
    return
      (currentOrNext(in: onToday, now: now) ?? active.first { $0.key.date > today } ?? active.last)?.key
  }
}

extension TimetableCalculator {
  /// Vorige nicht ausgefallene Stunde derselben Klasse im selben Fach vor `key`, höchstens `maxDays` Tage zurück
  /// („Letzte Stunde“, UI-35). Gegenstück zu `nextLesson(after:)`: Am Tag des Schlüssels zählen nur Stunden, die in
  /// der Tagesliste davor stehen; steht der Schlüssel dort nicht, zählen die mit kleinerer laufender Nummer.
  public static func previousLesson(
    before key: LessonKey, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange], maxDays: Int = 60
  ) -> Lesson? {
    guard maxDays >= 0 else { return nil }
    for offset in 0...maxDays {
      var dayLessons = lessons(
        on: key.date.adding(days: -offset), timetable: timetable, nonTeachingPeriods: nonTeachingPeriods,
        changes: changes)
      if offset == 0 {
        if let index = dayLessons.firstIndex(where: { $0.key == key }) {
          dayLessons = Array(dayLessons[..<index])
        } else {
          dayLessons = dayLessons.filter { $0.key.ordinal < key.ordinal }
        }
      }
      let candidate = dayLessons.last {
        $0.key.schoolClass == key.schoolClass && $0.key.subject == key.subject && !$0.isCancelled
      }
      if let candidate { return candidate }
    }
    return nil
  }
}
