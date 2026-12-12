/// Was das Übernehmen der Ferien für ein Schuljahr ändern würde (Vorschau und Auftrag an den Speicher, FR-7.1).
public struct HolidayImportPlan: Hashable, Sendable {
  /// Neue übernommene Zeiträume, nach Beginn sortiert.
  public var additions: [NonTeachingPeriod]
  /// Vorhandene übernommene Zeiträume des Schuljahrs, die nicht wieder geliefert werden.
  public var removals: [NonTeachingPeriod]
  /// Vorhandene übernommene Zeiträume, die genau so wieder geliefert werden; sie bleiben stehen.
  public var unchanged: [NonTeachingPeriod]
  /// Kandidaten, die ein von Hand eingetragener Zeitraum schon ganz abdeckt; sie werden nicht angelegt.
  public var coveredByManual: [NonTeachingPeriod]

  public init(
    additions: [NonTeachingPeriod] = [], removals: [NonTeachingPeriod] = [], unchanged: [NonTeachingPeriod] = [],
    coveredByManual: [NonTeachingPeriod] = []
  ) {
    self.additions = additions
    self.removals = removals
    self.unchanged = unchanged
    self.coveredByManual = coveredByManual
  }

  /// Wahr, wenn das Übernehmen nichts ändern würde.
  public var isEmpty: Bool { additions.isEmpty && removals.isEmpty }
}

/// Ferien und Feiertage zu unterrichtsfreien Zeiträumen zusammenführen und gegen den Bestand abgleichen
/// (FR-7.1, ADR-0023). Reine Logik; Abruf und Speichern liegen in der App.
///
/// Regeln:
/// - Ausnahmen für einzelne Orte (`isException`) und Zeiträume anderer Länder fallen weg.
/// - Kennt das Land Schularten (Gruppen), gelten Zeiträume ohne Gruppe immer und solche mit Gruppe nur für die gewählte;
///   ohne gültige Wahl die erste Gruppe nach Kennung.
/// - Gleiche Tage (gleiches Von und Bis) zählen einmal. Zeiträume werden nicht am Schuljahr beschnitten.
/// - Feiertage aus `PublicHolidays`: im Schuljahr, Montag bis Freitag, nicht in übernommenen Ferien.
/// - Ersetzt werden nur übernommene Zeiträume, die das Schuljahr überschneiden. Von Hand eingetragene bleiben immer.
public enum HolidayImport {
  /// Schularten des Landes in den gelieferten Ferien, nach Kennung sortiert; leer, wenn das Land keine kennt.
  public static func groupCodes(in holidays: [SchoolHoliday], state: GermanState) -> [String] {
    let codes = holidays.filter { applies($0, to: state) }.flatMap(\.groupCodes)
    return Array(Set(codes)).sorted()
  }

  /// Ferien des Landes im Schuljahr, gefiltert nach den Regeln oben und nach Beginn sortiert.
  public static func schoolHolidays(
    _ holidays: [SchoolHoliday], state: GermanState, groupCode: String?, window: SchoolYearWindow
  ) -> [SchoolHoliday] {
    let groups = groupCodes(in: holidays, state: state)
    let chosen = groupCode.flatMap { groups.contains($0) ? $0 : nil } ?? groups.first
    var seen: Set<DayRange> = []
    var result: [SchoolHoliday] = []
    for holiday in holidays where applies(holiday, to: state) && window.overlaps(holiday.from, holiday.to) {
      if let chosen, !holiday.groupCodes.isEmpty, !holiday.groupCodes.contains(chosen) { continue }
      // Swift-Hinweis: `insert` liefert ein Tupel; `.inserted` ist falsch, wenn der Wert schon im Set lag.
      guard seen.insert(DayRange(from: holiday.from, to: holiday.to)).inserted else { continue }
      result.append(holiday)
    }
    return result.sorted { ($0.from, $0.to, $0.name) < ($1.from, $1.to, $1.name) }
  }

  /// Unterrichtsfreie Zeiträume, die das Übernehmen anlegen würde, alle mit Herkunft `imported`, nach Beginn sortiert.
  /// `schoolHolidays` ist das Ergebnis von `schoolHolidays(_:state:groupCode:window:)`. Die Titel der Feiertage kommen
  /// von der App (`publicHolidayTitle`), weil der Kern keine deutschen Oberflächentexte enthält.
  public static func candidates(
    schoolHolidays: [SchoolHoliday], state: GermanState, window: SchoolYearWindow, includePublicHolidays: Bool,
    publicHolidayTitle: (PublicHolidayKey) -> String
  ) -> [NonTeachingPeriod] {
    var result = schoolHolidays.map {
      NonTeachingPeriod(from: $0.from, to: $0.to, title: $0.name, origin: .imported)
    }
    if includePublicHolidays {
      let holidays = [window.startYear, window.startYear + 1].flatMap { PublicHolidays.holidays(year: $0, state: state) }
      for holiday in holidays {
        let day = holiday.day
        guard window.from <= day, day <= window.to, day.weekday.rawValue <= Weekday.friday.rawValue,
          !schoolHolidays.contains(where: { $0.from <= day && day <= $0.to })
        else { continue }
        result.append(NonTeachingPeriod(from: day, to: day, title: publicHolidayTitle(holiday.key), origin: .imported))
      }
    }
    return result.sorted { ($0.from, $0.to, $0.title) < ($1.from, $1.to, $1.title) }
  }

  /// Abgleich der Kandidaten mit dem Bestand für ein Schuljahr.
  public static func plan(
    candidates: [NonTeachingPeriod], existing: [NonTeachingPeriod], window: SchoolYearWindow
  ) -> HolidayImportPlan {
    let manual = existing.filter { $0.origin == .manual }
    let importedInWindow = Set(existing.filter { $0.origin == .imported && window.overlaps($0.from, $0.to) })
    var plan = HolidayImportPlan()
    var handled: Set<NonTeachingPeriod> = []
    for candidate in candidates where handled.insert(candidate).inserted {
      if manual.contains(where: { $0.from <= candidate.from && candidate.to <= $0.to }) {
        plan.coveredByManual.append(candidate)
      } else if importedInWindow.contains(candidate) {
        plan.unchanged.append(candidate)
      } else {
        plan.additions.append(candidate)
      }
    }
    let kept = Set(plan.unchanged)
    plan.removals = importedInWindow.subtracting(kept).sorted { ($0.from, $0.to, $0.title) < ($1.from, $1.to, $1.title) }
    return plan
  }

  // MARK: - Intern

  private struct DayRange: Hashable {
    let from: CalendarDay
    let to: CalendarDay
  }

  /// Ausnahmen fallen weg; ohne Länderangabe gilt der Zeitraum (die Abfrage war schon auf das Land beschränkt).
  private static func applies(_ holiday: SchoolHoliday, to state: GermanState) -> Bool {
    !holiday.isException
      && (holiday.subdivisionCodes.isEmpty || holiday.subdivisionCodes.contains(OpenHolidays.subdivisionCode(state)))
  }
}
