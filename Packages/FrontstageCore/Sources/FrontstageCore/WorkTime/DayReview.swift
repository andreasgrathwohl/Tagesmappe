import Foundation

/// Eine Lücke im Arbeitstag: Zeit zwischen oder nach dem Unterricht, für die es keinen Eintrag gibt (FR-20.10).
public struct DayGap: Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable {
    /// Zwischen zwei Stunden; Beginn und Ende stehen fest.
    case between
    /// Nach der letzten Stunde; das Ende ist ein Vorschlag.
    case afterTeaching
  }

  public let day: CalendarDay
  public let start: Date
  public let end: Date
  /// Spätestes sinnvolles Ende (nächster Eintrag, jetzt oder Mitternacht); bei `.between` gleich `end`.
  public let latestEnd: Date
  public let kind: Kind

  public init(day: CalendarDay, start: Date, end: Date, latestEnd: Date, kind: Kind) {
    self.day = day
    self.start = start
    self.end = end
    self.latestEnd = latestEnd
    self.kind = kind
  }

  /// Bleibt gleich, solange der Beginn gleich bleibt – auch wenn das vorgeschlagene Ende mit der Zeit wandert.
  public var id: String { "\(day.storageText)/\(Int(start.timeIntervalSince1970))" }

  public var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }
}

/// Tagesrückblick (FR-20.10): Der Stundenplan erklärt den größten Teil des Tages; gefragt wird nur nach dem Rest.
public enum DayReview {
  /// Kürzere Reste zählen nicht, damit große Pausen keine Lücken sind.
  public static let minimumMinutes = 30
  /// Vorgeschlagene Dauer nach der letzten Stunde.
  public static let afterTeachingMinutes = 60

