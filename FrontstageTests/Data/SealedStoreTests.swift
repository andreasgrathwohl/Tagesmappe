import Foundation
import FrontstageCore
import SwiftData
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

  @Test("Alle achtzehn Arten: nach der Umstellung nichts Lesbares, Inhalt unverändert, zweiter Lauf ohne Arbeit")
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
    #expect(!student.needsSealing)

    student.displayName = "Erika Musterfrau"
    #expect(student.content.displayName == "Max Mustermann")
    #expect(student.needsSealing)
    #expect(try store.sealRemaining() == 1)
    #expect(student.displayName.isEmpty)
    #expect(student.content.displayName == "Max Mustermann")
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
