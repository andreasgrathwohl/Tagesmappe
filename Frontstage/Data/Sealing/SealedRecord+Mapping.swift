import Foundation
import FrontstageCore
import SwiftData

// Abbildung der achtzehn Datensätze auf ihren Inhalt (`…Payload` des Kerns). Je Art dieselben sieben Angaben; ein neues Feld kommt in
// `plainContent` (lesen und schreiben) dazu, sonst geht es nirgends hin – `RecordCodecTests` prüft den Weg hin und zurück.
//
// `blankContent(for:)` ist zugleich, was eine App vor 0.1.13 nach der Umstellung sieht. **Keine zwei Leerformen dürfen dort als Doppelte
// gelten:** Die alte App führte sie zusammen und löschte über iCloud den Bestand aller Geräte. Deshalb trägt der fachliche Schlüssel die
// Kennung oder ist ungültig (`BlankContentTests`). Eine leere Arbeitszeit endet sofort, statt dort als laufende Erfassung zu gelten.

/// Platzhalter, die für jeden Datensatz anders sind.
enum BlankKey {
  static func text(_ id: UUID) -> String { "sealed:" + id.uuidString }

  /// Negativ: Eine solche Seite gibt es in keinem Dokument. 48 Bit der Kennung reichen, damit sich zwei Notizen nicht treffen.
  static func number(_ id: UUID) -> Int {
    let bytes = id.uuid
    return -1 - [bytes.10, bytes.11, bytes.12, bytes.13, bytes.14, bytes.15].reduce(0) { $0 << 8 | Int($1) }
  }
}

// MARK: - TimetableRecord

extension TimetableRecord: SealedRecord {
  static var syncModel: SyncModel { .timetable }

  static func blankContent(for id: UUID) -> TimetablePayload {
    TimetablePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), name: "", validFromText: nil, validToText: nil,
      sourceKindRaw: "manual", sourceFetchedAt: nil, weekVariantCount: 1, referenceWeekAText: nil, bellSchedule: nil,
      isActive: false)
  }

  var plainContent: TimetablePayload {
    get {
      TimetablePayload(
        createdAt: createdAt, name: name, validFromText: validFromText, validToText: validToText,
        sourceKindRaw: sourceKindRaw, sourceFetchedAt: sourceFetchedAt, weekVariantCount: weekVariantCount,
        referenceWeekAText: referenceWeekAText, bellSchedule: plainBellSchedule, isActive: isActive)
    }
    set {
      name = newValue.name
      validFromText = newValue.validFromText
      validToText = newValue.validToText
      sourceKindRaw = newValue.sourceKindRaw
      sourceFetchedAt = newValue.sourceFetchedAt
      weekVariantCount = newValue.weekVariantCount
      referenceWeekAText = newValue.referenceWeekAText
      setPlainBellSchedule(newValue.bellSchedule)
      isActive = newValue.isActive
    }
  }

  func adoptMetadata(into content: inout TimetablePayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: TimetablePayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: TimetablePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .timetable(content)
  }
}

// MARK: - TimetableEntryRecord

extension TimetableEntryRecord: SealedRecord {
  static var syncModel: SyncModel { .timetableEntry }

  static func blankContent(for id: UUID) -> TimetableEntryPayload {
    TimetableEntryPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), weekVariantRaw: nil, weekdayRaw: 0, period: 1, schoolClassText: "",
      subjectText: "", originRaw: "manual", isManuallyEdited: false, timetableID: nil)
  }

  var plainContent: TimetableEntryPayload {
    get {
      TimetableEntryPayload(
        createdAt: createdAt, weekVariantRaw: weekVariantRaw, weekdayRaw: weekdayRaw, period: period,
        schoolClassText: schoolClassText, subjectText: subjectText, originRaw: originRaw, isManuallyEdited: isManuallyEdited,
        timetableID: timetable?.id)
    }
    set {
      weekVariantRaw = newValue.weekVariantRaw
      weekdayRaw = newValue.weekdayRaw
      period = newValue.period
      schoolClassText = newValue.schoolClassText
      subjectText = newValue.subjectText
      originRaw = newValue.originRaw
      isManuallyEdited = newValue.isManuallyEdited
    }
  }

  func adoptMetadata(into content: inout TimetableEntryPayload) {
    content.createdAt = createdAt
    content.timetableID = timetable?.id
  }

  func applyMetadata(of content: TimetableEntryPayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: TimetableEntryPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .timetableEntry(content)
  }
}

