import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// Zeilen der Befehlspalette am Mac (FR-23.4): Gruppen, Vorwahl, Handgriffe und Auswahl mit den Pfeiltasten.
@MainActor @Suite struct QuickAccessRowsTests {
  private let data: DataStore
  private let history: QuickAccessHistoryStore
  private let tue8b = Fixtures.key(.tue17, "8b", "Englisch")
  private let wed9c = Fixtures.key(.wed18, "9c", "Deutsch")

  init() throws {
    data = try makeStore()
    history = QuickAccessHistoryStore(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Englisch"), Fixtures.entry(.wednesday, 1, "9c", "Deutsch")])
  }

  /// Dienstag 8:40: Die 8b hat Englisch.
  private func makeModel() -> QuickAccessModel {
    let clock = QuickAccessClock(.tue17, 8, 40)
    let environment = AppEnvironment(
      store: data, storage: FakeStorage(), today: { clock.today }, now: { clock.now })
    let model = QuickAccessModel(environment: environment, history: history)
    model.reload()
    return model
  }

  @discardableResult private func assign(_ name: String, to key: LessonKey) throws -> MaterialLinkItem {
    try data.assignItem(Fixtures.reference(name, .pdf), to: key, at: nil)
  }

  private func rowGroups(
    _ model: QuickAccessModel, query: String = "", commands: QuickAccessRows.Commands = QuickAccessRows.Commands()
  ) -> [QuickAccessRowGroup] {
    model.search(query)
    return QuickAccessRows.groups(model: model, query: query, commands: commands)
  }

  @Test("AK-150: Vorgewählt ist das erste Material der laufenden Stunde")
  func firstRowIsRunningMaterial() throws {
    let item = try assign("Vokabeln.pdf", to: tue8b)
    let groups = rowGroups(makeModel())
    let selected = try #require(QuickAccessRows.selection(nil, in: groups))
    #expect(selected.title == "Vokabeln.pdf")
    #expect(selected.action == .open(.material(linkID: item.id, key: tue8b)))
    #expect(groups.first?.rows.map(\.id).suffix(2) == ["focus.board", "focus.lesson"])
  }

  @Test("Material der laufenden Stunde steht nicht noch einmal unter „Zuletzt geöffnet“")
  func recentSkipsShownMaterial() throws {
    let shown = try assign("Vokabeln.pdf", to: tue8b)
    let other = try assign("Gedicht.pdf", to: wed9c)
    history.noteOpened(other.id)
    history.noteOpened(shown.id)
    let recent = try #require(rowGroups(makeModel()).first { $0.id == "recent" })
    #expect(recent.rows.map(\.title) == ["Gedicht.pdf"])
  }

  @Test("Leere Gruppen fehlen; Klassenbildschirm nur mit Bildschirm")
  func emptyGroupsAreLeftOut() {
    let model = makeModel()
    #expect(rowGroups(model).map(\.id) == ["focus", "classes"])
    let withScreen = rowGroups(model, commands: QuickAccessRows.Commands(hasSecondScreen: true))
    #expect(withScreen.map(\.id) == ["focus", "commands", "classes"])
  }

  @Test("Läuft die Uhr, stehen Pausieren und Stoppen statt Starten da, in der Pause Fortsetzen")
  func runningClockOffersStop() throws {
    let activities = Array(WorkActivity.allCases.prefix(3))
    let running = try #require(activities.first)
    let model = makeModel()
    let idle = rowGroups(model, commands: QuickAccessRows.Commands(startable: activities))
    #expect(idle.first { $0.id == "commands" }?.rows.map(\.action) == [.chooseWork])
    let busy = rowGroups(model, commands: QuickAccessRows.Commands(running: running, startable: activities))
    #expect(busy.first { $0.id == "commands" }?.rows.map(\.action) == [.pauseWork, .stopWork])
    let resting = rowGroups(model, commands: QuickAccessRows.Commands(paused: running, startable: activities))
    #expect(resting.first { $0.id == "commands" }?.rows.map(\.action) == [.resumeWork, .stopWork])
  }

  @Test("AK-151: „Arbeitszeit starten“ als Suchtext zeigt die Tätigkeiten")
  func searchFindsActivities() {
    let activities = Array(WorkActivity.allCases.prefix(3))
    let query = String(localized: "quickAccess.workTime.start")
    let found = rowGroups(makeModel(), query: query, commands: QuickAccessRows.Commands(startable: activities))
    let actions = found.first { $0.id == "commands" }?.rows.map(\.action) ?? []
    #expect(Set(actions) == Set(activities.map { QuickAccessAction.startWork($0) }))
  }

  @Test("Suche: Material vor Stunden, Bereiche mit Kürzel")
  func searchGroups() throws {
    try assign("Vokabeln.pdf", to: tue8b)
    let model = makeModel()
    #expect(rowGroups(model, query: "8b").map(\.id) == ["materials", "lessons"])
    let section = try #require(rowGroups(model, query: AppSection.seatingPlans.title).first { $0.id == "sections" })
    #expect(section.rows.first?.action == .show(.seatingPlans))
    #expect(section.rows.first?.shortcut == "⌘5")
  }

  @Test("Treffer: Wortanfänge der Eingabe sind fett, auch über Umlaute und ß hinweg")
  func highlightsMatches() {
    func bold(_ title: String, _ query: String) -> [String] {
      let parts = QuickAccessRows.titleParts(title, query: query)
      #expect(parts.map(\.text).joined() == title)
      return parts.filter(\.isMatch).map(\.text)
    }
    #expect(bold("8b · Englisch", "8b eng") == ["8b", "Eng"])
    #expect(bold("Übungen.docx", "ubu") == ["Übu"])
    #expect(bold("Straße.pdf", "strass") == ["Straß"])
    #expect(bold("Gedicht.pdf", "") == [])
  }

  @Test("Kein Treffer: keine Gruppe, keine Auswahl")
  func noHits() {
    let empty = rowGroups(makeModel(), query: "xyzxyz")
    #expect(empty.isEmpty)
    #expect(QuickAccessRows.selection(nil, in: empty) == nil)
    #expect(QuickAccessRows.selection(nil, movedBy: 1, in: empty) == nil)
  }

  @Test("↑ und ↓ laufen über Gruppen hinweg und bleiben an den Enden stehen")
  func arrowsStopAtEnds() throws {
    let groups = rowGroups(makeModel())
    let ids = groups.flatMap(\.rows).map(\.id)
    let first = try #require(ids.first)
    let last = try #require(ids.last)
    #expect(QuickAccessRows.selection(first, movedBy: -1, in: groups)?.id == first)
    #expect(QuickAccessRows.selection(last, movedBy: 1, in: groups)?.id == last)
    #expect(QuickAccessRows.selection(first, movedBy: 2, in: groups)?.id == ids[2])
    // Eine Wahl, die es nach neuer Eingabe nicht mehr gibt, fällt auf die erste Zeile zurück.
    #expect(QuickAccessRows.selection("weg", in: groups)?.id == first)
  }
}
