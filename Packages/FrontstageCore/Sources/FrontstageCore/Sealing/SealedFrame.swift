import Foundation

/// Kennung eines Schlüssels (4 Byte, aus dem Geheimnis abgeleitet): sagt, welcher Schlüssel passt, verrät ihn aber nicht.
public struct DataKeyID: Hashable, Codable, Sendable {
  public static let byteCount = 4
  public let bytes: Data

  public init?(bytes: Data) {
    guard bytes.count == Self.byteCount else { return nil }
    self.bytes = Data(bytes)
  }

  /// 8 Hexziffern, klein geschrieben.
  public var text: String {
    bytes.map { byte in
      let hex = String(byte, radix: 16)
      return hex.count == 1 ? "0" + hex : hex
    }.joined()
  }

  public init?(text: String) {
    guard text.count == Self.byteCount * 2, let number = UInt32(text, radix: 16) else { return nil }
    bytes = Data((0..<Self.byteCount).map { UInt8(truncatingIfNeeded: number >> (24 - 8 * $0)) })
  }

  public init(from decoder: any Decoder) throws {
    let text = try decoder.singleValueContainer().decode(String.self)
    guard let value = DataKeyID(text: text) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Keine Schlüsselkennung"))
    }
    self = value
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(text)
  }
}

/// Aufbau jeder verschlüsselten Ablage (ADR-0032): `FSE1`, Schlüsselkennung, dann Einmalwert, Inhalt und Prüfwert, wie AES-GCM
/// sie zusammengefasst liefert. Festes Format: Eine Änderung macht vorhandene Daten unlesbar.
public struct SealedFrame: Hashable, Sendable {
  private static let magic = Data("FSE1".utf8)
  /// Einmalwert (12 Byte) und Prüfwert (16 Byte); kürzer kann kein echter Inhalt sein.
  private static let minimumBoxSize = 28

  public let keyID: DataKeyID
  public let box: Data

  public init(keyID: DataKeyID, box: Data) {
    self.keyID = keyID
    self.box = box
  }

  /// `nil`: keine verschlüsselte Ablage dieser App.
  public init?(_ data: Data) {
    let headSize = Self.magic.count + DataKeyID.byteCount
    guard data.count >= headSize + Self.minimumBoxSize, data.prefix(Self.magic.count) == Self.magic,
      let keyID = DataKeyID(bytes: data.dropFirst(Self.magic.count).prefix(DataKeyID.byteCount))
    else { return nil }
    self.keyID = keyID
    // Swift-Hinweis: `dropFirst` liefert einen Ausschnitt, dessen Index nicht bei 0 beginnt; `Data(…)` macht daraus eine
    // eigenständige Kopie.
    box = Data(data.dropFirst(headSize))
  }

  public var data: Data { Self.magic + keyID.bytes + box }

  public static func isSealed(_ data: Data) -> Bool { SealedFrame(data) != nil }
}
