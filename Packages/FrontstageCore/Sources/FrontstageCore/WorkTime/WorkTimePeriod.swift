/// Art des Auswertungszeitraums.
public enum WorkTimePeriodKind: String, CaseIterable, Sendable { case week, month, schoolYear }

/// Auswertungszeitraum: Woche (Mo–So), Kalendermonat oder Bilanzjahr eines Schuljahrs.
public struct WorkTimePeriod: Hashable, Sendable {
  public let kind: WorkTimePeriodKind
  public let range: ClosedRange<CalendarDay>

  public init(kind: WorkTimePeriodKind, range: ClosedRange<CalendarDay>) {
    self.kind = kind
    self.range = range
  }

  /// Zeitraum der Art `kind`, der `day` enthält. Schuljahr: Bilanzjahr des Schuljahrs, das `day`
  /// enthält, sonst das Bilanzjahr, in das `day` fällt; ohne Treffer `nil`.
  /// `endsBeforeNextYear`: Das Bilanzjahr endet am Tag vor dem nächsten Schuljahr aus `schoolYears`
  /// (`WorkTimeBalance.accountingYear`).
  public static func containing(
    _ day: CalendarDay, kind: WorkTimePeriodKind, schoolYears: [SchoolYear], endsBeforeNextYear: Bool = false
  ) -> WorkTimePeriod? {
    switch kind {
    case .week:
      let monday = day.mondayOfWeek
      return WorkTimePeriod(kind: .week, range: monday...monday.adding(days: 6))
    case .month:
      return month(year: day.year, month: day.month)
    case .schoolYear:
      let sorted = schoolYears.sorted { $0.firstDay < $1.firstDay }
      let following = endsBeforeNextYear ? sorted : []
      func range(_ year: SchoolYear) -> ClosedRange<CalendarDay> {
        WorkTimeBalance.accountingYear(for: year, followingYears: following)
      }
      let hit = sorted.first { $0.contains(day) } ?? sorted.first { range($0).contains(day) }
      return hit.map { WorkTimePeriod(kind: .schoolYear, range: range($0)) }
    }
  }

  /// Um `steps` Zeiträume verschoben: Woche ±7 Tage, Monat ±1, Schuljahr das nächste/vorige
  /// vorhandene (`nil`, wenn keines da ist).
  public func shifted(by steps: Int, schoolYears: [SchoolYear], endsBeforeNextYear: Bool = false)
    -> WorkTimePeriod?
  {
    switch kind {
    case .week:
      let first = range.lowerBound.adding(days: 7 * steps)
      return WorkTimePeriod(kind: .week, range: first...first.adding(days: 6))
    case .month:
      let index = range.lowerBound.year * 12 + (range.lowerBound.month - 1) + steps
      return Self.month(year: floorDiv(index, 12), month: floorMod(index, 12) + 1)
    case .schoolYear:
      let sorted = schoolYears.sorted { $0.firstDay < $1.firstDay }
      let following = endsBeforeNextYear ? sorted : []
      let ranges = sorted.map { WorkTimeBalance.accountingYear(for: $0, followingYears: following) }
      guard let index = ranges.firstIndex(of: range) else { return nil }
      let target = index + steps
      guard ranges.indices.contains(target) else { return nil }
      return WorkTimePeriod(kind: .schoolYear, range: ranges[target])
    }
  }

  private static func month(year: Int, month: Int) -> WorkTimePeriod {
    let first = CalendarDay(year: year, month: month, day: 1)
    let next =
      month == 12
      ? CalendarDay(year: year + 1, month: 1, day: 1)
      : CalendarDay(year: year, month: month + 1, day: 1)
    return WorkTimePeriod(kind: .month, range: first...next.adding(days: -1))
  }
}
