import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// Laufende Stunde für die Menüleiste (UI-29.4, FR-4.3): Klasse, Restzeit und „Danach“.
@MainActor @Suite struct LessonStatusSourceTests {
  private let data: DataStore

  init() throws {
    data = try makeStore()
  }

  private func seedTuesday() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.tuesday, 3, "9c", "Englisch"), Fixtures.entry(.tuesday, 4, "10a", "Deutsch"),
      ])
  }

  @Test("Während der Stunde: Klasse, Fach, Restzeit und die Stunde danach")
  func currentDuringLesson() throws {
    try seedTuesday()
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    let current = try #require(source.current)
    #expect(current.label == "9c")
    #expect(current.subject == "Englisch")
    #expect(current.remainingMinutes == 25)
    #expect(current.next == "10a Deutsch")
    #expect(current.key == Fixtures.key(.tue17, "9c", "Englisch"))
  }

  @Test("In der Pause und nach der letzten Stunde: nichts")
  func nilInBreak() throws {
    try seedTuesday()
    let source = LessonStatusSource()
    source.bind(store: data)
    // Zwischen Stunde 3 (bis 10:25) und 4 (ab 10:30).
    source.refresh(now: Fixtures.date(.tue17, 10, 27))
    #expect(source.current == nil)
    source.refresh(now: Fixtures.date(.tue17, 14, 0))
    #expect(source.current == nil)
  }

  @Test("Eine laufende Stunde, die danach endet, wird nach dem Ende wieder leer")
  func clearsAfterLessonEnds() throws {
    try seedTuesday()
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    #expect(source.current != nil)
    source.refresh(now: Fixtures.date(.tue17, 10, 25))
    #expect(source.current == nil)
  }

  @Test("Ohne Speicher: nichts, kein Absturz")
  func nilWithoutStore() {
    let source = LessonStatusSource()
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    #expect(source.current == nil)
  }

  @Test("Ausgefallene Stunde läuft nicht und ist auch nicht „Danach“")
  func cancelledLessonIsSkipped() throws {
    try seedTuesday()
    try data.markCancelled(Fixtures.key(.tue17, "9c", "Englisch"))
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    #expect(source.current == nil)
  }

  @Test("Ist die nächste Stunde ausgefallen, gibt es kein „Danach“")
  func cancelledNextLessonIsNotNext() throws {
    try seedTuesday()
    try data.markCancelled(Fixtures.key(.tue17, "10a", "Deutsch"))
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    let current = try #require(source.current)
    #expect(current.label == "9c")
    #expect(current.next == nil)
  }

  @Test("„Stunde zeigen“: Bereichs- und Bühnenwunsch sind getrennt und je genau einmal abholbar")
  func requestsAreSeparateAndTakenOnce() throws {
    try seedTuesday()
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    let before = source.stageRequestID
    source.requestStage()
    #expect(source.stageRequestID == before + 1)
    let today = Fixtures.tue17
    // Der Bereichswunsch lässt den Bühnenwunsch unberührt (und umgekehrt).
    #expect(source.takePendingSection())
    #expect(!source.takePendingSection())
    #expect(source.takePendingStage(today: today) == Fixtures.key(.tue17, "9c", "Englisch"))
    #expect(source.takePendingStage(today: today) == nil)
  }

  @Test("Ein Bühnenwunsch für einen anderen Tag ist veraltet und wird verworfen")
  func staleStageRequestIsDropped() throws {
    try seedTuesday()
    let source = LessonStatusSource()
    source.bind(store: data)
    source.refresh(now: Fixtures.date(.tue17, 10, 0))
    source.requestStage()
    let otherDay = Fixtures.wed18
    #expect(source.takePendingStage(today: otherDay) == nil)
    #expect(source.takePendingStage(today: Fixtures.tue17) == nil)
  }
}
