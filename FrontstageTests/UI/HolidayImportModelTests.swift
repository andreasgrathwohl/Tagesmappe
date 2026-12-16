import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Ferienquelle im Speicher: liefert vorbereitete Ergebnisse und zählt die Abrufe.
private actor FakeHolidaySource: SchoolHolidaySource {
  var holidaysResult: Result<[SchoolHoliday], HolidayFetchError>
  var groupsResult: Result<[HolidayGroup], HolidayFetchError>
  private(set) var holidayRequests: [GermanState] = []
  private(set) var groupRequests = 0

  init(
    holidays: Result<[SchoolHoliday], HolidayFetchError>,
    groups: Result<[HolidayGroup], HolidayFetchError> = .success([])
  ) {
    holidaysResult = holidays
    groupsResult = groups
  }

  func setHolidays(_ result: Result<[SchoolHoliday], HolidayFetchError>) { holidaysResult = result }

  func schoolHolidays(state: GermanState, window: SchoolYearWindow) async throws(HolidayFetchError) -> [SchoolHoliday] {
    holidayRequests.append(state)
    return try holidaysResult.get()
  }

  func groups() async throws(HolidayFetchError) -> [HolidayGroup] {
    groupRequests += 1
    return try groupsResult.get()
  }
}

/// Ferienquelle, deren Antwort für ein Land zurückgehalten wird, bis der Test sie freigibt (langsames Netz).
private actor GatedHolidaySource: SchoolHolidaySource {
  let gatedState: GermanState
  let holidays: [SchoolHoliday]
  private var waiting: [CheckedContinuation<Void, Never>] = []

  init(gatedState: GermanState, holidays: [SchoolHoliday]) {
    self.gatedState = gatedState
    self.holidays = holidays
  }

  var waitingCount: Int { waiting.count }

  func schoolHolidays(state: GermanState, window: SchoolYearWindow) async throws(HolidayFetchError) -> [SchoolHoliday] {
    if state == gatedState {
      await withCheckedContinuation { continuation in waiting.append(continuation) }
    }
    return holidays
  }

  func groups() async throws(HolidayFetchError) -> [HolidayGroup] { [] }

  func release() {
    for continuation in waiting { continuation.resume() }
    waiting = []
  }
}

/// Blatt „Ferien übernehmen“ (FR-7.1, UI-27, AK-106 bis AK-109). „Heute“ ist der 17.11.2026, das Schuljahr also 2026/27.
/// Jeder Test hat eine eigene `UserDefaults`-Suite und löscht sie am Ende.
///
/// Die Herkunft eines Zeitraums speichert der Datensatz erst ab Schema V3; Tests, die nach dem Übernehmen `imported`
/// lesen oder erneut übernehmen, setzen diesen Stand voraus.
@MainActor @Suite struct HolidayImportModelTests {
  private let store: DataStore
  private let storage = FakeStorage()
  private let suite = "holiday-import-model-test-\(UUID().uuidString)"
  private let defaults: UserDefaults

  private let autumn = SchoolHoliday(
    from: CalendarDay(year: 2026, month: 10, day: 12), to: CalendarDay(year: 2026, month: 10, day: 23),
    name: "Herbstferien", subdivisionCodes: ["DE-SN"])
  private let winter = SchoolHoliday(
    from: CalendarDay(year: 2027, month: 2, day: 8), to: CalendarDay(year: 2027, month: 2, day: 19),
    name: "Winterferien", subdivisionCodes: ["DE-SN"])

  init() throws {
    store = try makeStore()
    defaults = try #require(UserDefaults(suiteName: suite))
  }

  private func makeModel(_ source: FakeHolidaySource) -> HolidayImportModel {
    HolidayImportModel(
      environment: Fixtures.environment(store: store, storage: storage), source: source, defaults: defaults)
  }

  /// Sachsen, ohne Feiertage, damit nur die Ferien der Probe zählen.
  private func loadedModel(_ source: FakeHolidaySource) async -> HolidayImportModel {
    let model = makeModel(source)
    model.state = .saxony
    model.includePublicHolidays = false
    await model.load()
    return model
  }