// MARK: - NonTeachingPeriodRecord

extension NonTeachingPeriodRecord: SealedRecord {
  static var syncModel: SyncModel { .nonTeachingPeriod }

  static func blankContent(for id: UUID) -> NonTeachingPeriodPayload {
    NonTeachingPeriodPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), fromText: "", toText: "", title: "", originRaw: nil)
  }

  var plainContent: NonTeachingPeriodPayload {
    get {
      NonTeachingPeriodPayload(
        createdAt: createdAt, fromText: fromText, toText: toText, title: title, originRaw: originRaw)
    }
    set {
      fromText = newValue.fromText
      toText = newValue.toText
      title = newValue.title
      originRaw = newValue.originRaw
    }
  }

  func adoptMetadata(into content: inout NonTeachingPeriodPayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: NonTeachingPeriodPayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: NonTeachingPeriodPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .nonTeachingPeriod(content)
  }
}

// MARK: - ScheduleChangeRecord

extension ScheduleChangeRecord: SealedRecord {
  static var syncModel: SyncModel { .scheduleChange }

  static func blankContent(for id: UUID) -> ScheduleChangePayload {
    ScheduleChangePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), kindRaw: "", originRaw: "manual", dayText: "", lessonKeyText: nil,
      period: nil, schoolClassText: nil, subjectText: nil)
  }

  var plainContent: ScheduleChangePayload {
    get {
      ScheduleChangePayload(
        createdAt: createdAt, kindRaw: kindRaw, originRaw: originRaw, dayText: dayText, lessonKeyText: lessonKeyText,
        period: period, schoolClassText: schoolClassText, subjectText: subjectText)
    }
    set {
      kindRaw = newValue.kindRaw
      originRaw = newValue.originRaw
      dayText = newValue.dayText
      lessonKeyText = newValue.lessonKeyText
      period = newValue.period
      schoolClassText = newValue.schoolClassText
      subjectText = newValue.subjectText
    }
  }

  func adoptMetadata(into content: inout ScheduleChangePayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: ScheduleChangePayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: ScheduleChangePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .scheduleChange(content)
  }
}

// MARK: - MaterialLinkRecord

extension MaterialLinkRecord: SealedRecord {
  static var syncModel: SyncModel { .materialLink }

  static func blankContent(for id: UUID) -> MaterialLinkPayload {
    MaterialLinkPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), lessonKeyText: BlankKey.text(id), dayText: "", position: 0, folderGrantName: "",
      relativePath: "", displayName: "", fileKindRaw: "other", oneDriveItemID: nil, oneDriveDriveID: nil, solution: nil,
      videoClips: nil)
  }

  var plainContent: MaterialLinkPayload {
    get {
      MaterialLinkPayload(
        createdAt: createdAt, lessonKeyText: lessonKeyText, dayText: dayText, position: position,
        folderGrantName: folderGrantName, relativePath: relativePath, displayName: displayName, fileKindRaw: fileKindRaw,
        oneDriveItemID: oneDriveItemID, oneDriveDriveID: oneDriveDriveID, solution: plainSolution,
        videoClips: plainClips.isEmpty ? nil : plainClips)
    }
    set {
      lessonKeyText = newValue.lessonKeyText
      dayText = newValue.dayText
      position = newValue.position
      folderGrantName = newValue.folderGrantName
      relativePath = newValue.relativePath
      displayName = newValue.displayName
      fileKindRaw = newValue.fileKindRaw
      oneDriveItemID = newValue.oneDriveItemID
      oneDriveDriveID = newValue.oneDriveDriveID
      setPlainSolution(newValue.solution)
      videoClipsData = VideoClips.encode(newValue.videoClips ?? [])
    }
  }

  func adoptMetadata(into content: inout MaterialLinkPayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: MaterialLinkPayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: MaterialLinkPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .materialLink(content)
  }
}

