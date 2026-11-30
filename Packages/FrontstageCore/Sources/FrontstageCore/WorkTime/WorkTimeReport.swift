import Foundation

/// Eingabe der Auswertung: alles, was der Kern braucht, ohne Uhr und ohne Speicher.
public struct WorkTimeReportInput: Sendable {
  public var entries: [WorkTimeEntry]
  public var teaching: [TeachingSession]
  public var range: ClosedRange<CalendarDay>
  public var now: Date
  public var calendar: Calendar
  public var nonTeachingPeriods: [NonTeachingPeriod]
  public var assessmentMondays: Set<CalendarDay>

  public init(
    entries: [WorkTimeEntry], teaching: [TeachingSession], range: ClosedRange<CalendarDay>,
    now: Date, calendar: Calendar, nonTeachingPeriods: [NonTeachingPeriod],
    assessmentMondays: Set<CalendarDay>
  ) {
    self.entries = entries
    self.teaching = teaching
    self.range = range
    self.now = now
    self.calendar = calendar
    self.nonTeachingPeriods = nonTeachingPeriods
    self.assessmentMondays = assessmentMondays
  }
}

public struct WorkTimeDayTotal: Hashable, Sendable {
  public let day: CalendarDay
  public let minutesByActivity: [WorkActivity: Int]
  public var totalMinutes: Int { minutesByActivity.values.reduce(0, +) }
}

public struct WorkTimeWeekTotal: Hashable, Sendable {
  public let monday: CalendarDay
  public let minutesByActivity: [WorkActivity: Int]
  public let isHolidayWeek: Bool
  public var totalMinutes: Int { minutesByActivity.values.reduce(0, +) }
}

/// Eine Zelle des Wochenrasters: Minuten je Wochentag und Stunde (0–23).
public struct WorkTimeHeatCell: Hashable, Sendable {
  public let weekday: Weekday
  public let hour: Int
  public let minutes: Int
}

public struct WorkTimeClassTotal: Hashable, Sendable {
  public let schoolClass: SchoolClass
  public let displayName: String
  public let teachingMinutes: Int
  public let otherMinutes: Int
}

/// Auffälligkeit der Auswertung (höchstens drei werden gezeigt).
public enum WorkTimeFinding: Hashable, Sendable {
  case longDays(count: Int)
  case holidayWork(weeks: Int, minutes: Int)
  case gradingPeak(monday: CalendarDay, minutes: Int)
  case longestDay(CalendarDay, minutes: Int)
}

public struct WorkTimeReport: Hashable, Sendable {
  public let totalMinutes: Int
  public let teachingMinutes: Int
  public let minutesByActivity: [WorkActivity: Int]
  public let days: [WorkTimeDayTotal]
  public let weeks: [WorkTimeWeekTotal]
  public let heatmap: [WorkTimeHeatCell]
  public let eveningMinutes: Int
  public let weekendMinutes: Int
  public let workedDays: Int
  public let averagePerWorkedDayMinutes: Int?
  public let classes: [WorkTimeClassTotal]
  public let lessonCount: Int
  public let prepMinutesPerLesson: Int?
  public let findings: [WorkTimeFinding]

  /// Ein Stück Arbeit an einem Tag. `startMinute == nil`: ohne Uhrzeit (Unterricht ohne Zeit).
  private struct Piece {
    let day: CalendarDay
    let startMinute: Int?
    let minutes: Int
    let activity: WorkActivity
  }

