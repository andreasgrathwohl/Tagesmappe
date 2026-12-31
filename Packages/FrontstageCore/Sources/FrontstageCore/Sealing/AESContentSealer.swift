#if canImport(CryptoKit)
  import CryptoKit
  import Foundation

  /// AES-256-GCM aus CryptoKit (ADR-0031, E2). Datenschlüssel und Kennung entstehen per HKDF-SHA256 aus dem Geheimnis; die
  /// Ableitungstexte sind Teil des Formats.
  public struct AESContentSealer: ContentSealer {
    public let keyID: DataKeyID
    private let key: SymmetricKey

    public init(secret: RecoverySecret) {
      self.init(material: secret.bytes)
    }

    /// Für den Schlüssel der Ablagen auf diesem Gerät (32 Zufallsbyte).
    public init(localKey: Data) {
      self.init(material: localKey)
    }

    private init(material: Data) {
      let input = SymmetricKey(data: material)
      key = HKDF<SHA256>.deriveKey(
        inputKeyMaterial: input, info: Data("frontstage/data-key/v1".utf8), outputByteCount: 32)
      let identifier = HKDF<SHA256>.deriveKey(
        inputKeyMaterial: input, info: Data("frontstage/key-id/v1".utf8), outputByteCount: DataKeyID.byteCount)
      // Die Länge ist oben festgelegt, die Kennung entsteht also immer.
      keyID = DataKeyID(bytes: identifier.withUnsafeBytes { Data($0) })!
    }

    public func seal(_ plain: Data, as context: SealingContext) throws(SealingError) -> Data {
      // Ohne Angabe erzeugt CryptoKit je Aufruf einen neuen zufälligen Einmalwert.
      guard let box = try? AES.GCM.seal(plain, using: key, authenticating: context.bytes), let combined = box.combined
      else { throw .cannotSeal }
      return SealedFrame(keyID: keyID, box: combined).data
    }

    public func open(_ sealed: Data, as context: SealingContext) throws(SealingError) -> Data {
      guard let frame = SealedFrame(sealed) else { throw .notSealed }
      guard frame.keyID == keyID else { throw .unknownKey(frame.keyID) }
      guard let box = try? AES.GCM.SealedBox(combined: frame.box),
        let plain = try? AES.GCM.open(box, using: key, authenticating: context.bytes)
      else { throw .notAuthentic }
      return plain
    }
  }
#endif
