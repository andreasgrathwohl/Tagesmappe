import Foundation
import Testing
@testable import FrontstageCore

// Ferien unten sind erfundene Termine im Format der Quelle; die Feiertage rechnet `PublicHolidays`.
// Wochentage nachgerechnet: 3.10.2026 Samstag, 31.10.2026 Samstag, 18.11.2026 Mittwoch, 25.12.2026 Freitag,
// 1.1.2027 Freitag, 26.3.2027 Freitag (Karfreitag), 29.3.2027 Montag (Ostermontag), 1.5.2027 Samstag,
// 6.5.2027 Donnerstag (Himmelfahrt), 17.5.2027 Montag (Pfingstmontag).

@Suite("HolidayImport")
struct HolidayImportTests {
  private func d(_ y: Int, _ m: Int, _ day: Int) -> CalendarDay { CalendarDay(year: y, month: m, day: day) }
  private let window = SchoolYearWindow(startYear: 2026)

  private func school(
    _ from: CalendarDay, _ to: CalendarDay, _ name: String, state: String = "DE-SN", groups: [String] = [],
    exception: Bool = false
  ) -> SchoolHoliday {
    SchoolHoliday(
      from: from, to: to, name: name, subdivisionCodes: [state], groupCodes: groups, isException: exception)
  }

  private func imported(_ from: CalendarDay, _ to: CalendarDay, _ title: String) -> NonTeachingPeriod {
    NonTeachingPeriod(from: from, to: to, title: title, origin: .imported)
  }

  private func manual(_ from: CalendarDay, _ to: CalendarDay, _ title: String) -> NonTeachingPeriod {
    NonTeachingPeriod(from: from, to: to, title: title)
  }