// MARK: - PenNoteRecord

extension PenNoteRecord: SealedRecord {
  static var syncModel: SyncModel { .penNote }

  static func blankContent(for id: UUID) -> PenNotePayload {
    PenNotePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), materialLinkID: nil, pageIndex: BlankKey.number(id), drawing: nil, pageWidth: 0,
      pageHeight: 0, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: PenNotePayload {
    get {
      PenNotePayload(
        createdAt: createdAt, materialLinkID: materialLink?.id, pageIndex: pageIndex, drawing: nil, pageWidth: pageWidth,
        pageHeight: pageHeight, updatedAt: updatedAt)
    }
    set {
      pageIndex = newValue.pageIndex
      pageWidth = newValue.pageWidth
      pageHeight = newValue.pageHeight
    }
  }

  func adoptMetadata(into content: inout PenNotePayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
    content.materialLinkID = materialLink?.id
    content.drawing = nil  // Verweis auf den Anhang: entsteht erst beim Export
  }

  func applyMetadata(of content: PenNotePayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: PenNotePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    var content = content
    content.drawing = attachments["drawing"]
    return .penNote(content)
  }

  func attachmentData() throws -> [String: Data] {
    var result: [String: Data] = [:]
    result["drawing"] = try openedAttachment(sealed: sealedDrawing, plain: drawingData, field: "drawing")
    return result
  }

  var hasPlainAttachments: Bool { drawingData != nil }

  func rekeyAttachments() {
    if let drawing { self.drawing = drawing }
  }

  func discardUnreadableAttachments() {
    if !canReplace(sealedDrawing, field: "drawing") { sealedDrawing = nil }
  }

  func sealPlainAttachments(with vault: DataVault, plainIsNewer: Bool) throws {
    if let plain = drawingData {
      if sealedDrawing == nil || plainIsNewer { sealedDrawing = try vault.sealAttachment(plain, id: recordID, field: "drawing") }
      drawingData = nil
    }
  }

  var drawing: Data? {
    get { try? openedAttachment(sealed: sealedDrawing, plain: drawingData, field: "drawing") }
    set {
      guard isReadable, canReplace(sealedDrawing, field: "drawing") else { return }
      guard let newValue else {
        sealedDrawing = nil
        drawingData = nil
        return
      }
      if let sealed = try? vault.sealAttachment(newValue, id: recordID, field: "drawing") {
        sealedDrawing = sealed
        drawingData = nil
      } else if let existing = sealedDrawing {
        vault.noteMissing(sealedBy: existing)  // Das Speichern scheitert dann, statt Lesbares abzulegen.
      } else {
        drawingData = newValue
      }
    }
  }
}

// MARK: - LessonInfoRecord

extension LessonInfoRecord: SealedRecord {
  static var syncModel: SyncModel { .lessonInfo }

  static func blankContent(for id: UUID) -> LessonInfoPayload {
    LessonInfoPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), lessonKeyText: BlankKey.text(id), topic: nil, toPrepare: nil, homework: nil,
      updatedAt: Date(timeIntervalSinceReferenceDate: 0), topicUpdatedAt: nil, toPrepareUpdatedAt: nil, homeworkUpdatedAt: nil)
  }

  var plainContent: LessonInfoPayload {
    get {
      LessonInfoPayload(
        createdAt: createdAt, lessonKeyText: lessonKeyText, topic: topic, toPrepare: toPrepare, homework: homework,
        updatedAt: updatedAt, topicUpdatedAt: topicUpdatedAt, toPrepareUpdatedAt: toPrepareUpdatedAt,
        homeworkUpdatedAt: homeworkUpdatedAt)
    }
    set {
      lessonKeyText = newValue.lessonKeyText
      topic = newValue.topic
      toPrepare = newValue.toPrepare
      homework = newValue.homework
      topicUpdatedAt = newValue.topicUpdatedAt
      toPrepareUpdatedAt = newValue.toPrepareUpdatedAt
      homeworkUpdatedAt = newValue.homeworkUpdatedAt
    }
  }

  func adoptMetadata(into content: inout LessonInfoPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: LessonInfoPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: LessonInfoPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .lessonInfo(content)
  }
}

