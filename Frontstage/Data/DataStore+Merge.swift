import Foundation
import FrontstageCore
import OSLog
import SwiftData

/// Zusammenführen doppelter Datensätze nach einer iCloud-Synchronisierung (Architecture Doc,
/// Nebenläufigkeit). Die Entscheidung trifft der reine Kern (`SyncMerger`); hier wird nur angewendet.
extension DataStore {
  /// Bildet alle Datensätze als Wertabbilder ab (Mengen im Hunderterbereich, daher vollständig geladen).
  /// Unlesbare Einträge, Abweichungen und Zeiträume (Rohtext nicht auswertbar) fehlen im Schnappschuss
  /// und bleiben damit unangetastet.
  func makeSyncSnapshot() throws -> SyncSnapshot {
    try LoadedRecords(modelContext).snapshot()
  }

  /// Schnappschuss → Plan → anwenden → speichern. Idempotent; ein leerer Plan speichert nichts.
  ///
  /// Kann dieses Gerät etwas nicht lesen (Schlüssel fehlt), führt es gar nicht zusammen: Eine Entscheidung auf halber Datenlage
  /// könnte mit einem aufgegebenen Datensatz auch dessen unlesbare Kinder löschen. Beschädigte Datensätze werden dagegen nur übergangen,
  /// sonst hielte ein einziger das Zusammenführen für immer an.
  @discardableResult
  func mergeDuplicates() throws -> MergePlan {
    guard try !isAwaitingKeys() else { return MergePlan() }
    // Einmal laden: dieselben Datensätze liefern den Schnappschuss und die id-Wörterbücher.
    let loaded = try LoadedRecords(modelContext)
    let plan = SyncMerger.plan(for: loaded.snapshot())
    let coursePlan = CoursePlanMerger.plan(for: loaded.coursePlanSnapshot())
    // Eine Zeichnung, die sich nicht öffnen lässt, sähe beim Übernehmen leer aus: lieber die Doppelten liegen lassen.
    for (keeperID, sourceID) in plan.penNoteDrawingSources {
      for note in loaded.penNotes where note.id == keeperID || note.id == sourceID {
        if (try? note.attachmentData()) == nil { return MergePlan() }
      }
    }
    let themePlan = ThemeMerger.plan(
      for: loaded.themes.map { ThemeMergeEntry(id: $0.id, createdAt: $0.createdAt, updatedAt: $0.updatedAt) })
    // Arbeitszeit-Einstellungen: dieselbe Regel wie beim Erscheinungsbild (ältester bleibt, Inhalt des
    // zuletzt geänderten), deshalb wird `ThemeMerger` wiederverwendet.
    let workTimeSettingsPlan = ThemeMerger.plan(
      for: loaded.workTimeSettings.map {
        ThemeMergeEntry(id: $0.id, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
      })
    // Höchstens eine laufende Erfassung (ADR-0017): jede ältere endet beim Beginn der nächstjüngeren.
    let workTimeEndings = Self.workTimeEndings(for: loaded.workTimeEntries)
    // Früher Ausgang nur, wenn alle Pläne leer sind: Doppelte Jahrespläne, ein doppeltes
    // Erscheinungsbild, doppelte Arbeitszeit-Einstellungen oder zwei laufende Erfassungen allein müssen laufen.
    if plan.isEmpty && coursePlan.isEmpty && themePlan.isEmpty && workTimeSettingsPlan.isEmpty
      && workTimeEndings.isEmpty
    {
      return plan
    }

    // Wörterbuch je Modell (id → Datensatz). Doppelte ids dürfte es nicht geben; falls doch, gewinnt
    // der erste Treffer, statt abzustürzen.
    let timetables = Self.byID(loaded.timetables, id: \.id)
    let entries = Self.byID(loaded.entries, id: \.id)
    let links = Self.byID(loaded.links, id: \.id)
    let notes = Self.byID(loaded.penNotes, id: \.id)
    let infos = Self.byID(loaded.lessonInfos, id: \.id)
    let changes = Self.byID(loaded.scheduleChanges, id: \.id)
    let periods = Self.byID(loaded.nonTeachingPeriods, id: \.id)

    // 1. Einträge an den behaltenen Stundenplan hängen (vor dem Löschen, sonst fiele der Eintrag
    //    mit dem aufgegebenen Stundenplan per Kaskade weg).
    for (entryID, timetableID) in plan.entryTimetableChanges {
      if let entry = entries[entryID], let timetable = timetables[timetableID] {
        entry.timetable = timetable
      }
    }

    // 2. Stiftnotizen an die behaltene Zuordnung hängen (aus demselben Grund vor dem Löschen).
    for (noteID, linkID) in plan.penNoteLinkChanges {
      if let note = notes[noteID], let link = links[linkID] {
        note.materialLink = link
      }
    }

    // 3. Zeichnung der zuletzt geänderten Notiz übernehmen (die Quelle existiert noch).
    for (keeperID, sourceID) in plan.penNoteDrawingSources {
      guard let keeper = notes[keeperID], let source = notes[sourceID] else { continue }
      keeper.drawing = source.drawing
      keeper.content.pageWidth = source.content.pageWidth
      keeper.content.pageHeight = source.content.pageHeight
      keeper.updatedAt = source.updatedAt
    }

    // 4. Stundenangaben je Feld übernehmen: Wert und Feld-Zeitstempel (die Quelle existiert noch).
    for (keeperID, sources) in plan.lessonInfoFieldSources {
      guard let keeper = infos[keeperID] else { continue }
      for (field, sourceID) in sources {
        guard let source = infos[sourceID] else { continue }
        switch field {
        case .topic:
          keeper.content.topic = source.content.topic
          keeper.content.topicUpdatedAt = source.content.topicUpdatedAt
        case .toPrepare:
          keeper.content.toPrepare = source.content.toPrepare
          keeper.content.toPrepareUpdatedAt = source.content.toPrepareUpdatedAt
        case .homework:
          keeper.content.homework = source.content.homework
          keeper.content.homeworkUpdatedAt = source.content.homeworkUpdatedAt
        }
        if source.updatedAt > keeper.updatedAt { keeper.updatedAt = source.updatedAt }
      }
    }

    // 4a. Lösung (FR-6.3) der aufgegebenen Zuordnung an die behaltene ohne Lösung (die Quelle existiert noch).
    for (keeperID, sourceID) in plan.linkSolutionSources {
      if let keeper = links[keeperID], let source = links[sourceID] {
        keeper.setSolution(source.solution)
      }
    }
    // 4b. Ebenso die Ausschnitte (FR-25.1).
    for (keeperID, sourceID) in plan.linkVideoClipSources {
      if let keeper = links[keeperID], let source = links[sourceID] {
        keeper.setVideoClips(source.videoClips)
      }
    }

    // 5. Records löschen; Kaskaden treffen jetzt nur noch Aufgegebenes.
    for id in plan.deletions {
      if let record = timetables[id] {
        modelContext.delete(record)
      } else if let record = entries[id] {
        modelContext.delete(record)
      } else if let record = links[id] {
        modelContext.delete(record)
      } else if let record = notes[id] {
        modelContext.delete(record)
      } else if let record = infos[id] {
        modelContext.delete(record)
      } else if let record = changes[id] {
        modelContext.delete(record)
      } else if let record = periods[id] {
        modelContext.delete(record)
      }
    }

    // 6. Jahrespläne: Kinder an den behaltenen Plan hängen, Wochen-Inhalt übernehmen, dann löschen
    //    (Kinder zuerst; sonst nähme die Kaskade der Pläne sie mit und ein zweites Löschen träfe Totes).
    let years = Self.byID(loaded.schoolYears, id: \.id)
    let coursePlans = Self.byID(loaded.coursePlans, id: \.id)
    let weeks = Self.byID(loaded.planWeeks, id: \.id)
    let assessments = Self.byID(loaded.assessments, id: \.id)

    for (childID, planID) in coursePlan.parentChanges {
      guard let target = coursePlans[planID] else { continue }
      if let week = weeks[childID] {
        week.coursePlan = target
      } else if let assessment = assessments[childID] {
        assessment.coursePlan = target
      }
    }

    for (keeperID, sourceID) in coursePlan.weekContentSources {
      guard let keeper = weeks[keeperID], let source = weeks[sourceID] else { continue }
      keeper.content.topic = source.content.topic
      keeper.content.notes = source.content.notes
      keeper.updatedAt = source.updatedAt
    }

    // Notenschlüssel (FR-21.2): Der behaltene Leistungsnachweis hat keinen, ein aufgegebenes Duplikat schon.
    // Alle fünf Felder vom Duplikat übernehmen, solange es noch existiert (vor den Löschungen).
    for (keeperID, sourceID) in coursePlan.gradingKeySources {
      guard let keeper = assessments[keeperID], let source = assessments[sourceID] else { continue }
      keeper.content.gradingMaxQuarterPoints = source.content.gradingMaxQuarterPoints
      keeper.content.gradingSchemeRaw = source.content.gradingSchemeRaw
      keeper.content.gradingThresholdsText = source.content.gradingThresholdsText
      keeper.content.gradingStepRaw = source.content.gradingStepRaw
      keeper.content.gradingFormatRaw = source.content.gradingFormatRaw
      keeper.updatedAt = .now
    }

    for id in coursePlan.deletions {
      if let record = weeks[id] {
        modelContext.delete(record)
      } else if let record = assessments[id] {
        modelContext.delete(record)
      }
    }
    for id in coursePlan.deletions {
      if let record = coursePlans[id] {
        modelContext.delete(record)
      } else if let record = years[id] {
        modelContext.delete(record)
      }
    }

    // 7. Erscheinungsbild: Inhalt des zuletzt geänderten auf den behaltenen Datensatz, dann löschen.
    let themes = Self.byID(loaded.themes, id: \.id)
    if let keeperID = themePlan.keeperID, let sourceID = themePlan.contentSourceID, keeperID != sourceID,
      let keeper = themes[keeperID], let source = themes[sourceID]
    {
      keeper.content.baseToneRaw = source.content.baseToneRaw
      keeper.content.accentHex = source.content.accentHex
      keeper.content.appearanceModeRaw = source.content.appearanceModeRaw
      keeper.updatedAt = source.updatedAt
    }
    for id in themePlan.deletions {
      if let record = themes[id] { modelContext.delete(record) }
    }

    // 8. Arbeitszeit: ältere laufende Erfassungen beenden (gemeinsame Hilfe mit dem Wiederherstellen, siehe
    //    `applyWorkTimeEndings`). Einstellungen wie Schritt 7.
    applyWorkTimeEndings(workTimeEndings, to: loaded.workTimeEntries, now: .now)
    let workTimeSettingsByID = Self.byID(loaded.workTimeSettings, id: \.id)
    if let keeperID = workTimeSettingsPlan.keeperID, let sourceID = workTimeSettingsPlan.contentSourceID,
      keeperID != sourceID, let keeper = workTimeSettingsByID[keeperID], let source = workTimeSettingsByID[sourceID]
    {
      keeper.content.weeklyTargetMinutes = source.content.weeklyTargetMinutes
      keeper.content.daysOffPerYear = source.content.daysOffPerYear
      keeper.content.countsTeaching = source.content.countsTeaching
      keeper.updatedAt = source.updatedAt
    }
    for id in workTimeSettingsPlan.deletions {
      if let record = workTimeSettingsByID[id] { modelContext.delete(record) }
    }

    // 9. Speichern (erhöht auch `revision`, damit die Oberfläche neu lädt).
    try saveAndBump()
    return plan
  }

  /// Zusammenführen nach einer bereits gespeicherten Änderung: Ein Fehler wird nur protokolliert,
  /// damit der Aufrufer keinen Fehler meldet, obwohl seine Änderung gespeichert ist
  /// (wie `SyncMergeTrigger`; der nächste Anlass führt erneut zusammen).
  func mergeDuplicatesLoggingFailure() {
    do {
      try mergeDuplicates()
    } catch {
      Self.mergeLogger.error(
        "Zusammenführen fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    }
  }

  private static let mergeLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "sync")

  private func isAwaitingKeys() throws -> Bool {
    for type in SealedRecords.types where try isAwaitingKeys(type) { return true }
    return false
  }

  private func isAwaitingKeys<Record: SealedRecord>(_ type: Record.Type) throws -> Bool {
    try modelContext.fetch(FetchDescriptor<Record>()).contains { $0.isAwaitingKey }
  }

  /// id → Datensatz; bei doppelter id gewinnt der erste Treffer.
  private static func byID<Record>(_ records: [Record], id: (Record) -> UUID) -> [UUID: Record] {
    Dictionary(records.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
  }
}

/// Alle zusammenführbaren Datensätze, einmal geladen.
@MainActor private struct LoadedRecords {
  let timetables: [TimetableRecord]
  let entries: [TimetableEntryRecord]
  let links: [MaterialLinkRecord]
  let penNotes: [PenNoteRecord]
  let lessonInfos: [LessonInfoRecord]
  let scheduleChanges: [ScheduleChangeRecord]
  let nonTeachingPeriods: [NonTeachingPeriodRecord]
  let schoolYears: [SchoolYearRecord]
  let coursePlans: [CoursePlanRecord]
  let planWeeks: [PlanWeekRecord]
  let assessments: [AssessmentRecord]
  let themes: [ThemeRecord]
  let workTimeEntries: [WorkTimeEntryRecord]
  let workTimeSettings: [WorkTimeSettingsRecord]

  init(_ context: ModelContext) throws {
    schoolYears = try context.fetchReadable(FetchDescriptor<SchoolYearRecord>())
    coursePlans = try context.fetchReadable(FetchDescriptor<CoursePlanRecord>())
    planWeeks = try context.fetchReadable(FetchDescriptor<PlanWeekRecord>())
    assessments = try context.fetchReadable(FetchDescriptor<AssessmentRecord>())
    themes = try context.fetchReadable(FetchDescriptor<ThemeRecord>())
    workTimeEntries = try context.fetchReadable(FetchDescriptor<WorkTimeEntryRecord>())
    workTimeSettings = try context.fetchReadable(FetchDescriptor<WorkTimeSettingsRecord>())
    timetables = try context.fetchReadable(FetchDescriptor<TimetableRecord>())
    entries = try context.fetchReadable(FetchDescriptor<TimetableEntryRecord>())
    links = try context.fetchReadable(FetchDescriptor<MaterialLinkRecord>())
    penNotes = try context.fetchReadable(FetchDescriptor<PenNoteRecord>())
    lessonInfos = try context.fetchReadable(FetchDescriptor<LessonInfoRecord>())
    scheduleChanges = try context.fetchReadable(FetchDescriptor<ScheduleChangeRecord>())
    nonTeachingPeriods = try context.fetchReadable(FetchDescriptor<NonTeachingPeriodRecord>())
  }

  /// Unlesbare Schuljahre, Jahrespläne (Jahrgang außerhalb 1...13) und Leistungsnachweise
  /// (unbekannte Art) fehlen und bleiben unangetastet.
  func coursePlanSnapshot() -> CoursePlanMergeSnapshot {
    CoursePlanMergeSnapshot(
      years: schoolYears.compactMap { record in
        record.makeSchoolYear().map {
          CoursePlanMergeSnapshot.Year(id: record.id, startYear: $0.startYear, createdAt: record.createdAt)
        }
      },
      plans: coursePlans.compactMap { record in
        record.key.map { CoursePlanMergeSnapshot.Plan(id: record.id, key: $0, createdAt: record.createdAt) }
      },
      weeks: planWeeks.map { record in
        let week = record.makePlanWeek()
        return CoursePlanMergeSnapshot.Week(
          id: record.id, planID: record.coursePlan?.id, monday: week.monday,
          createdAt: record.createdAt, updatedAt: record.updatedAt)
      },
      assessments: assessments.compactMap { record in
        record.makeAssessment().map {
          CoursePlanMergeSnapshot.Item(
            id: record.id, planID: record.coursePlan?.id, monday: $0.monday, day: $0.day,
            kind: $0.kind, title: $0.title, createdAt: record.createdAt,
            hasGradingKey: $0.gradingKey != nil)
        }
      })
  }

  func snapshot() -> SyncSnapshot {
    SyncSnapshot(
      timetables: timetables.map { $0.snapshot() },
      entries: entries.compactMap { $0.snapshot() },
      links: links.map { $0.snapshot() },
      penNotes: penNotes.map { $0.snapshot() },
      lessonInfos: lessonInfos.map { $0.snapshot() },
      scheduleChanges: scheduleChanges.compactMap { $0.snapshot() },
      nonTeachingPeriods: nonTeachingPeriods.compactMap { $0.snapshot() })
  }
}
