import Foundation

/// Geheimnis eines Datenbestands (128 Bit Zufall); aus ihm entsteht der Datenschlüssel. Als Text ist es der Wiederherstellungscode.
///
/// Der Code hat 28 Zeichen in Vierergruppen: 26 tragen das Geheimnis, die letzten zwei prüfen es (Reed-Solomon über 32 Zeichen).
/// Damit fallen jeder einzelne und jeder doppelte Tippfehler sowie jedes vertauschte Paar sicher auf.
public struct RecoverySecret: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
  public static let byteCount = 16
  public let bytes: Data

  /// Ohne I, L, O und U: nichts davon lässt sich beim Abschreiben verwechseln (Crockford Base32).
  private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
  private static let dataLength = 26
  private static let codeLength = 28

  public init?(bytes: Data) {
    guard bytes.count == Self.byteCount else { return nil }
    self.bytes = Data(bytes)
  }

  /// Swift-Hinweis: `SystemRandomNumberGenerator` (Vorgabe von `random(in:)`) nutzt den kryptografisch sicheren Zufall des Systems.
  public static func random() -> RecoverySecret {
    RecoverySecret(bytes: Data((0..<byteCount).map { _ in UInt8.random(in: .min ... .max) }))!
  }

  /// Nie das Geheimnis: Beschreibungen landen leicht in Protokollen.
  public var description: String { "RecoverySecret(…)" }
  public var debugDescription: String { description }

  // MARK: - Code

  /// 7 Vierergruppen mit Bindestrich.
  public var code: String { codeGroups.joined(separator: "-") }

  /// Die 7 Vierergruppen einzeln, zum Anzeigen und Abtippen.
  public var codeGroups: [String] {
    var symbols: [UInt8] = []
    var buffer: UInt32 = 0
    var bits = 0
    for byte in bytes {
      buffer = (buffer << 8) | UInt32(byte)
      bits += 8
      while bits >= 5 {
        bits -= 5
        symbols.append(UInt8((buffer >> UInt32(bits)) & 31))
      }
    }
    // 128 Bit füllen 25 Zeichen ganz und 3 Bit des letzten.
    symbols.append(UInt8((buffer << UInt32(5 - bits)) & 31))
    let text = (symbols + Self.checkSymbols(for: symbols)).map { Self.alphabet[Int($0)] }
    return stride(from: 0, to: text.count, by: 4).map { String(text[$0..<min($0 + 4, text.count)]) }
  }

  /// Eingabe, wie sie gemeint ist: Großbuchstaben, ohne Leerzeichen und Striche, O als 0, I und L als 1.
  public static func normalized(_ text: String) -> String {
    String(
      text.uppercased().compactMap { character -> Character? in
        if character.isWhitespace || character == "-" || character == "–" { return nil }
        switch character {
        case "O": return "0"
        case "I", "L": return "1"
        default: return character
        }
      })
  }

  /// Nimmt Kleinschreibung, Leerzeichen und Bindestriche hin und liest O als 0, I und L als 1. `nil` bei jedem anderen Fehler.
  public init?(code: String) {
    var symbols: [UInt8] = []
    for character in Self.normalized(code) {
      guard let value = Self.alphabet.firstIndex(of: character) else { return nil }
      symbols.append(UInt8(value))
    }
    guard symbols.count == Self.codeLength else { return nil }
    let data = Array(symbols.prefix(Self.dataLength))
    guard Self.checkSymbols(for: data) == Array(symbols.suffix(Self.codeLength - Self.dataLength)) else { return nil }

    var result = Data()
    var buffer: UInt32 = 0
    var bits = 0
    for symbol in data {
      buffer = (buffer << 5) | UInt32(symbol)
      bits += 5
      if bits >= 8 {
        bits -= 8
        result.append(UInt8((buffer >> UInt32(bits)) & 255))
      }
    }
    // Die zwei übrigen Bit sind immer 0.
    guard buffer & ((1 << UInt32(bits)) - 1) == 0 else { return nil }
    self.init(bytes: result)
  }

  // MARK: - Prüfzeichen

  /// Multiplikation im Körper mit 32 Elementen (Polynom x⁵ + x² + 1).
  private static func multiply(_ lhs: UInt8, _ rhs: UInt8) -> UInt8 {
    var a = lhs
    var b = rhs
    var product: UInt8 = 0
    while b > 0 {
      if b & 1 == 1 { product ^= a }
      a <<= 1
      if a & 32 != 0 { a ^= 0b100101 }
      b >>= 1
    }
    return product
  }

  /// Rest der Division durch (x − 2)(x − 4) = x² + 6x + 8. Bis 31 Zeichen bleibt jeder Fehler an höchstens zwei Stellen sichtbar.
  private static func checkSymbols(for data: [UInt8]) -> [UInt8] {
    var high: UInt8 = 0
    var low: UInt8 = 0
    for symbol in data {
      let factor = symbol ^ high
      high = low ^ multiply(factor, 6)
      low = multiply(factor, 8)
    }
    return [high, low]
  }
}
