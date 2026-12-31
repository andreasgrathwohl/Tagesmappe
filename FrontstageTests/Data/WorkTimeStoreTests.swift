import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

@MainActor @Suite struct WorkTimeStoreTests {
  /// Feste Zeitpunkte im Abstand von zehn Minuten; im Text „15:00“, „15:10“ usw.
  private let t1500 = Date(timeIntervalSince1970: 1_800_000_000)
  private var t1510: Date { t1500.addingTimeInterval(10 * 60) }
  private var t1520: Date { t1500.addingTimeInterval(20 * 60) }
  private var t1540: Date { t1500.addingTimeInterval(40 * 60) }

  /// Legt eine Erfassung direkt an (wie sie ein zweites Gerät nach dem Abgleich hinterlässt).
  @discardableResult
  private func insertEntry(
    start: Date, end: Date?, activity: WorkActivity, createdAt: Date, in store: DataStore
  ) throws -> WorkTimeEntryRecord {
    let record = WorkTimeEntryRecord()
    record.apply(WorkTimeEntry(start: start, end: end, activity: activity, origin: .timer, createdAt: createdAt))
    record.createdAt = createdAt
    record.updatedAt = createdAt
    store.modelContext.insert(record)
    try store.modelContext.save()
    return record
  }

  @discardableResult
  private func insertSettings(
    _ settings: WorkTimeSettings, createdAt: Date, updatedAt: Date, in store: DataStore
  ) throws -> WorkTimeSettingsRecord {
    let record = WorkTimeSettingsRecord()
    record.apply(settings)
    record.createdAt = createdAt
    record.updatedAt = updatedAt
    store.modelContext.insert(record)
    try store.modelContext.save()
    return record
  }

  @Test("Pause: beendet und gekennzeichnet; Fortsetzen legt einen neuen Eintrag an, Stoppen löst die Kennzeichnung")
  func pauseResumeStop() throws {
    let store = try makeStore()
    try store.pauseWork(at: t1500)
    #expect(try store.workTimeEntries().isEmpty)

    let first = try store.startWork(.grading, schoolClassText: "8b", subjectText: "Deutsch", at: t1500)
    try store.pauseWork(at: t1510)
    #expect(try store.runningWorkTimeEntry() == nil)
    let paused = try #require(try store.pausedWorkTimeEntry(now: t1520))
    #expect(paused.id == first)
    #expect(paused.end == t1510)
    #expect(paused.origin == .timerPaused)

    let second = try #require(try store.resumeWork(at: t1520))
    let running = try #require(try store.runningWorkTimeEntry())
    #expect(running.id == second)
    #expect(running.start == t1520)
    #expect(running.schoolClassText == "8b")
    #expect(running.subjectText == "Deutsch")
    // Die Uhr zählt weiter: Der neue Eintrag gehört zum pausierten.
    let session = WorkTimeSession(current: running, entries: try store.workTimeEntries())
    #expect(session.id == first)
    #expect(session.pauseSeconds == t1520.timeIntervalSince(t1510))

    try store.pauseWork(at: t1540)
    try store.stopWork(at: t1540.addingTimeInterval(60))
    #expect(try store.pausedWorkTimeEntry(now: t1540.addingTimeInterval(120)) == nil)
    let entries = try store.workTimeEntries()
    #expect(entries.map(\.end) == [t1540, t1510])
    // Die erste Pause bleibt am ersten Eintrag sichtbar.
    #expect(entries.map(\.origin) == [.timer, .timerPaused])
  }

  @Test("AK-70: Start, Wechsel und Stopp ergeben zwei Einträge ohne Lücke")
  func startStopSwitch() throws {
    let store = try makeStore()
    let grading = try store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: t1500)
    let preparation = try store.startWork(.preparation, schoolClassText: nil, subjectText: nil, at: t1520)

