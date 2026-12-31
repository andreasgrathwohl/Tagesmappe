import Foundation

/// Stand eines Datensatzes im lokalen Buch.
public struct LedgerEntry: Codable, Hashable, Sendable {
  public var model: SyncModel
  /// `nil` bei Löschmarke.
  public var payloadHash: String?
  /// Stand, der zuletzt geschrieben oder übernommen wurde.
  public var updatedAt: Date
  public var deviceID: String
  public var deleted: Bool
  /// Lokale Änderung, noch nicht geschrieben: Zeitpunkt der frühesten erkannten. Markiert den Eintrag als ausstehend.
  public var dirtySince: Date?
  /// Zeitpunkt der letzten erkannten, noch nicht geschriebenen lokalen Änderung. Mit ihm vergleicht `IncomingResolver`
  /// einen gelesenen Stand („zuletzt geschriebener Stand gilt“); fehlt er (älteres Buch, Beitritt), gilt `dirtySince`.
  /// Swift-Hinweis: Das synthetisierte `Codable` liest optionale Eigenschaften mit `decodeIfPresent` – ein älteres Buch
  /// ohne den Schlüssel bleibt lesbar.
  public var lastLocalChangeAt: Date?
  /// Prüfsumme des zuletzt als geändert erkannten lokalen Stands (`nil` bei ausstehender Löschmarke). Nur damit erkennt
  /// `DataFolderPlanner.markLocalChanges` eine *weitere* Änderung eines schon ausstehenden Datensatzes, ohne den
  /// Zeitpunkt bei jedem Prüfen vorzuschieben.
  public var lastLocalChangeHash: String?
  /// Zuletzt gelesene oder geschriebene unbekannte Felder des Inhalts (`RecordEnvelope.extraPayloadFields`);
  /// gehen mit der nächsten ausgehenden Hülle wieder hinaus (ADR-0020). Fehlt in älteren Büchern → `nil`.
  public var extraPayloadFields: Data?
  /// Die Datei im Datenordner ist verschlüsselt (Format 2). `nil` = nein oder unbekannt (älteres Buch).
  public var isSealed: Bool?

  public init(
    model: SyncModel, payloadHash: String?, updatedAt: Date, deviceID: String, deleted: Bool, dirtySince: Date?,
    extraPayloadFields: Data? = nil, lastLocalChangeAt: Date? = nil, lastLocalChangeHash: String? = nil
  ) {
    self.model = model
    self.payloadHash = payloadHash
    self.updatedAt = updatedAt
    self.deviceID = deviceID
    self.deleted = deleted
    self.dirtySince = dirtySince
    self.extraPayloadFields = extraPayloadFields
    self.lastLocalChangeAt = lastLocalChangeAt
    self.lastLocalChangeHash = lastLocalChangeHash
  }
}

/// Lokales Buch – je Gerät, nie abgeglichen, nie gesichert.
public struct SyncLedger: Codable, Equatable, Sendable {
  public var deviceID: String
  public var entries: [UUID: LedgerEntry]
  /// Pfad → zuletzt gelesenes oder geschriebenes eTag.
  public var seenETags: [String: String]
  public var remote: RemoteIndex
  public var lastSuccessfulSync: Date?
  /// Schemastand der Inhalte, bis zu dem gemerkte Zusatzfelder übernommen sind (Q-53). Fehlt in älteren Büchern und
  /// in neuen → `nil`, gilt als 1.
  /// Swift-Hinweis: Das synthetisierte `Codable` liest optionale Eigenschaften mit `decodeIfPresent` – ein Buch ohne
  /// den Schlüssel bleibt lesbar, und `nil` wird beim Schreiben weggelassen.
  public var schemaVersion: Int?
  /// Schlüssel, mit dem dieses Gerät in den Datenordner schreibt; `nil` = noch lesbar.
  public var sealingKeyID: DataKeyID?

  public init(deviceID: String, appFolderID: String) {
    self.deviceID = deviceID
    self.entries = [:]
    self.seenETags = [:]
    self.remote = RemoteIndex(appFolderID: appFolderID)
    self.lastSuccessfulSync = nil
    self.schemaVersion = nil
  }

  /// Kennungen mit lokaler Änderung, die noch nicht geschrieben ist.
  public var dirtyIDs: Set<UUID> {
    Set(entries.filter { $0.value.dirtySince != nil }.keys)
  }

