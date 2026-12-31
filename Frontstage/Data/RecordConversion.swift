import Foundation
import FrontstageCore

// Übersetzung zwischen den SwiftData-Datensätzen (Rohwerte, Text) und den reinen Kern-Typen.
// Unlesbare Rohwerte führen nie zum Absturz: Sie ergeben `nil` oder einen dokumentierten Rückfallwert.
// Die Übersetzung steht am Inhalt (`…Payload`), der Datensatz reicht sie durch: So gilt sie für lesbare und verschlüsselte
// Datensätze gleich (`SealedRecord.content`, ADR-0031).
// Hinweis zu Swift: Eine `extension` auf einer `@Model`-Klasse ist erlaubt, solange sie keine
// gespeicherten Eigenschaften hinzufügt; berechnete Eigenschaften und Methoden sind unproblematisch.

// MARK: - Stundenplan

extension TimetableRecord {
  /// Berechnet den Kern-Stundenplan. Fehlt die Bezugswoche, gilt der Tag von `createdAt`;
  /// ein nicht lesbares Zeitraster ergibt ein leeres Zeitraster.
  func makeTimetable() -> Timetable {
    let content = content
    let referenceWeek =
      content.referenceWeekAText.flatMap { CalendarDay(storageText: $0) }
      ?? CalendarDay(createdAt, calendar: .current)
    // Die Beziehung ist ungeordnet: für ein stabiles Ergebnis nach Wochentag und Stunde sortieren.
    let converted = readableEntries.compactMap { $0.makeEntry() }.sorted {
      ($0.weekday.rawValue, $0.period, $0.schoolClass.normalized)
        < ($1.weekday.rawValue, $1.period, $1.schoolClass.normalized)
    }
    return Timetable(
      weekVariantCount: content.weekVariantCount, referenceWeekA: referenceWeek,
      bellSchedule: content.bellSchedule ?? BellSchedule(), entries: converted)
  }

  /// Einträge, die dieses Gerät lesen kann.
  var readableEntries: [TimetableEntryRecord] { (entries ?? []).filter(\.isReadable) }

  func setBellSchedule(_ schedule: BellSchedule) { content.bellSchedule = schedule }

  func snapshot() -> TimetableSnapshot {
    TimetableSnapshot(id: id, isActive: content.isActive, createdAt: createdAt)
  }
}

extension TimetableEntryPayload {
  /// `nil` bei ungültigem Wochentag oder ungültiger Wochenvariante.
  func makeEntry() -> TimetableEntry? {
    guard let weekday = Weekday(rawValue: weekdayRaw) else { return nil }
    var variant: WeekVariant?
    if let raw = weekVariantRaw {
      guard let parsed = WeekVariant(rawValue: raw) else { return nil }
      variant = parsed
    }
    return TimetableEntry(
      weekVariant: variant, weekday: weekday, period: period, schoolClass: SchoolClass(schoolClassText),
      subject: Subject(subjectText))
  }

  /// Übernimmt die Felder des Eintrags; Klasse normalisiert, Fach in Anzeigeschreibweise.
  /// `isManuallyEdited` bleibt unberührt, das entscheidet der Aufrufer.
  mutating func apply(_ entry: TimetableEntry, origin: Origin) {
    weekVariantRaw = entry.weekVariant?.rawValue
    weekdayRaw = entry.weekday.rawValue
    period = entry.period
    schoolClassText = entry.schoolClass.normalized
    subjectText = entry.subject.display
    originRaw = origin.rawValue
  }

  /// Herkunft; ein unbekannter Rohwert gilt als `.manual`.
  var origin: Origin { Origin(rawValue: originRaw) ?? .manual }
}

extension TimetableEntryRecord {
  func makeEntry() -> TimetableEntry? { content.makeEntry() }
  func apply(_ entry: TimetableEntry, origin: Origin) { content.apply(entry, origin: origin) }
  var origin: Origin { content.origin }

  func snapshot() -> TimetableEntrySnapshot? {
    guard let entry = makeEntry() else { return nil }
    return TimetableEntrySnapshot(id: id, timetableID: timetable?.id, entry: entry, createdAt: createdAt)
  }
}

// MARK: - Unterrichtsfreie Zeit und Abweichungen

