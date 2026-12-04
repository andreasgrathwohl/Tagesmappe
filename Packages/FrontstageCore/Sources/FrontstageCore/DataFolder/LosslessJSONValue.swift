import Foundation

/// Beliebiger JSON-Wert, verlustarm gelesen und wieder geschrieben (ADR-0020: unbekannte Felder erhalten).
/// Ganzzahlen und Kommazahlen bleiben getrennt, damit `1` beim Zurückschreiben `1` bleibt und große Ganzzahlen nicht
/// über `Double` an Genauigkeit verlieren. Bewusst getrennt von `JSONValue` (Stundenplanquellen), das jede Zahl als
/// `Double` führt und dessen Aufrufer darauf bauen.
public enum LosslessJSONValue: Codable, Hashable, Sendable {
  case object([String: LosslessJSONValue])
  case array([LosslessJSONValue])
  case string(String)
  case integer(Int64)
  case number(Double)
  case bool(Bool)
  case null

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    // Swift-Hinweis: Die Reihenfolge zählt. `Bool` vor den Zahlen, `Int64` vor `Double` – der JSONDecoder lehnt
    // eine Zahl mit Nachkommastellen als Ganzzahl ab, dann greift `Double`.
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Int64.self) {
      self = .integer(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([LosslessJSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: LosslessJSONValue].self))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .object(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .string(let value): try container.encode(value)
    case .integer(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }
}

/// Schlüssel aus beliebigem Text, für Felder, die kein eigener `CodingKeys`-Typ kennt.
struct AnyCodingKey: CodingKey {
  var stringValue: String
  var intValue: Int? { nil }

  init(_ stringValue: String) { self.stringValue = stringValue }
  init?(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}
