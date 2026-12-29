import Foundation

/// Der Arbeitstag als Band (UI-33): Unterricht, Einträge, „Frei“ und offene Lücken nebeneinander auf einer Zeitachse.
/// Rechnet nur; gezeichnet wird in der App.
public struct DayBand: Hashable, Sendable {
  public enum Content: Hashable, Sendable {
    /// Unterrichtsstunde aus dem Stundenplan; `isOver` erst nach ihrem Ende.
    case lesson(schoolClassText: String, isOver: Bool)
    case entry(id: UUID, activity: WorkActivity, isRunning: Bool)
    case free
    case gap(DayGap)
  }

  public struct Segment: Hashable, Sendable, Identifiable {
    public let start: Date
    public let end: Date
    public let content: Content

    public init(start: Date, end: Date, content: Content) {
      self.start = start
      self.end = end
      self.content = content
    }

    /// Hängt nur am Beginn: Wird aus einer Lücke ein Eintrag, bleibt es dasselbe Stück und kann die Farbe wechseln.
    /// Stücke überlappen nie, deshalb ist der Beginn eindeutig.
    public var id: Int { Int(start.timeIntervalSince1970) }
  }

  /// Nach Beginn sortiert, ohne Überlappung.
  public let segments: [Segment]

  public init(segments: [Segment]) { self.segments = segments }

  public static let empty = DayBand(segments: [])

  public var start: Date? { segments.first?.start }
  public var end: Date? { segments.map(\.end).max() }

  /// Lage eines Zeitpunkts auf dem Band, 0…1.
  public func fraction(of date: Date) -> Double {
    guard let start, let end, end > start else { return 0 }
    return min(max(date.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
  }

  /// Volle Stunden auf der Achse, höchstens `limit`: jede, jede zweite, jede dritte … Stunde.
  public func hourMarks(limit: Int, calendar: Calendar) -> [Date] {
    guard limit > 0, let start, let end, end > start else { return [] }
    let gregorian = CalendarDay.gregorian(in: calendar.timeZone)
    guard let hour = gregorian.dateInterval(of: .hour, for: start) else { return [] }
    let first = hour.start == start ? start : hour.end
    guard first <= end else { return [] }
    let count = Int(end.timeIntervalSince(first) / 3600) + 1
    let step = (count + limit - 1) / limit
    return stride(from: 0, to: count, by: step).map { first.addingTimeInterval(TimeInterval($0 * 3600)) }
  }

  /// Baut das Band eines Tages. Bei Überschneidungen gewinnt der Unterricht vor dem Eintrag, der Eintrag vor „Frei“;
  /// ein früher begonnener Eintrag vor einem späteren. Eine laufende Erfassung reicht bis `now`.
  ///
  /// - Parameter gapEnds: gewähltes Ende je Lücke (`DayGap.id`), wenn es vom Vorschlag abweicht.
  public static func make(
    day: CalendarDay, lessons: [(schoolClassText: String, time: ClosedRange<TimeOfDay>)], entries: [WorkTimeEntry],
    dismissed: DismissedGaps, gaps: [DayGap], gapEnds: [String: Date] = [:], now: Date, calendar: Calendar
  ) -> DayBand {
    let gregorian = CalendarDay.gregorian(in: calendar.timeZone)
    func date(_ time: TimeOfDay) -> Date? {
      gregorian.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: time.hour, minute: time.minute))
    }

    var result: [Segment] = []
    /// Legt nur ab, was noch frei ist; ein Stück kann dabei in mehrere zerfallen.
    func add(_ start: Date, _ end: Date, _ content: Content) {
      var cursor = start
      var pieces: [ClosedRange<Date>] = []
      for taken in result.sorted(by: { $0.start < $1.start }) where taken.end > cursor && taken.start < end {
        if taken.start > cursor { pieces.append(cursor...taken.start) }
        cursor = max(cursor, taken.end)
      }
      if cursor < end { pieces.append(cursor...end) }
      result += pieces.map { Segment(start: $0.lowerBound, end: $0.upperBound, content: content) }
    }

    for lesson in lessons {
      guard let start = date(lesson.time.lowerBound), let end = date(lesson.time.upperBound) else { continue }
      add(start, end, .lesson(schoolClassText: lesson.schoolClassText, isOver: end <= now))
    }
    for entry in entries.sorted(by: { $0.start < $1.start }) {
      // Über Mitternacht: nur der Teil dieses Tages, wie in der Auswertung.
      for slice in WorkTimeSlicer.slices(start: entry.start, end: entry.end ?? now, calendar: calendar)
      where slice.day == day {
        add(
          slice.start, slice.end, .entry(id: entry.id, activity: entry.activity, isRunning: entry.end == nil))
      }
    }
    for range in dismissed.ranges(on: day) { add(range.lowerBound, range.upperBound, .free) }
    for gap in gaps { add(gap.start, gapEnds[gap.id] ?? gap.end, .gap(gap)) }

    return DayBand(segments: result.sorted { $0.start < $1.start })
  }
}
