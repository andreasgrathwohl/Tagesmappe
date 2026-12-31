import Foundation
import Testing
@testable import FrontstageCore

@Suite("DataFolder Format 2 (verschlüsselt)")
struct SealedFormatTests {
  private let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
  private let time = Date(timeIntervalSince1970: 1_795_000_000.123)
  private let ring = KeyRing.test

  private var payload: RecordPayload {
    .student(
      StudentPayload(
        createdAt: Date(timeIntervalSince1970: 1_795_000_000), schoolClassText: "8b", startYear: 2026,
        displayName: "Beispielkind", genderRaw: nil, position: 0, updatedAt: Date(timeIntervalSince1970: 1_795_000_000)))
  }

  private func envelope(sealed: Bool = true, deleted: Bool = false) -> RecordEnvelope {
    var result = RecordEnvelope(
      id: id, model: .student, updatedAt: time, deviceID: "device-A", deleted: deleted, payload: deleted ? nil : payload)
    if sealed { result.formatVersion = RecordEnvelope.sealedFormatVersion }
    return result
  }

  private func json(_ data: Data) throws -> [String: LosslessJSONValue] {
    try JSONDecoder().decode([String: LosslessJSONValue].self, from: data)
  }

  @Test("Lesbar bleibt nur, was der Abgleich braucht")
  func onlyHeaderIsReadable() throws {
    let data = try DataFolderCoding.encode(envelope(), ring: ring)
    #expect(Set(try json(data).keys) == ["formatVersion", "id", "model", "updatedAt", "deviceID", "deleted", "sealed"])
    #expect(data.range(of: Data("Beispielkind".utf8)) == nil)
    let read = try DataFolderCoding.decode(data, ring: ring)
    #expect(read.payload == payload)
    #expect(read.isSealed)
    #expect(read.deviceID == "device-A")
    #expect(abs(read.updatedAt.timeIntervalSince(time)) < 0.0011)
  }

  @Test("Ohne Schlüssel wird nie lesbar geschrieben")
  func neverFallsBackToPlain() {
    #expect(throws: SealingError.cannotSeal) { try DataFolderCoding.encode(envelope()) }
  }

  @Test("Löschmarke: ohne Inhalt, ohne Schlüssel lesbar")
  func tombstone() throws {
    let data = try DataFolderCoding.encode(envelope(deleted: true), ring: ring)
    #expect(try json(data)["sealed"] == nil)
    let read = try DataFolderCoding.decode(data)
    #expect(read.deleted)
    #expect(read.payload == nil)
  }

