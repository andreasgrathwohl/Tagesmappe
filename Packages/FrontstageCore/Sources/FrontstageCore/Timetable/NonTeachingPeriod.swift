/// Unterrichtsfreie Zeit (Ferien, Studientage), beide Enden eingeschlossen.
///
/// `origin` gehört zum Wert: Ein übernommener und ein von Hand eingetragener Zeitraum mit gleichen Tagen und gleichem
/// Titel sind zwei Einträge. Das Zusammenführen gleicher Werte (`SyncMerger`) legt sie deshalb nicht zusammen, und ein
/// von Hand eingetragener wird nie zu einem übernommenen, den das nächste Übernehmen entfernen dürfte.
public struct NonTeachingPeriod: Hashable, Codable, Sendable {
  public var from: CalendarDay
  public var to: CalendarDay
  public var title: String
  /// Von Hand oder aus dem Ferienkalender (FR-7.1). Ändert die Lehrkraft einen übernommenen Zeitraum von Hand, wird
  /// er `manual` (Vorgabe Andreas, 2026-12-12); heute gibt es für Zeiträume nur Anlegen und Entfernen.
  public var origin: NonTeachingPeriodOrigin

  public init(from: CalendarDay, to: CalendarDay, title: String, origin: NonTeachingPeriodOrigin = .manual) {
    self.from = from
    self.to = to
    self.title = title
    self.origin = origin
  }

  /// Wahr, wenn `day` zwischen `from` und `to` liegt (einschließlich).
  public func contains(_ day: CalendarDay) -> Bool {
    from <= day && day <= to
  }

  // Swift-Hinweis: Der vom Compiler erzeugte `Decodable`-Teil verlangt jeden Schlüssel, auch wenn die Eigenschaft
  // einen Vorgabewert hätte. Deshalb hier von Hand: fehlt `origin`, gilt `manual`.
  private enum CodingKeys: String, CodingKey { case from, to, title, origin }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    from = try container.decode(CalendarDay.self, forKey: .from)
    to = try container.decode(CalendarDay.self, forKey: .to)
    title = try container.decode(String.self, forKey: .title)
    origin = NonTeachingPeriodOrigin(raw: try container.decodeIfPresent(String.self, forKey: .origin))
  }
}
