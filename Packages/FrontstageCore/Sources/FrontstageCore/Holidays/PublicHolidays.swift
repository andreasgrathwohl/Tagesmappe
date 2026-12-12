import Foundation

/// Eines der 16 Bundesländer; Rohwert ist die Kennung nach ISO 3166-2:DE ohne Präfix `DE-`.
/// Die Reihenfolge ist die der amtlichen Länderliste (Rechtsstand siehe `PublicHolidays`).
public enum GermanState: String, CaseIterable, Codable, Sendable {
  case badenWurttemberg = "BW"
  case bavaria = "BY"
  case berlin = "BE"
  case brandenburg = "BB"
  case bremen = "HB"
  case hamburg = "HH"
  case hesse = "HE"
  case mecklenburgWesternPomerania = "MV"
  case lowerSaxony = "NI"
  case northRhineWestphalia = "NW"
  case rhinelandPalatinate = "RP"
  case saarland = "SL"
  case saxony = "SN"
  case saxonyAnhalt = "ST"
  case schleswigHolstein = "SH"
  case thuringia = "TH"
}

/// Schlüssel eines gesetzlichen Feiertags. Die Rohwerte sind stabil und dienen der App später als
/// Schlüssel in `Localizable.xcstrings` (z. B. `holiday.goodFriday`); deutsche Namen stehen nicht im Kern.
public enum PublicHolidayKey: String, CaseIterable, Codable, Sendable {
  case newYear
  case epiphany
  case womensDay
  case goodFriday
  case easterSunday
  case easterMonday
  case labourDay
  /// Einmaliger 8. Mai in Berlin (2020, 2025).
  case liberationDay
  case ascensionDay
  case pentecostSunday
  case pentecostMonday
  case corpusChristi
  case assumptionDay
  case worldChildrensDay
  case germanUnityDay
  case reformationDay
  case allSaintsDay
  case repentanceDay
  case christmasDay
  case boxingDay
}

/// Ein gesetzlicher Feiertag an einem Tag.
public struct PublicHoliday: Hashable, Sendable {
  public let day: CalendarDay
  public let key: PublicHolidayKey
}

/// Gesetzliche Feiertage, die im ganzen Bundesland gelten, berechnet je Jahr und Bundesland.
///
/// Rechtsstand: Dezember 2026. Grundlage sind die Feiertagsgesetze der Länder, zusammengeführt auf
/// https://de.wikipedia.org/wiki/Gesetzliche_Feiertage_in_Deutschland (Nachweis je Land mit Paragraph dort),
/// Einigungsvertrag Art. 2 (Tag der Deutschen Einheit). Weitere Belege:
/// - Reformationstag in Bremen, Hamburg, Niedersachsen, Schleswig-Holstein seit 2018 (Beschlüsse der
///   Länderparlamente 2018, https://www.evangelisch.de/inhalte/152950/24-10-2018/reformationstag-ist-tag-der-vielfalt);
///   Brandenburg, Mecklenburg-Vorpommern, Sachsen, Sachsen-Anhalt, Thüringen seit 1990. Einmalig 2017 in allen
///   Ländern (500 Jahre Reformation).
/// - Frauentag: Berlin seit 2019 (Gesetz über die Sonn- und Feiertage), Mecklenburg-Vorpommern seit 2023
///   (Landtagsbeschluss vom 28.6.2022, https://www.evangelisch.de/inhalte/202841/29-06-2022/frauentag-wird-gesetzlicher-feiertag).
/// - Weltkindertag in Thüringen seit 2019 (Thüringer Feier- und Gedenktagsgesetz). Das Einführungsjahr nennen
///   die Quellen einheitlich 2019, eine Primärquelle (Gesetzblatt) ist nicht geprüft.
/// - Einmalig: 8. Mai 2020 und 8. Mai 2025 in Berlin
///   (https://www.berlin.de/aktuelles/9188766-958090-einmaliger-feiertag-am-8-mai-2025.html).
/// - Buß- und Bettag: Sächsisches Sonn- und Feiertagsgesetz, Mittwoch vor dem 23. November.
/// - Fronleichnam: BW, BY, HE, NW, RP, SL; Allerheiligen: BW, BY, NW, RP, SL; Mariä Himmelfahrt: SL;
///   Heilige Drei Könige: BW, BY, ST; Oster- und Pfingstsonntag: nur BB.
///
/// **Bewusst nicht geliefert** (gelten nur in einzelnen Gemeinden, eine Zuordnung braucht den Schulort, nicht
/// das Bundesland): Augsburger Friedensfest (nur Stadt Augsburg), Mariä Himmelfahrt in Bayern (nur in Gemeinden
/// mit überwiegend katholischer Bevölkerung, Art. 1 Abs. 2 des bayerischen Feiertagsgesetzes), Fronleichnam in
/// Teilen Sachsens (Landkreis Bautzen, Fronleichnamsverordnung) und Thüringens (Eichsfeld, Unstrut-Hainich-Kreis,
/// Wartburgkreis). Solche Tage trägt die Lehrkraft als unterrichtsfreien Tag von Hand ein (FR-7).
///
/// Gerechnet wird ab dem Jahr 1990; davor ist das Ergebnis nicht belegt.
public enum PublicHolidays {
  /// Ostersonntag nach der anonymen gregorianischen Formel (Gauß/Meeus-Jones-Butcher), gültig für 1583...4099.
  public static func easterSunday(year: Int) -> CalendarDay {
    let a = year % 19
    let b = year / 100
    let c = year % 100
    let d = b / 4
    let e = b % 4
    let f = (b + 8) / 25
    let g = (b - f + 1) / 3
    let h = (19 * a + b - d - g + 15) % 30
    let i = c / 4
    let k = c % 4
    let l = (32 + 2 * e + 2 * i - h - k) % 7
    let m = (a + 11 * h + 22 * l) / 451
    let month = (h + l - 7 * m + 114) / 31
    let day = (h + l - 7 * m + 114) % 31 + 1
    return CalendarDay(year: year, month: month, day: day)
  }

