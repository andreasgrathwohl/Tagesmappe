import Foundation

/// Pause der Arbeitszeit (FR-20.13, ADR-0028). Eine Pause beendet den Eintrag wie „Stoppen“ und kennzeichnet ihn als
/// `WorkTimeOrigin.timerPaused`; „Fortsetzen“ beginnt einen neuen Eintrag derselben Tätigkeit. Was zusammengehört,
/// wird aus den Einträgen gelesen, nicht gespeichert.
public enum WorkTimePause {
  /// So lange (8 h) lässt sich eine Pause fortsetzen; danach gilt die Erfassung als beendet.
  public static let maximumLength: TimeInterval = 28_800

  /// Eine Pause: ab `start`, bis fortgesetzt wurde; `end == nil` = noch offen.
  public struct Interval: Hashable, Sendable {
    public let start: Date
    public let end: Date?

    public init(start: Date, end: Date?) {
      self.start = start
      self.end = end
    }
  }

  /// Die pausierte Erfassung, solange nichts läuft und die Pause nicht älter als `maximumLength` ist. Nachgetragene
  /// Einträge zählen nicht: Wer in der Pause etwas nachträgt, pausiert weiter.
  public static func paused(in entries: [WorkTimeEntry], now: Date) -> WorkTimeEntry? {
    guard let candidate = candidate(in: entries), let end = candidate.end,
      now.timeIntervalSince(end) < maximumLength
    else { return nil }
    return candidate
  }

  /// Wie `paused(in:now:)`, ohne auf die Länge der Pause zu achten.
  public static func candidate(in entries: [WorkTimeEntry]) -> WorkTimeEntry? {
    guard !entries.contains(where: \.isRunning), let last = entries.filter(isTimed).max(by: isBefore),
      last.origin == .timerPaused
    else { return nil }
    return last
  }

  /// Frühere Teile derselben Erfassung, der jüngste zuerst; leer ohne Pause davor.
  public static func earlierParts(of entry: WorkTimeEntry, in entries: [WorkTimeEntry]) -> [WorkTimeEntry] {
    guard isTimed(entry) else { return [] }
    let before = entries.filter { isTimed($0) && isBefore($0, entry) }.sorted { isBefore($1, $0) }
    var parts: [WorkTimeEntry] = []
    var next = entry
    for part in before {
      guard isContinued(part, by: next) else { break }
      parts.append(part)
      next = part
    }
    return parts
  }

  /// Pausen nach Kennung des Eintrags, der in die Pause ging; dazu die noch offene.
  public static func intervals(in entries: [WorkTimeEntry], now: Date) -> [UUID: Interval] {
    let timed = entries.filter(isTimed).sorted(by: isBefore)
    var result: [UUID: Interval] = [:]
    for (part, next) in zip(timed, timed.dropFirst()) where isContinued(part, by: next) {
      if let end = part.end { result[part.id] = Interval(start: end, end: next.start) }
    }
    if let open = paused(in: entries, now: now), let end = open.end {
      result[open.id] = Interval(start: end, end: nil)
    }
    return result
  }

  // MARK: - Hilfen

  private static func isTimed(_ entry: WorkTimeEntry) -> Bool { entry.origin != .manual }

  /// Dieselbe Ordnung wie `WorkTimeReconciler`.
  private static func isBefore(_ a: WorkTimeEntry, _ b: WorkTimeEntry) -> Bool {
    (a.start, a.createdAt, a.id.uuidString) < (b.start, b.createdAt, b.id.uuidString)
  }

  /// Ging `part` in die Pause, und setzt `next` dieselbe Tätigkeit für dieselbe Klasse fort?
  private static func isContinued(_ part: WorkTimeEntry, by next: WorkTimeEntry) -> Bool {
    guard part.origin == .timerPaused, let end = part.end else { return false }
    let gap = next.start.timeIntervalSince(end)
    return gap >= 0 && gap < maximumLength && part.activity == next.activity
      && part.schoolClass == next.schoolClass && part.subject == next.subject
  }
}

/// Eine Erfassung samt ihren früheren Teilen: seit wann, wie lange gearbeitet, wie lange pausiert.
public struct WorkTimeSession: Hashable, Sendable {
  /// Der laufende oder zuletzt pausierte Teil.
  public let current: WorkTimeEntry
  /// Kennung des ersten Teils; bleibt über alle Pausen gleich.
  public let id: UUID
  /// Beginn des ersten Teils.
  public let start: Date
  /// Gearbeitete Sekunden vor `current`.
  public let earlierSeconds: TimeInterval
  /// Beendete Pausen in Sekunden.
  public let pauseSeconds: TimeInterval

  public init(current: WorkTimeEntry, entries: [WorkTimeEntry]) {
    let parts = WorkTimePause.earlierParts(of: current, in: entries)
    self.current = current
    id = parts.last?.id ?? current.id
    start = parts.last?.start ?? current.start
    earlierSeconds = parts.reduce(0) { $0 + $1.duration(now: $1.start) }
    pauseSeconds = max(0, current.start.timeIntervalSince(start) - earlierSeconds)
  }

  /// Gearbeitete Sekunden bis `now`; bei einer Pause steht die Zahl.
  public func workedSeconds(now: Date) -> TimeInterval { earlierSeconds + current.duration(now: now) }
}