  /// Ferien eines erfundenen Schuljahrs in Sachsen.
  private var saxonyHolidays: [SchoolHoliday] {
    [
      school(d(2026, 7, 4), d(2026, 8, 14), "Sommerferien"),
      school(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien"),
      school(d(2026, 12, 23), d(2027, 1, 2), "Weihnachtsferien"),
      school(d(2027, 2, 8), d(2027, 2, 19), "Winterferien"),
      school(d(2027, 3, 26), d(2027, 4, 2), "Osterferien"),
      school(d(2027, 7, 10), d(2027, 8, 20), "Sommerferien"),
    ]
  }

  @Test("Herkunft aus dem Rohwert: fehlend oder unbekannt = von Hand")
  func originFromRaw() {
    #expect(NonTeachingPeriodOrigin(raw: nil) == .manual)
    #expect(NonTeachingPeriodOrigin(raw: "manual") == .manual)
    #expect(NonTeachingPeriodOrigin(raw: "robot") == .manual)
    #expect(NonTeachingPeriodOrigin(raw: "imported") == .imported)
    #expect(NonTeachingPeriod(from: d(2026, 11, 9), to: d(2026, 11, 9), title: "Studientag").origin == .manual)
  }

  @Test("Ein Zeitraum ohne Herkunft im JSON gilt als von Hand; mit Herkunft hin und zurück")
  func periodDecodesWithoutOrigin() throws {
    let json = #"{"from":{"year":2026,"month":10,"day":12},"to":{"year":2026,"month":10,"day":24},"title":"Herbstferien"}"#
    let manualDecoded = try JSONDecoder().decode(NonTeachingPeriod.self, from: Data(json.utf8))
    #expect(manualDecoded.origin == .manual)
    let period = imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien")
    let back = try JSONDecoder().decode(NonTeachingPeriod.self, from: try JSONEncoder().encode(period))
    #expect(back == period)
  }

  @Test("Übernommen und von Hand mit gleichen Tagen sind zwei Werte")
  func originIsPartOfValue() {
    #expect(imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien") != manual(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien"))
  }

  @Test("Schulart gefiltert, Ausnahmen und fremde Länder übergangen, gleiche Tage einmal")
  func groupAndExceptionFilter() {
    let holidays = [
      school(d(2026, 10, 19), d(2026, 10, 24), "Herbstferien", state: "DE-MV", groups: ["DE-MV-BBS"]),
      school(d(2026, 10, 15), d(2026, 10, 24), "Herbstferien", state: "DE-MV", groups: ["DE-MV-ABS"]),
      school(d(2026, 11, 26), d(2026, 11, 26), "Zusätzlicher Ferientag", state: "DE-MV", groups: ["DE-MV-ABS", "DE-MV-BBS"]),
      school(d(2027, 5, 14), d(2027, 5, 18), "Pfingstferien", state: "DE-MV"),
      school(d(2026, 10, 5), d(2026, 10, 17), "Herbstferien", state: "DE-MV", exception: true),
      school(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien", state: "DE-SN"),
      school(d(2027, 5, 14), d(2027, 5, 18), "Pfingstferien", state: "DE-MV"),
    ]
    let state = GermanState.mecklenburgWesternPomerania
    #expect(HolidayImport.groupCodes(in: holidays, state: state) == ["DE-MV-ABS", "DE-MV-BBS"])
    #expect(HolidayImport.groupCodes(in: holidays, state: .saxony) == [])

    let standard = HolidayImport.schoolHolidays(holidays, state: state, groupCode: nil, window: window)
    #expect(standard.map(\.from) == [d(2026, 10, 15), d(2026, 11, 26), d(2027, 5, 14)])

    let vocational = HolidayImport.schoolHolidays(holidays, state: state, groupCode: "DE-MV-BBS", window: window)
    #expect(vocational.map(\.from) == [d(2026, 10, 19), d(2026, 11, 26), d(2027, 5, 14)])

    let unknownGroup = HolidayImport.schoolHolidays(holidays, state: state, groupCode: "DE-MV-XYZ", window: window)
    #expect(unknownGroup == standard)
  }

  @Test("Nur Ferien, die das Schuljahr überschneiden; Sommerferien über den 1. August bleiben ganz")
  func windowFilterKeepsWholePeriods() {
    let holidays = [
      school(d(2026, 3, 30), d(2026, 4, 10), "Osterferien"),
      school(d(2026, 7, 4), d(2026, 8, 14), "Sommerferien"),
      school(d(2027, 8, 2), d(2027, 8, 6), "Sommerferien"),
    ]
    let result = HolidayImport.schoolHolidays(holidays, state: .saxony, groupCode: nil, window: window)
    #expect(result.map(\.from) == [d(2026, 7, 4)])
    #expect(result.first?.to == d(2026, 8, 14))
  }

  @Test("Kandidaten: Ferien und Feiertage Montag bis Freitag außerhalb der Ferien, alle übernommen")
  func candidatesWithPublicHolidays() {
    let ferien = HolidayImport.schoolHolidays(saxonyHolidays, state: .saxony, groupCode: nil, window: window)
    let candidates = HolidayImport.candidates(
      schoolHolidays: ferien, state: .saxony, window: window, includePublicHolidays: true,
      publicHolidayTitle: { $0.rawValue })
    #expect(candidates.allSatisfy { $0.origin == .imported })
    let singleDays = candidates.filter { $0.from == $0.to }.map { "\($0.from.storageText) \($0.title)" }
    // Nicht dabei: 3.10. und 31.10. (Samstag), 25./26.12. und 1.1. (in den Ferien), Karfreitag und Ostermontag
    // (in den Osterferien), 1.5. (Samstag), Ostersonntag und Pfingstsonntag (nur Brandenburg).
    #expect(
      singleDays == [
        "2026-11-18 repentanceDay", "2027-05-06 ascensionDay", "2027-05-17 pentecostMonday",
      ])
    #expect(candidates.count == saxonyHolidays.count + 3)
    #expect(candidates.map(\.from) == candidates.map(\.from).sorted())

    let withoutHolidays = HolidayImport.candidates(
      schoolHolidays: ferien, state: .saxony, window: window, includePublicHolidays: false,
      publicHolidayTitle: { $0.rawValue })
    #expect(withoutHolidays.count == saxonyHolidays.count)
    #expect(withoutHolidays.first == imported(d(2026, 7, 4), d(2026, 8, 14), "Sommerferien"))
  }

  @Test("Erneutes Übernehmen: von Hand bleibt, übernommen wird ersetzt, gleiche bleiben stehen")
  func planKeepsManualAndReplacesImported() {
    let studientag = manual(d(2026, 11, 9), d(2026, 11, 9), "Studientag")
    let oldAutumn = imported(d(2026, 10, 5), d(2026, 10, 17), "Herbstferien")
    let winter = imported(d(2027, 2, 8), d(2027, 2, 19), "Winterferien")
    let newAutumn = imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien")
    let plan = HolidayImport.plan(
      candidates: [newAutumn, winter], existing: [studientag, oldAutumn, winter], window: window)
    #expect(plan.additions == [newAutumn])
    #expect(plan.removals == [oldAutumn])
    #expect(plan.unchanged == [winter])
    #expect(plan.coveredByManual.isEmpty)
    #expect(!plan.isEmpty)
  }

  @Test("Ein von Hand eingetragener Zeitraum, der den Kandidaten abdeckt, verhindert ihn")
  func planSkipsCoveredByManual() {
    let typed = manual(d(2026, 10, 10), d(2026, 10, 25), "Herbst")
    let autumn = imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien")
    let partly = manual(d(2027, 2, 8), d(2027, 2, 10), "Winter (Teil)")
    let winter = imported(d(2027, 2, 8), d(2027, 2, 19), "Winterferien")
    let plan = HolidayImport.plan(candidates: [autumn, winter], existing: [typed, partly], window: window)
    #expect(plan.coveredByManual == [autumn])
    #expect(plan.additions == [winter])
    #expect(plan.removals.isEmpty)
  }

  @Test("Sommerferien über den 1. August: weder doppelt noch verloren")
  func overlappingSummerStaysOnePeriod() {
    let summer = imported(d(2026, 7, 4), d(2026, 8, 14), "Sommerferien")
    let plan = HolidayImport.plan(candidates: [summer], existing: [summer], window: window)
    #expect(plan.unchanged == [summer])
    #expect(plan.additions.isEmpty && plan.removals.isEmpty)
    #expect(plan.isEmpty)
  }

  @Test("Übernommene Zeiträume außerhalb des Schuljahrs bleiben unberührt")
  func importedOutsideWindowUntouched() {
    let later = imported(d(2027, 10, 4), d(2027, 10, 15), "Herbstferien")
    let earlier = imported(d(2026, 3, 30), d(2026, 4, 10), "Osterferien")
    let autumn = imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien")
    let plan = HolidayImport.plan(candidates: [autumn], existing: [later, earlier], window: window)
    #expect(plan.removals.isEmpty)
    #expect(plan.unchanged.isEmpty)
    #expect(plan.additions == [autumn])
  }

  @Test("Doppelte Kandidaten und doppelte Bestände zählen einmal")
  func duplicatesCountOnce() {
    let autumn = imported(d(2026, 10, 12), d(2026, 10, 24), "Herbstferien")
    let old = imported(d(2026, 10, 5), d(2026, 10, 17), "Herbstferien")
    let plan = HolidayImport.plan(candidates: [autumn, autumn], existing: [old, old], window: window)
    #expect(plan.additions == [autumn])
    #expect(plan.removals == [old])
  }
}
