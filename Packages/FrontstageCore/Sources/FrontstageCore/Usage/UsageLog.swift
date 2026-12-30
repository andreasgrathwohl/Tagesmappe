import Foundation

/// Eine abgeschlossene Woche, die gesendet werden soll. `id` ist zufällig, entsteht je Woche neu und bleibt bei einer
/// Wiederholung gleich, damit der Dienst nicht doppelt zählt.
public struct UsageBatch: Codable, Equatable, Sendable, Identifiable {
  public let id: UUID
  public let week: UsageWeek
  public let counts: [String: UsageBand]
}

/// Zähler dieses Geräts, je Kalenderwoche. Reine Rechnung; gespeichert wird in der App und nur nach Zustimmung.
public struct UsageLog: Codable, Equatable, Sendable {
  /// Ältere Wochen verfallen ungesendet.
  public static let maxWeeksBack = 2

  private struct Entry: Codable, Equatable {
    var week: UsageWeek
    var counts: [String: Int]
    var batchID: UUID?
  }

  private var entries: [Entry] = []
  /// Jüngste Woche, die der Dienst angenommen hat. Fällt das Gerät zurück (Uhr, Zeitzone), zählt sie nicht noch einmal.
  private var lastSentWeek: UsageWeek?

  public init() {}

  public var isEmpty: Bool { entries.isEmpty && lastSentWeek == nil }

  public mutating func record(_ metric: UsageMetric, in week: UsageWeek) {
    if let lastSentWeek, week <= lastSentWeek { return }
    if !entries.contains(where: { $0.week == week }) { entries.append(Entry(week: week, counts: [:])) }
    guard let index = entries.firstIndex(where: { $0.week == week }) else { return }
    let count = entries[index].counts[metric.rawValue, default: 0]
    // Über „10+“ hinaus muss das Gerät nichts wissen.
    entries[index].counts[metric.rawValue] = metric.isOncePerWeek ? 1 : min(count + 1, 10)
  }

  /// Stufen einer Woche, für „Das wird gesendet“.
  public func bands(in week: UsageWeek) -> [UsageMetric: UsageBand] {
    guard let entry = entries.first(where: { $0.week == week }) else { return [:] }
    var bands: [UsageMetric: UsageBand] = [:]
    for (name, count) in entry.counts {
      if let metric = UsageMetric(rawValue: name) { bands[metric] = UsageBand(count: count) }
    }
    return bands
  }

  /// Abgeschlossene, noch nicht gesendete Wochen, älteste zuerst.
  public func waitingWeeks(before current: UsageWeek) -> [UsageWeek] {
    entries.map(\.week).filter { (1...Self.maxWeeksBack).contains($0.weeks(until: current)) }.sorted()
  }

  /// Abgeschlossene Wochen, älteste zuerst. Verwirft dabei zu alte Wochen und solche in der Zukunft (die Uhr des Geräts
  /// ging vor).
  public mutating func due(at current: UsageWeek, makeID: () -> UUID = { UUID() }) -> [UsageBatch] {
    entries.removeAll { !(0...Self.maxWeeksBack).contains($0.week.weeks(until: current)) }
    entries.sort { $0.week < $1.week }
    var batches: [UsageBatch] = []
    for index in entries.indices where entries[index].week < current {
      let id = entries[index].batchID ?? makeID()
      entries[index].batchID = id
      batches.append(
        UsageBatch(id: id, week: entries[index].week, counts: entries[index].counts.compactMapValues { UsageBand(count: $0) }))
    }
    return batches
  }

  /// Entfernt eine Woche. `wasAccepted` nur, wenn der Dienst sie gezählt hat: Eine wegen vorgehender Uhr abgelehnte Woche
  /// darf das Zählen nicht bis zu ihrem Datum sperren.
  public mutating func remove(batch id: UUID, wasAccepted: Bool) {
    guard let week = entries.first(where: { $0.batchID == id })?.week else { return }
    entries.removeAll { $0.batchID == id }
    if wasAccepted { lastSentWeek = max(lastSentWeek ?? week, week) }
  }
}