// MARK: - BoardPageRecord

extension BoardPageRecord: SealedRecord {
  static var syncModel: SyncModel { .boardPage }

  static func blankContent(for id: UUID) -> BoardPagePayload {
    BoardPagePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), lessonKeyText: "", position: 0, backgroundRaw: "blank",
      backgroundImage: nil, drawing: nil, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: BoardPagePayload {
    get {
      BoardPagePayload(
        createdAt: createdAt, lessonKeyText: lessonKeyText, position: position, backgroundRaw: backgroundRaw,
        backgroundImage: nil, drawing: nil, updatedAt: updatedAt)
    }
    set {
      lessonKeyText = newValue.lessonKeyText
      position = newValue.position
      backgroundRaw = newValue.backgroundRaw
    }
  }

  func adoptMetadata(into content: inout BoardPagePayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
    content.backgroundImage = nil  // Verweis auf den Anhang: entsteht erst beim Export
    content.drawing = nil  // Verweis auf den Anhang: entsteht erst beim Export
  }

  func applyMetadata(of content: BoardPagePayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: BoardPagePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    var content = content
    content.backgroundImage = attachments["backgroundImage"]
    content.drawing = attachments["drawing"]
    return .boardPage(content)
  }

  func attachmentData() throws -> [String: Data] {
    var result: [String: Data] = [:]
    result["backgroundImage"] = try openedAttachment(sealed: sealedBackgroundImage, plain: backgroundImageData, field: "backgroundImage")
    result["drawing"] = try openedAttachment(sealed: sealedDrawing, plain: drawingData, field: "drawing")
    return result
  }

  var hasPlainAttachments: Bool { backgroundImageData != nil || drawingData != nil }

  func rekeyAttachments() {
    if let backgroundImage { self.backgroundImage = backgroundImage }
    if let drawing { self.drawing = drawing }
  }

  func discardUnreadableAttachments() {
    if !canReplace(sealedBackgroundImage, field: "backgroundImage") { sealedBackgroundImage = nil }
    if !canReplace(sealedDrawing, field: "drawing") { sealedDrawing = nil }
  }

  func sealPlainAttachments(with vault: DataVault, plainIsNewer: Bool) throws {
    if let plain = backgroundImageData {
      if sealedBackgroundImage == nil || plainIsNewer { sealedBackgroundImage = try vault.sealAttachment(plain, id: recordID, field: "backgroundImage") }
      backgroundImageData = nil
    }
    if let plain = drawingData {
      if sealedDrawing == nil || plainIsNewer { sealedDrawing = try vault.sealAttachment(plain, id: recordID, field: "drawing") }
      drawingData = nil
    }
  }

  var backgroundImage: Data? {
    get { try? openedAttachment(sealed: sealedBackgroundImage, plain: backgroundImageData, field: "backgroundImage") }
    set {
      guard isReadable, canReplace(sealedBackgroundImage, field: "backgroundImage") else { return }
      guard let newValue else {
        sealedBackgroundImage = nil
        backgroundImageData = nil
        return
      }
      if let sealed = try? vault.sealAttachment(newValue, id: recordID, field: "backgroundImage") {
        sealedBackgroundImage = sealed
        backgroundImageData = nil
      } else if let existing = sealedBackgroundImage {
        vault.noteMissing(sealedBy: existing)  // Das Speichern scheitert dann, statt Lesbares abzulegen.
      } else {
        backgroundImageData = newValue
      }
    }
  }

  var drawing: Data? {
    get { try? openedAttachment(sealed: sealedDrawing, plain: drawingData, field: "drawing") }
    set {
      guard isReadable, canReplace(sealedDrawing, field: "drawing") else { return }
      guard let newValue else {
        sealedDrawing = nil
        drawingData = nil
        return
      }
      if let sealed = try? vault.sealAttachment(newValue, id: recordID, field: "drawing") {
        sealedDrawing = sealed
        drawingData = nil
      } else if let existing = sealedDrawing {
        vault.noteMissing(sealedBy: existing)  // Das Speichern scheitert dann, statt Lesbares abzulegen.
      } else {
        drawingData = newValue
      }
    }
  }

