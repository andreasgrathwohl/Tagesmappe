/// Modell eines Datensatzes; `rawValue` ist der Unterordner im Datenordner.
public enum SyncModel: String, Codable, Sendable, CaseIterable {
  case timetable = "Timetable"
  case timetableEntry = "TimetableEntry"
  case nonTeachingPeriod = "NonTeachingPeriod"
  case scheduleChange = "ScheduleChange"
  case materialLink = "MaterialLink"
  case penNote = "PenNote"
  case lessonInfo = "LessonInfo"
  case boardPage = "BoardPage"
  case schoolYear = "SchoolYear"
  case coursePlan = "CoursePlan"
  case planWeek = "PlanWeek"
  case assessment = "Assessment"
  case theme = "Theme"
  case workTimeEntry = "WorkTimeEntry"
  case workTimeSettings = "WorkTimeSettings"
  // Sitzplan (FR-22, ADR-0021); ohne Eltern, Verweise nur als Kennung.
  case student = "Student"
  case seatingRule = "SeatingRule"
  case seatingPlan = "SeatingPlan"
  /// Link an der Stunde (FR-26, ADR-0030); ohne Eltern.
  case webLink = "WebLink"

  /// Eltern vor Kindern (= Reihenfolge von `allCases`).
  public static var applyOrder: [SyncModel] { allCases }
}

/// Verweis auf eine Anhang-Datei; die Datei heißt `<Kennung>.<field>.<hash>.bin`.
public struct AttachmentRef: Codable, Hashable, Sendable {
  public var hash: String
  public var byteCount: Int

  public init(hash: String, byteCount: Int) {
    self.hash = hash
    self.byteCount = byteCount
  }
}
