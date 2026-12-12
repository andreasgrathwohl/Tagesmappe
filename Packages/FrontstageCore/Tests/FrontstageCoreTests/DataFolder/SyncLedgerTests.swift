import Foundation
import Testing
@testable import FrontstageCore

/// Lokales Buch: Schemastand und Übernahme gemerkter Zusatzfelder nach dem Versionswechsel (Q-53, ADR-0020).
@Suite("DataFolder Buch")
struct SyncLedgerTests {
  private let withExtras = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
  private let withoutExtras = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
  private let tombstoneID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
  private let extras = Data(#"{"colorHint":"petrol"}"#.utf8)

  private func entry(deleted: Bool = false, dirtySince: Date? = nil, extras: Data?) -> LedgerEntry {
    LedgerEntry(
      model: .assessment, payloadHash: deleted ? nil : "h1", updatedAt: Date(timeIntervalSince1970: 1),
      deviceID: "dev-B", deleted: deleted, dirtySince: dirtySince, extraPayloadFields: extras)
  }

  /// Buch mit drei Einträgen: einer mit Zusatzfeldern, einer ohne, eine Löschmarke mit (veralteten) Zusatzfeldern.
  private func sampleBook() -> SyncLedger {
    var book = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    book.entries[withExtras] = entry(extras: extras)
    book.entries[withoutExtras] = entry(extras: nil)
    book.entries[tombstoneID] = entry(deleted: true, extras: extras)
    return book
  }

  @Test("Q-53: Buch ohne Schemastand (ältere Version) wird gelesen und nennt die Einträge mit Zusatzfeldern")
  func ledgerWithoutSchemaVersionDecodes() throws {
    var book = sampleBook()
    book.schemaVersion = 2
    // JSON wie aus einer älteren Version: der Schlüssel `schemaVersion` fehlt ganz.
    var object = try #require(
      try JSONSerialization.jsonObject(with: try JSONEncoder().encode(book)) as? [String: Any])
    #expect(object.removeValue(forKey: "schemaVersion") != nil)
    let oldJSON = try JSONSerialization.data(withJSONObject: object)

    let decoded = try JSONDecoder().decode(SyncLedger.self, from: oldJSON)
    #expect(decoded.schemaVersion == nil)
    #expect(decoded.entries.count == 3)
    #expect(decoded.idsNeedingAbsorb(currentSchemaVersion: 2) == [withExtras])
  }

  @Test("Q-53: neues Buch startet ohne Schemastand")
  func newLedgerHasNoSchemaVersion() {
    #expect(SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT").schemaVersion == nil)
  }

  @Test("Q-53: aktueller Schemastand → nichts zu übernehmen")
  func noAbsorbWhenVersionCurrent() {
    var book = sampleBook()
    book.schemaVersion = 2
    #expect(book.idsNeedingAbsorb(currentSchemaVersion: 2).isEmpty)
    // Ohne Stand gilt 1: bei aktuellem Stand 1 ebenfalls nichts.
    book.schemaVersion = nil
    #expect(book.idsNeedingAbsorb(currentSchemaVersion: 1).isEmpty)
  }

  @Test("Q-53: Kennungen sortiert nach Text")
  func idsNeedingAbsorbAreSorted() {
    var book = sampleBook()
    let later = UUID(uuidString: "F0000000-0000-0000-0000-000000000000")!
    let earlier = UUID(uuidString: "0A000000-0000-0000-0000-000000000000")!
    book.entries[later] = entry(extras: extras)
    book.entries[earlier] = entry(extras: extras)
    #expect(book.idsNeedingAbsorb(currentSchemaVersion: 2) == [withExtras, earlier, later])
  }

  @Test("Q-53: Übernahme behält eine ausstehende Änderung, ersetzt sonst den Payload-Hash")
  func recordAbsorbedKeepsPendingChange() {
    var book = sampleBook()
    let pendingSince = Date(timeIntervalSince1970: 5)
    book.entries[withoutExtras] = entry(dirtySince: pendingSince, extras: extras)
    let remaining = Data(#"{"futureNote":"x"}"#.utf8)

    // Ausstehend: Hash und `dirtySince` bleiben, nur die Zusatzfelder werden ersetzt.
    book.recordAbsorbed(id: withoutExtras, payloadHash: "h2", remaining: remaining)
    #expect(book.entries[withoutExtras]?.payloadHash == "h1")
    #expect(book.entries[withoutExtras]?.dirtySince == pendingSince)
    #expect(book.entries[withoutExtras]?.extraPayloadFields == remaining)

    // Sauber: Hash ersetzt, weiter nicht ausstehend.
    book.recordAbsorbed(id: withExtras, payloadHash: "h2", remaining: nil)
    #expect(book.entries[withExtras]?.payloadHash == "h2")
    #expect(book.entries[withExtras]?.dirtySince == nil)
    #expect(book.entries[withExtras]?.extraPayloadFields == nil)
  }
}
