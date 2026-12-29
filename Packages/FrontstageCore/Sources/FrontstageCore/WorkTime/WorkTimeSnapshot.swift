import Foundation

/// Stand der Arbeitszeit für Widget und Live-Aktivität (FR-20.7). Wird im App-Prozess berechnet und
/// als JSON in die Gruppen-`UserDefaults` geschrieben; Erweiterungen lesen nur.
public struct WorkTimeSnapshot: Codable, Hashable, Sendable {
  /// Die laufende Erfassung, soweit Widget und Live-Aktivität sie brauchen.
  public struct Running: Codable, Hashable, Sendable {
    public var id: UUID
    public var activityRaw: String
    public var start: Date
    public var schoolClassText: String?
    /// Fertige und alle Hefte, wenn die Erfassung zu einem Korrekturstapel gehört (FR-20.11).
    public var stackDone: Int?
    public var stackTotal: Int?

    public init(
      id: UUID, activityRaw: String, start: Date, schoolClassText: String?, stackDone: Int? = nil,
      stackTotal: Int? = nil
    ) {
      self.id = id
      self.activityRaw = activityRaw
      self.start = start
      self.schoolClassText = schoolClassText
      self.stackDone = stackDone
      self.stackTotal = stackTotal
    }
  }

  public var running: Running?
  /// Heute, ohne die laufende Erfassung, mit Unterricht von heute.
  public var todayMinutes: Int
  /// Mo–So der Woche von `now`, ohne die laufende Erfassung.
  public var weekMinutes: Int
  public var weekTargetMinutes: Int
  /// Rohwerte von `WorkActivity`, höchstens 4.
  public var quickActivities: [String]
  public var updatedAt: Date

  /// Schlüssel in den Gruppen-`UserDefaults`.
  public static let defaultsKey = "workTime.snapshot"

  public init(
    running: Running?, todayMinutes: Int, weekMinutes: Int, weekTargetMinutes: Int,
    quickActivities: [String], updatedAt: Date
  ) {
    self.running = running
    self.todayMinutes = todayMinutes
    self.weekMinutes = weekMinutes
    self.weekTargetMinutes = weekTargetMinutes
    self.quickActivities = quickActivities
    self.updatedAt = updatedAt
  }

  /// Berechnet den Schnappschuss. Unterricht zählt nur bei `settings.countsTeaching`.
  public static func make(
    entries: [WorkTimeEntry], teaching: [TeachingSession], settings: WorkTimeSettings,
    year: WorkTimeYearTarget?, now: Date, calendar: Calendar
  ) -> WorkTimeSnapshot {
    let today = CalendarDay(now, calendar: calendar)
    let monday = today.mondayOfWeek
    let sunday = monday.adding(days: 6)

    // Nur beendete Einträge; die laufende Erfassung zählt bewusst nicht mit (die Anzeige tickt selbst).
    var todayMinutes = 0
    var weekMinutes = 0
    for entry in entries {
      guard let end = entry.end else { continue }
      for slice in WorkTimeSlicer.slices(start: entry.start, end: end, calendar: calendar) {
        let minutes = Int(slice.minutes.rounded())
        if slice.day >= monday && slice.day <= sunday { weekMinutes += minutes }
        if slice.day == today { todayMinutes += minutes }
      }
    }
    if settings.countsTeaching {
      for session in teaching where session.minutes > 0 {
        if session.day >= monday && session.day <= sunday { weekMinutes += session.minutes }
        if session.day == today { todayMinutes += session.minutes }
      }
    }

    // Bei mehreren laufenden (vor dem Abgleich möglich) gilt die zuletzt gestartete; bei gleichem Beginn
    // dieselbe Ordnung wie in der App (ADR-0017): Anlagezeit, dann Kennung.
    let runningEntry = entries.filter { $0.isRunning }.max {
      ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString)
    }
    let running = runningEntry.map {
      Running(
        id: $0.id, activityRaw: $0.activity.rawValue, start: $0.start,
        schoolClassText: $0.schoolClassText)
    }

    let quick = WorkTimeQuickActivities.top(
      entries: entries, countsTeaching: settings.countsTeaching, now: now, calendar: calendar,
      limit: 4)

    return WorkTimeSnapshot(
      running: running, todayMinutes: todayMinutes, weekMinutes: weekMinutes,
      weekTargetMinutes: WorkTimeBalance.targetMinutes(
        from: monday, through: sunday, year: year, settings: settings),
      quickActivities: quick.map(\.rawValue), updatedAt: now)
  }

  public func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(self)
  }

  /// `nil` bei fehlenden oder unlesbaren Daten (frische Installation, neuere Fassung); wirft nie.
  public static func decoded(from data: Data?) -> WorkTimeSnapshot? {
    guard let data else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try? decoder.decode(WorkTimeSnapshot.self, from: data)
  }
}

/// Tätigkeiten für die Schnellstart-Knöpfe.
public enum WorkTimeQuickActivities {
  /// Meistgenutzt der letzten 30 Tage nach Minuten (beendete Einträge), ohne `.teaching`, wenn
  /// Unterricht berechnet wird; Gleichstand in `WorkActivity.allCases`-Reihenfolge; aufgefüllt in
  /// Listenreihenfolge bis `limit`.
  public static func top(
    entries: [WorkTimeEntry], countsTeaching: Bool, now: Date, calendar: Calendar, limit: Int
  ) -> [WorkActivity] {
    let candidates = WorkActivity.allCases.filter { !(countsTeaching && $0 == .teaching) }
    guard let from = calendar.date(byAdding: .day, value: -30, to: now) else {
      return Array(candidates.prefix(limit))
    }
    var seconds: [WorkActivity: TimeInterval] = [:]
    for entry in entries {
      guard let end = entry.end, entry.start >= from, entry.start <= now else { continue }
      seconds[entry.activity, default: 0] += max(0, end.timeIntervalSince(entry.start))
    }
    // Swift-Hinweis: `sorted` ist nicht als stabil garantiert; der Index als zweiter Schlüssel
    // erzwingt die Listenreihenfolge bei Gleichstand.
    let ranked = candidates.enumerated()
      .filter { (seconds[$0.element] ?? 0) > 0 }
      .sorted {
        let a = seconds[$0.element] ?? 0
        let b = seconds[$1.element] ?? 0
        return a != b ? a > b : $0.offset < $1.offset
      }
      .map(\.element)
    let rest = candidates.filter { !ranked.contains($0) }
    return Array((ranked + rest).prefix(limit))
  }
}
