import Foundation
import FrontstageCore
import SwiftData
import Synchronization
import Testing

@testable import Frontstage

/// Umstellung des vorhandenen Bestands (NFR-5, ADR-0031).
@MainActor @Suite struct SealedStoreTests {
  private func populated(_ vault: DataVault) throws -> DataStore {
    let store = try makeStore(vault: vault)
    RecordCodecTests().populate(store.modelContext)
    try store.modelContext.save()
    return store
  }

  private func hashes(_ store: DataStore) throws -> [UUID: String] {
    let records = try RecordCodec.exportAll(from: store.modelContext)
    return Dictionary(uniqueKeysWithValues: try records.map { ($0.id, try RecordCodec.state(of: $0).payloadHash) })
  }

  @Test("Alle neunzehn Arten: nach der Umstellung nichts Lesbares, Inhalt unverändert, zweiter Lauf ohne Arbeit")
  func sealsEveryModel() throws {
    let vault = TestVault.plain
    let store = try populated(vault)
    let before = try hashes(store)
    #expect(try store.sealRemaining() == 0)  // noch nicht eingeschaltet

    try vault.add(TestVault.secret)
    let count = try store.unsealedRecordCount()
    #expect(count == before.count)
    #expect(try store.sealRemaining() == count)
    #expect(try store.unsealedRecordCount() == 0)
    #expect(try store.sealRemaining() == 0)
    #expect(try hashes(store) == before)
  }

  @Test("In Schritten: Ein Abbruch hinterlässt einen gemischten, lesbaren Bestand; der nächste Lauf macht weiter")
  func continuesAfterInterruption() async throws {
    let vault = TestVault.plain
    let store = try populated(vault)
    let before = try hashes(store)
    try vault.add(TestVault.secret)
    let total = try store.unsealedRecordCount()
    #expect(try store.sealRemaining(limit: 5) == 5)
    #expect(try store.unsealedRecordCount() == total - 5)
    #expect(try hashes(store) == before)

    var last = -1.0
    var isMonotonic = true
    try await store.sealEverything { value in
      if value < last { isMonotonic = false }
      last = value
    }
    #expect(isMonotonic)
    #expect(last == 1)
    #expect(try store.unsealedRecordCount() == 0)
    #expect(try hashes(store) == before)
  }

  @Test("Fehlt der Schlüssel, bleibt alles liegen: nichts exportiert, nichts verändert, Speichern abgelehnt")
  func missingKeyChangesNothing() throws {
    let store = try populated(TestVault.sealing())
    while try store.sealRemaining() > 0 {}
    let context = store.modelContext
    let sealed = try context.fetch(FetchDescriptor<StudentRecord>()).map(\.sealedContent)
    #expect(sealed.allSatisfy { $0 != nil })
    let liveIDs = try RecordCodec.liveIDs(in: context)

    let locked = TestVault.plain
    context.vault = locked
    #expect(try RecordCodec.exportAll(from: context).isEmpty)
    #expect(try RecordCodec.unreadableIDs(in: context) == liveIDs)
    #expect(throws: DataVaultError.keyMissing) { try locked.requireWritable() }
    #expect(try context.fetch(FetchDescriptor<StudentRecord>()).map(\.sealedContent) == sealed)
  }

  @Test("Ein altes Gerät schreibt Lesbares in einen verschlüsselten Datensatz: Der verschlüsselte Inhalt gilt, das Lesbare verschwindet")
  func plainNextToSealedIsRemoved() throws {
    let store = try makeStore(vault: TestVault.sealing())
    let student = StudentRecord()
    store.modelContext.insert(student)
    student.content.displayName = "Max Mustermann"
    try store.saveAndBump()
    #expect(!student.needsSealing())

    student.displayName = "Erika Musterfrau"
    #expect(student.content.displayName == "Max Mustermann")
    #expect(student.needsSealing())
    #expect(try store.sealRemaining() == 1)
    #expect(student.displayName.isEmpty)
    #expect(student.content.displayName == "Max Mustermann")
  }

