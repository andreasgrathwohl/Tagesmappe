import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

@MainActor @Suite struct SyncMergeTriggerTests {
  private let store: DataStore
  private let key = LessonKey(
    date: tue17, schoolClass: SchoolClass("8a"), subject: Subject("Englisch"), ordinal: 1)

  init() throws {
    store = try makeStore()
  }

  /// Legt denselben Ausfall zweimal an, wie nach dem Abgleich zweier Geräte.
  private func insertDuplicateCancellations() throws {
    store.insertChangeRecord(.cancellation(key, .manual))
    store.insertChangeRecord(.cancellation(key, .manual))
    try store.modelContext.save()
    #expect(try store.scheduleChanges().count == 2)
  }

  @Test("Fernänderung führt nach der Entprellzeit zusammen")
  func remoteChangeMergesAfterDebounce() async throws {
    try insertDuplicateCancellations()
    let trigger = SyncMergeTrigger(store: store, debounce: .milliseconds(50))
    trigger.remoteChangeReceived()
    trigger.remoteChangeReceived()
    try await Task.sleep(for: .milliseconds(300))
    #expect(try store.scheduleChanges().count == 1)
  }

  /// Final-Review I-1: Ein iCloud-Import (Start oder Stopp am anderen Gerät) ergibt keinen Plan zum
  /// Zusammenführen; die Oberfläche muss trotzdem neu lesen.
  @Test("Fernänderung ohne Doppelte erhöht revision nach der Entprellzeit")
  func remoteChangeBumpsRevisionWithoutDuplicates() async throws {
    let revision = store.revision
    let trigger = SyncMergeTrigger(store: store, debounce: .milliseconds(50))
    trigger.remoteChangeReceived()
    try await Task.sleep(for: .milliseconds(300))
    #expect(store.revision > revision)
  }

  @Test("Vordergrund erhöht revision auch ohne Doppelte")
  func becomingActiveBumpsRevision() {
    let revision = store.revision
    let trigger = SyncMergeTrigger(store: store, debounce: .seconds(30))
    trigger.sceneDidBecomeActive()
    #expect(store.revision > revision)
  }

  @Test("Fernänderung führt nicht vor Ablauf der Entprellzeit zusammen")
  func remoteChangeWaitsForDebounce() async throws {
    try insertDuplicateCancellations()
    let trigger = SyncMergeTrigger(store: store, debounce: .seconds(30))
    trigger.remoteChangeReceived()
    try await Task.sleep(for: .milliseconds(100))
    #expect(try store.scheduleChanges().count == 2)
    trigger.stop()
  }

  /// Regression (CI-Absturz „signal trap“): Die Wartezeit hielt einen verworfenen Auslöser fest, der dann
  /// auf dem Kontext eines schon freigegebenen Containers zusammenführte.
  @Test("Verworfener Auslöser lebt nach einer Fernänderung nicht weiter und führt nicht zusammen")
  func droppedTriggerDoesNotMergeLater() async throws {
    try insertDuplicateCancellations()
    var trigger: SyncMergeTrigger? = SyncMergeTrigger(store: store, debounce: .milliseconds(50))
    weak var released = trigger
    trigger?.remoteChangeReceived()
    trigger = nil
    #expect(released == nil)
    try await Task.sleep(for: .milliseconds(300))
    #expect(try store.scheduleChanges().count == 2)
  }

  @Test("Vordergrund führt sofort zusammen")
  func becomingActiveMergesImmediately() throws {
    try insertDuplicateCancellations()
    let trigger = SyncMergeTrigger(store: store, debounce: .seconds(30))
    trigger.sceneDidBecomeActive()
    #expect(try store.scheduleChanges().count == 1)
  }

  @Test("Start führt einmal zusammen")
  func startMergesOnce() throws {
    try insertDuplicateCancellations()
    let trigger = SyncMergeTrigger(store: store, debounce: .seconds(30))
    trigger.start()
    #expect(try store.scheduleChanges().count == 1)
    trigger.stop()
  }
}
