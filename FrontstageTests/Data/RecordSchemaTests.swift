import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

/// Liefert ein Bündel, das den Schlüssel `FrontstageCloudKitContainer` nicht trägt
/// (`Bundle(for:)` braucht eine Klasse; `Bundle.main` wäre im gehosteten Test die App).
private final class BundleToken {}

@MainActor @Suite struct RecordSchemaTests {
  @Test("Jedes Modell lässt sich mit Vorgabewerten anlegen und speichern")
  func everyRecordSavesWithDefaults() throws {
    let container = try ModelContainerFactory.makeInMemoryContainer()  // festhalten, solange der Kontext lebt
    let context = ModelContext(container)
    let link = MaterialLinkRecord()
    context.insert(TimetableRecord())
    context.insert(TimetableEntryRecord())
    context.insert(NonTeachingPeriodRecord())
    context.insert(ScheduleChangeRecord())
    context.insert(link)
    context.insert(PenNoteRecord(materialLink: link, pageIndex: 0))
    context.insert(LessonInfoRecord())
    context.insert(BoardPageRecord())
    context.insert(SchoolYearRecord())
    context.insert(CoursePlanRecord())
    context.insert(PlanWeekRecord())
    context.insert(AssessmentRecord())
    context.insert(ThemeRecord())
    context.insert(WorkTimeEntryRecord())
    context.insert(WorkTimeSettingsRecord())
    context.insert(StudentRecord())
    context.insert(SeatingRuleRecord())
    context.insert(SeatingPlanRecord())
    context.insert(WebLinkRecord())
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<SchoolYearRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<CoursePlanRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<PlanWeekRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<AssessmentRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<TimetableRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<TimetableEntryRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<NonTeachingPeriodRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<ScheduleChangeRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<MaterialLinkRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<LessonInfoRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<BoardPageRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<PenNoteRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<ThemeRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<WorkTimeEntryRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<WorkTimeSettingsRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<StudentRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<SeatingRuleRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<SeatingPlanRecord>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<WebLinkRecord>()) == 1)
  }

  @Test("Zuordnung löschen löscht ihre Stiftnotizen mit (Area anzeige, Stiftnotizen)")
  func deletingLinkCascadesToPenNotes() throws {
    let container = try ModelContainerFactory.makeInMemoryContainer()
    let context = ModelContext(container)
    let link = MaterialLinkRecord(dayText: "2026-11-17", displayName: "Beispiel.pdf")
    context.insert(link)
    context.insert(PenNoteRecord(materialLink: link, pageIndex: 0))
    context.insert(PenNoteRecord(materialLink: link, pageIndex: 1))
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<PenNoteRecord>()) == 2)

    context.delete(link)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<MaterialLinkRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<PenNoteRecord>()) == 0)
  }

  @Test("Stundenplan löschen löscht seine Einträge mit")
  func deletingTimetableCascadesToEntries() throws {
    let container = try ModelContainerFactory.makeInMemoryContainer()
    let context = ModelContext(container)
    let timetable = TimetableRecord(name: "Beispielplan", isActive: true)
    context.insert(timetable)
    context.insert(TimetableEntryRecord(weekdayRaw: 2, period: 2, schoolClassText: "8b", subjectText: "Englisch", timetable: timetable))
    context.insert(TimetableEntryRecord(weekdayRaw: 4, period: 3, schoolClassText: "8b", subjectText: "Englisch", timetable: timetable))
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<TimetableEntryRecord>()) == 2)

    context.delete(timetable)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<TimetableEntryRecord>()) == 0)
  }

  @Test("Container öffnet mit Versionsplan, der Plan kennt acht Versionen")
  func containerOpensWithMigrationPlan() throws {
    _ = try ModelContainerFactory.makeInMemoryContainer()
    #expect(FrontstageMigrationPlan.schemas.count == 8)
    #expect(FrontstageMigrationPlan.stages.count == 7)
  }

  @Test("Bestehender Speicher ohne Version öffnet mit dem Versionsplan und behält seine Daten")
  func unversionedStoreOpensWithMigrationPlan() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "legacy.store", directoryHint: .notDirectory)

    // Alter Weg ohne Versionsplan, in der Form von Version 1 (eingefrorene Typen); der Container lebt nur in
    // diesem Bereich und wird danach freigegeben.
    do {
      let schema = Schema(FrontstageSchemaV1.models)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let legacy = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(legacy)
      context.insert(FrontstageSchemaV1.SchoolYearRecord())
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    #expect(try context.fetchCount(FetchDescriptor<SchoolYearRecord>()) == 1)
  }

  @Test("Das aktuelle versionierte Schema nennt alle Modelle der Fabrik")
  func versionedSchemaListsAllModels() {
    let versioned = Set(FrontstageSchemaV8.models.map { ObjectIdentifier($0) })
    let all = Set(ModelContainerFactory.modelTypes.map { ObjectIdentifier($0) })
    #expect(versioned == all)
    #expect(!versioned.isEmpty)
    // V1 bis V7 nennen eingefrorene Kopien: 15 bzw. 18 Typen, aber keinen Typ der App und keinen einer anderen Version.
    let frozen1 = Set(FrontstageSchemaV1.models.map { ObjectIdentifier($0) })
    let frozen2 = Set(FrontstageSchemaV2.models.map { ObjectIdentifier($0) })
    let frozen3 = Set(FrontstageSchemaV3.models.map { ObjectIdentifier($0) })
    let frozen4 = Set(FrontstageSchemaV4.models.map { ObjectIdentifier($0) })
    let frozen5 = Set(FrontstageSchemaV5.models.map { ObjectIdentifier($0) })
    let frozen6 = Set(FrontstageSchemaV6.models.map { ObjectIdentifier($0) })
    let frozen7 = Set(FrontstageSchemaV7.models.map { ObjectIdentifier($0) })
    #expect(frozen1.count == 15)
    #expect(frozen2.count == 15)
    #expect(frozen3.count == 15)
    #expect(frozen4.count == 18)
    #expect(frozen5.count == 18)
    #expect(all.count == 19)
    #expect(frozen1.isDisjoint(with: all))
    #expect(frozen2.isDisjoint(with: all))
    #expect(frozen3.isDisjoint(with: all))
    #expect(frozen1.isDisjoint(with: frozen2))
    #expect(frozen1.isDisjoint(with: frozen3))
    #expect(frozen2.isDisjoint(with: frozen3))
    #expect(frozen4.isDisjoint(with: all))
    #expect(frozen4.isDisjoint(with: frozen3))
    #expect(frozen5.isDisjoint(with: all))
    #expect(frozen5.isDisjoint(with: frozen4))
    #expect(frozen6.count == 18)
    #expect(frozen6.isDisjoint(with: all))
    #expect(frozen6.isDisjoint(with: frozen5))
    #expect(frozen7.count == 18)
    #expect(frozen7.isDisjoint(with: all))
    #expect(frozen7.isDisjoint(with: frozen6))
  }

  @Test("Die aktuelle Schemaversion ist 8")
  func testSchemaVersionIs8() {
    #expect(FrontstageSchema.currentVersionNumber == 8)
    #expect(FrontstageSchemaV8.versionIdentifier == Schema.Version(8, 0, 0))
  }

  @Test("Speicher der Version 1 wird auf Version 2 gehoben und behält den Leistungsnachweis")
  func storeOfVersion1MigratesToVersion2() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v1.store", directoryHint: .notDirectory)

    // Speicher in Version 1 anlegen; der Container wird am Ende des Bereichs freigegeben.
    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV1.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let assessment = FrontstageSchemaV1.AssessmentRecord()
      assessment.kindRaw = "classTest"
      assessment.title = "KA 1"
      context.insert(assessment)
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let assessments = try context.fetch(FetchDescriptor<AssessmentRecord>())
    #expect(assessments.count == 1)
    #expect(assessments.first?.title == "KA 1")
    #expect(assessments.first?.gradingSchemeRaw == nil)
  }

  @Test("Speicher der Version 2 wird auf Version 3 gehoben; vorhandene Zeiträume gelten als von Hand eingetragen")
  func storeOfVersion2MigratesToVersion3() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v2.store", directoryHint: .notDirectory)

    // Speicher in Version 2 anlegen; der Container wird am Ende des Bereichs freigegeben.
    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV2.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let period = FrontstageSchemaV2.NonTeachingPeriodRecord()
      period.fromText = "2026-10-12"
      period.toText = "2026-10-23"
      period.title = "Herbstferien"
      context.insert(period)
      let assessment = FrontstageSchemaV2.AssessmentRecord()
      assessment.title = "KA 1"
      assessment.gradingSchemeRaw = "ihk"
      context.insert(assessment)
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let periods = try context.fetch(FetchDescriptor<NonTeachingPeriodRecord>())
    #expect(periods.count == 1)
    #expect(periods.first?.originRaw == nil)
    #expect(periods.first?.makePeriod()?.origin == .manual)
    #expect(periods.first?.makePeriod()?.title == "Herbstferien")
    let assessments = try context.fetch(FetchDescriptor<AssessmentRecord>())
    #expect(assessments.first?.gradingSchemeRaw == "ihk")
  }

  @Test("Speicher der Version 3 wird auf Version 4 gehoben, behält seine Daten und kennt die Klassenliste")
  func storeOfVersion3MigratesToVersion4() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v3.store", directoryHint: .notDirectory)

    // Speicher in Version 3 anlegen; der Container wird am Ende des Bereichs freigegeben.
    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV3.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let period = FrontstageSchemaV3.NonTeachingPeriodRecord()
      period.fromText = "2026-10-12"
      period.toText = "2026-10-23"
      period.title = "Herbstferien"
      period.originRaw = "imported"
      context.insert(period)
      let assessment = FrontstageSchemaV3.AssessmentRecord()
      assessment.kindRaw = "classTest"
      assessment.title = "KA 1"
      assessment.gradingSchemeRaw = "linear"
      context.insert(assessment)
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let periods = try context.fetch(FetchDescriptor<NonTeachingPeriodRecord>())
    #expect(periods.count == 1)
    #expect(periods.first?.originRaw == "imported")
    let assessments = try context.fetch(FetchDescriptor<AssessmentRecord>())
    #expect(assessments.count == 1)
    #expect(assessments.first?.gradingSchemeRaw == "linear")
    #expect(try context.fetchCount(FetchDescriptor<StudentRecord>()) == 0)
    let student = StudentRecord()
    student.displayName = "Max M."
    context.insert(student)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<StudentRecord>()) == 1)
  }

  @Test("Speicher der Version 4 wird auf Version 5 gehoben, behält Person und Sitzplan; Tischangaben sind nil")
  func storeOfVersion4MigratesToVersion5() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v4.store", directoryHint: .notDirectory)

    // Speicher in Version 4 anlegen; der Container wird am Ende des Bereichs freigegeben.
    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV4.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let student = FrontstageSchemaV4.StudentRecord()
      student.displayName = "Max M."
      student.schoolClassText = "8b"
      student.startYear = 2026
      context.insert(student)
      let plan = FrontstageSchemaV4.SeatingPlanRecord()
      plan.name = "Ab Herbst"
      plan.schoolClassText = "8b"
      plan.startYear = 2026
      plan.layoutText = "xx.xx/xx.xx"
      context.insert(plan)
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let students = try context.fetch(FetchDescriptor<StudentRecord>())
    #expect(students.count == 1)
    #expect(students.first?.displayName == "Max M.")
    let plans = try context.fetch(FetchDescriptor<SeatingPlanRecord>())
    #expect(plans.count == 1)
    #expect(plans.first?.name == "Ab Herbst")
    #expect(plans.first?.layoutText == "xx.xx/xx.xx")
    #expect(plans.first?.tablesText == nil)
    #expect(plans.first?.frontRows == nil)
  }

  @Test("Speicher der Version 5 wird auf Version 6 gehoben, behält Zuordnung und Lösung; Ausschnitte fehlen")
  func storeOfVersion5MigratesToVersion6() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v5.store", directoryHint: .notDirectory)

    // Speicher in Version 5 anlegen; der Container wird am Ende des Bereichs freigegeben.
    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV5.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let link = FrontstageSchemaV5.MaterialLinkRecord()
      link.dayText = "2026-11-17"
      link.displayName = "Experiment.mp4"
      link.relativePath = "Physik/Experiment.mp4"
      link.fileKindRaw = "other"
      link.solutionRelativePath = "Physik/Auswertung.pdf"
      context.insert(link)
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let links = try context.fetch(FetchDescriptor<MaterialLinkRecord>())
    #expect(links.count == 1)
    #expect(links.first?.displayName == "Experiment.mp4")
    #expect(links.first?.solutionRelativePath == "Physik/Auswertung.pdf")
    #expect(links.first?.videoClipsData == nil)
    // Vor V6 als „other“ verknüpfte Videos gelten jetzt als Video.
    #expect(links.first?.reference.fileKind == .video)
  }

  @Test("Speicher der Version 6 wird auf Version 7 gehoben; Inhalt, Zeichnung und Beziehung bleiben lesbar")
  func storeOfVersion6MigratesToVersion7() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v6.store", directoryHint: .notDirectory)

    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV6.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let link = FrontstageSchemaV6.MaterialLinkRecord()
      link.displayName = "Vokabeln.pdf"
      context.insert(link)
      let note = FrontstageSchemaV6.PenNoteRecord()
      note.drawingData = Data([1, 2, 3])
      note.pageIndex = 2
      context.insert(note)
      note.materialLink = link
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let link = try #require(try context.fetch(FetchDescriptor<MaterialLinkRecord>()).first)
    #expect(link.sealedContent == nil)
    #expect(link.content.displayName == "Vokabeln.pdf")
    let note = try #require(link.penNotes?.first)
    #expect(note.content.pageIndex == 2)
    #expect(note.drawing == Data([1, 2, 3]))
  }

  @Test("Speicher der Version 7 wird auf Version 8 gehoben, behält verschlüsselten Inhalt und kennt Links")
  func storeOfVersion7MigratesToVersion8() throws {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "frontstage-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "v7.store", directoryHint: .notDirectory)

    do {
      let schema = Schema(versionedSchema: FrontstageSchemaV7.self)
      let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
      let old = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(old)
      let link = FrontstageSchemaV7.MaterialLinkRecord()
      link.sealedContent = Data([1, 2, 3])
      context.insert(link)
      let note = FrontstageSchemaV7.PenNoteRecord()
      note.sealedDrawing = Data([4, 5])
      context.insert(note)
      note.materialLink = link
      try context.save()
    }

    let reopened = try ModelContainerFactory.makeOneDriveContainer(url: url)
    let context = ModelContext(reopened)
    let link = try #require(try context.fetch(FetchDescriptor<MaterialLinkRecord>()).first)
    #expect(link.sealedContent == Data([1, 2, 3]))
    #expect(link.penNotes?.first?.sealedDrawing == Data([4, 5]))
    #expect(try context.fetchCount(FetchDescriptor<WebLinkRecord>()) == 0)
    context.insert(WebLinkRecord())
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<WebLinkRecord>()) == 1)
  }

  @Test("Datenschutz: Eine Person der Klassenliste hat nur Name, Geschlecht und Reihenfolge (ADR-0021)")
  func studentRecordHasOnlyAllowedFields() throws {
    let schema = Schema([StudentRecord.self])
    let entity = try #require(schema.entities.first { $0.name == "StudentRecord" })
    // Kein Notizfeld, kein Freitext, kein Merkmal, keine Leistungsangabe (Vorgabe vom 2026-12-08).
    // Wer hier ein Feld ergänzen will, braucht zuerst eine neue ADR.
    #expect(
      Set(entity.attributesByName.keys) == [
        "id", "createdAt", "schoolClassText", "startYear", "displayName", "genderRaw", "position", "updatedAt",
        // Dieselben Angaben, verschlüsselt (ADR-0031); welche es sind, legt `StudentPayload` fest.
        "sealedContent",
      ])
  }

  @Test("Datenschutz: Der Leistungsnachweis speichert nur Eckdaten und den Notenschlüssel, keine Ergebnisse")
  func assessmentRecordHasNoResultFields() throws {
    let schema = Schema([AssessmentRecord.self, CoursePlanRecord.self, PlanWeekRecord.self])
    let entity = try #require(schema.entities.first { $0.name == "AssessmentRecord" })
    // Keine Namen, Punkte, Noten oder Verteilungen je Person (Vorgabe „keine Leistungsdaten zu Personen“).
    // Wer hier ein Feld ergänzen will, prüft zuerst diese Vorgabe.
    #expect(
      Set(entity.attributesByName.keys) == [
        "id", "createdAt", "mondayText", "dayText", "kindRaw", "title", "updatedAt",
        "gradingMaxQuarterPoints", "gradingSchemeRaw", "gradingThresholdsText", "gradingStepRaw",
        "gradingFormatRaw", "sealedContent",
      ])
  }

  @Test("Container-Kennung kommt aus der Info.plist, fehlt sie, gilt nil")
  func containerIdentifierFromBundle() {
    #expect(ModelContainerFactory.cloudKitContainerIdentifier(bundle: Bundle(for: BundleToken.self)) == nil)
  }
}