  @Test("Fehlender Schlüssel und geänderter Kopf werden erkannt")
  func rejects() throws {
    let data = try DataFolderCoding.encode(envelope(), ring: ring)
    #expect(throws: SealingError.unknownKey(TestSealer(1).keyID)) {
      try DataFolderCoding.decode(data, ring: KeyRing([TestSealer(2)]))
    }
    for (old, new) in [("device-A", "device-B"), ("2026-11-18", "2026-11-19"), ("000000000001", "000000000002")] {
      let changed = String(decoding: data, as: UTF8.self).replacing(old, with: new)
      #expect(throws: SealingError.notAuthentic) { try DataFolderCoding.decode(Data(changed.utf8), ring: ring) }
    }
  }

  @Test("ADR-0020: unbekannte Felder überstehen auch das verschlüsselte Format")
  func keepsUnknownFields() throws {
    var newer = envelope()
    newer.extraPayloadFields = Data(#"{"futureField":7,"position":99}"#.utf8)
    let read = try DataFolderCoding.decode(try DataFolderCoding.encode(newer, ring: ring), ring: ring)
    #expect(read.payload == payload)
    #expect(try json(#require(read.extraPayloadFields)) == ["futureField": .integer(7)])
  }

  @Test("Anhang: lesbar nur neben lesbarer Hülle")
  func attachments() throws {
    let plain = Data("Bilddaten".utf8)
    let sealed = try DataFolderCoding.encodeAttachment(plain, id: id, field: "drawing", ring: ring)
    #expect(sealed != plain)
    #expect(try DataFolderCoding.encodeAttachment(plain, id: id, field: "drawing", ring: nil) == plain)
    for requiresSealed in [true, false] {
      #expect(
        try DataFolderCoding.decodeAttachment(
          sealed, id: id, field: "drawing", requiresSealed: requiresSealed, ring: ring) == plain)
    }
    #expect(
      try DataFolderCoding.decodeAttachment(plain, id: id, field: "drawing", requiresSealed: false, ring: ring) == plain)
    #expect(throws: SealingError.notSealed) {
      try DataFolderCoding.decodeAttachment(plain, id: id, field: "drawing", requiresSealed: true, ring: ring)
    }
  }

  // MARK: - Umschreiben

  private func file(_ eTag: String = "e1") -> RemoteFile {
    RemoteFile(
      path: RemoteLayout.recordPath(model: .student, id: id), itemID: "item", eTag: eTag, size: 1, lastModified: time)
  }

  @Test("Umschreiben behält Zeitpunkt und Gerät und läuft je Datei nur einmal")
  func resealing() throws {
    var ledger = SyncLedger(deviceID: "device-B", appFolderID: "app")
    ledger.recordWritten(envelope(sealed: false), payloadHash: "h", file: file())
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger) == [id])
    let rewrite = try #require(
      DataFolderPlanner.resealing(ledger: ledger, payloads: [id: payload], excluding: []).first)
    #expect(rewrite.isSealed)
    #expect(rewrite.updatedAt == time)
    #expect(rewrite.deviceID == "device-A")
    #expect(DataFolderPlanner.resealing(ledger: ledger, payloads: [id: payload], excluding: [id]).isEmpty)
    ledger.recordWritten(rewrite, payloadHash: "h", file: file("e2"))
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger).isEmpty)
    // Ein altes Gerät schreibt wieder lesbar: erneut umschreiben.
    ledger.recordApplied(envelope(sealed: false), payloadHash: "h2")
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger) == [id])
  }

  @Test("Anhänge gelöschter Datensätze verschwinden nach einer Woche, die lebender bleiben")
  func attachmentsOfDeleted() {
    var ledger = SyncLedger(deviceID: "device-B", appFolderID: "app")
    let attachment = RemoteFile(
      path: RemoteLayout.attachmentPath(model: .student, id: id, field: "drawing", hash: "0123456789abcdef"), itemID: "a",
      eTag: "e", size: 1, lastModified: time)
    let files = [id: [attachment]]
    let later = time.addingTimeInterval(8 * 86_400)
    ledger.recordApplied(envelope(sealed: false), payloadHash: "h")
    #expect(DataFolderPlanner.attachmentsOfDeleted(ledger: ledger, among: files, now: later).isEmpty)
    ledger.recordApplied(envelope(sealed: false, deleted: true), payloadHash: nil)
    #expect(DataFolderPlanner.attachmentsOfDeleted(ledger: ledger, among: files, now: later) == [attachment])
    #expect(DataFolderPlanner.attachmentsOfDeleted(ledger: ledger, among: files, now: time).isEmpty)
    #expect(DataFolderPlanner.supersededAttachments(of: envelope(), among: [attachment]) == [attachment])
  }

  @Test("Ausstehende und gelöschte Datensätze werden nicht umgeschrieben")
  func resealingSkips() {
    var ledger = SyncLedger(deviceID: "device-B", appFolderID: "app")
    ledger.recordApplied(envelope(sealed: false), payloadHash: "h")
    ledger.entries[id]?.dirtySince = time
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger).isEmpty)
    ledger.recordApplied(envelope(sealed: false, deleted: true), payloadHash: nil)
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger).isEmpty)
  }

  @Test("Von einem anderen Gerät schon umgeschrieben: gesehen, nicht noch einmal schreiben")
  func resolverReportsSealedFiles() throws {
    var ledger = SyncLedger(deviceID: "device-B", appFolderID: "app")
    ledger.recordWritten(envelope(sealed: false), payloadHash: "h", file: file())
    let resolution = IncomingResolver.resolve(
      read: [ReadFile(file: file("e2"), outcome: .decoded(envelope()))], ledger: ledger, now: time)
    #expect(resolution.apply.isEmpty)
    #expect(resolution.sealedIDs == [id])
    ledger.recordSealed(resolution.sealedIDs)
    #expect(DataFolderPlanner.idsToReseal(ledger: ledger).isEmpty)
  }

  @Test("Fehlt der Schlüssel, wartet die Kennung: nicht übernehmen, nicht schreiben, nicht als gesehen merken")
  func lockedWaits() {
    let ledger = SyncLedger(deviceID: "device-B", appFolderID: "app")
    let resolution = IncomingResolver.resolve(
      read: [ReadFile(file: file(), outcome: .locked(TestSealer(1).keyID))], ledger: ledger, now: time)
    #expect(resolution.waitingIDs == [id])
    #expect(resolution.missingKeys == [TestSealer(1).keyID])
    #expect(resolution.seenFiles.isEmpty && resolution.apply.isEmpty && resolution.removeFiles.isEmpty)
  }

  @Test("library.json: Schlüsselkennung nur nach der Umstellung; ältere Apps sehen eine neuere Version")
  func marker() throws {
    var marker = LibraryMarker(libraryID: id, createdAt: Date(timeIntervalSince1970: 1_795_000_000))
    #expect(!marker.isSealed)
    #expect(!String(decoding: try DataFolderCoding.encodeMarker(marker), as: UTF8.self).contains("keyID"))
    marker.markSealed(with: TestSealer(1).keyID)
    let read = try DataFolderCoding.decodeMarker(try DataFolderCoding.encodeMarker(marker))
    #expect(read == marker)
    #expect(read.formatVersion == 2)
  }

  @Test("Schlüsselwechsel: Nur ein anderer Schlüssel setzt zurück, was schon umgeschrieben ist")
  func beginSealingResetsOnlyForOtherKey() {
    let (first, second) = (TestSealer(1).keyID, TestSealer(2).keyID)
    var fresh = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    fresh.entries[id] = LedgerEntry(
      model: .student, payloadHash: "h1", updatedAt: time, deviceID: "dev-A", deleted: false, dirtySince: nil)
    fresh.recordSealed([id])

    var book = fresh
    book.beginSealing(with: first)
    #expect(book.sealingKeyID == first)
    #expect(book.entries[id]?.isSealed == true)
    book.beginSealing(with: first, replacing: second)
    #expect(book.entries[id]?.isSealed == true)
    book.beginSealing(with: second)
    #expect(book.sealingKeyID == second)
    #expect(book.entries[id]?.isSealed == nil)

    // Dieses Gerät verschlüsselt zum ersten Mal, im Datenordner galt bisher ein anderer Schlüssel.
    book = fresh
    book.beginSealing(with: first, replacing: second)
    #expect(book.entries[id]?.isSealed == nil)
  }

  // MARK: - Koppeln

  @Test("Koppeln: Geheimnis nur in Version 2, mit Ablauf; beschädigt gilt der ganze Code als ungültig")
  func pairing() throws {
    let plain = PairingPayload(dataLocation: .iCloud)
    #expect(plain.text == "frontstage-pair:?v=1&loc=iCloud")
    let secret = RecoverySecret.random()
    let now = Date(timeIntervalSince1970: 1_795_000_000.7)
    let withSecret = plain.withSecret(secret, now: now)
    let read = try #require(PairingPayload(text: withSecret.text))
    #expect(read == withSecret)
    #expect(read.version == 2)
    #expect(read.secret == secret)
    #expect(!read.isExpired(now: now))
    #expect(read.isExpired(now: now + 301))
    #expect(!plain.isExpired(now: now))
    var characters = Array(withSecret.text)
    let position = try #require(withSecret.text.range(of: "key=")).upperBound.utf16Offset(in: withSecret.text)
    characters[position] = characters[position] == "7" ? "8" : "7"
    #expect(PairingPayload(text: String(characters)) == nil)
  }
}