extension NonTeachingPeriodPayload {
  /// `nil`, wenn einer der beiden Tagestexte nicht lesbar ist.
  func makePeriod() -> NonTeachingPeriod? {
    guard let from = CalendarDay(storageText: fromText), let to = CalendarDay(storageText: toText) else {
      return nil
    }
    return NonTeachingPeriod(from: from, to: to, title: title, origin: NonTeachingPeriodOrigin(raw: originRaw))
  }

  /// Schreibt `nil` für `manual`, damit vorhandene Zeiträume ihre Form im Datenordner behalten.
  mutating func apply(_ period: NonTeachingPeriod) {
    fromText = period.from.storageText
    toText = period.to.storageText
    title = period.title
    originRaw = period.origin.storedRaw
  }
}

extension NonTeachingPeriodRecord {
  func makePeriod() -> NonTeachingPeriod? { content.makePeriod() }
  func apply(_ period: NonTeachingPeriod) { content.apply(period) }

  func snapshot() -> NonTeachingPeriodSnapshot? {
    guard let period = makePeriod() else { return nil }
    return NonTeachingPeriodSnapshot(id: id, period: period, createdAt: createdAt)
  }
}

extension ScheduleChangePayload {
  private static let cancellationKind = "cancellation"
  private static let substituteKind = "substituteLesson"

  /// `nil` bei unbekannter Art oder fehlenden/unlesbaren Feldern.
  func makeChange() -> ScheduleChange? {
    let origin = Origin(rawValue: originRaw) ?? .manual
    switch kindRaw {
    case Self.cancellationKind:
      guard let text = lessonKeyText, let key = LessonKey(storageText: text) else { return nil }
      return .cancellation(key, origin)
    case Self.substituteKind:
      guard let day = CalendarDay(storageText: dayText), let period, let schoolClassText,
        let subjectText
      else { return nil }
      return .substituteLesson(
        date: day, period: period, schoolClass: SchoolClass(schoolClassText),
        subject: Subject(subjectText), origin)
    default:
      return nil
    }
  }

  /// Schreibt alle Felder neu; Felder der jeweils anderen Art werden auf `nil` gesetzt.
  mutating func apply(_ change: ScheduleChange) {
    switch change {
    case .cancellation(let key, let origin):
      kindRaw = Self.cancellationKind
      originRaw = origin.rawValue
      dayText = key.date.storageText
      lessonKeyText = key.storageText
      period = nil
      schoolClassText = nil
      subjectText = nil
    case .substituteLesson(let date, let lessonPeriod, let schoolClass, let subject, let origin):
      kindRaw = Self.substituteKind
      originRaw = origin.rawValue
      dayText = date.storageText
      lessonKeyText = nil
      period = lessonPeriod
      schoolClassText = schoolClass.normalized
      subjectText = subject.display
    }
  }
}

extension ScheduleChangeRecord {
  func makeChange() -> ScheduleChange? { content.makeChange() }
  func apply(_ change: ScheduleChange) { content.apply(change) }

  func snapshot() -> ScheduleChangeSnapshot? {
    guard let change = makeChange() else { return nil }
    return ScheduleChangeSnapshot(id: id, change: change, createdAt: createdAt)
  }
}

// MARK: - Material, Stiftnotizen, Tafel

extension MaterialLinkPayload {
  /// Schlüssel der Stunde; `nil` bei „Material ohne Stunde“ oder unlesbarem Text.
  var lessonKey: LessonKey? { LessonKey(storageText: lessonKeyText) }

  /// Setzt Schlüsseltext und Tagestext zugleich (Abfrage je Tag, ohne das Schlüsselformat zu kennen).
  mutating func setLessonKey(_ key: LessonKey) {
    lessonKeyText = key.storageText
    dayText = key.date.storageText
  }

  /// Ein Video steht als „other“ in der Datenbank, die Endung macht es kenntlich (Q-75, ADR-0030).
  static func fileKind(stored: String, path: String) -> MaterialFileKind {
    MaterialFileKind(storedRaw: stored, fileExtension: (path as NSString).pathExtension)
  }