  @Test("Ohne Bundesland wird nichts abgefragt")
  func noStateNoRequest() async {
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = FakeHolidaySource(holidays: .success([autumn]))
    let model = makeModel(source)
    #expect(model.state == nil)
    await model.load()
    #expect(model.phase == .idle)
    #expect(await source.holidayRequests.isEmpty)
    #expect(!model.canApply)
  }

  @Test("„Erneut versuchen“: Eine späte Antwort für ein vorher gewähltes Land überschreibt die neue Wahl nicht")
  func lateAnswerOfEarlierLoadIsDropped() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = GatedHolidaySource(gatedState: .bavaria, holidays: [autumn])
    let model = HolidayImportModel(
      environment: Fixtures.environment(store: store, storage: storage), source: source, defaults: defaults)
    model.state = .bavaria
    // Wie der Knopf „Erneut versuchen“: eine eigene Aufgabe, die niemand abbricht.
    let retry = Task { await model.load() }
    while await source.waitingCount == 0 { await Task.yield() }
    model.state = .saxony
    await model.load()
    #expect(model.fetchedFor?.state == .saxony)
    await source.release()
    await retry.value
    #expect(model.fetchedFor?.state == .saxony)
    #expect(model.phase == .loaded)
  }

  @Test("Laden zeigt die Vorschau für das laufende Schuljahr")
  func loadBuildsPlan() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = FakeHolidaySource(holidays: .success([winter, autumn]))
    let model = await loadedModel(source)
    #expect(model.window == SchoolYearWindow(startYear: 2026))
    #expect(model.windows.map(\.startYear) == [2026, 2027])
    #expect(model.phase == .loaded)
    let plan = try #require(model.plan)
    #expect(plan.additions.map(\.title) == ["Herbstferien", "Winterferien"])
    #expect(plan.additions.allSatisfy { $0.origin == .imported })
    #expect(plan.removals.isEmpty)
    #expect(model.canApply)
    #expect(await source.groupRequests == 0)
  }

  @Test("AK-106: Übernehmen legt die Ferien als übernommene Zeiträume an")
  func applyAddsImported() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = await loadedModel(FakeHolidaySource(holidays: .success([autumn, winter])))
    #expect(model.apply())
    let periods = try store.nonTeachingPeriods().sorted { $0.from < $1.from }
    #expect(periods.map(\.title) == ["Herbstferien", "Winterferien"])
    #expect(periods.allSatisfy { $0.origin == .imported })
    // Danach ändert ein zweites Übernehmen nichts mehr.
    #expect(!model.canApply)
  }

  @Test("AK-106: Feiertage an Werktagen kommen mit, wenn der Schalter an ist")
  func publicHolidaysAreIncluded() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = makeModel(FakeHolidaySource(holidays: .success([autumn])))
    model.state = .saxony
    await model.load()
    #expect(model.includePublicHolidays)
    let plan = try #require(model.plan)
    // Der 3.10.2026 ist ein Samstag und fehlt; der Buß- und Bettag 18.11.2026 ist ein Mittwoch.
    #expect(!plan.additions.contains { $0.from == CalendarDay(year: 2026, month: 10, day: 3) })
    #expect(plan.additions.contains { $0.from == CalendarDay(year: 2026, month: 11, day: 18) && $0.to == $0.from })
  }

  @Test("AK-107: Erneutes Übernehmen ersetzt nur übernommene Zeiträume, von Hand eingetragene bleiben")
  func reimportKeepsManualPeriods() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let manual = NonTeachingPeriod(
      from: CalendarDay(year: 2026, month: 12, day: 1), to: CalendarDay(year: 2026, month: 12, day: 1),
      title: "Pädagogischer Tag")
    try store.addNonTeachingPeriod(manual)
    let source = FakeHolidaySource(holidays: .success([autumn, winter]))
    let first = await loadedModel(source)
    #expect(first.apply())

    // Der Ferienkalender verschiebt die Winterferien um eine Woche.
    let moved = SchoolHoliday(
      from: CalendarDay(year: 2027, month: 2, day: 15), to: CalendarDay(year: 2027, month: 2, day: 26),
      name: "Winterferien", subdivisionCodes: ["DE-SN"])
    await source.setHolidays(.success([autumn, moved]))
    let second = await loadedModel(source)
    let plan = try #require(second.plan)
    #expect(plan.additions.map(\.from) == [moved.from])
    #expect(plan.removals.map(\.from) == [winter.from])
    #expect(plan.unchanged.map(\.title) == ["Herbstferien"])
    #expect(second.apply())

    let periods = try store.nonTeachingPeriods().sorted { $0.from < $1.from }
    #expect(periods.map(\.title) == ["Herbstferien", "Pädagogischer Tag", "Winterferien"])
    #expect(periods.map(\.origin) == [.imported, .manual, .imported])
    #expect(periods.last?.from == moved.from)
  }

  @Test("RISK-20: Eine leere Antwort sperrt das Übernehmen und entfernt nichts")
  func emptyResponseBlocksApply() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = FakeHolidaySource(holidays: .success([autumn]))
    #expect(await loadedModel(source).apply())

    await source.setHolidays(.success([]))
    let model = await loadedModel(source)
    #expect(model.hasNoSchoolHolidays)
    #expect(!model.canApply)
    #expect(!model.apply())
    #expect(try store.nonTeachingPeriods().map(\.title) == ["Herbstferien"])
  }

  @Test("AK-108: Ohne Verbindung meldet das Blatt den Fehler, der Bestand bleibt")
  func networkErrorKeepsData() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let manual = NonTeachingPeriod(
      from: CalendarDay(year: 2026, month: 12, day: 1), to: CalendarDay(year: 2026, month: 12, day: 1),
      title: "Pädagogischer Tag")
    try store.addNonTeachingPeriod(manual)
    let model = await loadedModel(FakeHolidaySource(holidays: .failure(.network)))
    #expect(model.phase == .failed(.network))
    #expect(model.plan == nil)
    #expect(!model.canApply)
    #expect(!model.apply())
    #expect(try store.nonTeachingPeriods() == [manual])
  }

  @Test("Bundesland, Schulart und Feiertagsschalter bleiben auf dem Gerät gemerkt")
  func stateIsRemembered() async {
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = FakeHolidaySource(holidays: .success([autumn]))
    let first = await loadedModel(source)
    #expect(first.phase == .loaded)

    let second = makeModel(source)
    #expect(second.state == .saxony)
    #expect(!second.includePublicHolidays)
  }

  @Test("AK-109: Länder mit Schularten bieten sie zur Wahl an, die erste ist vorgewählt")
  func groupsOfferedForStateWithGroups() async throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let general = SchoolHoliday(
      from: CalendarDay(year: 2026, month: 10, day: 12), to: CalendarDay(year: 2026, month: 10, day: 17),
      name: "Herbstferien", subdivisionCodes: ["DE-MV"], groupCodes: ["DE-MV-ABS"])
    let vocational = SchoolHoliday(
      from: CalendarDay(year: 2026, month: 10, day: 19), to: CalendarDay(year: 2026, month: 10, day: 24),
      name: "Herbstferien", subdivisionCodes: ["DE-MV"], groupCodes: ["DE-MV-BBS"])
    let source = FakeHolidaySource(
      holidays: .success([general, vocational]),
      groups: .success([
        HolidayGroup(code: "DE-MV-ABS", name: "Allgemeinbildende Schulen", subdivisionCodes: ["DE-MV"]),
        HolidayGroup(code: "DE-MV-BBS", name: "Berufliche Schulen", subdivisionCodes: ["DE-MV"]),
      ]))
    let model = makeModel(source)
    model.state = .mecklenburgWesternPomerania
    model.includePublicHolidays = false
    await model.load()

    #expect(model.groupCodes == ["DE-MV-ABS", "DE-MV-BBS"])
    #expect(model.effectiveGroupCode == "DE-MV-ABS")
    #expect(model.groupName("DE-MV-BBS") == "Berufliche Schulen")
    #expect(model.schoolHolidays.map(\.from) == [general.from])
    #expect(await source.groupRequests == 1)

    model.groupCode = "DE-MV-BBS"
    #expect(model.schoolHolidays.map(\.from) == [vocational.from])
  }
}
