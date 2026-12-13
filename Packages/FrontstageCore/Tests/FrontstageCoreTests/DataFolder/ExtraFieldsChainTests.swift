import Foundation
import Testing
@testable import FrontstageCore

/// Kette über alle Stufen (ADR-0020): Datei lesen → entscheiden → ins Buch → lokal ändern → ausgehende Hülle → Datei.
@Suite("DataFolder Zusatzfelder, Kette")
struct ExtraFieldsChainTests {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let recordID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

  private func link(_ name: String) -> MaterialLinkPayload {
    MaterialLinkPayload(
      createdAt: Date(timeIntervalSince1970: 1), lessonKeyText: "8b-Mo-1", dayText: "2026-11-16", position: 0,
      folderGrantName: "Material", relativePath: "\(name).pdf", displayName: name, fileKindRaw: "pdf",
      oneDriveItemID: nil, oneDriveDriveID: nil)
  }

  /// Rohe Datei eines neueren Schreibers: bekannter Inhalt plus `colorHint` unter `payload`.
  private func rawFile(updatedAt: Date) throws -> Data {
    let envelope = RecordEnvelope(
      id: recordID, model: .materialLink, updatedAt: updatedAt, deviceID: "dev-B", deleted: false,
      payload: .materialLink(link("Vokabeln")))
    let text = String(decoding: try DataFolderCoding.encode(envelope), as: UTF8.self)
    let patched = text.replacingOccurrences(
      of: "\"payload\" : {", with: "\"payload\" : {\n    \"colorHint\" : \"petrol\",")
    #expect(patched != text)
    return Data(patched.utf8)
  }

  private func remoteFile() -> RemoteFile {
    RemoteFile(
      path: RemoteLayout.recordPath(model: .materialLink, id: recordID), itemID: "I1", eTag: "e1", size: 1,
      lastModified: now)
  }

