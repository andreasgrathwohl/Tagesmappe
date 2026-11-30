import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeReconciler")
struct WorkTimeReconcilerTests {
  private let t = Date(timeIntervalSince1970: 1_800_000_000)

  private func c(_ offset: TimeInterval, id: UUID = UUID(), created: TimeInterval? = nil)
    -> RunningEntryCandidate
  {
    RunningEntryCandidate(
      id: id, start: t.addingTimeInterval(offset),
      createdAt: t.addingTimeInterval(created ?? offset))
  }

  @Test("Zuletzt begonnene läuft weiter")
  func reconcilerKeepsLatestStart() {
    let a = c(0), b = c(600)
    #expect(WorkTimeReconciler.endings(for: [a, b]) == [a.id: b.start])
    let x = c(0), y = c(3600), z = c(7200)
    let result = WorkTimeReconciler.endings(for: [z, x, y])
    #expect(result == [x.id: y.start, y.id: z.start])
  }

  @Test("Gleicher Beginn: createdAt, dann UUID-Text")
  func reconcilerTieBreaksByCreatedAtThenID() {
    let older = c(0, created: 0), newer = c(0, created: 5)
    #expect(WorkTimeReconciler.endings(for: [newer, older]) == [older.id: t])
    let idLow = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let idHigh = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let low = c(0, id: idLow, created: 0), high = c(0, id: idHigh, created: 0)
    #expect(WorkTimeReconciler.endings(for: [high, low]) == [idLow: t])
  }

  @Test("Keiner oder einer: nichts zu tun")
  func reconcilerSingleOrNone() {
    #expect(WorkTimeReconciler.endings(for: []).isEmpty)
    #expect(WorkTimeReconciler.endings(for: [c(0)]).isEmpty)
  }
}
