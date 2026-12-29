import Foundation

/// Korrekturstapel (FR-20.11): Klasse, Anzahl der Hefte und wie viele fertig sind. Bewusst nur Zahlen – keine Namen,
/// keine Noten, kein Freitext je Heft (ADR-0021). Bleibt auf dem Gerät und wird nicht abgeglichen.
///
/// Die Zeit steht nicht im Stapel, sondern kommt aus den Einträgen, die er gestartet hat. So stimmt sie auch, wenn am
/// iPad gestoppt oder ein Eintrag später berichtigt wurde.
public struct GradingStack: Codable, Hashable, Sendable, Identifiable {
  public static let totalRange = 1...500

  public let id: UUID
  public let schoolClassText: String?
  public private(set) var total: Int
  public private(set) var done: Int
  public private(set) var entryIDs: [UUID]
  public let createdAt: Date

  /// `total` wird auf 1…500 begrenzt.
  public init(id: UUID = UUID(), schoolClassText: String?, total: Int, createdAt: Date) {
    self.id = id
    self.schoolClassText = schoolClassText
    self.total = min(max(total, Self.totalRange.lowerBound), Self.totalRange.upperBound)
    self.done = 0
    self.entryIDs = []
    self.createdAt = createdAt
  }

  public var remaining: Int { max(0, total - done) }
  public var isFinished: Bool { remaining == 0 }

  public mutating func markDone() { done = min(total, done + 1) }
  public mutating func undoDone() { done = max(0, done - 1) }

  /// Merkt sich einen Eintrag, dessen Zeit zum Stapel gehört.
  public mutating func attach(entryID: UUID) {
    if !entryIDs.contains(entryID) { entryIDs.append(entryID) }
  }

  /// Zeit aller Einträge des Stapels in Sekunden; eine laufende Erfassung zählt bis `now`.
  public func elapsed(entries: [WorkTimeEntry], now: Date) -> TimeInterval {
    let ids = Set(entryIDs)
    return entries.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.duration(now: now) }
  }

  /// Zeit je fertigem Heft mal offene Hefte; `nil` ohne fertiges Heft oder ohne erfasste Zeit.
  public func remainingTime(entries: [WorkTimeEntry], now: Date) -> TimeInterval? {
    let spent = elapsed(entries: entries, now: now)
    guard done > 0, spent > 0 else { return nil }
    return spent / Double(done) * Double(remaining)
  }
}