  /// Gesetzliche Feiertage des Bundeslandes im Jahr, aufsteigend nach Datum. Tage vor der Einführung eines
  /// Feiertags fehlen. Feiertage, die auf ein Wochenende fallen, sind enthalten.
  public static func holidays(year: Int, state: GermanState) -> [PublicHoliday] {
    let easter = easterSunday(year: year)
    func fixed(_ month: Int, _ day: Int, _ key: PublicHolidayKey) -> PublicHoliday {
      PublicHoliday(day: CalendarDay(year: year, month: month, day: day), key: key)
    }
    func easterOffset(_ days: Int, _ key: PublicHolidayKey) -> PublicHoliday {
      PublicHoliday(day: easter.adding(days: days), key: key)
    }

    var result: [PublicHoliday] = [
      fixed(1, 1, .newYear),
      easterOffset(-2, .goodFriday),
      easterOffset(1, .easterMonday),
      fixed(5, 1, .labourDay),
      easterOffset(39, .ascensionDay),
      easterOffset(50, .pentecostMonday),
      fixed(10, 3, .germanUnityDay),
      fixed(12, 25, .christmasDay),
      fixed(12, 26, .boxingDay),
    ]

    if [.badenWurttemberg, .bavaria, .saxonyAnhalt].contains(state) { result.append(fixed(1, 6, .epiphany)) }
    if state == .brandenburg {
      result.append(easterOffset(0, .easterSunday))
      result.append(easterOffset(49, .pentecostSunday))
    }
    if [.badenWurttemberg, .bavaria, .hesse, .northRhineWestphalia, .rhinelandPalatinate, .saarland].contains(state) {
      result.append(easterOffset(60, .corpusChristi))
    }
    if state == .saarland { result.append(fixed(8, 15, .assumptionDay)) }
    if [.badenWurttemberg, .bavaria, .northRhineWestphalia, .rhinelandPalatinate, .saarland].contains(state) {
      result.append(fixed(11, 1, .allSaintsDay))
    }
    if state == .saxony { result.append(PublicHoliday(day: repentanceDay(year: year), key: .repentanceDay)) }
    if state == .berlin && year >= 2019 { result.append(fixed(3, 8, .womensDay)) }
    if state == .mecklenburgWesternPomerania && year >= 2023 { result.append(fixed(3, 8, .womensDay)) }
    if state == .thuringia && year >= 2019 { result.append(fixed(9, 20, .worldChildrensDay)) }
    if state == .berlin && (year == 2020 || year == 2025) { result.append(fixed(5, 8, .liberationDay)) }

    // Reformationstag: seit 1990 in den fünf östlichen Ländern, seit 2018 auch im Norden, 2017 einmalig überall.
    let eastern: Set<GermanState> = [
      .brandenburg, .mecklenburgWesternPomerania, .saxony, .saxonyAnhalt, .thuringia,
    ]
    let northern: Set<GermanState> = [.bremen, .hamburg, .lowerSaxony, .schleswigHolstein]
    if eastern.contains(state) || (northern.contains(state) && year >= 2018) || year == 2017 {
      result.append(fixed(10, 31, .reformationDay))
    }

    return result.sorted { $0.day < $1.day }
  }

  /// Mittwoch vor dem 23. November (liegt zwischen dem 16. und dem 22. November).
  static func repentanceDay(year: Int) -> CalendarDay {
    let november22 = CalendarDay(year: year, month: 11, day: 22)
    let back = floorMod(november22.weekday.rawValue - Weekday.wednesday.rawValue, 7)
    return november22.adding(days: -back)
  }
}
