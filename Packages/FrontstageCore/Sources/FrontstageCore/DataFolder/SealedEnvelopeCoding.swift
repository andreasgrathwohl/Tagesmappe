import Foundation

/// Datei eines Datensatzes im Format 2 (ADR-0031, E5): Lesbar bleibt nur, was der Abgleich braucht; der Inhalt steht als Base64 in
/// `sealed`. Löschmarken haben keinen Inhalt.
private struct SealedEnvelopeFile: Codable {
  var formatVersion: Int
  var id: UUID
  var model: SyncModel
  /// Als Text statt als Datum: Er geht in den Prüfwert ein und muss beim Lesen zeichengleich sein.
  var updatedAt: String
  var deviceID: String
  var deleted: Bool
  var sealed: Data?

  var context: SealingContext { .envelope(model, id, updatedAt: updatedAt, deviceID: deviceID) }
}

extension DataFolderCoding {
  static func encodeSealed(_ envelope: RecordEnvelope, ring: KeyRing) throws -> Data {
    var file = SealedEnvelopeFile(
      formatVersion: RecordEnvelope.sealedFormatVersion, id: envelope.id, model: envelope.model,
      updatedAt: envelope.updatedAt.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
      deviceID: envelope.deviceID, deleted: envelope.deleted, sealed: nil)
    if !envelope.deleted {
      guard let payload = envelope.payload else { throw DataFolderCodingError.payloadMissing }
      guard payload.model == envelope.model else { throw DataFolderCodingError.modelMismatch }
      var plain = try encodePayload(payload)
      if let extras = envelope.extraPayloadFields {
        var fields = try JSONDecoder().decode([String: LosslessJSONValue].self, from: extras)
        fields.merge(try JSONDecoder().decode([String: LosslessJSONValue].self, from: plain)) { _, known in known }
        plain = try JSONEncoder().encode(fields)
      }
      file.sealed = try ring.seal(plain, as: file.context)
    }
    return try encoder.encode(file)
  }

  static func decodeSealed(_ data: Data, ring: KeyRing) throws -> RecordEnvelope {
    let file = try decoder.decode(SealedEnvelopeFile.self, from: data)
    var head: [String: LosslessJSONValue] = [
      "formatVersion": .integer(Int64(RecordEnvelope.plainFormatVersion)), "id": .string(file.id.uuidString),
      "model": .string(file.model.rawValue), "updatedAt": .string(file.updatedAt),
      "deviceID": .string(file.deviceID), "deleted": .bool(file.deleted),
    ]
    if !file.deleted {
      guard let sealed = file.sealed else { throw DataFolderCodingError.payloadMissing }
      let plain = try ring.open(sealed, as: file.context)
      head["payload"] = .object(try JSONDecoder().decode([String: LosslessJSONValue].self, from: plain))
    }
    // Ab hier derselbe Weg wie für Format 1, samt unbekannter Felder.
    var envelope = try decode(JSONEncoder().encode(head))
    envelope.formatVersion = RecordEnvelope.sealedFormatVersion
    return envelope
  }

  // MARK: - Anhänge

  public static func encodeAttachment(_ data: Data, id: UUID, field: String, ring: KeyRing?) throws -> Data {
    guard let ring else { return data }
    return try ring.seal(data, as: .attachment(id, field: field))
  }

  /// `requiresSealed`: Die Hülle ist verschlüsselt; ein lesbarer Anhang daneben gehört nicht dazu (noch nicht ersetzt oder fremd).
  /// Umgekehrt darf neben einer noch lesbaren Hülle schon ein verschlüsselter Anhang liegen, denn Anhänge gehen zuerst hinaus.
  public static func decodeAttachment(_ data: Data, id: UUID, field: String, requiresSealed: Bool, ring: KeyRing) throws
    -> Data
  {
    if !SealedFrame.isSealed(data), !requiresSealed { return data }
    return try ring.open(data, as: .attachment(id, field: field))
  }
}