    let entries = try store.workTimeEntries()
    #expect(entries.count == 2)
    #expect(entries.map(\.id) == [preparation, grading])  // nach Beginn absteigend
    let first = try #require(entries.first { $0.id == grading })
    #expect(first.activity == .grading)
    #expect(first.schoolClassText == "8b")
    #expect(first.origin == .timer)
    #expect(first.end == t1520)
    #expect(try store.runningWorkTimeEntry()?.id == preparation)
    #expect(try store.runningWorkTimeEntry()?.activity == .preparation)

    try store.stopWork(at: t1540)
    #expect(try store.runningWorkTimeEntry() == nil)
    #expect(try store.workTimeEntries().first { $0.id == preparation }?.end == t1540)
  }

  @Test("Stopp ohne laufende Erfassung tut nichts und wirft nicht")
  func stopWithoutRunningIsNoOp() throws {
    let store = try makeStore()
    let revision = store.revision
    try store.stopWork(at: t1500)
    #expect(store.revision == revision)
    #expect(try store.workTimeEntries().isEmpty)
  }

  @Test("Stopp vor dem Beginn setzt Ende = Beginn")
  func stopBeforeStartClampsToStart() throws {
    let store = try makeStore()
    let id = try store.startWork(.meetings, schoolClassText: nil, subjectText: nil, at: t1520)
    try store.stopWork(at: t1500)
    let entry = try #require(try store.workTimeEntries().first { $0.id == id })
    #expect(entry.end == t1520)
    #expect(try store.runningWorkTimeEntry() == nil)
  }

  @Test("Ende vor Beginn wird nicht gespeichert")
  func saveRejectsEndBeforeStart() throws {
    let store = try makeStore()
    let entry = WorkTimeEntry(start: t1520, end: t1500, activity: .other, createdAt: t1500)
    #expect(throws: WorkTimeError.endBeforeStart) {
      try store.saveWorkTimeEntry(entry)
    }
    #expect(try store.workTimeEntries().isEmpty)
  }

  @Test("Speichern fügt nach id ein oder ersetzt; Entfernen löscht, unbekannte id ist kein Fehler")
  func saveReplacesByIDAndRemoves() throws {
    let store = try makeStore()
    var entry = WorkTimeEntry(
      start: t1500, end: t1520, activity: .conversations, schoolClassText: "9c", note: "Elterngespräch",
      createdAt: t1500)
    try store.saveWorkTimeEntry(entry)
    entry.end = t1540
    entry.note = nil
    try store.saveWorkTimeEntry(entry)

    let entries = try store.workTimeEntries()
    #expect(entries == [entry])

    try store.removeWorkTimeEntry(id: entry.id)
    #expect(try store.workTimeEntries().isEmpty)
    let revision = store.revision
    try store.removeWorkTimeEntry(id: entry.id)
    #expect(store.revision == revision)
  }

  /// Final-Review I-2: Das Blatt hielt die Erfassung noch für laufend, das andere Gerät hatte sie gestoppt.
  @Test("Sichern öffnet keinen beendeten Eintrag")
  func saveDoesNotReopenStoppedEntry() throws {
    let store = try makeStore()
    let id = try store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: t1500)
    let snapshot = try #require(try store.runningWorkTimeEntry())
    try store.stopWork(at: t1520)  // anderes Gerät stoppt

    var edited = snapshot
    edited.note = "KA 1"
    try store.saveWorkTimeEntry(edited)

    let saved = try #require(try store.workTimeEntries().first { $0.id == id })
    #expect(saved.end == t1520)
    #expect(saved.note == "KA 1")
    #expect(try store.runningWorkTimeEntry() == nil)
  }

  @Test("Sichern belebt keinen gelöschten laufenden Eintrag")
  func saveDoesNotResurrectDeletedRunningEntry() throws {
    let store = try makeStore()
    let id = try store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: t1500)
    let snapshot = try #require(try store.runningWorkTimeEntry())
    try store.removeWorkTimeEntry(id: id)  // anderes Gerät löscht

    try store.saveWorkTimeEntry(snapshot)

    #expect(try store.workTimeEntries().isEmpty)
    #expect(try store.runningWorkTimeEntry() == nil)
  }

  /// Final-Review M-2: „Ende festlegen …“ gilt nur der vergessenen Erfassung, nicht einer neueren.
  @Test("Stopp nach id beendet nur diese Erfassung")
  func stopByIDLeavesNewerRunning() throws {
    let store = try makeStore()
    let forgotten = try insertEntry(start: t1500, end: nil, activity: .grading, createdAt: t1500, in: store)
    // Per Abgleich gekommen, noch nicht zusammengeführt: eine neuere laufende Erfassung des anderen Geräts.
    let newer = try insertEntry(start: t1520, end: nil, activity: .preparation, createdAt: t1520, in: store)

    try store.stopWork(id: forgotten.id, at: t1510)
    #expect(try store.workTimeEntries().first { $0.id == forgotten.id }?.end == t1510)
    #expect(try store.runningWorkTimeEntry()?.id == newer.id)

    // Nicht mehr laufend: nichts.
    let revision = store.revision
    try store.stopWork(id: forgotten.id, at: t1540)
    #expect(store.revision == revision)
    #expect(try store.workTimeEntries().first { $0.id == forgotten.id }?.end == t1510)
  }

  @Test("AK-71: Nach dem Zusammenführen endet die ältere laufende Erfassung beim Beginn der jüngeren")
  func mergeEndsOlderRunningEntries() throws {
    let store = try makeStore()
    let older = try insertEntry(start: t1500, end: nil, activity: .grading, createdAt: t1500, in: store)
    let younger = try insertEntry(start: t1510, end: nil, activity: .preparation, createdAt: t1510, in: store)

    try store.mergeDuplicates()

    let entries = try store.workTimeEntries()
    #expect(entries.count == 2)
    #expect(entries.first { $0.id == older.id }?.end == t1510)
    #expect(entries.first { $0.id == younger.id }?.end == nil)
    #expect(try store.runningWorkTimeEntry()?.id == younger.id)
  }

  @Test("Zwei laufende Erfassungen mit gleichem Beginn: eine bleibt, kein Eintrag ohne Dauer")
  func mergeDeletesRunningEntryWithSameStart() throws {
    let store = try makeStore()
    try insertEntry(start: t1500, end: nil, activity: .grading, createdAt: t1500, in: store)
    try insertEntry(start: t1500, end: nil, activity: .preparation, createdAt: t1510, in: store)

    try store.mergeDuplicates()

    let entries = try store.workTimeEntries()
    #expect(entries.count == 1)
    #expect(entries.first?.isRunning == true)
    // Die zuletzt angelegte läuft weiter (gleiche Ordnung wie `WorkTimeReconciler`).
    #expect(entries.first?.activity == .preparation)
  }

  @Test("Rückgängig: Wiederherstellen nach dem Löschen behält id und alle Felder")
  func restoreAfterRemoveKeepsIDAndFields() throws {
    let store = try makeStore()
    let entry = WorkTimeEntry(
      start: t1500, end: t1520, activity: .grading, schoolClassText: "8b", subjectText: "Deutsch", note: "KA 1",
      origin: .manual, createdAt: t1500)
    try store.saveWorkTimeEntry(entry)
    try store.removeWorkTimeEntry(id: entry.id)
    #expect(try store.workTimeEntries().isEmpty)

    try store.restoreWorkTimeEntry(entry)
    #expect(try store.workTimeEntries() == [entry])
  }

  @Test("Rückgängig für einen vorhandenen Eintrag tut nichts")
  func restoreExistingIsNoOp() throws {
    let store = try makeStore()
    let entry = WorkTimeEntry(start: t1500, end: t1520, activity: .grading, createdAt: t1500)
    try store.saveWorkTimeEntry(entry)
    let revision = store.revision

    var changed = entry
    changed.end = t1540
    try store.restoreWorkTimeEntry(changed)
    #expect(store.revision == revision)
    #expect(try store.workTimeEntries() == [entry])
  }

  @Test("Rückgängig einer laufenden Erfassung, während inzwischen eine andere läuft: keine zwei Läufer")
  func restoreRunningWhileAnotherRunsEndsOlder() throws {
    let store = try makeStore()
    let deletedID = try store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: t1500)
    let deleted = try #require(try store.runningWorkTimeEntry())
    #expect(deleted.id == deletedID)
    try store.removeWorkTimeEntry(id: deletedID)
    let newer = try store.startWork(.preparation, schoolClassText: nil, subjectText: nil, at: t1520)

    try store.restoreWorkTimeEntry(deleted)

    let entries = try store.workTimeEntries()
    #expect(entries.count == 2)
    #expect(entries.filter(\.isRunning).map(\.id) == [newer])
    let restored = try #require(entries.first { $0.id == deletedID })
    #expect(restored.end == t1520)
    #expect(restored.schoolClassText == "8b")
  }

  @Test("Rückgängig einer laufenden Erfassung ohne andere Läufer: sie läuft weiter")
  func restoreRunningAlone() throws {
    let store = try makeStore()
    let id = try store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: t1500)
    let deleted = try #require(try store.runningWorkTimeEntry())
    try store.removeWorkTimeEntry(id: id)

    try store.restoreWorkTimeEntry(deleted)
    #expect(try store.runningWorkTimeEntry() == deleted)
  }

  @Test("Einstellungen: ohne Datensatz Standard; zwei Datensätze werden zu einem mit neuestem Inhalt")
  func settingsDefaultAndDuplicateMerge() throws {
    let store = try makeStore()
    #expect(try store.workTimeSettings() == .standard)

    let custom = WorkTimeSettings(weeklyTargetMinutes: 2000, daysOffPerYear: 35, countsTeaching: false)
    let oldest = try insertSettings(.standard, createdAt: t1500, updatedAt: t1500, in: store)
    try insertSettings(custom, createdAt: t1510, updatedAt: t1520, in: store)
    #expect(try store.workTimeSettings() == custom)

    try store.mergeDuplicates()
    let remaining = try store.modelContext.fetch(FetchDescriptor<WorkTimeSettingsRecord>())
    #expect(remaining.count == 1)
    #expect(remaining.first?.id == oldest.id)
    #expect(try store.workTimeSettings() == custom)
  }

  @Test("Einstellungen speichern: ein Datensatz; gleicher Inhalt schreibt nichts")
  func setSettingsRoundTripsAndSkipsUnchanged() throws {
    let store = try makeStore()
    let custom = WorkTimeSettings(weeklyTargetMinutes: 2000, daysOffPerYear: 35, countsTeaching: false)
    try store.setWorkTimeSettings(custom)
    let revision = store.revision
    try store.setWorkTimeSettings(custom)
    #expect(store.revision == revision)
    #expect(try store.workTimeSettings() == custom)
    #expect(try store.modelContext.fetchCount(FetchDescriptor<WorkTimeSettingsRecord>()) == 1)
  }

  @Test("Montage der Leistungsnachweise: nur mit Woche, ohne Doppelte")
  func assessmentMondaysCollectsWeeks() throws {
    let store = try makeStore()
    for mondayText in ["2026-11-16", "2026-11-16", "2026-11-23", nil] {
      let record = AssessmentRecord()
      record.content.mondayText = mondayText
      store.modelContext.insert(record)
    }
    try store.modelContext.save()
    #expect(
      try store.assessmentMondays()
        == [CalendarDay(year: 2026, month: 11, day: 16), CalendarDay(year: 2026, month: 11, day: 23)])
  }

  @Test("Unbekannte Rohwerte ergeben Sonstiges und manuell")
  func unknownRawValuesFallBack() {
    let record = WorkTimeEntryRecord()
    record.content.activityRaw = "zaubern"
    record.content.originRaw = "funk"
    let entry = record.makeEntry()
    #expect(entry.activity == .other)
    #expect(entry.origin == .manual)
  }
}
