import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

@MainActor @Suite struct RecordCodecTests {
  private let date = Date(timeIntervalSince1970: 1_800_000_000)
  private let later = Date(timeIntervalSince1970: 1_800_003_600)

  private func makeContext() throws -> ModelContext { try makeStore().modelContext }

  /// Füllt einen Store mit je einem Datensatz aller neunzehn Modelle (alle Felder gesetzt).
  @discardableResult
  func populate(_ context: ModelContext) -> (timetable: TimetableRecord, link: MaterialLinkRecord) {
    let timetable = TimetableRecord(
      name: "Plan A", sourceKindRaw: "schulmanager", weekVariantCount: 2,
      referenceWeekAText: "2026-11-16", isActive: true)
    timetable.createdAt = date
    timetable.content.validFromText = "2026-09-01"
    timetable.content.validToText = "2027-07-31"
    timetable.content.sourceFetchedAt = later
    timetable.setBellSchedule(
      BellSchedule(periods: [
        1: TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 8, minute: 45),
        2: TimeOfDay(hour: 8, minute: 50)...TimeOfDay(hour: 9, minute: 35),
        3: TimeOfDay(hour: 9, minute: 50)...TimeOfDay(hour: 10, minute: 35),
      ]))
    context.insert(timetable)

    let entry = TimetableEntryRecord(
      weekVariantRaw: "a", weekdayRaw: 2, period: 3, schoolClassText: "8b", subjectText: "Englisch",
      originRaw: "source", isManuallyEdited: true, timetable: timetable)
    entry.createdAt = date
    context.insert(entry)

    let period = NonTeachingPeriodRecord(fromText: "2026-12-21", toText: "2027-01-01", title: "Ferien")
    period.createdAt = date
    context.insert(period)

    let change = ScheduleChangeRecord(
      kindRaw: "substituteLesson", originRaw: "source", dayText: "2026-11-17", lessonKeyText: nil,
      period: 4, schoolClassText: "9c", subjectText: "Deutsch")
    change.createdAt = date
    context.insert(change)

    let link = MaterialLinkRecord(
      lessonKeyText: "2026-11-17|3|8b|Englisch", dayText: "2026-11-17", position: 1,
      folderGrantName: "Unterricht", relativePath: "Englisch/Blatt.pdf", displayName: "Blatt.pdf",
      fileKindRaw: "pdf", oneDriveItemID: "item-1", oneDriveDriveID: "drive-1")
    link.createdAt = date
    // FR-6.3: Lösung, damit der Rundweg auch sie prüft.
    link.setSolution(
      MaterialReference(
        folderGrantName: "Unterricht", relativePath: "Englisch/Blatt – Lösung.pdf", displayName: "Blatt – Lösung.pdf",
        fileKind: .pdf, oneDriveItemID: "item-2", oneDriveDriveID: "drive-1"))
    context.insert(link)

    let note = PenNoteRecord(materialLink: link, pageIndex: 2)
    note.createdAt = date
    note.drawing = Data([1, 2, 3, 4])
    note.content.pageWidth = 595
    note.content.pageHeight = 842
    note.updatedAt = later
    context.insert(note)

    let info = LessonInfoRecord(lessonKeyText: "2026-11-17|3|8b|Englisch")
    info.createdAt = date
    info.content.topic = "Past Tense"
    info.content.toPrepare = "Kopien"
    info.content.homework = "S. 12"
    info.updatedAt = later
    info.content.topicUpdatedAt = date
    info.content.toPrepareUpdatedAt = later
    info.content.homeworkUpdatedAt = later
    context.insert(info)

    let page = BoardPageRecord(lessonKeyText: "2026-11-17|3|8b|Englisch", position: 1, backgroundRaw: "grid")
    page.createdAt = date
    page.backgroundImage = Data([9, 8, 7])
    page.drawing = Data([5, 6])
    page.updatedAt = later
    context.insert(page)

    let year = SchoolYearRecord()
    year.createdAt = date
    year.apply(
      SchoolYear(
        firstDay: CalendarDay(year: 2026, month: 8, day: 31),
        secondTermStart: CalendarDay(year: 2027, month: 2, day: 1),
        lastDay: CalendarDay(year: 2027, month: 7, day: 2), gradeOverrides: ["ef": 11]))
    context.insert(year)

