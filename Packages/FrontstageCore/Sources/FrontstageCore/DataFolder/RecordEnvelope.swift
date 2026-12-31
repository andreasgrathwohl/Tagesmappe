import Foundation

/// Inhalt einer Datei `<Modell>/<Kennung>.json`.
public struct RecordEnvelope: Codable, Hashable, Sendable {
  /// Lesbarer Inhalt (`payload`), Stand bis zur Umstellung.
  public static let plainFormatVersion = 1
  /// Verschlüsselter Inhalt (`sealed`, ADR-0031).
  public static let sealedFormatVersion = 2
  /// Höchste Version, die diese App liest.
  public static let currentFormatVersion = 2

  public var formatVersion: Int
  public var id: UUID
  public var model: SyncModel
  public var updatedAt: Date
  public var deviceID: String
  public var deleted: Bool
  /// `nil` genau dann, wenn `deleted`.
  public var payload: RecordPayload?
  /// Felder im `payload`, die diese Version nicht kennt (ein neuerer Schreiber hat sie angelegt), als JSON-Objekt.
  /// Sie werden beim Schreiben wieder in `payload` gemischt, damit ein älteres Gerät nichts verliert (ADR-0020).
  /// Nicht in `CodingKeys`: `DataFolderCoding.decode` setzt sie nach dem Lesen; `nil` = keine.
  public var extraPayloadFields: Data?

  public init(
    id: UUID, model: SyncModel, updatedAt: Date, deviceID: String, deleted: Bool, payload: RecordPayload?,
    extraPayloadFields: Data? = nil
  ) {
    self.formatVersion = Self.plainFormatVersion
    self.id = id
    self.model = model
    self.updatedAt = updatedAt
    self.deviceID = deviceID
    self.deleted = deleted
    self.payload = payload
    self.extraPayloadFields = extraPayloadFields
  }

  public var isSealed: Bool { formatVersion == Self.sealedFormatVersion }

  /// „Zuletzt geschrieben gilt“: späteres `updatedAt`; bei Gleichstand die größere Geräte-Kennung.
  public func isNewer(than other: (updatedAt: Date, deviceID: String)) -> Bool {
    if updatedAt != other.updatedAt { return updatedAt > other.updatedAt }
    return deviceID > other.deviceID
  }

  private enum CodingKeys: String, CodingKey {
    case formatVersion, id, model, updatedAt, deviceID, deleted, payload
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    formatVersion = try container.decode(Int.self, forKey: .formatVersion)
    id = try container.decode(UUID.self, forKey: .id)
    model = try container.decode(SyncModel.self, forKey: .model)
    updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    deviceID = try container.decode(String.self, forKey: .deviceID)
    deleted = try container.decode(Bool.self, forKey: .deleted)
    if deleted {
      payload = nil
    } else {
      guard container.contains(.payload) else { throw DataFolderCodingError.payloadMissing }
      // Erst das Modell, dann der dazu passende Inhalt.
      payload = try RecordPayload(model: model, from: try container.superDecoder(forKey: .payload))
    }
    extraPayloadFields = nil
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(formatVersion, forKey: .formatVersion)
    try container.encode(id, forKey: .id)
    try container.encode(model, forKey: .model)
    try container.encode(updatedAt, forKey: .updatedAt)
    try container.encode(deviceID, forKey: .deviceID)
    try container.encode(deleted, forKey: .deleted)
    if deleted { return }
    guard let payload else { throw DataFolderCodingError.payloadMissing }
    guard payload.model == model else { throw DataFolderCodingError.modelMismatch }
    guard let extraPayloadFields else {
      // Ohne Zusatzfelder genau der bisherige Weg – das Dateiformat bleibt byte-gleich.
      try container.encode(payload, forKey: .payload)
      return
    }
    let extras = try JSONDecoder().decode([String: LosslessJSONValue].self, from: extraPayloadFields)
    // Bekannte Felder gewinnen: nur Schlüssel ergänzen, die der Inhalt selbst nicht schreibt.
    let known = try JSONDecoder().decode([String: LosslessJSONValue].self, from: DataFolderCoding.encodePayload(payload))
    // Swift-Hinweis: `superEncoder(forKey:)` liefert einen eigenen Encoder für den Wert unter `payload`. Der Inhalt
    // kodiert sich hinein; ein zweiter `container(keyedBy:)` auf demselben Encoder setzt dasselbe JSON-Objekt fort.
    let payloadEncoder = container.superEncoder(forKey: .payload)
    try payload.encode(to: payloadEncoder)
    var extraContainer = payloadEncoder.container(keyedBy: AnyCodingKey.self)
    for (key, value) in extras where known[key] == nil {
      try extraContainer.encode(value, forKey: AnyCodingKey(key))
    }
  }
}