  /// Ohne die Zeichnung zu laden und zu öffnen.
  var hasDrawing: Bool { sealedDrawing != nil || drawingData != nil }
}

// MARK: - SchoolYearRecord

extension SchoolYearRecord: SealedRecord {
  static var syncModel: SyncModel { .schoolYear }

  static func blankContent(for id: UUID) -> SchoolYearPayload {
    SchoolYearPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), firstDayText: "", secondTermStartText: "", lastDayText: "",
      gradeOverrides: [:])
  }

  var plainContent: SchoolYearPayload {
    get {
      SchoolYearPayload(
        createdAt: createdAt, firstDayText: firstDayText, secondTermStartText: secondTermStartText, lastDayText: lastDayText,
        gradeOverrides: plainGradeOverrides)
    }
    set {
      firstDayText = newValue.firstDayText
      secondTermStartText = newValue.secondTermStartText
      lastDayText = newValue.lastDayText
      setPlainGradeOverrides(newValue.gradeOverrides)
    }
  }

  func adoptMetadata(into content: inout SchoolYearPayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: SchoolYearPayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: SchoolYearPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .schoolYear(content)
  }
}

// MARK: - CoursePlanRecord

extension CoursePlanRecord: SealedRecord {
  static var syncModel: SyncModel { .coursePlan }

  static func blankContent(for id: UUID) -> CoursePlanPayload {
    CoursePlanPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), subjectText: "", gradeLevel: 0, startYear: 0, notes: nil)
  }

  var plainContent: CoursePlanPayload {
    get {
      CoursePlanPayload(
        createdAt: createdAt, subjectText: subjectText, gradeLevel: gradeLevel, startYear: startYear, notes: notes)
    }
    set {
      subjectText = newValue.subjectText
      gradeLevel = newValue.gradeLevel
      startYear = newValue.startYear
      notes = newValue.notes
    }
  }

  func adoptMetadata(into content: inout CoursePlanPayload) {
    content.createdAt = createdAt
  }

  func applyMetadata(of content: CoursePlanPayload) {
    createdAt = content.createdAt
  }

  static func payload(_ content: CoursePlanPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .coursePlan(content)
  }
}

// MARK: - PlanWeekRecord

extension PlanWeekRecord: SealedRecord {
  static var syncModel: SyncModel { .planWeek }

  static func blankContent(for id: UUID) -> PlanWeekPayload {
    PlanWeekPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), coursePlanID: nil, mondayText: nil, position: 0, topic: nil,
      notes: nil, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: PlanWeekPayload {
    get {
      PlanWeekPayload(
        createdAt: createdAt, coursePlanID: coursePlan?.id, mondayText: mondayText, position: position, topic: topic,
        notes: notes, updatedAt: updatedAt)
    }
    set {
      mondayText = newValue.mondayText
      position = newValue.position
      topic = newValue.topic
      notes = newValue.notes
    }
  }

  func adoptMetadata(into content: inout PlanWeekPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
    content.coursePlanID = coursePlan?.id
  }

  func applyMetadata(of content: PlanWeekPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: PlanWeekPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .planWeek(content)
  }
}

// MARK: - AssessmentRecord

extension AssessmentRecord: SealedRecord {
  static var syncModel: SyncModel { .assessment }

