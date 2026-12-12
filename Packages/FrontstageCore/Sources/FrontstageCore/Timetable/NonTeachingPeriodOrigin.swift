/// Herkunft eines unterrichtsfreien Zeitraums (FR-7.1, ADR-0023): von Hand eingetragen oder aus dem Ferienkalender
/// übernommen. Erneutes Übernehmen ersetzt nur übernommene; von Hand eingetragene bleiben immer unberührt.
///
/// Im Datenformat steht der Rohwert als `originRaw` (ADR-0020): fehlend bei `manual`, `"imported"` bei übernommen.
public enum NonTeachingPeriodOrigin: String, Codable, Sendable {
  case manual
  case imported

  /// Fehlender oder unbekannter Rohwert gilt als `manual`: Ein Zeitraum, den keine Übernahme angelegt hat, darf
  /// keine Übernahme entfernen.
  public init(raw: String?) {
    self = raw.flatMap(Self.init(rawValue:)) ?? .manual
  }

  /// Rohwert für das Datenformat: `nil` bei `manual`, damit vorhandene Zeiträume byte-gleich bleiben.
  public var storedRaw: String? { self == .manual ? nil : rawValue }
}
