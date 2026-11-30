import Foundation

/// Das Nötigste einer laufenden Erfassung für den Abgleich.
public struct RunningEntryCandidate: Hashable, Sendable {
  public let id: UUID
  public let start: Date
  public let createdAt: Date

  public init(id: UUID, start: Date, createdAt: Date) {
    self.id = id
    self.start = start
    self.createdAt = createdAt
  }
}

/// Nach dem Abgleich zweier Geräte darf höchstens eine Erfassung laufen. Die Regel ist
/// deterministisch, damit beide Geräte gleich entscheiden.
public enum WorkTimeReconciler {
  /// id → neues Ende für jede laufende Erfassung, die beendet werden muss; leer bei höchstens einer.
  /// Sortiert nach (Beginn, createdAt, UUID-Text); jede außer der letzten endet beim Beginn
  /// ihrer Nachfolgerin.
  public static func endings(for running: [RunningEntryCandidate]) -> [UUID: Date] {
    guard running.count > 1 else { return [:] }
    let sorted = running.sorted {
      ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString)
    }
    var result: [UUID: Date] = [:]
    for (index, candidate) in sorted.dropLast().enumerated() {
      result[candidate.id] = sorted[index + 1].start
    }
    return result
  }
}