  static func blankContent(for id: UUID) -> AssessmentPayload {
    AssessmentPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), coursePlanID: nil, mondayText: nil, dayText: nil, kindRaw: "",
      title: "", updatedAt: Date(timeIntervalSinceReferenceDate: 0), gradingMaxQuarterPoints: nil, gradingSchemeRaw: nil,
      gradingThresholdsText: nil, gradingStepRaw: nil, gradingFormatRaw: nil)
  }

  var plainContent: AssessmentPayload {
    get {
      AssessmentPayload(
        createdAt: createdAt, coursePlanID: coursePlan?.id, mondayText: mondayText, dayText: dayText, kindRaw: kindRaw,
        title: title, updatedAt: updatedAt, gradingMaxQuarterPoints: gradingMaxQuarterPoints,
        gradingSchemeRaw: gradingSchemeRaw, gradingThresholdsText: gradingThresholdsText, gradingStepRaw: gradingStepRaw,
        gradingFormatRaw: gradingFormatRaw)
    }
    set {
      mondayText = newValue.mondayText
      dayText = newValue.dayText
      kindRaw = newValue.kindRaw
      title = newValue.title
      gradingMaxQuarterPoints = newValue.gradingMaxQuarterPoints
      gradingSchemeRaw = newValue.gradingSchemeRaw
      gradingThresholdsText = newValue.gradingThresholdsText
      gradingStepRaw = newValue.gradingStepRaw
      gradingFormatRaw = newValue.gradingFormatRaw
    }
  }

  func adoptMetadata(into content: inout AssessmentPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
    content.coursePlanID = coursePlan?.id
  }

  func applyMetadata(of content: AssessmentPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: AssessmentPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .assessment(content)
  }
}

// MARK: - ThemeRecord

extension ThemeRecord: SealedRecord {
  static var syncModel: SyncModel { .theme }

  static func blankContent(for id: UUID) -> ThemePayload {
    ThemePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), baseToneRaw: "warm", accentHex: nil, appearanceModeRaw: "system",
      updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: ThemePayload {
    get {
      ThemePayload(
        createdAt: createdAt, baseToneRaw: baseToneRaw, accentHex: accentHex, appearanceModeRaw: appearanceModeRaw,
        updatedAt: updatedAt)
    }
    set {
      baseToneRaw = newValue.baseToneRaw
      accentHex = newValue.accentHex
      appearanceModeRaw = newValue.appearanceModeRaw
    }
  }

  func adoptMetadata(into content: inout ThemePayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: ThemePayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: ThemePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .theme(content)
  }
}

// MARK: - WorkTimeEntryRecord

extension WorkTimeEntryRecord: SealedRecord {
  static var syncModel: SyncModel { .workTimeEntry }

  static func blankContent(for id: UUID) -> WorkTimeEntryPayload {
    WorkTimeEntryPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), startedAt: Date(timeIntervalSinceReferenceDate: 0),
      endedAt: Date(timeIntervalSinceReferenceDate: 0), activityRaw: "other", schoolClassText: nil, subjectText: nil,
      note: nil, originRaw: "manual", updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: WorkTimeEntryPayload {
    get {
      WorkTimeEntryPayload(
        createdAt: createdAt, startedAt: startedAt, endedAt: endedAt, activityRaw: activityRaw,
        schoolClassText: schoolClassText, subjectText: subjectText, note: note, originRaw: originRaw, updatedAt: updatedAt)
    }
    set {
      startedAt = newValue.startedAt
      endedAt = newValue.endedAt
      activityRaw = newValue.activityRaw
      schoolClassText = newValue.schoolClassText
      subjectText = newValue.subjectText
      note = newValue.note
      originRaw = newValue.originRaw
    }
  }

  func adoptMetadata(into content: inout WorkTimeEntryPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: WorkTimeEntryPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: WorkTimeEntryPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .workTimeEntry(content)
  }
}

// MARK: - WorkTimeSettingsRecord

extension WorkTimeSettingsRecord: SealedRecord {
  static var syncModel: SyncModel { .workTimeSettings }

  static func blankContent(for id: UUID) -> WorkTimeSettingsPayload {
    WorkTimeSettingsPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: true,
      updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: WorkTimeSettingsPayload {
    get {
      WorkTimeSettingsPayload(
        createdAt: createdAt, weeklyTargetMinutes: weeklyTargetMinutes, daysOffPerYear: daysOffPerYear,
        countsTeaching: countsTeaching, updatedAt: updatedAt)
    }
    set {
      weeklyTargetMinutes = newValue.weeklyTargetMinutes
      daysOffPerYear = newValue.daysOffPerYear
      countsTeaching = newValue.countsTeaching
    }
  }

  func adoptMetadata(into content: inout WorkTimeSettingsPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: WorkTimeSettingsPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: WorkTimeSettingsPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .workTimeSettings(content)
  }
}

// MARK: - StudentRecord

extension StudentRecord: SealedRecord {
  static var syncModel: SyncModel { .student }