    let plan = CoursePlanRecord()
    plan.createdAt = date
    plan.content.subjectText = "Englisch"
    plan.content.gradeLevel = 8
    plan.content.startYear = 2026
    plan.content.notes = "Lehrwerk Band 4"
    context.insert(plan)

    let week = PlanWeekRecord()
    week.createdAt = date
    week.coursePlan = plan
    week.content.mondayText = "2026-11-16"
    week.content.position = 12
    week.content.topic = "Past Tense"
    week.content.notes = "Kopien"
    week.updatedAt = later
    context.insert(week)

    let assessment = AssessmentRecord()
    assessment.createdAt = date
    assessment.coursePlan = plan
    assessment.content.mondayText = "2026-11-16"
    assessment.content.dayText = "2026-11-18"
    assessment.content.kindRaw = "classTest"
    assessment.content.title = "Klassenarbeit 2"
    assessment.updatedAt = later
    context.insert(assessment)

    let theme = ThemeRecord()
    theme.createdAt = date
    theme.content.baseToneRaw = "petrol"
    theme.content.accentHex = "#C2410C"
    theme.content.appearanceModeRaw = "dark"
    theme.updatedAt = later
    context.insert(theme)

    let workTimeEntry = WorkTimeEntryRecord()
    workTimeEntry.createdAt = date
    workTimeEntry.content.startedAt = date
    workTimeEntry.content.endedAt = later
    workTimeEntry.content.activityRaw = "grading"
    workTimeEntry.content.schoolClassText = "8b"
    workTimeEntry.content.subjectText = "Englisch"
    workTimeEntry.content.note = "KA 1"
    workTimeEntry.content.originRaw = "timer"
    workTimeEntry.updatedAt = later
    context.insert(workTimeEntry)

    let workTimeSettings = WorkTimeSettingsRecord()
    workTimeSettings.createdAt = date
    workTimeSettings.content.weeklyTargetMinutes = 2400
    workTimeSettings.content.daysOffPerYear = 30
    workTimeSettings.content.countsTeaching = false
    workTimeSettings.updatedAt = later
    context.insert(workTimeSettings)

    // Erfundene Namen (Datenhygiene).
    let student = StudentRecord()
    student.createdAt = date
    student.content.schoolClassText = "8b"
    student.content.startYear = 2026
    student.content.displayName = "Max M."
    student.content.genderRaw = "male"
    student.content.position = 3
    student.updatedAt = later
    context.insert(student)

    let rule = SeatingRuleRecord()
    rule.createdAt = date
    rule.content.schoolClassText = "8b"
    rule.content.startYear = 2026
    rule.content.kindRaw = "fixedSeat"
    rule.content.studentID = student.id
    rule.content.seatRow = 1
    rule.content.seatColumn = 2
    rule.content.isEnabled = false
    rule.updatedAt = later
    context.insert(rule)

    let seatingPlan = SeatingPlanRecord()
    seatingPlan.createdAt = date
    seatingPlan.content.schoolClassText = "8b"
    seatingPlan.content.startYear = 2026
    seatingPlan.content.name = "Ab Herbst"
    seatingPlan.content.roomName = "R 101"
    seatingPlan.content.layoutText = "xx.xx/xx.xx"
    seatingPlan.content.assignmentsText = "1,1=\(student.id.uuidString)"
    seatingPlan.content.seedText = "18446744073709551615"
    seatingPlan.content.tablesText = "dh:0.0,0.1;dh:0.3,0.4;dh:1.0,1.1;dh:1.3,1.4"
    seatingPlan.content.frontRows = 1
    seatingPlan.content.activatedAt = later
    seatingPlan.updatedAt = later
    context.insert(seatingPlan)

    let webLink = WebLinkRecord()
    webLink.createdAt = date
    webLink.content.lessonKeyText = link.content.lessonKeyText
    webLink.content.dayText = link.content.dayText
    webLink.content.position = 1
    webLink.content.urlText = "https://example.com/versuch.mp4"
    webLink.content.title = "Versuch"
    webLink.content.videoClips = [VideoClip(title: "Aufbau", start: 5, end: 12)]
    webLink.updatedAt = later
    context.insert(webLink)

