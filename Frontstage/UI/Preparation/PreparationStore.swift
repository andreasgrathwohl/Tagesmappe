import Foundation
import FrontstageCore

/// Wertabbild einer Zuordnung (`MaterialLinkRecord`) oder eines Links (`WebLinkRecord`) für die Oberfläche: Die View-Modelle halten
/// Werte statt SwiftData-Objekten und bleiben so ohne SwiftData-Import testbar.
struct MaterialLinkItem: Identifiable, Hashable, Sendable {
  let id: UUID
  /// `nil` bei Material, dessen Schlüssel sich nicht lesen lässt.
  var lessonKey: LessonKey?
  var position: Int
  var reference: MaterialReference
  /// Lösung neben dem Blatt (FR-6.3); `nil` = keine.
  var solution: MaterialReference? = nil
  /// Ausschnitte eines Videos (FR-25.1).
  var videoClips: [VideoClip] = []
  /// Link statt Datei (FR-26). `reference` ist dann nur ein Platzhalter mit Name und Art, damit Reihenfolge, Kacheln und
  /// Listen keinen zweiten Weg brauchen; eine Datei gibt es dazu nicht.
  var webLink: WebLink? = nil
}

/// Schmale Sicht auf die Daten für Tagesansicht, Vorbereiten und Einrichten.
///
/// Swift-Hinweis: Hat `DataStore` eine Methode schon mit gleichem Namen und gleicher Signatur,
/// erfüllt sie die Protokollanforderung ohne weiteren Code (Standardargumente und
/// `@discardableResult` gehören nicht zur Signatur). Nur die Wert-Methoden unten sind neu und
/// bilden `MaterialLinkRecord` auf `MaterialLinkItem` ab.
@MainActor protocol PreparationStore: AnyObject {
  var revision: Int { get }

  // Stundenplan, Zeiträume, Abweichungen
  func timetable() throws -> Timetable?
  func lessons(on day: CalendarDay) throws -> [Lesson]
  func nextLesson(after key: LessonKey) throws -> LessonKey?
  func manuallyEditedEntries() throws -> Set<TimetableEntry>
  func addEntry(_ entry: TimetableEntry, origin: Origin) throws
  func replaceEntry(_ old: TimetableEntry, with new: TimetableEntry) throws
  func removeEntry(_ entry: TimetableEntry) throws
  func setWeekVariants(count: Int, referenceWeekA: CalendarDay) throws
  func setBellSchedule(_ schedule: BellSchedule) throws
  func nonTeachingPeriods() throws -> [NonTeachingPeriod]
  func addNonTeachingPeriod(_ period: NonTeachingPeriod) throws
  func removeNonTeachingPeriod(_ period: NonTeachingPeriod) throws
  /// Ferien übernehmen (FR-7.1): entfernt `removals` (nur übernommene), legt `additions` an, ein Speichervorgang.
  func applyHolidayImport(_ plan: HolidayImportPlan) throws
  func scheduleChanges() throws -> [ScheduleChange]
  func markCancelled(_ key: LessonKey) throws
  func removeCancellation(_ key: LessonKey) throws -> Bool
  func addSubstituteLesson(date: CalendarDay, period: Int, schoolClass: SchoolClass, subject: Subject)
    throws -> LessonKey?
  func removeSubstituteLesson(date: CalendarDay, period: Int, schoolClass: SchoolClass, subject: Subject)
    throws -> Bool

  // Übernehmen und Stundenangaben
  func candidateLessons(for schoolClass: SchoolClass, from day: CalendarDay, maxDays: Int) throws -> [Lesson]
  func selectableClasses(excluding: SchoolClass) throws -> [SchoolClass]
  func copyMaterialLinks(from source: LessonKey, to target: LessonKey) throws -> Int
  func moveLinks(in key: LessonKey, fromOffsets: IndexSet, toOffset: Int) throws
  func moveAllLinksToNextLesson(from key: LessonKey) throws -> LessonKey?
  // Ganze Vorbereitung verschieben (FR-8.1)
  func hasPreparation(_ key: LessonKey) throws -> Bool
  func movePreparation(from source: LessonKey, to target: LessonKey) throws -> PreparationMoveResult
  func undoPreparationMove(_ move: PreparationMove) throws -> PreparationMoveUndo
  func folderGrantNames() throws -> Set<String>
  func lessonInfo(for key: LessonKey) throws -> LessonInfo
  func setLessonInfo(_ info: LessonInfo, for key: LessonKey) throws
  /// Themen vieler Stunden auf einmal (Suche im Schnellzugriff, FR-23.3); Stunden ohne Thema fehlen.
  func lessonTopics(for lessons: [Lesson]) throws -> [LessonKey: String]

  // Jahresplan (FR-15.5, FR-15.6); `DataStore` erfüllt beide über `DataStore+CoursePlans`.
  func lessonPlanHint(for lesson: Lesson) throws -> LessonPlanHint?
  func plannedAssessments(inWeekOf monday: CalendarDay) throws -> [PlannedAssessment]

