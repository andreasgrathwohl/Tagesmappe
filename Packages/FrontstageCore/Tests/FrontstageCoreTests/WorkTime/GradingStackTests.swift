import Foundation
import Testing
@testable import FrontstageCore

@Suite("GradingStack")
struct GradingStackTests {
  private let start = Date(timeIntervalSince1970: 1_790_000_000)

  private func entry(_ id: UUID, minutes: Double, offset: Double = 0) -> WorkTimeEntry {
    let begin = start.addingTimeInterval(offset * 60)
    return WorkTimeEntry(
      id: id, start: begin, end: begin.addingTimeInterval(minutes * 60), activity: .grading, createdAt: begin)
  }

  @Test("7 von 28 Heften in 35 Minuten: noch 105 Minuten")
  func remainingTimeFollowsOwnPace() {
    let ids = [UUID(), UUID()]
    var stack = GradingStack(schoolClassText: "8b", total: 28, createdAt: start)
    ids.forEach { stack.attach(entryID: $0) }
    stack.attach(entryID: ids[0])  // doppelt zählt nicht
    let entries = [entry(ids[0], minutes: 20), entry(ids[1], minutes: 15, offset: 60), entry(UUID(), minutes: 99)]
    #expect(stack.remainingTime(entries: entries, now: start) == nil)
    for _ in 0..<7 { stack.markDone() }
    // Benannter Wert: Swift 6.4.2 stürzt bei `#expect` mit einem optionalen `Double` gegen einen Rechenausdruck ab.
    let expected: TimeInterval = 6300  // 105 Minuten
    #expect(stack.elapsed(entries: entries, now: start) == 35 * 60)
    #expect(stack.remainingTime(entries: entries, now: start) == expected)
    // Eintrag gelöscht: keine Zeit, keine Aussage.
    #expect(stack.remainingTime(entries: [], now: start) == nil)
  }

  @Test func countStaysWithinBounds() {
    var stack = GradingStack(schoolClassText: nil, total: 2, createdAt: start)
    stack.undoDone()
    #expect(stack.done == 0)
    for _ in 0..<5 { stack.markDone() }
    #expect(stack.done == 2)
    #expect(stack.isFinished)
    #expect(stack.remaining == 0)
    #expect(GradingStack(schoolClassText: nil, total: 0, createdAt: start).total == 1)
    #expect(GradingStack(schoolClassText: nil, total: 9_999, createdAt: start).total == 500)
  }

  @Test("Ein Schnappschuss der Vorversion ohne Stapelfelder bleibt lesbar")
  func snapshotWithoutStackFieldsDecodes() throws {
    let json = """
      {"running":{"id":"00000000-0000-0000-0000-000000000001","activityRaw":"grading","start":"2026-11-30T09:00:00Z"},
      "todayMinutes":1,"weekMinutes":2,"weekTargetMinutes":3,"quickActivities":[],"updatedAt":"2026-11-30T09:00:00Z"}
      """
    let snapshot = try #require(WorkTimeSnapshot.decoded(from: Data(json.utf8)))
    #expect(snapshot.running?.stackDone == nil)
    var changed = snapshot
    changed.running?.stackDone = 3
    changed.running?.stackTotal = 28
    #expect(WorkTimeSnapshot.decoded(from: try changed.encoded()) == changed)
  }
}
