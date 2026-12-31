import Foundation
import FrontstageCore
import Observation

/// Korrekturstapel dieses Geräts (FR-20.11). Liegt in `UserDefaults` und wird nicht abgeglichen (ADR-0025): Ein
/// abgeglichenes Modell wäre nur noch additiv änderbar. Gespeichert werden Klasse und Anzahl, nie Namen oder Noten.
@MainActor @Observable final class GradingStackStore {
  static let shared = GradingStackStore(defaults: .standard)
  static let defaultsKey = "workTime.gradingStacks"

  /// Zuletzt angelegter zuerst.
  private(set) var stacks: [GradingStack]

  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    let data = defaults.data(forKey: Self.defaultsKey)
    stacks = data.flatMap { try? JSONDecoder().decode([GradingStack].self, from: $0) } ?? []
  }

  @discardableResult
  func add(schoolClassText: String?, total: Int, at date: Date) -> GradingStack {
    let stack = GradingStack(
      schoolClassText: WorkTimeModel.cleaned(schoolClassText), total: total, createdAt: date)
    stacks.insert(stack, at: 0)
    save()
    UsageRecorder.shared.record(.gradingStackAdd)
    return stack
  }

  func remove(id: UUID) {
    stacks.removeAll { $0.id == id }
    save()
  }

  func attach(entryID: UUID, to id: UUID) { change(id) { $0.attach(entryID: entryID) } }
  func markDone(id: UUID) { change(id) { $0.markDone() } }
  func undoDone(id: UUID) { change(id) { $0.undoDone() } }

  /// Stapel, zu dem ein Eintrag gehört; `nil` ohne Eintrag oder wenn keiner passt.
  func stack(forEntry entryID: UUID?) -> GradingStack? {
    guard let entryID else { return nil }
    return stacks.first { $0.entryIDs.contains(entryID) }
  }

  /// Ein inzwischen gelöschter Stapel ändert nichts.
  private func change(_ id: UUID, _ action: (inout GradingStack) -> Void) {
    guard let index = stacks.firstIndex(where: { $0.id == id }) else { return }
    action(&stacks[index])
    save()
  }

  private func save() {
    guard let data = try? JSONEncoder().encode(stacks) else { return }
    defaults.set(data, forKey: Self.defaultsKey)
  }
}