  @Test("Eine App vor 0.1.13 findet nach der Umstellung keine Doppelten und löscht nichts")
  func oldAppMergesNothing() throws {
    let store = try makeStore(vault: TestVault.sealing())
    let context = store.modelContext
    let timetable = TimetableRecord()
    context.insert(timetable)
    let link = MaterialLinkRecord()
    context.insert(link)
    let plan = CoursePlanRecord()
    context.insert(plan)
    for number in 1...3 {
      let entry = TimetableEntryRecord()
      context.insert(entry)
      entry.timetable = timetable
      entry.content.period = number
      let other = MaterialLinkRecord()
      context.insert(other)
      other.content.relativePath = "Datei \(number).pdf"
      context.insert(PenNoteRecord(materialLink: link, pageIndex: number))
      let info = LessonInfoRecord()
      context.insert(info)
      info.content.lessonKeyText = "Stunde \(number)"
      let week = PlanWeekRecord()
      context.insert(week)
      week.coursePlan = plan
      week.content.position = number
      context.insert(ScheduleChangeRecord())
      context.insert(NonTeachingPeriodRecord())
      context.insert(SchoolYearRecord())
      let assessment = AssessmentRecord()
      context.insert(assessment)
      assessment.coursePlan = plan
      context.insert(WorkTimeEntryRecord())
      context.insert(CoursePlanRecord())
      context.insert(TimetableRecord())
    }
    while try store.sealRemaining() > 0 {}
    let before = try RecordCodec.liveIDs(in: context)

    // So sieht es die alte App: Sie kennt `sealedContent` nicht und liest die bisherigen Felder.
    context.vault = TestVault.plain
    for record in try context.fetch(FetchDescriptor<TimetableRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<TimetableEntryRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<MaterialLinkRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<PenNoteRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<LessonInfoRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<PlanWeekRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<ScheduleChangeRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<NonTeachingPeriodRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<SchoolYearRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<AssessmentRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<WorkTimeEntryRecord>()) { record.sealedContent = nil }
    for record in try context.fetch(FetchDescriptor<CoursePlanRecord>()) { record.sealedContent = nil }
    let reader = DataStore(modelContext: context, vault: TestVault.plain)
    #expect(try reader.mergeDuplicates().isEmpty)
    #expect(try RecordCodec.liveIDs(in: context) == before)
  }

  @Test("Ein Gerät ohne Schlüssel änderte danach noch Lesbares: Seine jüngere Änderung wird übernommen, der Rest bleibt")
  func newerPlainIsMerged() throws {
    let store = try makeStore(vault: TestVault.sealing())
    let info = LessonInfoRecord()
    store.modelContext.insert(info)
    info.content.lessonKeyText = "Stunde"
    info.content.topic = "Lesestrategien"
    info.content.homework = "Seite 12"
    info.updatedAt = Date(timeIntervalSince1970: 100)
    info.content = info.content
    try store.saveAndBump()

    info.topic = "Gedichte"
    info.updatedAt = Date(timeIntervalSince1970: 200)
    #expect(try store.sealRemaining() == 1)
    #expect(info.topic == nil)
    #expect(info.content.topic == "Gedichte")
    #expect(info.content.homework == "Seite 12")
    #expect(info.content.lessonKeyText == "Stunde")
  }

  @Test("Eine Zeichnung ohne passenden Schlüssel sieht leer aus, wird aber nie überschrieben")
  func unreadableAttachmentIsKept() throws {
    let vault = TestVault.sealing()
    let store = try makeStore(vault: vault)
    let page = BoardPageRecord()
    store.modelContext.insert(page)
    page.content.position = 1
    page.sealedDrawing = try TestVault.sealing(TestVault.otherSecret).sealAttachment(
      Data("Skizze".utf8), id: page.id, field: "drawing")
    let sealed = page.sealedDrawing
    #expect(page.drawing == nil)
    page.drawing = Data("neu".utf8)
    #expect(page.sealedDrawing == sealed)
    #expect(page.drawingData == nil)
    #expect(!vault.missingKeys.isEmpty)
  }

