import Foundation

/// Lokaler Stand eines Datensatzes: Kennung, Modell und Prüfsumme des kanonischen Inhalts.
public struct LocalRecordState: Hashable, Sendable {
  public var id: UUID
  public var model: SyncModel
  public var payloadHash: String

  public init(id: UUID, model: SyncModel, payloadHash: String) {
    self.id = id
    self.model = model
    self.payloadHash = payloadHash
  }
}

/// Reine Planung des Abgleichs: was lokal neu ist, was geschrieben und was gelesen werden muss.
public enum DataFolderPlanner {
  /// `changed`: geprüfte Datensätze (Prüfsumme ≠ Buch → ausstehend). `liveIDs`: alle lokalen Kennungen;
  /// im Buch bekannte, nicht gelöschte, die fehlen → Löschmarke ausstehend. `nil` = keine Löschprüfung.
  ///
  /// `dirtySince` hält die früheste ungeschriebene Änderung, `lastLocalChangeAt` die letzte. Ein weiterhin
  /// ungeschriebener Datensatz erscheint bei jedem Prüfen erneut mit „Prüfsumme ≠ Buch“; als *weitere* Änderung zählt
  /// er nur, wenn seine Prüfsumme von `lastLocalChangeHash` abweicht – sonst bliebe der Zeitpunkt nicht stehen.
  public static func markLocalChanges(
    changed: [LocalRecordState], liveIDs: Set<UUID>?, ledger: SyncLedger, now: Date
  ) -> SyncLedger {
    var result = ledger
    for state in changed {
      if var entry = result.entries[state.id] {
        // Gleiche Prüfsumme und nicht gelöscht: nichts zu tun.
        if !entry.deleted, entry.payloadHash == state.payloadHash { continue }
        if entry.dirtySince != nil, !entry.deleted {
          if entry.lastLocalChangeAt == nil {
            // Älteres Buch oder Beitritt (`dirtySince = .distantPast`): Der Zeitpunkt der letzten Änderung ist
            // unbekannt. Prüfsumme merken, Zeitpunkt nicht vorschieben – beim Beitritt gewinnt der Ordner.
            entry.lastLocalChangeAt = entry.dirtySince
            entry.lastLocalChangeHash = state.payloadHash
            result.entries[state.id] = entry
            continue
          }
          // Schon ausstehend und seitdem unverändert: nichts.
          if entry.lastLocalChangeHash == state.payloadHash { continue }
        }
        entry.model = state.model
        entry.deleted = false
        entry.dirtySince = entry.dirtySince ?? now  // früheste ungeschriebene Änderung bleibt
        entry.lastLocalChangeAt = now  // letzte ungeschriebene Änderung zählt beim Vergleich (IncomingResolver)
        entry.lastLocalChangeHash = state.payloadHash
        result.entries[state.id] = entry
      } else {
        // Neu: Stand „nie geschrieben“, bis `recordWritten` ihn setzt.
        result.entries[state.id] = LedgerEntry(
          model: state.model, payloadHash: nil, updatedAt: .distantPast, deviceID: ledger.deviceID,
          deleted: false, dirtySince: now, lastLocalChangeAt: now, lastLocalChangeHash: state.payloadHash)
      }
    }
    if let liveIDs {
      for (id, var entry) in result.entries where !entry.deleted && !liveIDs.contains(id) {
        entry.deleted = true
        entry.dirtySince = entry.dirtySince ?? now
        entry.lastLocalChangeAt = now
        entry.lastLocalChangeHash = nil
        result.entries[id] = entry
      }
    }
    return result
  }

  /// Hüllen für alle ausstehenden Kennungen außer `excluding`; `updatedAt = now`, `deviceID = ledger.deviceID`.
  /// Ausstehend, aber weder gelöscht noch in `payloads` (lokal verschwunden): ausgelassen.
  public static func outgoing(
    ledger: SyncLedger, payloads: [UUID: RecordPayload], excluding: Set<UUID>, now: Date
  ) -> [RecordEnvelope] {
    var result: [RecordEnvelope] = []
    for id in ledger.dirtyIDs.subtracting(excluding) {
      guard let entry = ledger.entries[id] else { continue }
      if entry.deleted {
        result.append(
          RecordEnvelope(
            id: id, model: entry.model, updatedAt: now, deviceID: ledger.deviceID, deleted: true, payload: nil))
      } else if let payload = payloads[id] {
        // ADR-0020: gemerkte unbekannte Felder gehen wieder mit hinaus (Löschmarken tragen keine).
        result.append(
          RecordEnvelope(
            id: id, model: payload.model, updatedAt: now, deviceID: ledger.deviceID, deleted: false,
            payload: payload, extraPayloadFields: entry.extraPayloadFields))
      }
    }
    // Feste Reihenfolge: Eltern vor Kindern, dann nach Kennung.
    return result.sorted {
      let lhs = modelRank($0.model), rhs = modelRank($1.model)
      return lhs != rhs ? lhs < rhs : $0.id.uuidString < $1.id.uuidString
    }
  }

