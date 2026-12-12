/// Ein Ferienzeitraum aus dem Ferienkalender (Glossar), wie ihn die OpenHolidays API liefert (ADR-0023).
public struct SchoolHoliday: Hashable, Sendable {
  /// Erster Ferientag (eingeschlossen).
  public var from: CalendarDay
  /// Letzter Ferientag (eingeschlossen).
  public var to: CalendarDay
  /// Deutscher Name, z. B. „Herbstferien“; fehlt er, der erste gelieferte.
  public var name: String
  /// Länder nach ISO 3166-2 mit Präfix, z. B. `DE-SN`; leer, wenn die Quelle keine nennt.
  public var subdivisionCodes: [String]
  /// Schularten, für die der Zeitraum gilt, z. B. `DE-MV-ABS`; leer = für alle.
  public var groupCodes: [String]
  /// Abweichender Termin nur für einzelne Orte (Tag `Exception` der Quelle), etwa für Inseln.
  public var isException: Bool

  public init(
    from: CalendarDay, to: CalendarDay, name: String, subdivisionCodes: [String] = [], groupCodes: [String] = [],
    isException: Bool = false
  ) {
    self.from = from
    self.to = to
    self.name = name
    self.subdivisionCodes = subdivisionCodes
    self.groupCodes = groupCodes
    self.isException = isException
  }
}

/// Eine Gruppe des Ferienkalenders, in Deutschland eine Schulart (heute nur in Mecklenburg-Vorpommern).
public struct HolidayGroup: Hashable, Sendable {
  /// Kennung, z. B. `DE-MV-ABS`.
  public var code: String
  /// Deutscher Name, z. B. „Allgemeinbildende Schulen“.
  public var name: String
  /// Länder, in denen die Gruppe gilt, z. B. `DE-MV`.
  public var subdivisionCodes: [String]

  public init(code: String, name: String, subdivisionCodes: [String]) {
    self.code = code
    self.name = name
    self.subdivisionCodes = subdivisionCodes
  }
}