  static func blankContent(for id: UUID) -> StudentPayload {
    StudentPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), schoolClassText: "", startYear: 0, displayName: "", genderRaw: nil,
      position: 0, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: StudentPayload {
    get {
      StudentPayload(
        createdAt: createdAt, schoolClassText: schoolClassText, startYear: startYear, displayName: displayName,
        genderRaw: genderRaw, position: position, updatedAt: updatedAt)
    }
    set {
      schoolClassText = newValue.schoolClassText
      startYear = newValue.startYear
      displayName = newValue.displayName
      genderRaw = newValue.genderRaw
      position = newValue.position
    }
  }

  func adoptMetadata(into content: inout StudentPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: StudentPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: StudentPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .student(content)
  }
}

// MARK: - WebLinkRecord

extension WebLinkRecord: SealedRecord {
  static var syncModel: SyncModel { .webLink }

  static func blankContent(for id: UUID) -> WebLinkPayload {
    WebLinkPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), lessonKeyText: "", dayText: "", position: 0, urlText: "", title: "",
      videoClips: nil, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: WebLinkPayload {
    get {
      let clips = VideoClips.decode(videoClipsData)
      return WebLinkPayload(
        createdAt: createdAt, lessonKeyText: lessonKeyText, dayText: dayText, position: position, urlText: urlText, title: title,
        videoClips: clips.isEmpty ? nil : clips, updatedAt: updatedAt)
    }
    set {
      lessonKeyText = newValue.lessonKeyText
      dayText = newValue.dayText
      position = newValue.position
      urlText = newValue.urlText
      title = newValue.title
      videoClipsData = VideoClips.encode(newValue.videoClips ?? [])
    }
  }

  func adoptMetadata(into content: inout WebLinkPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: WebLinkPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: WebLinkPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .webLink(content)
  }
}

// MARK: - SeatingRuleRecord

extension SeatingRuleRecord: SealedRecord {
  static var syncModel: SyncModel { .seatingRule }

  static func blankContent(for id: UUID) -> SeatingRulePayload {
    SeatingRulePayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), schoolClassText: "", startYear: 0, kindRaw: "", studentID: nil,
      otherStudentID: nil, seatRow: nil, seatColumn: nil, isEnabled: true, updatedAt: Date(timeIntervalSinceReferenceDate: 0))
  }

  var plainContent: SeatingRulePayload {
    get {
      SeatingRulePayload(
        createdAt: createdAt, schoolClassText: schoolClassText, startYear: startYear, kindRaw: kindRaw, studentID: studentID,
        otherStudentID: otherStudentID, seatRow: seatRow, seatColumn: seatColumn, isEnabled: isEnabled, updatedAt: updatedAt)
    }
    set {
      schoolClassText = newValue.schoolClassText
      startYear = newValue.startYear
      kindRaw = newValue.kindRaw
      studentID = newValue.studentID
      otherStudentID = newValue.otherStudentID
      seatRow = newValue.seatRow
      seatColumn = newValue.seatColumn
      isEnabled = newValue.isEnabled
    }
  }

  func adoptMetadata(into content: inout SeatingRulePayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: SeatingRulePayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: SeatingRulePayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .seatingRule(content)
  }
}

// MARK: - SeatingPlanRecord

extension SeatingPlanRecord: SealedRecord {
  static var syncModel: SyncModel { .seatingPlan }

  static func blankContent(for id: UUID) -> SeatingPlanPayload {
    SeatingPlanPayload(
      createdAt: Date(timeIntervalSinceReferenceDate: 0), schoolClassText: "", startYear: 0, name: "", roomName: nil,
      layoutText: "", assignmentsText: "", seedText: nil, activatedAt: nil,
      updatedAt: Date(timeIntervalSinceReferenceDate: 0), tablesText: nil, frontRows: nil)
  }

