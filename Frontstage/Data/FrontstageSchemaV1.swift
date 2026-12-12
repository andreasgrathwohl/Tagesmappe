import Foundation
import SwiftData

// Eingefrorene Modelltypen der Schemaversion 1 (ADR-0020). Nie ändern: Sie beschreiben die Form der
// Speicher, die vor Version 2 angelegt wurden. Stand: `main` vor dem Notenschlüssel (Teilplan 20).
//
// Swift-Hinweis: SwiftData erkennt eine Version an der Prüfsumme ihrer Modelle. Würde V1 die echten
// Klassen nennen, beschriebe V1 nach jeder Änderung die neue Form, V1 und V2 hätten dieselbe
// Prüfsumme, und ein alter Speicher passte zu keiner Version. Deshalb liegen hier Kopien in der Form
// von V1. Sie sind in `FrontstageSchemaV1` verschachtelt und tragen denselben Klassennamen; SwiftData
// benennt die Entität nach dem unqualifizierten Klassennamen („AssessmentRecord“), so erkennt die
// leichte Migration sie wieder. Innerhalb von `extension FrontstageSchemaV1 { … }` meint ein
// unqualifizierter Name wie `PlanWeekRecord` die verschachtelte Kopie, nicht den Typ der App; so zeigen
// Beziehungen und ihre Gegenseiten (`inverse:`) auf eingefrorene Typen.
// Nur gespeicherte Eigenschaften und ein leerer Initialisierer; keine Hilfsfunktionen. Alle
// Eigenschaften haben einen Vorgabewert oder sind optional (ADR-0002), daher genügt `init() {}`.

extension FrontstageSchemaV1 {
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

  @Model
  final class NonTeachingPeriodRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var fromText: String = ""
    var toText: String = ""
    var title: String = ""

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

  /// Leistungsnachweis in der Form von V1: ohne die fünf Felder des Notenschlüssels.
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
}
