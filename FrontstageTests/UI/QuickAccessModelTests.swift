import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// Schnellzugriff (FR-23): laufende oder nächste Stunde, Angeheftetes und zuletzt Geöffnetes, Klassen, Suche.
@MainActor @Suite struct QuickAccessModelTests {
  private let data: DataStore
  private let storage = FakeStorage()
  private let history: QuickAccessHistoryStore
  private let clock = QuickAccessClock(.tue17, 8, 40)

  private let tue8b = Fixtures.key(.tue17, "8b", "Englisch")
  private let wed9c = Fixtures.key(.wed18, "9c", "Deutsch")

  init() throws {
    data = try makeStore()
    history = QuickAccessHistoryStore(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Englisch"), Fixtures.entry(.wednesday, 1, "9c", "Deutsch")])
  }

  private func makeModel() -> QuickAccessModel {
    let clock = clock
    let environment = AppEnvironment(
      store: data, storage: storage, today: { clock.today }, now: { clock.now })
    let model = QuickAccessModel(environment: environment, history: history)
    model.reload()
    return model
  }

  @discardableResult private func assign(_ name: String, to key: LessonKey) throws -> MaterialLinkItem {
    try data.assignItem(Fixtures.reference(name, .pdf), to: key, at: nil)
  }

  // MARK: Jetzt, Als Nächstes (FR-23.1)

  @Test("AK-131: Während der Stunde steht sie vorn, mit ihrem Material")
  func focusIsRunningLesson() throws {
    try assign("Vokabeln.pdf", to: tue8b)
    let model = makeModel()
    let focus = try #require(model.focus)
    #expect(focus.row.lesson.key == tue8b)
    #expect(focus.row.materials.map(\.item.reference.displayName) == ["Vokabeln.pdf"])
    #expect(model.runningKey == tue8b)
  }

  @Test("Nach der letzten Stunde: die erste des nächsten Unterrichtstags, ohne Jetzt-Moment")
  func focusMovesToNextDay() throws {
    let model = makeModel()
    clock.set(.tue17, 10, 0)
    model.tick()
    let focus = try #require(model.focus)
    #expect(focus.row.lesson.key == wed9c)
    #expect(focus.moment == nil)
    #expect(model.runningKey == nil)
  }

  @Test("Tageswechsel: der Takt liest neu")
  func tickReadsNewDay() {
    let model = makeModel()
    clock.set(.wed18, 7, 50)
    model.tick()
    #expect(model.runningKey == wed9c)
  }

  @Test("Ohne Stundenplan: keine Stunde, keine Klassen, kein Fehler")
  func withoutTimetable() throws {
    let empty = try makeStore()
    let clock = clock
    let environment = AppEnvironment(
      store: empty, storage: storage, today: { clock.today }, now: { clock.now })
    let model = QuickAccessModel(environment: environment, history: history)
    model.reload()
    #expect(model.focus == nil)
    #expect(model.classes.isEmpty)
    #expect(!model.loadFailed)
  }

  @Test("Klassen: je Klasse ihre laufende oder nächste Stunde")
  func classesWithNextLesson() {
    let model = makeModel()
    #expect(model.classes.map(\.title) == ["8b", "9c"])
    #expect(model.classes.map(\.id) == [tue8b, wed9c])
  }

  // MARK: Angeheftet, Zuletzt geöffnet (FR-23.2)

  @Test("AK-132: Zuletzt Geöffnetes steht vorn, Angeheftetes nur unter „Angeheftet“")
  func pinnedLeavesRecent() throws {
    let first = try assign("Vokabeln.pdf", to: tue8b)
    let second = try assign("Gedicht.pdf", to: wed9c)
    history.noteOpened(first.id)
    history.noteOpened(second.id)
    let model = makeModel()
    #expect(model.recent.map(\.title) == ["Gedicht.pdf", "Vokabeln.pdf"])

    let vocabulary = try #require(model.recent.last)
    model.togglePin(vocabulary)
    #expect(model.isPinned(vocabulary))
    #expect(model.pinned.map(\.title) == ["Vokabeln.pdf"])
    #expect(model.recent.map(\.title) == ["Gedicht.pdf"])

    model.togglePin(vocabulary)
    #expect(model.pinned.isEmpty)
    #expect(model.recent.count == 2)
  }

  @Test("Unbekannte Zuordnungen fehlen, ihre Kennung bleibt gemerkt")
  func unknownLinksAreSkipped() {
    let missing = UUID()
    history.noteOpened(missing)
    let model = makeModel()
    #expect(model.recent.isEmpty)
    #expect(history.history.recent == [missing])
  }

  @Test("Alle acht Plätze belegt: Anheften verdrängt nichts")
  func fullPinsRefuseNinth() throws {
    for index in 1...8 {
      let item = try assign("Blatt \(index).pdf", to: wed9c)
      history.pin(item.id, known: [])
    }
    let ninth = try assign("Blatt 9.pdf", to: wed9c)
    history.noteOpened(ninth.id)
    let model = makeModel()
    #expect(model.isPinnedFull)
    let material = try #require(model.recent.first)
    model.togglePin(material)
    #expect(!model.isPinned(material))
    #expect(model.pinned.count == 8)
  }

  @Test("AK-133: In die laufende Stunde legen ordnet zu, samt Lösung, und öffnet dort")
  func placesInRunningLesson() throws {
    let item = try assign("Gedicht.pdf", to: wed9c)
    try data.setSolution(Fixtures.reference("Gedicht Lösung.pdf", .pdf), forLinkID: item.id)
    history.noteOpened(item.id)
    let model = makeModel()
    let material = try #require(model.recent.first)

    let request = try model.placeInRunningLesson(material)

    let placed = try #require(try data.materialLinkItems(for: tue8b).first)
    #expect(request == .material(linkID: placed.id, key: tue8b))
    #expect(placed.id != item.id)
    #expect(placed.solution?.displayName == "Gedicht Lösung.pdf")
    #expect(try data.materialLinkItems(for: wed9c).map(\.id) == [item.id])
  }

  @Test("Liegt es schon in der laufenden Stunde, wird nur geöffnet")
  func alreadyInRunningLesson() throws {
    let item = try assign("Vokabeln.pdf", to: tue8b)
    history.noteOpened(item.id)
    let model = makeModel()
    let material = try #require(model.recent.first)
    let request = try model.placeInRunningLesson(material)
    #expect(request == .material(linkID: item.id, key: tue8b))
    #expect(try data.materialLinkItems(for: tue8b).count == 1)
  }

  @Test("Läuft keine Stunde mehr, wird nichts zugeordnet")
  func nothingWithoutRunningLesson() throws {
    let item = try assign("Gedicht.pdf", to: wed9c)
    history.noteOpened(item.id)
    let model = makeModel()
    let material = try #require(model.recent.first)
    clock.set(.tue17, 10, 0)
    let request = try model.placeInRunningLesson(material)
    #expect(request == nil)
    #expect(try data.materialLinkItems(for: tue8b).isEmpty)
  }

  // MARK: Suche (FR-23.3)

  @Test("AK-134: „8b eng“ findet Material und Stunden der 8b in Englisch")
  func searchFindsClassAndSubject() throws {
    try assign("Vokabeln.pdf", to: tue8b)
    try assign("Gedicht.pdf", to: wed9c)
    let model = makeModel()
    model.search("8b eng")
    #expect(model.isSearching)
    #expect(model.results.materials.map(\.title) == ["Vokabeln.pdf"])
    #expect(model.results.lessons.first?.id == tue8b)
    #expect(model.results.lessons.allSatisfy { $0.lesson.key.schoolClass == SchoolClass("8b") })
  }

  @Test("Stunden nach Thema")
  func searchFindsTopic() throws {
    try data.setLessonInfo(LessonInfo(topic: "Balladen"), for: wed9c)
    let model = makeModel()
    model.search("ballad")
    #expect(model.results.lessons.map(\.id) == [wed9c])
  }

  @Test("Bereiche nach Namen; der Titel ist übersetzt")
  func searchFindsSection() {
    let model = makeModel()
    let title = AppSection.seatingPlans.title
    #expect(title != "app.section.seatingPlans")
    model.search(title)
    #expect(model.results.sections == [.seatingPlans])
  }

  @Test("Leere Eingabe beendet die Suche")
  func emptyQueryEndsSearch() throws {
    try assign("Vokabeln.pdf", to: tue8b)
    let model = makeModel()
    model.search("vok")
    model.search("  ")
    #expect(!model.isSearching)
    #expect(model.results.isEmpty)
  }

  @Test("Neuer Stand während der Suche: Treffer ziehen nach")
  func reloadRefreshesResults() throws {
    let model = makeModel()
    model.search("vok")
    #expect(model.results.materials.isEmpty)
    try assign("Vokabeln.pdf", to: tue8b)
    model.reload()
    #expect(model.results.materials.map(\.title) == ["Vokabeln.pdf"])
  }

  @Test("Material außerhalb des Suchbereichs (60 Tage zurück) fehlt")
  func searchRange() throws {
    try assign("Alt.pdf", to: Fixtures.key(Fixtures.tue17.adding(days: -61), "8b", "Englisch"))
    try assign("Altbau.pdf", to: Fixtures.key(Fixtures.tue17.adding(days: -60), "8b", "Englisch"))
    let model = makeModel()
    model.search("alt")
    #expect(model.results.materials.map(\.title) == ["Altbau.pdf"])
  }
}

/// Stellbare Uhr der Tests.
@MainActor private final class QuickAccessClock {
  private(set) var today: CalendarDay
  private(set) var now: Date

  init(_ day: CalendarDay, _ hour: Int, _ minute: Int) {
    today = day
    now = Fixtures.date(day, hour, minute)
  }

  func set(_ day: CalendarDay, _ hour: Int, _ minute: Int) {
    today = day
    now = Fixtures.date(day, hour, minute)
  }
}
