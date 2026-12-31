import Foundation

/// Entschlüsselter Inhalt eines Datensatzes samt der Felder, die diese Version nicht kennt.
public struct OpenedPayload<Payload: Codable & Hashable & Sendable>: Hashable, Sendable {
  public var payload: Payload
  /// Unbekannte Felder der obersten Ebene als JSON-Objekt, `nil` = keine (Regel aus ADR-0020).
  public var extras: Data?

  public init(payload: Payload, extras: Data? = nil) {
    self.payload = payload
    self.extras = extras
  }
}

/// Inhalt eines Datensatzes ↔ `sealedContent` in der Datenbank.
///
/// Anders als im Datenordner stehen Zeitpunkte hier als Zahl und damit ohne Rundung: Der Inhalt wird bei jeder Änderung gelesen und
/// neu geschrieben, gerundete Zeitpunkte wanderten dabei.
public enum SealedPayload {
  public static func seal<Payload>(
    _ opened: OpenedPayload<Payload>, as context: SealingContext, with ring: KeyRing
  ) throws -> Data {
    var plain = try JSONEncoder().encode(opened.payload)
    if let extras = opened.extras {
      var fields = try JSONDecoder().decode([String: LosslessJSONValue].self, from: extras)
      // Bekannte Felder gewinnen.
      fields.merge(try JSONDecoder().decode([String: LosslessJSONValue].self, from: plain)) { _, known in known }
      plain = try JSONEncoder().encode(fields)
    }
    return try ring.seal(plain, as: context)
  }

  public static func open<Payload>(
    _ type: Payload.Type, from sealed: Data, as context: SealingContext, with ring: KeyRing
  ) throws -> OpenedPayload<Payload> {
    let plain = try ring.open(sealed, as: context)
    let payload = try JSONDecoder().decode(Payload.self, from: plain)
    let raw = try JSONDecoder().decode([String: LosslessJSONValue].self, from: plain)
    let known = try JSONDecoder().decode([String: LosslessJSONValue].self, from: JSONEncoder().encode(payload))
    let unknown = raw.filter { key, value in value != .null && known[key] == nil }
    return OpenedPayload(payload: payload, extras: unknown.isEmpty ? nil : try JSONEncoder().encode(unknown))
  }
}