  var plainContent: SeatingPlanPayload {
    get {
      SeatingPlanPayload(
        createdAt: createdAt, schoolClassText: schoolClassText, startYear: startYear, name: name, roomName: roomName,
        layoutText: layoutText, assignmentsText: assignmentsText, seedText: seedText, activatedAt: activatedAt,
        updatedAt: updatedAt, tablesText: tablesText, frontRows: frontRows)
    }
    set {
      schoolClassText = newValue.schoolClassText
      startYear = newValue.startYear
      name = newValue.name
      roomName = newValue.roomName
      layoutText = newValue.layoutText
      assignmentsText = newValue.assignmentsText
      seedText = newValue.seedText
      activatedAt = newValue.activatedAt
      tablesText = newValue.tablesText
      frontRows = newValue.frontRows
    }
  }

  func adoptMetadata(into content: inout SeatingPlanPayload) {
    content.createdAt = createdAt
    content.updatedAt = updatedAt
  }

  func applyMetadata(of content: SeatingPlanPayload) {
    createdAt = content.createdAt
    updatedAt = content.updatedAt
  }

  static func payload(_ content: SeatingPlanPayload, attachments: [String: AttachmentRef]) -> RecordPayload {
    .seatingPlan(content)
  }
}

// MARK: - Hilfen für zusammengesetzte Felder

extension SealedRecord {
  /// Ein Anhang im Klartext; `nil` = keiner gesetzt.
  fileprivate func openedAttachment(sealed: Data?, plain: Data?, field: String) throws -> Data? {
    guard let sealed else { return plain }
    return try vault.openAttachment(sealed, id: recordID, field: field)
  }

  /// Einen Anhang, den dieses Gerät nicht öffnen kann, nie überschreiben: Er sähe nur leer aus.
  fileprivate func canReplace(_ sealed: Data?, field: String) -> Bool {
    guard let sealed else { return true }
    return (try? vault.openAttachment(sealed, id: recordID, field: field)) != nil
  }
}

extension TimetableRecord {
  /// Ein unlesbares Zeitraster gilt wie „keines“.
  fileprivate var plainBellSchedule: BellSchedule? {
    bellScheduleData.flatMap { try? JSONDecoder().decode(BellSchedule.self, from: $0) }
  }

  fileprivate func setPlainBellSchedule(_ schedule: BellSchedule?) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    bellScheduleData = schedule.flatMap { try? encoder.encode($0) }
  }
}

extension SchoolYearRecord {
  /// Eine unlesbare Zuordnung von Hand gilt wie „keine“.
  fileprivate var plainGradeOverrides: [String: Int] {
    gradeOverridesData.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
  }

  fileprivate func setPlainGradeOverrides(_ overrides: [String: Int]) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    gradeOverridesData = overrides.isEmpty ? nil : try? encoder.encode(overrides)
  }
}

extension MaterialLinkRecord {
  /// `nil`, solange kein Pfad gesetzt ist.
  fileprivate var plainSolution: MaterialReference? {
    guard let path = solutionRelativePath, !path.isEmpty else { return nil }
    return MaterialReference(
      folderGrantName: solutionFolderGrantName ?? "", relativePath: path, displayName: solutionDisplayName ?? "",
      fileKind: MaterialLinkPayload.fileKind(stored: solutionFileKindRaw ?? "", path: path),
      oneDriveItemID: solutionOneDriveItemID, oneDriveDriveID: solutionOneDriveDriveID)
  }

  fileprivate func setPlainSolution(_ reference: MaterialReference?) {
    solutionFolderGrantName = reference?.folderGrantName
    solutionRelativePath = reference?.relativePath
    solutionDisplayName = reference?.displayName
    solutionFileKindRaw = reference?.fileKind.storedRaw
    solutionOneDriveItemID = reference?.oneDriveItemID
    solutionOneDriveDriveID = reference?.oneDriveDriveID
  }

  fileprivate var plainClips: [VideoClip] { VideoClips.decode(videoClipsData) }
}
