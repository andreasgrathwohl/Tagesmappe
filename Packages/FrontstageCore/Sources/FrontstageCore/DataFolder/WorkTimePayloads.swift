import Foundation

/// Inhalt eines Arbeitszeit-Eintrags (`WorkTimeEntry`). Ohne `endedAt` läuft die Erfassung noch.
/// Swift-Hinweis: synthetisiertes `Codable` liest fehlende optionale Schlüssel als `nil`
/// (Datenordner älterer Versionen bleiben lesbar).
public struct WorkTimeEntryPayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  public var startedAt: Date
  public var endedAt: Date?
  public var activityRaw: String
  public var schoolClassText: String?
  public var subjectText: String?
  public var note: String?
  public var originRaw: String
  public var updatedAt: Date

  public init(
    createdAt: Date, startedAt: Date, endedAt: Date?, activityRaw: String, schoolClassText: String?,
    subjectText: String?, note: String?, originRaw: String, updatedAt: Date
  ) {
    self.createdAt = createdAt
    self.startedAt = startedAt
    self.endedAt = endedAt
    self.activityRaw = activityRaw
    self.schoolClassText = schoolClassText
    self.subjectText = subjectText
    self.note = note
    self.originRaw = originRaw
    self.updatedAt = updatedAt
  }
}

/// Inhalt der Arbeitszeit-Einstellungen (ein Datensatz je Datenordner, `WorkTimeSettings`).
public struct WorkTimeSettingsPayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  public var weeklyTargetMinutes: Int
  public var daysOffPerYear: Int
  public var countsTeaching: Bool
  public var updatedAt: Date

  public init(
    createdAt: Date, weeklyTargetMinutes: Int, daysOffPerYear: Int, countsTeaching: Bool, updatedAt: Date
  ) {
    self.createdAt = createdAt
    self.weeklyTargetMinutes = weeklyTargetMinutes
    self.daysOffPerYear = daysOffPerYear
    self.countsTeaching = countsTeaching
    self.updatedAt = updatedAt
  }
}