  /// Verweis aus den Feldern am Datensatz; ein unbekannter `fileKindRaw` ergibt `.other`.
  var reference: MaterialReference {
    MaterialReference(
      folderGrantName: folderGrantName, relativePath: relativePath, displayName: displayName,
      fileKind: Self.fileKind(stored: fileKindRaw, path: relativePath), oneDriveItemID: oneDriveItemID,
      oneDriveDriveID: oneDriveDriveID)
  }

  mutating func setReference(_ reference: MaterialReference) {
    folderGrantName = reference.folderGrantName
    relativePath = reference.relativePath
    displayName = reference.displayName
    fileKindRaw = reference.fileKind.storedRaw
    oneDriveItemID = reference.oneDriveItemID
    oneDriveDriveID = reference.oneDriveDriveID
  }
}

extension MaterialLinkRecord {
  var lessonKey: LessonKey? { content.lessonKey }
  func setLessonKey(_ key: LessonKey) { content.setLessonKey(key) }
  var reference: MaterialReference { content.reference }
  func setReference(_ reference: MaterialReference) { content.setReference(reference) }

  /// Lösung (FR-6.3); `nil`, solange kein Pfad gesetzt ist.
  var solution: MaterialReference? { content.solution }
  /// Setzt oder entfernt (`nil`) die Lösung.
  func setSolution(_ reference: MaterialReference?) { content.solution = reference }

  /// Ausschnitte (FR-25.1), nach Anfang geordnet.
  var videoClips: [VideoClip] { content.videoClips ?? [] }
  func setVideoClips(_ clips: [VideoClip]) {
    let tidy = VideoClips.normalized(clips)
    content.videoClips = tidy.isEmpty ? nil : tidy
  }

  func snapshot() -> MaterialLinkSnapshot {
    let content = content
    return MaterialLinkSnapshot(
      id: id, lessonKeyText: content.lessonKeyText, fileIdentity: content.reference.fileIdentity, createdAt: createdAt,
      hasSolution: content.solution != nil, hasVideoClips: !(content.videoClips ?? []).isEmpty)
  }
}

extension PenNoteRecord {
  func snapshot() -> PenNoteSnapshot {
    PenNoteSnapshot(
      id: id, linkID: materialLink?.id, pageIndex: content.pageIndex, createdAt: createdAt, updatedAt: updatedAt)
  }
}

extension BoardPageRecord {
  /// Hintergrund der Seite; ein unbekannter Rohwert ergibt `.blank`.
  var background: BoardBackground {
    get { BoardBackground(rawValue: content.backgroundRaw) ?? .blank }
    set { content.backgroundRaw = newValue.rawValue }
  }
}

// MARK: - Stundenangaben

extension LessonInfoPayload {
  func makeInfo() -> LessonInfo {
    LessonInfo(topic: topic, toPrepare: toPrepare, homework: homework)
  }

  /// Übernimmt nur geänderte Felder, setzt deren `*UpdatedAt` und `updatedAt` auf `now`.
  /// Verglichen wird der normalisierte neue Wert mit dem gespeicherten.
  mutating func apply(_ info: LessonInfo, now: Date) {
    let new = info.normalized()
    var changed = false
    if new.topic != topic {
      topic = new.topic
      topicUpdatedAt = now
      changed = true
    }
    if new.toPrepare != toPrepare {
      toPrepare = new.toPrepare
      toPrepareUpdatedAt = now
      changed = true
    }
    if new.homework != homework {
      homework = new.homework
      homeworkUpdatedAt = now
      changed = true
    }
    if changed { updatedAt = now }
  }
}

extension LessonInfoRecord {
  func makeInfo() -> LessonInfo { content.makeInfo() }
  func apply(_ info: LessonInfo, now: Date) { content.apply(info, now: now) }

  func snapshot() -> LessonInfoSnapshot {
    let content = content
    var stamps: [LessonInfoField: Date] = [:]
    if let topicUpdatedAt = content.topicUpdatedAt { stamps[.topic] = topicUpdatedAt }
    if let toPrepareUpdatedAt = content.toPrepareUpdatedAt { stamps[.toPrepare] = toPrepareUpdatedAt }
    if let homeworkUpdatedAt = content.homeworkUpdatedAt { stamps[.homework] = homeworkUpdatedAt }
    return LessonInfoSnapshot(
      id: id, lessonKeyText: content.lessonKeyText, createdAt: createdAt, fieldUpdatedAt: stamps)
  }
}