  /// Kennungen, deren gemerkte Zusatzfelder nach einem Versionswechsel zu prüfen sind (Q-53): leer, wenn das Buch
  /// schon auf `currentSchemaVersion` steht; sonst alle nicht gelöschten Einträge mit Zusatzfeldern, nach Text sortiert.
  public func idsNeedingAbsorb(currentSchemaVersion: Int) -> [UUID] {
    guard (schemaVersion ?? 1) < currentSchemaVersion else { return [] }
    return entries
      .filter { !$0.value.deleted && $0.value.extraPayloadFields != nil }
      .map(\.key)
      .sorted { $0.uuidString < $1.uuidString }
  }

  /// Nach dem Übernehmen der Zusatzfelder in den lokalen Datensatz: `remaining` ersetzt die gemerkten Zusatzfelder.
  /// Ein sauberer Eintrag bekommt den neuen `payloadHash`, damit der übernommene Inhalt nicht als lokale Änderung
  /// gilt; bei einer ausstehenden Änderung bleibt der Hash, sie geht ohnehin hinaus.
  public mutating func recordAbsorbed(id: UUID, payloadHash: String, remaining: Data?) {
    guard var entry = entries[id] else { return }
    entry.extraPayloadFields = remaining
    if entry.dirtySince == nil { entry.payloadHash = payloadHash }
    entries[id] = entry
  }

  /// Nach erfolgreichem Schreiben: Stand der Hülle übernehmen, ausstehend aufheben, eTag merken.
  public mutating func recordWritten(_ envelope: RecordEnvelope, payloadHash: String?, file: RemoteFile) {
    recordApplied(envelope, payloadHash: payloadHash)
    seenETags[file.path] = file.eTag
  }

  /// Nach dem Übernehmen einer fremden Hülle in die lokale Datenbank.
  public mutating func recordApplied(_ envelope: RecordEnvelope, payloadHash: String?) {
    entries[envelope.id] = LedgerEntry(
      model: envelope.model, payloadHash: envelope.deleted ? nil : payloadHash, updatedAt: envelope.updatedAt,
      deviceID: envelope.deviceID, deleted: envelope.deleted, dirtySince: nil,
      extraPayloadFields: envelope.deleted ? nil : envelope.extraPayloadFields)
    entries[envelope.id]?.isSealed = envelope.isSealed ? true : nil
  }

  /// Ab jetzt wird mit diesem Schlüssel geschrieben. War es bisher ein anderer (zwei Geräte haben zugleich eingeschaltet), gelten alle
  /// Dateien wieder als umzuschreiben: Am Ende ist der ganze Datenordner mit einem Schlüssel lesbar.
  public mutating func beginSealing(with keyID: DataKeyID, replacing previous: DataKeyID? = nil) {
    guard sealingKeyID != keyID else { return }
    if let old = sealingKeyID ?? previous, old != keyID { for id in entries.keys { entries[id]?.isSealed = nil } }
    sealingKeyID = keyID
  }

  /// Die Dateien dieser Kennungen sind schon verschlüsselt, auch wenn ihr Stand nicht übernommen wurde.
  public mutating func recordSealed(_ ids: Set<UUID>) {
    for id in ids { entries[id]?.isSealed = true }
  }

  /// Eine Datei gelesen, aber nicht übernommen (z. B. unterlegen): eTag merken, damit sie nicht erneut gelesen wird.
  public mutating func recordSeen(_ file: RemoteFile) {
    seenETags[file.path] = file.eTag
  }

  /// Wendet eine Delta-Seite auf das Bild des Datenordners an und vergisst die eTags entfernter Dateien –
  /// sonst ginge das nächste Schreiben mit einem `If-Match` hinaus, das auf keine Datei mehr passt.
  public mutating func applyRemote(_ items: [RemoteItem]) {
    for path in remote.apply(items) { seenETags[path] = nil }
  }

  /// Nach einer vollständigen Aufzählung: eTags von Pfaden vergessen, die es im Datenordner nicht mehr gibt.
  public mutating func pruneSeenETags() {
    let present = remote.filesByPath
    seenETags = seenETags.filter { present[$0.key] != nil }
  }

  /// Eine Kennung ganz vergessen (abgelaufene Löschmarke entfernt): Eintrag und eTag der Datensatzdatei.
  public mutating func forget(_ id: UUID) {
    if let model = entries[id]?.model {
      seenETags[RemoteLayout.recordPath(model: model, id: id)] = nil
    }
    entries[id] = nil
  }
}