  /// Nicht ausgefallene Stunden mit Uhrzeit, nach Beginn sortiert; überlappende Stunden werden ein Block.
  public static func teachingBlocks(
    on day: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]
  ) -> [ClosedRange<TimeOfDay>] {
    let times = TimetableCalculator.lessons(
      on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes
    )
    .filter { !$0.isCancelled }
    .compactMap(\.time)
    .sorted { $0.lowerBound < $1.lowerBound }

    var blocks: [ClosedRange<TimeOfDay>] = []
    for time in times {
      if let last = blocks.last, time.lowerBound <= last.upperBound {
        blocks[blocks.count - 1] = last.lowerBound...max(last.upperBound, time.upperBound)
      } else {
        blocks.append(time)
      }
    }
    return blocks
  }

  /// Fehlt einer gehaltenen Stunde die Uhrzeit? Dann ist unbekannt, welche Zeit sie erklärt; eine vermeintliche Lücke
  /// zählte doppelt, weil die Unterrichtszeit die Stunde trotzdem mitrechnet (`TeachingTimeCalculator`).
  public static func missesTimes(
    on day: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]
  ) -> Bool {
    TimetableCalculator.lessons(
      on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes
    )
    .contains { !$0.isCancelled && $0.time == nil }
  }

  /// Offene Lücken des Tages, nach Beginn sortiert. Eine Lücke zwischen zwei Stunden gilt erst, wenn sie vorbei ist.
  /// Eine laufende Erfassung zählt bis `now` als Eintrag. Ohne Unterricht gibt es keine Lücken.
  public static func gaps(
    on day: CalendarDay, blocks: [ClosedRange<TimeOfDay>], entries: [WorkTimeEntry], dismissed: DismissedGaps,
    now: Date, calendar: Calendar
  ) -> [DayGap] {
    let gregorian = CalendarDay.gregorian(in: calendar.timeZone)
    let teaching = blocks.compactMap { block -> ClosedRange<Date>? in
      guard let start = date(day, block.lowerBound, gregorian), let end = date(day, block.upperBound, gregorian),
        start <= end
      else { return nil }
      return start...end
    }
    guard let last = teaching.last else { return [] }

    // Alles, was schon erklärt ist: Einträge, „Frei“ und Pausen.
    // Eine Pause ist keine vergessene Arbeit (FR-20.13).
    let pauses = WorkTimePause.intervals(in: entries, now: now).values.compactMap { pause -> ClosedRange<Date>? in
      let end = pause.end ?? now
      return end > pause.start ? pause.start...end : nil
    }
    let covered =
      pauses
      + entries.compactMap { entry -> ClosedRange<Date>? in
        let end = entry.end ?? now
        return end > entry.start ? entry.start...end : nil
      } + dismissed.ranges(on: day)

    var result: [DayGap] = []
    for (block, next) in zip(teaching, teaching.dropFirst()) where next.lowerBound <= now {
      for piece in remaining(from: block.upperBound, to: next.lowerBound, covered: covered)
      where isLongEnough(piece) {
        result.append(
          DayGap(
            day: day, start: piece.lowerBound, end: piece.upperBound, latestEnd: piece.upperBound, kind: .between))
      }
    }

    // Nach der letzten Stunde: nur das Stück, das direkt an sie anschließt. Sonst fragte die App nach einem kurzen
    // Eintrag gleich nach dem Rest, obwohl die Lehrkraft den Tag damit schon erklärt hat.
    let startOfDay = gregorian.startOfDay(for: last.upperBound)
    let limit = min(now, gregorian.date(byAdding: .day, value: 1, to: startOfDay) ?? now)
    if limit > last.upperBound,
      let piece = remaining(from: last.upperBound, to: limit, covered: covered).first,
      piece.lowerBound == last.upperBound, isLongEnough(piece)
    {
      let suggested = last.upperBound.addingTimeInterval(TimeInterval(afterTeachingMinutes * 60))
      result.append(
        DayGap(
          day: day, start: piece.lowerBound, end: min(suggested, piece.upperBound), latestEnd: piece.upperBound,
          kind: .afterTeaching))
    }
    return result
  }

  /// Tätigkeiten für eine Lücke: zuerst, was in den letzten 30 Tagen am selben Wochentag zu dieser Uhrzeit erfasst
  /// wurde (nach Dauer), dann die meistgenutzten. Ohne `.teaching`, wenn Unterricht berechnet wird.
  public static func suggestions(
    for gap: DayGap, entries: [WorkTimeEntry], countsTeaching: Bool, now: Date, calendar: Calendar, limit: Int
  ) -> [WorkActivity] {
    let gregorian = CalendarDay.gregorian(in: calendar.timeZone)
    let ranked = WorkTimeQuickActivities.top(
      entries: entries, countsTeaching: countsTeaching, now: now, calendar: calendar,
      limit: WorkActivity.allCases.count)
    let from = TimeOfDay(gap.start, calendar: calendar)
    let to = TimeOfDay(gap.end, calendar: calendar)
    let oldest = CalendarDay(now, calendar: calendar).adding(days: -30)

    var seconds: [WorkActivity: TimeInterval] = [:]
    for entry in entries {
      guard let end = entry.end else { continue }
      let entryDay = CalendarDay(entry.start, calendar: calendar)
      guard entryDay.weekday == gap.day.weekday, entryDay >= oldest,
        let windowStart = date(entryDay, from, gregorian), let windowEnd = date(entryDay, to, gregorian)
      else { continue }
      let overlap = min(end, windowEnd).timeIntervalSince(max(entry.start, windowStart))
      if overlap > 0 { seconds[entry.activity, default: 0] += overlap }
    }
    // Swift-Hinweis: `sorted` ist nicht als stabil garantiert; der Index erhält die Reihenfolge bei Gleichstand.
    let ordered = ranked.enumerated().sorted {
      let a = seconds[$0.element] ?? 0
      let b = seconds[$1.element] ?? 0
      return a != b ? a > b : $0.offset < $1.offset
    }
    return Array(ordered.map(\.element).prefix(limit))
  }

  // MARK: - Hilfen

  private static func date(_ day: CalendarDay, _ time: TimeOfDay, _ gregorian: Calendar) -> Date? {
    gregorian.date(
      from: DateComponents(year: day.year, month: day.month, day: day.day, hour: time.hour, minute: time.minute))
  }

  private static func isLongEnough(_ range: ClosedRange<Date>) -> Bool {
    range.upperBound.timeIntervalSince(range.lowerBound) >= TimeInterval(minimumMinutes * 60)
  }

  /// `from`…`to` ohne die überdeckten Teile, nach Beginn sortiert.
  private static func remaining(from: Date, to: Date, covered: [ClosedRange<Date>]) -> [ClosedRange<Date>] {
    var result: [ClosedRange<Date>] = []
    var cursor = from
    for range in covered.sorted(by: { $0.lowerBound < $1.lowerBound }) {
      if range.upperBound <= cursor { continue }
      if range.lowerBound >= to { break }
      if range.lowerBound > cursor { result.append(cursor...range.lowerBound) }
      cursor = max(cursor, range.upperBound)
    }
    if cursor < to { result.append(cursor...to) }
    return result
  }
}

/// Mit „Frei“ beantwortete Lücken (FR-20.10). Bleibt auf dem Gerät und wird nicht abgeglichen.
public struct DismissedGaps: Codable, Hashable, Sendable {
  /// Nach `CalendarDay.storageText`; der Text sortiert wie das Datum.
  private var rangesByDay: [String: [ClosedRange<Date>]] = [:]

  public init() {}

  public mutating func dismiss(_ gap: DayGap) {
    rangesByDay[gap.day.storageText, default: []].append(gap.start...gap.end)
  }

  /// Nimmt „Frei“ für die Lücke mit diesem Beginn zurück.
  public mutating func restore(_ gap: DayGap) {
    let key = gap.day.storageText
    let kept = (rangesByDay[key] ?? []).filter { $0.lowerBound != gap.start }
    rangesByDay[key] = kept.isEmpty ? nil : kept
  }

  public func ranges(on day: CalendarDay) -> [ClosedRange<Date>] { rangesByDay[day.storageText] ?? [] }

  /// Vergisst Tage vor `day`.
  public mutating func prune(before day: CalendarDay) {
    rangesByDay = rangesByDay.filter { $0.key >= day.storageText }
  }
}