  public static func make(_ input: WorkTimeReportInput) -> WorkTimeReport {
    let range = input.range
    var pieces: [Piece] = []

    for entry in input.entries {
      let end = entry.end ?? input.now
      for slice in WorkTimeSlicer.slices(start: entry.start, end: end, calendar: input.calendar)
      where range.contains(slice.day) {
        let minutes = Int(slice.minutes.rounded())
        guard minutes > 0 else { continue }
        pieces.append(
          Piece(
            day: slice.day,
            startMinute: TimeOfDay(slice.start, calendar: input.calendar).minutesSinceMidnight,
            minutes: minutes, activity: entry.activity))
      }
    }
    let sessions = input.teaching.filter { range.contains($0.day) }
    for session in sessions where session.minutes > 0 {
      pieces.append(
        Piece(
          day: session.day, startMinute: session.time?.lowerBound.minutesSinceMidnight,
          minutes: session.minutes, activity: .teaching))
    }

    // Summen je Tätigkeit, Tag und Woche.
    var byActivity: [WorkActivity: Int] = [:]
    var byDay: [CalendarDay: [WorkActivity: Int]] = [:]
    var byWeek: [CalendarDay: [WorkActivity: Int]] = [:]
    var heat: [Int: Int] = [:]  // Schlüssel: Wochentag * 24 + Stunde
    var evening = 0
    var weekend = 0
    for piece in pieces {
      byActivity[piece.activity, default: 0] += piece.minutes
      byDay[piece.day, default: [:]][piece.activity, default: 0] += piece.minutes
      byWeek[piece.day.mondayOfWeek, default: [:]][piece.activity, default: 0] += piece.minutes
      guard let start = piece.startMinute else { continue }  // ohne Uhrzeit nicht im Raster
      let weekday = piece.day.weekday
      let end = min(start + piece.minutes, 24 * 60)
      var cursor = start
      while cursor < end {
        let hour = cursor / 60
        let chunkEnd = min(end, (hour + 1) * 60)
        let chunk = chunkEnd - cursor
        heat[weekday.rawValue * 24 + hour, default: 0] += chunk
        if weekday.rawValue <= Weekday.friday.rawValue, hour >= 18 { evening += chunk }
        if weekday == .saturday || weekday == .sunday { weekend += chunk }
        cursor = chunkEnd
      }
    }

    // Tage des Zeitraums, auch leere.
    var days: [WorkTimeDayTotal] = []
    var day = range.lowerBound
    while day <= range.upperBound {
      days.append(WorkTimeDayTotal(day: day, minutesByActivity: byDay[day] ?? [:]))
      day = day.adding(days: 1)
    }

    // Wochen, deren Mo–So den Zeitraum schneiden.
    var weeks: [WorkTimeWeekTotal] = []
    var monday = range.lowerBound.mondayOfWeek
    while monday <= range.upperBound {
      let isHoliday = (0..<5).allSatisfy { offset in
        let d = monday.adding(days: offset)
        return input.nonTeachingPeriods.contains { $0.contains(d) }
      }
      weeks.append(
        WorkTimeWeekTotal(
          monday: monday, minutesByActivity: byWeek[monday] ?? [:], isHolidayWeek: isHoliday))
      monday = monday.adding(days: 7)
    }

    let heatmap = heat.keys.sorted().compactMap { key -> WorkTimeHeatCell? in
      guard let weekday = Weekday(rawValue: key / 24), let minutes = heat[key], minutes > 0
      else { return nil }
      return WorkTimeHeatCell(weekday: weekday, hour: key % 24, minutes: minutes)
    }

    let total = byActivity.values.reduce(0, +)
    let workedDayTotals = days.filter { $0.totalMinutes > 0 }
    let workedDays = workedDayTotals.count
    let average = workedDays > 0 ? (total + workedDays / 2) / workedDays : nil

    let lessonCount = sessions.count
    let prepSum = (byActivity[.preparation] ?? 0) + (byActivity[.grading] ?? 0)
    let prepPerLesson = lessonCount > 0 ? (prepSum + lessonCount / 2) / lessonCount : nil

    return WorkTimeReport(
      totalMinutes: total, teachingMinutes: byActivity[.teaching] ?? 0,
      minutesByActivity: byActivity, days: days, weeks: weeks, heatmap: heatmap,
      eveningMinutes: evening, weekendMinutes: weekend, workedDays: workedDays,
      averagePerWorkedDayMinutes: average,
      classes: classTotals(input, range: range, sessions: sessions),
      lessonCount: lessonCount, prepMinutesPerLesson: prepPerLesson,
      findings: findings(days: workedDayTotals, weeks: weeks, input: input))
  }

