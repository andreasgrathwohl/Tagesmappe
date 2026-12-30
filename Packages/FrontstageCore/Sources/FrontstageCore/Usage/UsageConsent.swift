import Foundation

/// Antwort auf die Frage nach Nutzungsdaten, je Gerät (ADR-0029). Bleibt auf dem Gerät; mit Fassung und Zeitpunkt lässt
/// sich zeigen, worin eingewilligt wurde (Art. 7 Abs. 1 DSGVO), ohne eine Kennung zu brauchen.
public struct UsageConsent: Codable, Equatable, Sendable {
  /// Fassung von Frage und Zählerliste. Der Wortlaut jeder Fassung steht in `docs/release/nutzungsdaten-texte.md`.
  public static let currentVersion = 1

  public let isGranted: Bool
  public let version: Int
  public let answeredAt: Date

  public init(isGranted: Bool, version: Int = UsageConsent.currentVersion, answeredAt: Date) {
    self.isGranted = isGranted
    self.version = version
    self.answeredAt = answeredAt
  }

  /// Gezählt und gesendet wird nur bei einem Ja zur jetzigen Fassung.
  public var allowsCounting: Bool { isGranted && version == Self.currentVersion }
}

/// Wann die App von sich aus fragt.
public enum UsagePromptRules {
  public static let minimumActiveDays = 5

  /// - Parameters:
  ///   - activeDays: Tage mit verknüpftem Material oder erfasster Arbeitszeit, gelesen aus vorhandenen Daten. Eigens
  ///     gezählt wird vor der Zustimmung nichts.
  ///   - isTeaching: Gerade läuft eine Stunde.
  public static func shouldAsk(consent: UsageConsent?, activeDays: Int, isTeaching: Bool) -> Bool {
    guard !isTeaching, activeDays >= minimumActiveDays else { return false }
    guard let consent else { return true }
    // Ein Nein gilt für immer; nach einem Ja wird nur bei einer neuen Fassung wieder gefragt.
    return consent.isGranted && consent.version < UsageConsent.currentVersion
  }
}
