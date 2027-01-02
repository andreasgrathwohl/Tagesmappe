import Foundation
import FrontstageCore
import SwiftData

/// Ein Datensatz mit Inhalt und den Bytes seiner Anhänge (Feldname → Daten).
struct ExportedRecord: Sendable {
  let id: UUID
  let payload: RecordPayload
  let attachmentData: [String: Data]
}

enum RecordCodecError: Error, Equatable {
  /// Der Elterndatensatz (Stundenplan bzw. Zuordnung) fehlt lokal.
  case missingParent(UUID)
  /// Im Inhalt ist ein Anhang genannt, seine Bytes fehlen aber (Feldname).
  case attachmentMissing(String)
}

/// Übersetzt zwischen den SwiftData-Datensätzen und dem Inhalt der Dateien im Datenordner (ADR-0012).
/// Der Codec speichert nie selbst; das tut der Aufrufer nach einer ganzen Übernahme.
///
/// Swift-Hinweis: `@Model`-Klassen sind nicht `Sendable` und an ihren `ModelContext` gebunden;
/// deshalb läuft der Codec auf dem Hauptakteur und reicht nur Werttypen (`ExportedRecord`) heraus.
@MainActor enum RecordCodec {

  // MARK: - Export

  /// Alle Datensätze, die dieses Gerät lesen kann. Ob etwas fehlt, sagt `unreadableIDs(in:)`.
  static func exportAll(from context: ModelContext) throws -> [ExportedRecord] {
    var result: [ExportedRecord] = []
    // Swift-Hinweis: Beim Aufruf mit einem Element aus `[any SealedRecord.Type]` setzt der Compiler den konkreten Typ für
    // den generischen Parameter ein („implicitly opened existential“).
    for type in SealedRecords.types { result += try exportAll(type, from: context) }
    return result
  }

  private static func exportAll<Record: SealedRecord>(_ type: Record.Type, from context: ModelContext) throws
    -> [ExportedRecord]
  {
    try context.fetch(FetchDescriptor<Record>()).compactMap { export($0) }
  }

  /// Nur die genannten Datensätze; unbekannte, fremde und unlesbare werden übergangen.
  static func export(_ identifiers: Set<PersistentIdentifier>, from context: ModelContext) throws
    -> [ExportedRecord]
  {
    identifiers.compactMap { identifier in
      guard let record = context.model(for: identifier) as? any SealedRecord else { return nil }
      return export(record)
    }
  }

  /// Datensätze, die sich nicht öffnen lassen (Schlüssel fehlt oder Bytes verändert). Sie bleiben, wo sie sind.
  static func unreadableIDs(in context: ModelContext) throws -> Set<UUID> {
    var result: Set<UUID> = []
    for type in SealedRecords.types { result.formUnion(try unreadableIDs(type, in: context)) }
    return result
  }

  private static func unreadableIDs<Record: SealedRecord>(_ type: Record.Type, in context: ModelContext) throws
    -> Set<UUID>
  {
    Set(try context.fetch(FetchDescriptor<Record>()).filter { export($0) == nil }.map(\.recordID))
  }