  /// Läuft die ganze Kette und liefert die geschriebene Datei samt entschiedener Hülle.
  private func runChain(fileUpdatedAt: Date) throws -> (resolved: RecordEnvelope, written: Data) {
    var book = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    let decoded = try DataFolderCoding.decode(try rawFile(updatedAt: fileUpdatedAt))
    #expect(decoded.extraPayloadFields != nil)

    let resolution = IncomingResolver.resolve(
      read: [ReadFile(file: remoteFile(), outcome: .decoded(decoded))], ledger: book, now: now)
    let resolved = try #require(resolution.apply.first)

    let hash = try DataFolderCoding.payloadHash(try #require(resolved.payload))
    book.recordApplied(resolved, payloadHash: hash)

    // Lokale Änderung des bekannten Werts: neuer Payload-Hash.
    let changed = RecordPayload.materialLink(link("Vokabeln neu"))
    book = DataFolderPlanner.markLocalChanges(
      changed: [
        LocalRecordState(id: recordID, model: .materialLink, payloadHash: try DataFolderCoding.payloadHash(changed))
      ],
      liveIDs: [recordID], ledger: book, now: now)

    let outgoing = DataFolderPlanner.outgoing(
      ledger: book, payloads: [recordID: changed], excluding: [], now: now)
    let envelope = try #require(outgoing.first)
    return (resolved, try DataFolderCoding.encode(envelope))
  }

  private func payloadObject(_ data: Data) throws -> [String: Any] {
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    return try #require(root["payload"] as? [String: Any])
  }

  @Test("ADR-0020: Zusatzfelder überleben die ganze Abgleichskette")
  func extraFieldsSurviveSyncChain() throws {
    let result = try runChain(fileUpdatedAt: now.addingTimeInterval(-60))
    let payload = try payloadObject(result.written)
    #expect(payload["colorHint"] as? String == "petrol")
    #expect(payload["displayName"] as? String == "Vokabeln neu")
  }

  @Test("ADR-0020: gekappter Zeitstempel behält die Zusatzfelder in der Kette")
  func cappedTimestampKeepsExtrasInChain() throws {
    let result = try runChain(fileUpdatedAt: now.addingTimeInterval(365 * 24 * 3600))
    #expect(result.resolved.updatedAt == now)
    let payload = try payloadObject(result.written)
    #expect(payload["colorHint"] as? String == "petrol")
    #expect(payload["displayName"] as? String == "Vokabeln neu")
  }

  // MARK: - Q-53: Zusatzfelder nach dem Versionswechsel übernehmen

  private let assessmentID = UUID(uuidString: "00000000-0000-0000-0000-000000000040")!

  private func assessment() -> AssessmentPayload {
    AssessmentPayload(
      createdAt: Date(timeIntervalSince1970: 1), coursePlanID: nil, mondayText: "2026-11-16",
      dayText: "2026-11-18", kindRaw: "test", title: "Arbeit 1", updatedAt: Date(timeIntervalSince1970: 1))
  }

  /// Datei eines neueren Schreibers: Leistungsnachweis mit Notenschlüssel plus `futureNote`, das kein Modell kennt.
  private func assessmentFileWithKey() throws -> (data: Data, key: GradingKey) {
    let key = GradingKey(
      maxQuarterPoints: 160, scheme: .ihk, thresholds: [9200, 8100, 6700, 5000, 3000], step: .half,
      format: .decimal)
    var payload = assessment()
    payload.setGradingKey(key)
    let envelope = RecordEnvelope(
      id: assessmentID, model: .assessment, updatedAt: now.addingTimeInterval(-60), deviceID: "dev-B",
      deleted: false, payload: .assessment(payload))
    let text = String(decoding: try DataFolderCoding.encode(envelope), as: UTF8.self)
    let patched = text.replacingOccurrences(
      of: "\"payload\" : {", with: "\"payload\" : {\n    \"futureNote\" : \"Hinweis\",")
    #expect(patched != text)
    return (Data(patched.utf8), key)
  }

  @Test("Q-53: nach dem Versionswechsel wandern gemerkte Schlüsselfelder in den Inhalt")
  func extrasReachPayloadAfterSchemaBump() throws {
    let file = try assessmentFileWithKey()
    let decoded = try DataFolderCoding.decode(file.data)
    guard case .assessment(let full) = try #require(decoded.payload) else {
      Issue.record("falsches Modell"); return
    }

    // Älterer Stand: kennt die fünf Schlüsselfelder nicht und merkt sie neben `futureNote` als Zusatzfelder.
    var older = full
    older.setGradingKey(nil)
    // Swift-Hinweis: `#require` darf nicht in einem anderen `#require` stehen (Makro-Rekursion), daher zwei Schritte.
    let fileExtras = try #require(decoded.extraPayloadFields)
    var olderExtras = try #require(try JSONSerialization.jsonObject(with: fileExtras) as? [String: Any])
    let fullObject = try #require(
      try JSONSerialization.jsonObject(with: try DataFolderCoding.encodePayload(.assessment(full))) as? [String: Any])
    for (key, value) in fullObject where key.hasPrefix("grading") { olderExtras[key] = value }
    #expect(olderExtras.count == 6)
    var olderEnvelope = decoded
    olderEnvelope.payload = .assessment(older)
    olderEnvelope.extraPayloadFields = try JSONSerialization.data(withJSONObject: olderExtras, options: [.sortedKeys])
    var book = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    book.recordApplied(olderEnvelope, payloadHash: try DataFolderCoding.payloadHash(.assessment(older)))

    // Diese Version: Schema 2 kennt die Felder.
    let ids = book.idsNeedingAbsorb(currentSchemaVersion: 2)
    #expect(ids == [assessmentID])
    let entry = try #require(book.entries[assessmentID])
    let absorbed = try DataFolderCoding.absorbExtras(
      into: .assessment(older), extras: try #require(entry.extraPayloadFields))
    let newHash = try DataFolderCoding.payloadHash(absorbed.payload)
    book.recordAbsorbed(id: assessmentID, payloadHash: newHash, remaining: absorbed.remaining)
    book.schemaVersion = 2

    guard case .assessment(let merged) = absorbed.payload else { Issue.record("falsches Modell"); return }
    #expect(merged.gradingKey == file.key)
    #expect(book.entries[assessmentID]?.extraPayloadFields == Data(#"{"futureNote":"Hinweis"}"#.utf8))
    #expect(book.idsNeedingAbsorb(currentSchemaVersion: 2).isEmpty)

    // Die App speichert den übernommenen Inhalt; der nächste Abgleich sieht keine lokale Änderung.
    let marked = DataFolderPlanner.markLocalChanges(
      changed: [LocalRecordState(id: assessmentID, model: .assessment, payloadHash: newHash)],
      liveIDs: [assessmentID], ledger: book, now: now)
    #expect(marked.dirtyIDs.isEmpty)
  }
}
