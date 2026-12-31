import Foundation

public enum DataFolderCodingError: Error, Equatable {
  case unsupportedFormatVersion(Int)
  case payloadMissing
  case modelMismatch
}

/// Festes Dateiformat der Datensätze im Datenordner (ADR-0012). Änderungen am Format brechen ältere Stände.
public enum DataFolderCoding {
  /// Nur zum Vorab-Lesen der Formatversion, bevor der Rest interpretiert wird.
  private struct VersionProbe: Decodable { var formatVersion: Int }

  /// Schlüssel sortiert, eingerückt, Datum als ISO 8601 in UTC mit Millisekunden.
  static var encoder: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
    encoder.dateEncodingStrategy = dateEncoding
    return encoder
  }

  static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = dateDecoding
    return decoder
  }

  private static var dateEncoding: JSONEncoder.DateEncodingStrategy {
    .custom { date, encoder in
      var container = encoder.singleValueContainer()
      try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
  }

  private static var dateDecoding: JSONDecoder.DateDecodingStrategy {
    .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      do {
        return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)
      } catch {
        throw DecodingError.dataCorrupted(
          .init(codingPath: decoder.codingPath, debugDescription: "Kein ISO-8601-Datum: \(text)"))
      }
    }
  }

  /// Schreibt im Format der Hülle: `sealedFormatVersion` braucht `ring`, sonst wirft es – nie fällt es auf lesbar zurück.
  public static func encode(_ envelope: RecordEnvelope, ring: KeyRing? = nil) throws -> Data {
    guard envelope.isSealed else { return try encoder.encode(envelope) }
    return try encodeSealed(envelope, ring: ring ?? KeyRing())
  }

  /// Ein verschlüsselter Inhalt ohne passenden Schlüssel wirft `SealingError.unknownKey`, ein veränderter `.notAuthentic`.
  public static func decode(_ data: Data, ring: KeyRing = KeyRing()) throws -> RecordEnvelope {
    let version = try decoder.decode(VersionProbe.self, from: data).formatVersion
    guard version <= RecordEnvelope.currentFormatVersion else {
      throw DataFolderCodingError.unsupportedFormatVersion(version)
    }
    if version == RecordEnvelope.sealedFormatVersion { return try decodeSealed(data, ring: ring) }
    var envelope = try decoder.decode(RecordEnvelope.self, from: data)
    envelope.extraPayloadFields = try unknownPayloadFields(raw: data, envelope: envelope)
    return envelope
  }

  /// Nur der rohe `payload` als JSON-Objekt, ohne Bindung an ein Modell.
  private struct RawPayloadProbe: Decodable { var payload: [String: LosslessJSONValue]? }

  /// Felder im rohen `payload`, die nach Lesen und erneutem Kodieren des Inhalts fehlen (ADR-0020), als JSON-Objekt
  /// mit sortierten Schlüsseln; `nil` bei keinen und bei Löschmarken. Schlüssel mit dem Wert `null` zählen nicht: Ein
  /// bekanntes optionales Feld ohne Wert lässt der Inhalt beim Kodieren weg, und `null` trägt nichts, was verloren ginge.
  ///
  /// Grenzen: Erfasst werden nur Schlüssel der obersten Ebene von `payload`; ein neues Feld in einem verschachtelten
  /// Typ geht beim Zurückschreiben verloren, deshalb werden verschachtelte Typen nie erweitert (ADR-0020). Annahme:
  /// Jedes Modell schreibt jeden bekannten Schlüssel mit Wert ungleich `nil` wieder hinaus; eine eigene `encode(to:)`
  /// darf das nicht ändern, sonst würde ein bekanntes Feld hier fälschlich als unbekannt gemerkt.
  public static func unknownPayloadFields(raw: Data, envelope: RecordEnvelope) throws -> Data? {
    guard !envelope.deleted, let payload = envelope.payload else { return nil }
    guard let rawPayload = try JSONDecoder().decode(RawPayloadProbe.self, from: raw).payload else { return nil }
    let known = try JSONDecoder().decode([String: LosslessJSONValue].self, from: encodePayload(payload))
    let unknown = rawPayload.filter { key, value in value != .null && known[key] == nil }
    guard !unknown.isEmpty else { return nil }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(unknown)
  }

  /// Übernimmt gemerkte Zusatzfelder, die diese Version inzwischen kennt, in den Inhalt (Q-53, ADR-0020).
  /// Weg über das Vorhandene: Hülle aus `payload` und `extras` bauen, schreiben, wieder lesen. Damit gilt dieselbe
  /// Regel wie beim Schreiben – bekannte Felder mit Wert gewinnen, ein lokaler Wert wird also nie überschrieben.
  /// `remaining`: was weiter unbekannt bleibt (`nil` = nichts). Wirft, wenn ein Zusatzfeld unter einem jetzt
  /// bekannten Schlüssel einen unpassenden Typ trägt – dieselbe Datei wäre dann auch nicht lesbar.
  public static func absorbExtras(
    into payload: RecordPayload, extras: Data
  ) throws -> (payload: RecordPayload, remaining: Data?) {
    // Kennung, Zeit und Gerät sind nur Füllwerte der Hülle; verwendet wird allein der Inhalt.
    let envelope = RecordEnvelope(
      id: absorbEnvelopeID, model: payload.model, updatedAt: Date(timeIntervalSince1970: 0), deviceID: "",
      deleted: false, payload: payload, extraPayloadFields: extras)
    let read = try decode(try encode(envelope))
    guard let merged = read.payload else { throw DataFolderCodingError.payloadMissing }
    return (merged, read.extraPayloadFields)
  }

  private static let absorbEnvelopeID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

  /// `library.json`: gleiches Format wie die Datensätze (sortiert, eingerückt, ISO 8601 UTC mit Millisekunden).
  public static func encodeMarker(_ marker: LibraryMarker) throws -> Data {
    try encoder.encode(marker)
  }

  /// Liest `library.json`. Das Datum darf mit oder ohne Millisekunden stehen (andere Schreiber).
  public static func decodeMarker(_ data: Data) throws -> LibraryMarker {
    let lenient = JSONDecoder()
    lenient.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) { return date }
      if let date = try? Date.ISO8601FormatStyle().parse(text) { return date }
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Kein ISO-8601-Datum: \(text)"))
    }
    return try lenient.decode(LibraryMarker.self, from: data)
  }

  /// Kanonische Form des Inhalts (sortiert, ohne Einrückung) als Grundlage der Prüfsumme.
  public static func encodePayload(_ payload: RecordPayload) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    encoder.dateEncodingStrategy = dateEncoding
    return try encoder.encode(payload)
  }

  public static func payloadHash(_ payload: RecordPayload) throws -> String {
    ContentHash.fnv1a64(try encodePayload(payload))
  }
}