  /// Noch lesbare Dateien, die verschlüsselt neu zu schreiben sind (ADR-0031). `updatedAt` und `deviceID` bleiben: Der Inhalt ist
  /// derselbe, und mit neuem Zeitpunkt verlöre eine noch nicht gesendete Änderung eines anderen Geräts. Ausstehende gehen ohnehin
  /// verschlüsselt hinaus, Löschmarken haben keinen Inhalt.
  public static func resealing(ledger: SyncLedger, payloads: [UUID: RecordPayload], excluding: Set<UUID>) -> [RecordEnvelope] {
    idsToReseal(ledger: ledger).subtracting(excluding).sorted { $0.uuidString < $1.uuidString }.compactMap { id in
      guard let entry = ledger.entries[id], let payload = payloads[id] else { return nil }
      var envelope = RecordEnvelope(
        id: id, model: payload.model, updatedAt: entry.updatedAt, deviceID: entry.deviceID, deleted: false,
        payload: payload, extraPayloadFields: entry.extraPayloadFields)
      envelope.formatVersion = RecordEnvelope.sealedFormatVersion
      return envelope
    }
  }

  public static func idsToReseal(ledger: SyncLedger) -> Set<UUID> {
    Set(ledger.entries.filter { !$0.value.deleted && $0.value.dirtySince == nil && $0.value.isSealed != true }.keys)
  }

  /// Anhänge im Datenordner je Datensatz.
  public static func attachmentFiles(ledger: SyncLedger) -> [UUID: [RemoteFile]] {
    var result: [UUID: [RemoteFile]] = [:]
    for file in ledger.remote.files {
      if case .attachment(_, let id, _, _)? = RemoteLayout.classify(path: file.path) { result[id, default: []].append(file) }
    }
    return result
  }

  /// Anhänge, auf die der eben geschriebene Datensatz nicht mehr verweist. Sofort löschbar: Schreibt ein anderes Gerät denselben Datensatz
  /// gleichzeitig, scheitert es an der geänderten Datei und lädt seine Anhänge danach neu hoch.
  public static func supersededAttachments(of envelope: RecordEnvelope, among files: [RemoteFile]) -> [RemoteFile] {
    let current = Set(
      (envelope.payload?.attachments ?? [:]).map { field, ref in
        RemoteLayout.attachmentPath(model: envelope.model, id: envelope.id, field: field, hash: ref.hash)
      })
    return files.filter { !current.contains($0.path) }.sorted { $0.path < $1.path }
  }

  /// Anhänge gelöschter Datensätze, älter als eine Woche: So lange kann ein Gerät, das länger offline war, den Datensatz noch zurückbringen.
  public static func attachmentsOfDeleted(
    ledger: SyncLedger, among files: [UUID: [RemoteFile]], now: Date
  ) -> [RemoteFile] {
    files.filter { ledger.entries[$0.key]?.deleted == true }.flatMap(\.value)
      .filter { now.timeIntervalSince($0.lastModified) > 7 * 86_400 }.sorted { $0.path < $1.path }
  }

  /// Zu lesen: Datensätze und Konfliktkopien aus `ledger.remote.files`, deren eTag von `seenETags` abweicht oder fehlt;
  /// Reihenfolge `SyncModel.applyOrder`, dann Pfad. Dateien außerhalb von `scope` fehlen.
  public static func filesToRead(ledger: SyncLedger, scope: SyncScope = .full) -> [RemoteFile] {
    let models = scope.models
    var ranked: [(rank: Int, file: RemoteFile)] = []
    for file in ledger.remote.files {
      guard let entry = RemoteLayout.classify(path: file.path) else { continue }
      let model: SyncModel
      switch entry {
      case .record(let recordModel, _), .conflictCopy(let recordModel, _): model = recordModel
      default: continue  // library.json und Anhänge liest der Abgleich nicht als Datensatz
      }
      guard models.contains(model) else { continue }
      if ledger.seenETags[file.path] == file.eTag { continue }
      ranked.append((modelRank(model), file))
    }
    return ranked.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.file.path < $1.file.path }.map(\.file)
  }

  /// eTag für If-Match beim Schreiben; `nil` = Datei unbekannt (neu anlegen).
  public static func ifMatch(for path: String, ledger: SyncLedger) -> String? {
    ledger.seenETags[path]
  }

  private static func modelRank(_ model: SyncModel) -> Int {
    SyncModel.applyOrder.firstIndex(of: model) ?? Int.max
  }
}
