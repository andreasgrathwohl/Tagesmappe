import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// „Letzte Stunde“ auf der Stundenbühne (UI-35).
@MainActor @Suite struct LastLessonTests {
  private let data: DataStore
  private let storage = FakeStorage()
  private let tue24 = Fixtures.key(.tue24, "8b", "Englisch")

  init() throws {
    data = try makeStore()
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Englisch"), Fixtures.entry(.wednesday, 1, "8b", "Deutsch")])
  }

  @Test("AK-136: Material der vorigen Stunde derselben Klasse im selben Fach")
  func previousLessonMaterial() throws {
    let item = try data.assignItem(
      Fixtures.reference("Vokabeln.pdf", .pdf), to: Fixtures.key(.tue17, "8b", "Englisch"), at: nil)
    _ = try data.assignItem(
      Fixtures.reference("Gedicht.pdf", .pdf), to: Fixtures.key(.wed18, "8b", "Deutsch"), at: nil)
    let last = try #require(LastLesson.load(before: tue24, store: data, storage: storage))
    #expect(last.lesson.key.date == Fixtures.tue17)
    #expect(last.materials.map(\.id) == [item.id])
  }

  @Test("Ausgefallene Stunden zählen nicht")
  func skipsCancelled() throws {
    let item = try data.assignItem(
      Fixtures.reference("Vokabeln.pdf", .pdf),
      to: Fixtures.key(Fixtures.tue17.adding(days: -7), "8b", "Englisch"), at: nil)
    try data.markCancelled(Fixtures.key(.tue17, "8b", "Englisch"))
    let last = try #require(LastLesson.load(before: tue24, store: data, storage: storage))
    #expect(last.materials.map(\.id) == [item.id])
  }

  @Test("Ohne Material an der vorigen Stunde: nichts")
  func withoutMaterial() {
    #expect(LastLesson.load(before: tue24, store: data, storage: storage) == nil)
  }
}
