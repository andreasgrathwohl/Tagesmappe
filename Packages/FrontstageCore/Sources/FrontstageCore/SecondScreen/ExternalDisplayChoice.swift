import Foundation

/// Ein am Mac angeschlossener Bildschirm, reduziert auf das, was die Wahl braucht.
public struct DisplayCandidate: Equatable, Sendable {
  /// Kennung des Bildschirms (am Mac die `CGDirectDisplayID`).
  public let id: UInt32
  /// Eingebauter Bildschirm des Geräts.
  public let isBuiltin: Bool
  /// Der Bildschirm zeigt nur das Bild eines anderen (Spiegelung).
  public let isMirrored: Bool
  /// Breite in Punkten.
  public let width: Double
  /// Höhe in Punkten.
  public let height: Double

  public init(id: UInt32, isBuiltin: Bool, isMirrored: Bool, width: Double, height: Double) {
    self.id = id
    self.isBuiltin = isBuiltin
    self.isMirrored = isMirrored
    self.width = width
    self.height = height
  }

  /// Breite zu Höhe; `nil` bei Höhe ≤ 0 oder nicht endlichem Ergebnis.
  public var aspectRatio: Double? {
    guard height > 0 else { return nil }
    let ratio = width / height
    return ratio.isFinite ? ratio : nil
  }
}

/// Wahl des Zweitbildschirms am Mac.
public enum ExternalDisplayChoice {
  /// Liefert den Bildschirm für die Bühne oder `nil`.
  ///
  /// Der Bedienbildschirm ist `controlDisplayID`, bei `nil` oder unbekannter Kennung der
  /// erste Eintrag. Kandidaten sind alle anderen, nicht gespiegelten Bildschirme; nicht
  /// eingebaute stehen vor eingebauten, sonst gilt die Listenreihenfolge.
  public static func pick(
    from displays: [DisplayCandidate], controlDisplayID: UInt32?
  ) -> DisplayCandidate? {
    guard let first = displays.first else { return nil }
    let controlID =
      controlDisplayID.flatMap { id in displays.contains { $0.id == id } ? id : nil } ?? first.id
    let candidates = displays.filter { $0.id != controlID && !$0.isMirrored }
    return candidates.first { !$0.isBuiltin } ?? candidates.first
  }

  /// Wie `pick`, unterscheidet aber zusätzlich Spiegelung von „nichts angeschlossen“.
  ///
  /// Ohne Treffer ist der Status `.mirroring`, wenn irgendein Eintrag gespiegelt ist,
  /// sonst `.none`. Ein eigener, nicht gespiegelter Bildschirm schlägt die Spiegelung.
  public static func status(
    of displays: [DisplayCandidate], controlDisplayID: UInt32?
  ) -> ExternalDisplayStatus {
    if let external = pick(from: displays, controlDisplayID: controlDisplayID) {
      return .external(external)
    }
    return displays.contains { $0.isMirrored } ? .mirroring : .none
  }
}

/// Zustand der externen Anzeige am Mac.
public enum ExternalDisplayStatus: Equatable, Sendable {
  /// Ein eigener Bildschirm steht für die Bühne bereit.
  case external(DisplayCandidate)
  /// Der Bildschirm ist nur gespiegelt, die Bühne hat keinen eigenen.
  case mirroring
  /// Kein weiterer Bildschirm.
  case none
}