  /// Alle lokalen Kennungen; geladen wird nur das Feld `id`.
  static func liveIDs(in context: ModelContext) throws -> Set<UUID> {
    var ids: Set<UUID> = []
    ids.formUnion(try fetchIDs(TimetableRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(TimetableEntryRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(NonTeachingPeriodRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(ScheduleChangeRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(MaterialLinkRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(PenNoteRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(LessonInfoRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(BoardPageRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(SchoolYearRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(CoursePlanRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(PlanWeekRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(AssessmentRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(ThemeRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(WorkTimeEntryRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(WorkTimeSettingsRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(StudentRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(SeatingRuleRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(SeatingPlanRecord.self, \.id, in: context))
    ids.formUnion(try fetchIDs(WebLinkRecord.self, \.id, in: context))
    return ids
  }

  private static func fetchIDs<T: PersistentModel>(
    _ type: T.Type, _ keyPath: KeyPath<T, UUID>, in context: ModelContext
  ) throws -> [UUID] {
    var descriptor = FetchDescriptor<T>()
    descriptor.propertiesToFetch = [keyPath]
    return try context.fetch(descriptor).map { $0[keyPath: keyPath] }
  }

  static func state(of record: ExportedRecord) throws -> LocalRecordState {
    LocalRecordState(
      id: record.id, model: record.payload.model,
      payloadHash: try DataFolderCoding.payloadHash(record.payload))
  }

  // MARK: - Datensatz → Inhalt

  /// `nil`, wenn sich Inhalt oder Anhang nicht öffnen lassen – nie ein leerer Inhalt, sonst löschte der Abgleich echte Daten.
  private static func export<Record: SealedRecord>(_ record: Record) -> ExportedRecord? {
    guard record.isReadable, let files = try? record.attachmentData() else { return nil }
    let refs = files.mapValues { AttachmentRef(hash: ContentHash.fnv1a64($0), byteCount: $0.count) }
    return ExportedRecord(
      id: record.recordID, payload: Record.payload(record.content, attachments: refs), attachmentData: files)
  }

  // MARK: - Inhalt → Datensatz

  /// Einfügen oder nach `id` überschreiben; Beziehungen über `timetableID`/`materialLinkID`.
  /// Speichert nicht. Wirft vor jeder Änderung, wenn Elterndatensatz oder Anhang fehlt. Rohwerte werden übernommen, wie sie in der
  /// Datei stehen; geprüft wird erst beim Lesen (`makeAssessment()`, `makeRule()`).
  static func upsert(
    _ payload: RecordPayload, id: UUID, attachmentData: [String: Data], into context: ModelContext
  ) throws {
    switch payload {
    case .timetable(let value):
      let record = try existing(TimetableRecord.self, #Predicate<TimetableRecord> { $0.id == id }, in: context)
        ?? insert(TimetableRecord(), id: id, in: context)
      record.replaceContent(value)

    case .timetableEntry(let value):
      let parent = try timetable(value.timetableID, in: context)
      let record = try existing(TimetableEntryRecord.self, #Predicate<TimetableEntryRecord> { $0.id == id }, in: context)
        ?? insert(TimetableEntryRecord(), id: id, in: context)
      record.timetable = parent
      record.replaceContent(value)

    case .nonTeachingPeriod(let value):
      let record = try existing(NonTeachingPeriodRecord.self, #Predicate<NonTeachingPeriodRecord> { $0.id == id }, in: context)
        ?? insert(NonTeachingPeriodRecord(), id: id, in: context)
      record.replaceContent(value)

    case .scheduleChange(let value):
      let record = try existing(ScheduleChangeRecord.self, #Predicate<ScheduleChangeRecord> { $0.id == id }, in: context)
        ?? insert(ScheduleChangeRecord(), id: id, in: context)
      record.replaceContent(value)

    case .materialLink(let value):
      let record = try existing(MaterialLinkRecord.self, #Predicate<MaterialLinkRecord> { $0.id == id }, in: context)
        ?? insert(MaterialLinkRecord(), id: id, in: context)
      record.replaceContent(value)

    case .penNote(let value):
      let parent = try materialLink(value.materialLinkID, in: context)
      let drawing = try bytes(of: value.drawing, field: "drawing", in: attachmentData)
      let record = try existing(PenNoteRecord.self, #Predicate<PenNoteRecord> { $0.id == id }, in: context)
        ?? insert(PenNoteRecord(materialLink: nil, pageIndex: 0), id: id, in: context)
      record.materialLink = parent
      record.replaceContent(value)
      record.drawing = drawing

    case .lessonInfo(let value):
      let record = try existing(LessonInfoRecord.self, #Predicate<LessonInfoRecord> { $0.id == id }, in: context)
        ?? insert(LessonInfoRecord(), id: id, in: context)
      record.replaceContent(value)

    case .boardPage(let value):
      let backgroundImage = try bytes(of: value.backgroundImage, field: "backgroundImage", in: attachmentData)
      let drawing = try bytes(of: value.drawing, field: "drawing", in: attachmentData)
      let record = try existing(BoardPageRecord.self, #Predicate<BoardPageRecord> { $0.id == id }, in: context)
        ?? insert(BoardPageRecord(), id: id, in: context)
      record.replaceContent(value)
      record.backgroundImage = backgroundImage
      record.drawing = drawing

    case .schoolYear(let value):
      let record = try existing(SchoolYearRecord.self, #Predicate<SchoolYearRecord> { $0.id == id }, in: context)
        ?? insert(SchoolYearRecord(), id: id, in: context)
      record.replaceContent(value)

    case .coursePlan(let value):
      let record = try existing(CoursePlanRecord.self, #Predicate<CoursePlanRecord> { $0.id == id }, in: context)
        ?? insert(CoursePlanRecord(), id: id, in: context)
      record.replaceContent(value)

    case .planWeek(let value):
      let parent = try coursePlan(value.coursePlanID, in: context)
      let record = try existing(PlanWeekRecord.self, #Predicate<PlanWeekRecord> { $0.id == id }, in: context)
        ?? insert(PlanWeekRecord(), id: id, in: context)
      record.coursePlan = parent
      record.replaceContent(value)

    case .assessment(let value):
      let parent = try coursePlan(value.coursePlanID, in: context)
      let record = try existing(AssessmentRecord.self, #Predicate<AssessmentRecord> { $0.id == id }, in: context)
        ?? insert(AssessmentRecord(), id: id, in: context)
      record.coursePlan = parent
      record.replaceContent(value)

    case .theme(let value):
      let record = try existing(ThemeRecord.self, #Predicate<ThemeRecord> { $0.id == id }, in: context)
        ?? insert(ThemeRecord(), id: id, in: context)
      record.replaceContent(value)

    case .workTimeEntry(let value):
      let record = try existing(WorkTimeEntryRecord.self, #Predicate<WorkTimeEntryRecord> { $0.id == id }, in: context)
        ?? insert(WorkTimeEntryRecord(), id: id, in: context)
      record.replaceContent(value)

    case .workTimeSettings(let value):
      let record = try existing(WorkTimeSettingsRecord.self, #Predicate<WorkTimeSettingsRecord> { $0.id == id }, in: context)
        ?? insert(WorkTimeSettingsRecord(), id: id, in: context)
      record.replaceContent(value)

    case .student(let value):
      let record = try existing(StudentRecord.self, #Predicate<StudentRecord> { $0.id == id }, in: context)
        ?? insert(StudentRecord(), id: id, in: context)
      record.replaceContent(value)

    case .seatingRule(let value):
      let record = try existing(SeatingRuleRecord.self, #Predicate<SeatingRuleRecord> { $0.id == id }, in: context)
        ?? insert(SeatingRuleRecord(), id: id, in: context)
      record.replaceContent(value)

    case .seatingPlan(let value):
      let record = try existing(SeatingPlanRecord.self, #Predicate<SeatingPlanRecord> { $0.id == id }, in: context)
        ?? insert(SeatingPlanRecord(), id: id, in: context)
      record.replaceContent(value)

    case .webLink(let value):
      let record = try existing(WebLinkRecord.self, #Predicate<WebLinkRecord> { $0.id == id }, in: context)
        ?? insert(WebLinkRecord(), id: id, in: context)
      record.replaceContent(value)
    }
  }

  /// Löscht nach Kennung; ein nicht vorhandener Datensatz ist kein Fehler. Kaskaden wie im Modell
  /// (Stundenplan → Einträge, Zuordnung → Stiftnotizen). Speichert nicht.
  static func delete(id: UUID, model: SyncModel, from context: ModelContext) throws {
    switch model {
    case .timetable:
      if let record = try existing(TimetableRecord.self, #Predicate<TimetableRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .timetableEntry:
      if let record = try existing(TimetableEntryRecord.self, #Predicate<TimetableEntryRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .nonTeachingPeriod:
      if let record = try existing(NonTeachingPeriodRecord.self, #Predicate<NonTeachingPeriodRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .scheduleChange:
      if let record = try existing(ScheduleChangeRecord.self, #Predicate<ScheduleChangeRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .materialLink:
      if let record = try existing(MaterialLinkRecord.self, #Predicate<MaterialLinkRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .penNote:
      if let record = try existing(PenNoteRecord.self, #Predicate<PenNoteRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .lessonInfo:
      if let record = try existing(LessonInfoRecord.self, #Predicate<LessonInfoRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .boardPage:
      if let record = try existing(BoardPageRecord.self, #Predicate<BoardPageRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .schoolYear:
      if let record = try existing(SchoolYearRecord.self, #Predicate<SchoolYearRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .coursePlan:
      if let record = try existing(CoursePlanRecord.self, #Predicate<CoursePlanRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .planWeek:
      if let record = try existing(PlanWeekRecord.self, #Predicate<PlanWeekRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .assessment:
      if let record = try existing(AssessmentRecord.self, #Predicate<AssessmentRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .theme:
      if let record = try existing(ThemeRecord.self, #Predicate<ThemeRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .workTimeEntry:
      if let record = try existing(WorkTimeEntryRecord.self, #Predicate<WorkTimeEntryRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .workTimeSettings:
      if let record = try existing(WorkTimeSettingsRecord.self, #Predicate<WorkTimeSettingsRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .student:
      if let record = try existing(StudentRecord.self, #Predicate<StudentRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .seatingRule:
      if let record = try existing(SeatingRuleRecord.self, #Predicate<SeatingRuleRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .seatingPlan:
      if let record = try existing(SeatingPlanRecord.self, #Predicate<SeatingPlanRecord> { $0.id == id }, in: context) { context.delete(record) }
    case .webLink:
      if let record = try existing(WebLinkRecord.self, #Predicate<WebLinkRecord> { $0.id == id }, in: context) { context.delete(record) }
    }
  }

  // MARK: - Hilfen

  private static func existing<T: PersistentModel>(
    _ type: T.Type, _ predicate: Predicate<T>, in context: ModelContext
  ) throws -> T? {
    var descriptor = FetchDescriptor<T>(predicate: predicate)
    descriptor.fetchLimit = 1
    return try context.fetch(descriptor).first
  }

  /// Fügt ein neues Objekt mit der vorgegebenen Kennung ein; die Kennung wird nie neu erzeugt.
  private static func insert<T: PersistentModel & HasRecordID>(
    _ record: T, id: UUID, in context: ModelContext
  ) -> T {
    record.id = id
    context.insert(record)
    return record
  }

  private static func timetable(_ id: UUID?, in context: ModelContext) throws -> TimetableRecord? {
    guard let id else { return nil }
    guard let parent = try existing(TimetableRecord.self, #Predicate<TimetableRecord> { $0.id == id }, in: context)
    else { throw RecordCodecError.missingParent(id) }
    return parent
  }

  private static func materialLink(_ id: UUID?, in context: ModelContext) throws -> MaterialLinkRecord? {
    guard let id else { return nil }
    guard let parent = try existing(MaterialLinkRecord.self, #Predicate<MaterialLinkRecord> { $0.id == id }, in: context)
    else { throw RecordCodecError.missingParent(id) }
    return parent
  }

  private static func coursePlan(_ id: UUID?, in context: ModelContext) throws -> CoursePlanRecord? {
    guard let id else { return nil }
    guard let parent = try existing(CoursePlanRecord.self, #Predicate<CoursePlanRecord> { $0.id == id }, in: context)
    else { throw RecordCodecError.missingParent(id) }
    return parent
  }

  private static func bytes(of ref: AttachmentRef?, field: String, in files: [String: Data]) throws -> Data? {
    guard ref != nil else { return nil }
    guard let data = files[field] else { throw RecordCodecError.attachmentMissing(field) }
    return data
  }
}
