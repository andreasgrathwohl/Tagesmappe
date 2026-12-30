import Foundation

/// Tätigkeit einer Arbeitszeit-Erfassung. Feste Liste, damit Auswertungen über Jahre vergleichbar
/// bleiben; Freitext steht in der Notiz.
public enum WorkActivity: String, CaseIterable, Codable, Sendable {
  case teaching, preparation, grading, meetings, conversations, supervision, training
  case administration, events, other

  /// Unbekannter oder fehlender Wert (etwa aus einer neueren App-Version) wird zu `.other`.
  public init(raw: String?) {
    self = raw.flatMap(Self.init(rawValue:)) ?? .other
  }
}

/// Wie ein Eintrag entstanden ist.
public enum WorkTimeOrigin: String, Codable, Sendable {
  case timer, manual
  /// Mit der Uhr erfasst und in die Pause gegangen (FR-20.13). Ältere App-Versionen lesen das als `.manual`, also als
  /// gewöhnlichen beendeten Eintrag.
  case timerPaused

  /// Unbekannter oder fehlender Wert wird zu `.manual`.
  public init(raw: String?) {
    self = raw.flatMap(Self.init(rawValue:)) ?? .manual
  }
}

/// Ein Zeitabschnitt Arbeit. `end == nil` heißt: läuft noch (laufende Erfassung).
public struct WorkTimeEntry: Hashable, Sendable, Identifiable {
  public var id: UUID
  public var start: Date
  public var end: Date?
  public var activity: WorkActivity
  public var schoolClassText: String?
  public var subjectText: String?
  public var note: String?
  public var origin: WorkTimeOrigin
  public var createdAt: Date

  public init(
    id: UUID = UUID(), start: Date, end: Date? = nil, activity: WorkActivity,
    schoolClassText: String? = nil, subjectText: String? = nil, note: String? = nil,
    origin: WorkTimeOrigin = .manual, createdAt: Date
  ) {
    self.id = id
    self.start = start
    self.end = end
    self.activity = activity
    self.schoolClassText = schoolClassText
    self.subjectText = subjectText
    self.note = note
    self.origin = origin
    self.createdAt = createdAt
  }

  public var isRunning: Bool { end == nil }

  /// Klasse aus dem Text; `nil` bei leerem Text oder reinem Leerraum.
  public var schoolClass: SchoolClass? {
    guard let text = schoolClassText,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return SchoolClass(text)
  }

  /// Fach aus dem Text; `nil` bei leerem Text oder reinem Leerraum.
  public var subject: Subject? {
    guard let text = subjectText,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return Subject(text)
  }

  /// Dauer in Sekunden; eine laufende Erfassung zählt bis `now`, nie negativ.
  public func duration(now: Date) -> TimeInterval {
    max(0, (end ?? now).timeIntervalSince(start))
  }
}

/// Einstellungen der Arbeitszeit (ein abgeglichener Datensatz).
public struct WorkTimeSettings: Hashable, Codable, Sendable {
  public var weeklyTargetMinutes: Int
  public var daysOffPerYear: Int
  public var countsTeaching: Bool

  public init(weeklyTargetMinutes: Int, daysOffPerYear: Int, countsTeaching: Bool) {
    self.weeklyTargetMinutes = weeklyTargetMinutes
    self.daysOffPerYear = daysOffPerYear
    self.countsTeaching = countsTeaching
  }

  /// Wochensoll 41 h, 40 freie Arbeitstage, Unterricht zählt an.
  public static let standard = WorkTimeSettings(
    weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: true)
}
