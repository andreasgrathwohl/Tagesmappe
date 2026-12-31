import Foundation
import SwiftData

// Eingefrorene Modelltypen der Schemaversion 6 (ADR-0020). Nie ändern: Sie beschreiben die Form der
// Speicher, die vor Version 7 angelegt wurden (v0.1.11). Stand: V5 und dazu die Ausschnitte am Video
// (`videoClipsData`); noch ohne verschlüsselten Inhalt (`sealedContent`).
//
// Swift-Hinweis: Warum Kopien statt der echten Klassen, steht in `FrontstageSchemaV1.swift`. Innerhalb von
// `extension FrontstageSchemaV6 { … }` meint ein unqualifizierter Name wie `PlanWeekRecord` die verschachtelte
// Kopie dieser Version.
// Nur gespeicherte Eigenschaften und ein leerer Initialisierer; keine Hilfsfunktionen.

extension FrontstageSchemaV6 {
  @Model
  final class TimetableRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var name: String = ""
    var validFromText: String?
    var validToText: String?
    var sourceKindRaw: String = "manual"
    var sourceFetchedAt: Date?
    var weekVariantCount: Int = 1
    var referenceWeekAText: String?
    var bellScheduleData: Data?
    var isActive: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \TimetableEntryRecord.timetable)
    var entries: [TimetableEntryRecord]? = []

    init() {}
  }

  @Model
  final class TimetableEntryRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var weekVariantRaw: String?
    var weekdayRaw: Int = 1
    var period: Int = 1
    var schoolClassText: String = ""
    var subjectText: String = ""
    var originRaw: String = "manual"
    var isManuallyEdited: Bool = false
    var timetable: TimetableRecord?

    init() {}
  }

  /// Unterrichtsfreier Zeitraum in der Form von V3: mit der Herkunft `originRaw` (FR-7.1).
  @Model
  final class NonTeachingPeriodRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var fromText: String = ""
    var toText: String = ""
    var title: String = ""
    var originRaw: String?

    init() {}
  }

  @Model
  final class ScheduleChangeRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var kindRaw: String = "cancellation"
    var originRaw: String = "manual"
    var dayText: String = ""
    var lessonKeyText: String?
    var period: Int?
    var schoolClassText: String?
    var subjectText: String?

    init() {}
  }

  @Model
  final class MaterialLinkRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var lessonKeyText: String = ""
    var dayText: String = ""
    var position: Int = 0
    var folderGrantName: String = ""
    var relativePath: String = ""
    var displayName: String = ""
    var fileKindRaw: String = "other"
    var oneDriveItemID: String?
    var oneDriveDriveID: String?
    var solutionFolderGrantName: String?
    var solutionRelativePath: String?
    var solutionDisplayName: String?
    var solutionFileKindRaw: String?
    var solutionOneDriveItemID: String?
    var solutionOneDriveDriveID: String?
    var videoClipsData: Data?
    @Relationship(deleteRule: .cascade, inverse: \PenNoteRecord.materialLink)
    var penNotes: [PenNoteRecord]? = []

    init() {}
  }

  @Model
  final class PenNoteRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var materialLink: MaterialLinkRecord?
    var pageIndex: Int = 0
    @Attribute(.externalStorage) var drawingData: Data?
    var pageWidth: Double = 0
    var pageHeight: Double = 0
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class LessonInfoRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var lessonKeyText: String = ""
    var topic: String?
    var toPrepare: String?
    var homework: String?
    var updatedAt: Date = Date.now
    var topicUpdatedAt: Date?
    var toPrepareUpdatedAt: Date?
    var homeworkUpdatedAt: Date?

    init() {}
  }

  @Model
  final class BoardPageRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var lessonKeyText: String = ""
    var position: Int = 0
    var backgroundRaw: String = "blank"
    @Attribute(.externalStorage) var backgroundImageData: Data?
    @Attribute(.externalStorage) var drawingData: Data?
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class SchoolYearRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var firstDayText: String = ""
    var secondTermStartText: String = ""
    var lastDayText: String = ""
    var gradeOverridesData: Data?

    init() {}
  }

  @Model
  final class CoursePlanRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var subjectText: String = ""
    var gradeLevel: Int = 0
    var startYear: Int = 0
    var notes: String?
    @Relationship(deleteRule: .cascade, inverse: \PlanWeekRecord.coursePlan)
    var planWeeks: [PlanWeekRecord]? = []
    @Relationship(deleteRule: .cascade, inverse: \AssessmentRecord.coursePlan)
    var assessments: [AssessmentRecord]? = []

    init() {}
  }

  @Model
  final class PlanWeekRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var coursePlan: CoursePlanRecord?
    var mondayText: String?
    var position: Int = 0
    var topic: String?
    var notes: String?
    var updatedAt: Date = Date.now

    init() {}
  }

  /// Leistungsnachweis wie in V2: mit den fünf Feldern des Notenschlüssels.
  @Model
  final class AssessmentRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var coursePlan: CoursePlanRecord?
    var mondayText: String?
    var dayText: String?
    var kindRaw: String = "test"
    var title: String = ""
    var updatedAt: Date = Date.now
    var gradingMaxQuarterPoints: Int?
    var gradingSchemeRaw: String?
    var gradingThresholdsText: String?
    var gradingStepRaw: Int?
    var gradingFormatRaw: String?

    init() {}
  }

  @Model
  final class ThemeRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var baseToneRaw: String = "warm"
    var accentHex: String?
    var appearanceModeRaw: String = "system"
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class WorkTimeEntryRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var startedAt: Date = Date.now
    var endedAt: Date?
    var activityRaw: String = "other"
    var schoolClassText: String?
    var subjectText: String?
    var note: String?
    var originRaw: String = "manual"
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class WorkTimeSettingsRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var weeklyTargetMinutes: Int = 2460
    var daysOffPerYear: Int = 40
    var countsTeaching: Bool = true
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class StudentRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var schoolClassText: String = ""
    var startYear: Int = 0
    var displayName: String = ""
    var genderRaw: String?
    var position: Int = 0
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class SeatingRuleRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var schoolClassText: String = ""
    var startYear: Int = 0
    var kindRaw: String = ""
    var studentID: UUID?
    var otherStudentID: UUID?
    var seatRow: Int?
    var seatColumn: Int?
    var isEnabled: Bool = true
    var updatedAt: Date = Date.now

    init() {}
  }

  @Model
  final class SeatingPlanRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var schoolClassText: String = ""
    var startYear: Int = 0
    var name: String = ""
    var roomName: String?
    var layoutText: String = ""
    var assignmentsText: String = ""
    var seedText: String?
    var activatedAt: Date?
    var updatedAt: Date = Date.now
    var tablesText: String?
    var frontRows: Int?

    init() {}
  }
}