  // Zuordnungen als Werte und über ihre id
  func materialLinkItems(for key: LessonKey) throws -> [MaterialLinkItem]
  func materialLinkItems(from: CalendarDay, through: CalendarDay) throws -> [MaterialLinkItem]
  func orphanedLinkItems(on day: CalendarDay) throws -> [MaterialLinkItem]
  func materialLinkItem(id: UUID) throws -> MaterialLinkItem?
  func assignItem(_ reference: MaterialReference, to key: LessonKey, at index: Int?) throws -> MaterialLinkItem
  /// Link an die Stunde hängen (FR-26); steht die Adresse schon dort, der vorhandene.
  func addWebLinkItem(_ link: WebLink, to key: LessonKey) throws -> MaterialLinkItem
  func updateWebLink(_ link: WebLink, id: UUID) throws
  func moveLinkToNextLesson(id: UUID) throws -> LessonKey?
  func moveLink(id: UUID, to key: LessonKey) throws
  func removeLink(id: UUID) throws
  /// Lösung setzen oder entfernen (FR-6.3); unbekannte id → nichts geändert.
  func setSolution(_ reference: MaterialReference?, forLinkID id: UUID) throws
  /// Ausschnitte eines Videos ersetzen (FR-25.1); unbekannte id → nichts geändert.
  func setVideoClips(_ clips: [VideoClip], forLinkID id: UUID) throws
}

/// Vorgaben für Test-Attrappen ohne Jahresplan: kein Hinweis, keine Leistungsnachweise.
///
/// Swift-Hinweis: Diese Vorgaben greifen auch über `any PreparationStore` nur, weil beide Methoden als
/// **Anforderung** im Protokoll stehen. `DataStore` liefert eigene Methoden gleicher Signatur und gewinnt.
extension PreparationStore {
  func lessonPlanHint(for lesson: Lesson) throws -> LessonPlanHint? { nil }
  func plannedAssessments(inWeekOf monday: CalendarDay) throws -> [PlannedAssessment] { [] }
}

extension MaterialLinkItem {
  init(_ record: MaterialLinkRecord) {
    self.init(
      id: record.id, lessonKey: record.lessonKey, position: record.content.position, reference: record.reference,
      solution: record.solution, videoClips: record.videoClips)
  }

  init(_ record: WebLinkRecord) {
    let link = record.link
    self.init(
      id: record.id, lessonKey: record.lessonKey, position: record.content.position,
      reference: MaterialReference(
        folderGrantName: "", relativePath: "weblink/\(record.id.uuidString)",
        displayName: link?.displayName ?? record.content.title, fileKind: link?.kind.isVideo == true ? .video : .other),
      videoClips: record.videoClips, webLink: link)
  }

  /// Swift-Hinweis: `any LessonOrdered` kann beides sein; `as?` fragt nach dem wirklichen Typ.
  init?(_ item: any LessonOrdered) {
    if let record = item as? MaterialLinkRecord {
      self.init(record)
    } else if let record = item as? WebLinkRecord {
      self.init(record)
    } else {
      return nil
    }
  }
}

extension DataStore: PreparationStore {
  func materialLinkItems(for key: LessonKey) throws -> [MaterialLinkItem] {
    try lessonItems(for: key).compactMap { MaterialLinkItem($0) }
  }

  func materialLinkItems(from: CalendarDay, through: CalendarDay) throws -> [MaterialLinkItem] {
    try lessonItems(from: from, through: through).compactMap { MaterialLinkItem($0) }
  }

  func orphanedLinkItems(on day: CalendarDay) throws -> [MaterialLinkItem] {
    var items: [any LessonOrdered] = try orphanedLinks(on: day)
    for link in try orphanedWebLinks(on: day) { items.append(link) }
    return items.sorted { Self.lessonOrder($0, $1) }.compactMap { MaterialLinkItem($0) }
  }

  /// Unbekannte id → `nil`.
  func materialLinkItem(id: UUID) throws -> MaterialLinkItem? {
    try lessonItem(id: id).flatMap { MaterialLinkItem($0) }
  }

  private func lessonItem(id: UUID) throws -> (any LessonOrdered)? {
    if let record = try link(id: id) { return record }
    return try webLink(id: id)
  }

  func addWebLinkItem(_ link: WebLink, to key: LessonKey) throws -> MaterialLinkItem {
    MaterialLinkItem(try addWebLink(link, to: key))
  }

  func assignItem(_ reference: MaterialReference, to key: LessonKey, at index: Int?) throws -> MaterialLinkItem {
    MaterialLinkItem(try assign(reference, to: key, at: index))
  }

  /// Unbekannte id → `nil`, nichts geändert.
  func moveLinkToNextLesson(id: UUID) throws -> LessonKey? {
    guard let record = try lessonItem(id: id) else { return nil }
    return try moveLinkToNextLesson(record)
  }

  /// Unbekannte id → nichts geändert.
  func moveLink(id: UUID, to key: LessonKey) throws {
    guard let record = try lessonItem(id: id) else { return }
    try moveLink(record, to: key)
  }

  /// Unbekannte id → nichts geändert.
  func removeLink(id: UUID) throws {
    if let record = try link(id: id) {
      try removeLink(record)
    } else if let record = try webLink(id: id) {
      modelContext.delete(record)
      try saveAndBump()
    }
  }
}