    return (timetable, link)
  }

  /// Übernimmt in der Reihenfolge Eltern vor Kindern (`SyncModel.applyOrder`).
  func copy(_ records: [ExportedRecord], into context: ModelContext) throws {
    for model in SyncModel.applyOrder {
      for record in records where record.payload.model == model {
        try RecordCodec.upsert(
          record.payload, id: record.id, attachmentData: record.attachmentData, into: context)
      }
    }
  }

  private func hashes(_ records: [ExportedRecord]) throws -> [UUID: String] {
    Dictionary(uniqueKeysWithValues: try records.map { ($0.id, try RecordCodec.state(of: $0).payloadHash) })
  }

  @Test("FR-14/FR-15: Jedes der neunzehn Modelle hin und zurück ergibt dieselbe Prüfsumme")
  func roundTripKeepsHashForEveryModel() throws {
    let source = try makeContext()
    populate(source)
    let exported = try RecordCodec.exportAll(from: source)
    #expect(Set(exported.map(\.payload.model)) == Set(SyncModel.allCases))

    let target = try makeContext()
    try copy(exported, into: target)
    try target.save()
    let again = try RecordCodec.exportAll(from: target)

    #expect(try hashes(again) == hashes(exported))
    // Anhänge kommen byteweise zurück.
    let sourcePage = exported.first { $0.payload.model == .boardPage }
    let targetPage = again.first { $0.payload.model == .boardPage }
    #expect(sourcePage?.attachmentData == targetPage?.attachmentData)
    #expect(sourcePage?.attachmentData.keys.sorted() == ["backgroundImage", "drawing"])
  }

  @Test("FR-6.3: Lösung der Zuordnung kommt im Datenordner zurück")
  func solutionRoundTrips() throws {
    let source = try makeContext()
    let (_, link) = populate(source)
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()
    let copied = try target.fetch(FetchDescriptor<MaterialLinkRecord>())
    #expect(copied.first?.solution == link.solution)
    #expect(copied.first?.solution?.relativePath == "Englisch/Blatt – Lösung.pdf")
  }

  @Test("FR-25.1: Ausschnitte kommen im Datenordner zurück")
  func videoClipsRoundTrip() throws {
    let source = try makeContext()
    let (_, link) = populate(source)
    let clip = VideoClip(title: "Aufbau", start: 5, end: 20.5)
    link.setVideoClips([clip])
    try source.save()
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()
    let copied = try target.fetch(FetchDescriptor<MaterialLinkRecord>())
    #expect(copied.first?.videoClips == [clip])
  }

  @Test("Beziehungen kommen über die Kennung des Elterndatensatzes zurück")
  func relationsRestoredByParentID() throws {
    let source = try makeContext()
    let (timetable, link) = populate(source)
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()

    let entries = try target.fetch(FetchDescriptor<TimetableEntryRecord>())
    #expect(entries.first?.timetable?.id == timetable.id)
    let notes = try target.fetch(FetchDescriptor<PenNoteRecord>())
    #expect(notes.first?.materialLink?.id == link.id)
  }

  @Test("Planwoche und Leistungsnachweis kommen über die Kennung des Jahresplans zurück")
  func coursePlanChildrenRestoredByParentID() throws {
    let source = try makeContext()
    populate(source)
    let plan = try #require(try source.fetch(FetchDescriptor<CoursePlanRecord>()).first)
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()

    let weeks = try target.fetch(FetchDescriptor<PlanWeekRecord>())
    #expect(weeks.count == 1)
    #expect(weeks.first?.coursePlan?.id == plan.id)
    #expect(weeks.first?.content.topic == "Past Tense")
    let assessments = try target.fetch(FetchDescriptor<AssessmentRecord>())
    #expect(assessments.count == 1)
    #expect(assessments.first?.coursePlan?.id == plan.id)
    #expect(assessments.first?.content.kindRaw == "classTest")
    let year = try #require(try target.fetch(FetchDescriptor<SchoolYearRecord>()).first)
    #expect(year.makeSchoolYear()?.gradeOverrides == ["ef": 11])
  }

  @Test("FR-21.2: Leistungsnachweis mit Notenschlüssel kommt mit demselben Schlüssel zurück")
  func assessmentWithGradingKeyRoundTrips() throws {
    let source = try makeContext()
    populate(source)
    let key = GradingKey(
      maxQuarterPoints: 150, scheme: .passMark, thresholds: [8750, 7500, 6250, 5000, 2500], step: .quarter,
      format: .tendencies)
    let record = try #require(try source.fetch(FetchDescriptor<AssessmentRecord>()).first)
    let assessment = try #require(record.makeAssessment())
    var keyed = assessment
    keyed.gradingKey = key
    record.apply(keyed)

    let exported = try RecordCodec.exportAll(from: source)
    let payload = try #require(
      exported.compactMap { item -> AssessmentPayload? in
        if case .assessment(let value) = item.payload { return value }
        return nil
      }.first)
    #expect(payload.gradingKey == key)

    let target = try makeContext()
    try copy(exported, into: target)
    try target.save()
    let copied = try #require(try target.fetch(FetchDescriptor<AssessmentRecord>()).first)
    #expect(copied.makeAssessment()?.gradingKey == key)
    #expect(copied.content.gradingThresholdsText == "8750;7500;6250;5000;2500")
    #expect(try hashes(RecordCodec.exportAll(from: target)) == hashes(exported))
  }

  @Test("FR-7.1: Herkunft des Zeitraums kommt zurück; von Hand eingetragene tragen kein Feld")
  func nonTeachingPeriodOriginRoundTrips() throws {
    let source = try makeContext()
    let day = CalendarDay(year: 2026, month: 10, day: 12)
    let imported = NonTeachingPeriodRecord()
    imported.apply(NonTeachingPeriod(from: day, to: day.adding(days: 11), title: "Herbstferien", origin: .imported))
    let manual = NonTeachingPeriodRecord()
    manual.apply(NonTeachingPeriod(from: day.adding(days: 50), to: day.adding(days: 50), title: "Studientag"))
    source.insert(imported)
    source.insert(manual)
    try source.save()

    let exported = try RecordCodec.exportAll(from: source)
    let payloads = exported.compactMap { item -> NonTeachingPeriodPayload? in
      if case .nonTeachingPeriod(let value) = item.payload { return value }
      return nil
    }
    #expect(Set(payloads.map(\.originRaw)) == [nil, "imported"])

    let target = try makeContext()
    try copy(exported, into: target)
    try target.save()
    let copied = try target.fetch(FetchDescriptor<NonTeachingPeriodRecord>()).compactMap { $0.makePeriod() }
    #expect(copied.first { $0.title == "Herbstferien" }?.origin == .imported)
    #expect(copied.first { $0.title == "Studientag" }?.origin == .manual)
    #expect(try hashes(RecordCodec.exportAll(from: target)) == hashes(exported))
  }

  @Test("Löschen eines Jahresplans nimmt Planwochen und Leistungsnachweise mit")
  func deletingCoursePlanCascades() throws {
    let context = try makeContext()
    populate(context)
    try context.save()
    let plan = try #require(try context.fetch(FetchDescriptor<CoursePlanRecord>()).first)
    try RecordCodec.delete(id: plan.id, model: .coursePlan, from: context)
    try context.save()

    #expect(try context.fetchCount(FetchDescriptor<CoursePlanRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<PlanWeekRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<AssessmentRecord>()) == 0)
  }

  @Test("Kind ohne Eltern wirft missingParent")
  func childWithoutParentThrows() throws {
    let context = try makeContext()
    let missing = UUID()
    let entry = TimetableEntryPayload(
      createdAt: date, weekVariantRaw: nil, weekdayRaw: 1, period: 1, schoolClassText: "8b",
      subjectText: "Englisch", originRaw: "manual", isManuallyEdited: false, timetableID: missing)
    #expect(throws: RecordCodecError.missingParent(missing)) {
      try RecordCodec.upsert(.timetableEntry(entry), id: UUID(), attachmentData: [:], into: context)
    }
    #expect(try context.fetchCount(FetchDescriptor<TimetableEntryRecord>()) == 0)
  }

  @Test("Überschreiben nach id legt keinen zweiten Datensatz an")
  func upsertOverwritesByID() throws {
    let context = try makeContext()
    let id = UUID()
    let first = NonTeachingPeriodPayload(createdAt: date, fromText: "2026-12-21", toText: "2027-01-01", title: "Ferien")
    var second = first
    second.title = "Weihnachtsferien"
    try RecordCodec.upsert(.nonTeachingPeriod(first), id: id, attachmentData: [:], into: context)
    try context.save()
    try RecordCodec.upsert(.nonTeachingPeriod(second), id: id, attachmentData: [:], into: context)
    try context.save()

    let all = try context.fetch(FetchDescriptor<NonTeachingPeriodRecord>())
    #expect(all.count == 1)
    #expect(all.first?.content.title == "Weihnachtsferien")
    #expect(all.first?.id == id)
  }

  @Test("createdAt bleibt beim Übernehmen erhalten")
  func upsertKeepsCreatedAt() throws {
    let context = try makeContext()
    let payload = NonTeachingPeriodPayload(createdAt: date, fromText: "2026-12-21", toText: "2027-01-01", title: "Ferien")
    try RecordCodec.upsert(.nonTeachingPeriod(payload), id: UUID(), attachmentData: [:], into: context)
    let all = try context.fetch(FetchDescriptor<NonTeachingPeriodRecord>())
    #expect(all.first?.createdAt == date)
  }

  @Test("Fehlende Anhangsdaten werfen attachmentMissing")
  func missingAttachmentThrows() throws {
    let context = try makeContext()
    let note = PenNotePayload(
      createdAt: date, materialLinkID: nil, pageIndex: 0, drawing: AttachmentRef(hash: "00", byteCount: 1),
      pageWidth: 0, pageHeight: 0, updatedAt: date)
    #expect(throws: RecordCodecError.attachmentMissing("drawing")) {
      try RecordCodec.upsert(.penNote(note), id: UUID(), attachmentData: [:], into: context)
    }
  }

  @Test("Löschen nach id nimmt Stiftnotizen mit (Kaskade aus 02)")
  func deleteCascades() throws {
    let context = try makeContext()
    let (_, link) = populate(context)
    try context.save()
    try RecordCodec.delete(id: link.id, model: .materialLink, from: context)
    try context.save()

    #expect(try context.fetchCount(FetchDescriptor<MaterialLinkRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<PenNoteRecord>()) == 0)
  }

  @Test("FR-20.1: Arbeitszeit-Eintrag und Einstellungen kommen mit allen Feldern zurück")
  func workTimeRecordsRoundTrip() throws {
    let source = try makeContext()
    populate(source)
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()

    let entry = try #require(try target.fetch(FetchDescriptor<WorkTimeEntryRecord>()).first)
    #expect(entry.createdAt == date)
    #expect(entry.content.startedAt == date)
    #expect(entry.content.endedAt == later)
    #expect(entry.content.activityRaw == "grading")
    #expect(entry.content.schoolClassText == "8b")
    #expect(entry.content.subjectText == "Englisch")
    #expect(entry.content.note == "KA 1")
    #expect(entry.content.originRaw == "timer")
    #expect(entry.updatedAt == later)
    let settings = try #require(try target.fetch(FetchDescriptor<WorkTimeSettingsRecord>()).first)
    #expect(settings.makeSettings() == WorkTimeSettings(weeklyTargetMinutes: 2400, daysOffPerYear: 30, countsTeaching: false))
    #expect(settings.updatedAt == later)
  }

  @Test("FR-22.1: Person, Sitzregel und Sitzplan kommen mit allen Feldern zurück")
  func seatingRecordsRoundTrip() throws {
    let source = try makeContext()
    populate(source)
    let target = try makeContext()
    try copy(try RecordCodec.exportAll(from: source), into: target)
    try target.save()

    let student = try #require(try target.fetch(FetchDescriptor<StudentRecord>()).first)
    #expect(student.createdAt == date)
    #expect(student.content.schoolClassText == "8b")
    #expect(student.content.startYear == 2026)
    #expect(student.content.displayName == "Max M.")
    #expect(student.content.genderRaw == "male")
    #expect(student.content.position == 3)
    #expect(student.updatedAt == later)
    let rule = try #require(try target.fetch(FetchDescriptor<SeatingRuleRecord>()).first)
    #expect(
      rule.makeRule()
        == StoredSeatingRule(
          id: rule.id, rule: .fixedSeat(student: student.id, seat: SeatPosition(row: 1, column: 2)),
          isEnabled: false))
    #expect(rule.classYear == ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026))
    let plan = try #require(try target.fetch(FetchDescriptor<SeatingPlanRecord>()).first)
    let value = try #require(plan.makePlan())
    #expect(value.name == "Ab Herbst")
    #expect(value.roomName == "R 101")
    #expect(value.layout.text == "xx.xx/xx.xx")
    #expect(value.arrangement.seat(of: student.id) == SeatPosition(row: 1, column: 1))
    #expect(value.seed == UInt64.max)
    #expect(value.activatedAt == later)
    #expect(value.updatedAt == later)
    #expect(plan.content.tablesText == "dh:0.0,0.1;dh:0.3,0.4;dh:1.0,1.1;dh:1.3,1.4")
    #expect(plan.content.frontRows == 1)
    #expect(value.layout.tablesText == plan.content.tablesText)
    #expect(value.layout.frontRows == 1)
  }

  @Test("ADR-0020: Sitzplan ohne Tischfelder wird importiert, die Felder bleiben nil")
  func seatingPlanWithoutTableFieldsImports() throws {
    let target = try makeContext()
    let id = UUID()
    let payload = SeatingPlanPayload(
      createdAt: date, schoolClassText: "8b", startYear: 2026, name: "Ohne Tische", roomName: nil,
      layoutText: "xx.xx/xx.xx", assignmentsText: "", seedText: nil, activatedAt: nil, updatedAt: date)
    try RecordCodec.upsert(.seatingPlan(payload), id: id, attachmentData: [:], into: target)
    try target.save()
    let plan = try #require(try target.fetch(FetchDescriptor<SeatingPlanRecord>()).first)
    #expect(plan.content.tablesText == nil)
    #expect(plan.content.frontRows == nil)
    #expect(plan.makePlan()?.layout.text == "xx.xx/xx.xx")
  }

  @Test("Laufende Erfassung (ohne Ende) kommt ohne Ende zurück")
  func runningWorkTimeEntryRoundTrips() throws {
    let context = try makeContext()
    let id = UUID()
    let payload = WorkTimeEntryPayload(
      createdAt: date, startedAt: date, endedAt: nil, activityRaw: "preparation", schoolClassText: nil,
      subjectText: nil, note: nil, originRaw: "timer", updatedAt: date)
    try RecordCodec.upsert(.workTimeEntry(payload), id: id, attachmentData: [:], into: context)
    try context.save()
    let exported = try RecordCodec.exportAll(from: context)
    #expect(exported.map(\.id) == [id])
    #expect(exported.first?.payload == .workTimeEntry(payload))
  }

  @Test("Löschen nach id entfernt Arbeitszeit-Eintrag und Einstellungen")
  func deleteWorkTimeRecords() throws {
    let context = try makeContext()
    populate(context)
    try context.save()
    let entry = try #require(try context.fetch(FetchDescriptor<WorkTimeEntryRecord>()).first)
    let settings = try #require(try context.fetch(FetchDescriptor<WorkTimeSettingsRecord>()).first)
    try RecordCodec.delete(id: entry.id, model: .workTimeEntry, from: context)
    try RecordCodec.delete(id: settings.id, model: .workTimeSettings, from: context)
    try context.save()

    #expect(try context.fetchCount(FetchDescriptor<WorkTimeEntryRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<WorkTimeSettingsRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<ThemeRecord>()) == 1)
  }

  @Test("liveIDs liefert alle Kennungen")
  func liveIDsCoverAllModels() throws {
    let context = try makeContext()
    populate(context)
    try context.save()
    let exported = try RecordCodec.exportAll(from: context)
    #expect(try RecordCodec.liveIDs(in: context) == Set(exported.map(\.id)))
    #expect(exported.count == 19)
  }

  @Test("export(_:) liefert nur die genannten Datensätze")
  func exportByIdentifier() throws {
    let context = try makeContext()
    let (timetable, _) = populate(context)
    try context.save()
    let result = try RecordCodec.export([timetable.persistentModelID], from: context)
    #expect(result.map(\.id) == [timetable.id])
  }
}