  @Test("Nach einer Fernänderung wird nur Lesbares verschlüsselt, nicht auf einen anderen Schlüssel umgeschrieben")
  func remoteChangeDoesNotRekey() throws {
    let vault = TestVault.sealing(TestVault.otherSecret)
    let store = try populated(vault)
    while try store.sealRemaining() > 0 {}
    let count = try RecordCodec.liveIDs(in: store.modelContext).count
    try vault.add(TestVault.secret, createdAt: Date(timeIntervalSince1970: -100))
    #expect(try store.sealRemaining(rekeying: false) == 0)
    #expect(try store.sealRemaining() == count)
  }

  @Test("Schlüsselwechsel: Ein älterer Schlüssel schreibt alles neu, auch Anhänge; danach genügt er allein")
  func rekeysToOlderKey() throws {
    let vault = DataVault(keys: InMemoryDataKeyStore([
      StoredDataKey(secret: TestVault.otherSecret, createdAt: Date(timeIntervalSince1970: 200))
    ]))
    let store = try populated(vault)
    while try store.sealRemaining() > 0 {}
    let before = try hashes(store)

    try vault.add(TestVault.secret, createdAt: Date(timeIntervalSince1970: 100))
    #expect(try store.sealRemaining() == before.count)
    #expect(try store.sealRemaining() == 0)

    store.modelContext.vault = TestVault.sealing()
    #expect(try RecordCodec.unreadableIDs(in: store.modelContext).isEmpty)
    #expect(try hashes(store) == before)
  }
}

/// Schlüsselverwaltung ohne Schlüsselbund.
@Suite struct DataVaultTests {
  private struct Unavailable: Error {}
  private struct BrokenKeyStore: DataKeyStoring {
    func load() throws -> [StoredDataKey] { throw Unavailable() }
    func add(_ key: StoredDataKey) throws { throw Unavailable() }
  }

  @Test("Verschwindet der Schlüssel aus dem Schlüsselbund, gilt er bis zum Beenden weiter")
  func keepsKnownKeys() throws {
    final class Emptied: DataKeyStoring {
      let isEmpty = Mutex(false)
      func load() -> [StoredDataKey] {
        isEmpty.withLock { $0 } ? [] : [StoredDataKey(secret: TestVault.secret, createdAt: .now)]
      }
      func add(_ key: StoredDataKey) {}
    }
    let keys = Emptied()
    let vault = DataVault(keys: keys)
    keys.isEmpty.withLock { $0 = true }
    vault.reload()
    #expect(vault.isSealing)
    try vault.requireWritable()
  }

  @Test("Ohne Schlüssel lesbar wie bisher, mit Schlüssel verschlüsselt")
  func keyMeansSealing() throws {
    let vault = TestVault.plain
    #expect(!vault.isSealing)
    try vault.requireWritable()
    try vault.add(TestVault.secret)
    #expect(vault.isSealing)
    #expect(try vault.activeSecret() == TestVault.secret)
  }

  @Test("Ein übernommener Schlüssel schreibt vor dem eigenen")
  func adoptedKeyBecomesActive() throws {
    let vault = TestVault.plain
    try vault.add(TestVault.otherSecret)
    try vault.adopt(TestVault.secret)
    #expect(try vault.activeSecret() == TestVault.secret)
    #expect(vault.keyIDs.count == 2)
  }

  @Test("Schlüsselbund nicht lesbar: Speichern wird abgelehnt statt lesbar zu schreiben")
  func unavailableKeychainBlocksWriting() {
    let vault = DataVault(keys: BrokenKeyStore())
    #expect(throws: DataVaultError.keyMissing) { try vault.requireWritable() }
    #expect(throws: (any Error).self) { try vault.add(TestVault.secret) }
  }

  @Test("Ein nachgereichter Schlüssel hebt die Sperre auf")
  func missingKeyArrives() throws {
    let vault = TestVault.plain
    let needed = try #require(TestVault.sealing().ring.activeKeyID)
    vault.noteMissing([needed])
    #expect(throws: DataVaultError.keyMissing) { try vault.requireWritable() }
    try vault.adopt(TestVault.secret)
    #expect(vault.missingKeys.isEmpty)
    try vault.requireWritable()
  }
}
