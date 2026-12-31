import Foundation
@testable import FrontstageCore

/// Ersatz für CryptoKit unter Windows: verschiebt die Bytes und hängt eine Prüfsumme über Schlüssel, Kontext und Inhalt an. Keine
/// Sicherheit, aber dasselbe Verhalten nach außen (unlesbar, an Kontext und Schlüssel gebunden).
struct TestSealer: ContentSealer {
  let keyID: DataKeyID
  private let shift: UInt8

  init(_ number: UInt8) {
    keyID = DataKeyID(bytes: Data([0, 0, 0, number]))!
    shift = number &* 37 &+ 101
  }

  private func check(_ plain: Data, _ context: SealingContext) -> Data {
    Data(ContentHash.fnv1a64(Data([shift]) + context.bytes + Data([0]) + plain).utf8)  // 16 Byte
  }

  func seal(_ plain: Data, as context: SealingContext) throws(SealingError) -> Data {
    let box = Data(repeating: 7, count: 12) + Data(plain.map { $0 ^ shift }) + check(plain, context)
    return SealedFrame(keyID: keyID, box: box).data
  }

  func open(_ sealed: Data, as context: SealingContext) throws(SealingError) -> Data {
    guard let frame = SealedFrame(sealed) else { throw .notSealed }
    guard frame.keyID == keyID else { throw .unknownKey(frame.keyID) }
    let plain = Data(frame.box.dropFirst(12).dropLast(16).map { $0 ^ shift })
    guard frame.box.prefix(12) == Data(repeating: 7, count: 12), frame.box.suffix(16) == check(plain, context) else {
      throw .notAuthentic
    }
    return plain
  }
}

extension KeyRing {
  static let test = KeyRing([TestSealer(1)])
}