  /// Minuten je Klasse; Unterricht zählt als Unterrichtsminuten, Einträge nach Tätigkeit.
  private static func classTotals(
    _ input: WorkTimeReportInput, range: ClosedRange<CalendarDay>, sessions: [TeachingSession]
  ) -> [WorkTimeClassTotal] {
    var names: [SchoolClass: String] = [:]
    var teaching: [SchoolClass: Int] = [:]
    var other: [SchoolClass: Int] = [:]
    var order: [SchoolClass] = []
    func note(_ schoolClass: SchoolClass, name: String) {
      if names[schoolClass] == nil {
        names[schoolClass] = name
        order.append(schoolClass)
      }
    }
    for entry in input.entries {
      guard let schoolClass = entry.schoolClass else { continue }
      let end = entry.end ?? input.now
      let minutes = WorkTimeSlicer.slices(start: entry.start, end: end, calendar: input.calendar)
        .filter { range.contains($0.day) }
        .reduce(0) { $0 + Int($1.minutes.rounded()) }
      guard minutes > 0 else { continue }
      note(
        schoolClass,
        name: entry.schoolClassText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
      if entry.activity == .teaching {
        teaching[schoolClass, default: 0] += minutes
      } else {
        other[schoolClass, default: 0] += minutes
      }
    }
    for session in sessions {
      note(session.schoolClass, name: session.schoolClass.normalized)
      teaching[session.schoolClass, default: 0] += session.minutes
    }
    return order.map {
      WorkTimeClassTotal(
        schoolClass: $0, displayName: names[$0] ?? "", teachingMinutes: teaching[$0] ?? 0,
        otherMinutes: other[$0] ?? 0)
    }.sorted {
      let a = $0.teachingMinutes + $0.otherMinutes
      let b = $1.teachingMinutes + $1.otherMinutes
      return a != b ? a > b : $0.displayName < $1.displayName
    }
  }

  private static func findings(
    days workedDays: [WorkTimeDayTotal], weeks: [WorkTimeWeekTotal], input: WorkTimeReportInput
  ) -> [WorkTimeFinding] {
    var result: [WorkTimeFinding] = []

    let longDays = workedDays.filter { $0.totalMinutes > WorkTimeRules.longDayMinutes }.count
    if longDays > 0 { result.append(.longDays(count: longDays)) }

    let holidayWeeks = weeks.filter { $0.isHolidayWeek && $0.totalMinutes > 0 }
    if !holidayWeeks.isEmpty {
      result.append(
        .holidayWork(
          weeks: holidayWeeks.count, minutes: holidayWeeks.reduce(0) { $0 + $1.totalMinutes }))
    }

    let grading = weeks.map { ($0.monday, $0.minutesByActivity[.grading] ?? 0) }.filter { $0.1 > 0 }
    if !grading.isEmpty {
      let average = Double(grading.reduce(0) { $0 + $1.1 }) / Double(grading.count)
      let peak = grading.filter { input.assessmentMondays.contains($0.0) }
        .max { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 > $1.0 }
      if let peak, Double(peak.1) >= 1.5 * average {
        result.append(.gradingPeak(monday: peak.0, minutes: peak.1))
      }
    }

    if workedDays.count >= 2,
      let longest = workedDays.max(by: {
        $0.totalMinutes != $1.totalMinutes ? $0.totalMinutes < $1.totalMinutes : $0.day > $1.day
      })
    {
      result.append(.longestDay(longest.day, minutes: longest.totalMinutes))
    }
    return Array(result.prefix(3))
  }
}

extension WorkTimeRules {
  /// Ein Tag mit mehr als 600 Minuten (10 h) gilt als langer Tag.
  public static let longDayMinutes = 600
}
