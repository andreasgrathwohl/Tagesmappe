import Foundation

/// Alle Schlüssel, die dieses Gerät kennt. Lesen kann es mit jedem, geschrieben wird mit genau einem (`active`).
///
/// Mehrere gibt es, wenn zwei Geräte die Verschlüsselung gleichzeitig eingeschaltet haben.
public struct KeyRing: Sendable {
  private var sealers: [DataKeyID: any ContentSealer] = [:]
  /// Womit geschrieben wird; `nil` = noch kein Schlüssel.
  public private(set) var activeKeyID: DataKeyID?

  /// Der erste Eintrag ist der aktive.
  public init(_ ordered: [any ContentSealer] = []) {
    for sealer in ordered where sealers[sealer.keyID] == nil { sealers[sealer.keyID] = sealer }
    activeKeyID = ordered.first?.keyID
  }

  public var active: (any ContentSealer)? { activeKeyID.flatMap { sealers[$0] } }
  public var keyIDs: Set<DataKeyID> { Set(sealers.keys) }

  public func open(_ sealed: Data, as context: SealingContext) throws(SealingError) -> Data {
    guard let frame = SealedFrame(sealed) else { throw .notSealed }
    guard let sealer = sealers[frame.keyID] else { throw .unknownKey(frame.keyID) }
    return try sealer.open(sealed, as: context)
  }

  public func seal(_ plain: Data, as context: SealingContext) throws(SealingError) -> Data {
    guard let active else { throw .cannotSeal }
    return try active.seal(plain, as: context)
  }
}
