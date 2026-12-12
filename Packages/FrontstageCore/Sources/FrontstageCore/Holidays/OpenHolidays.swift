import Foundation

/// Die Antwort der OpenHolidays API passt nicht zum erwarteten Format.
public enum OpenHolidaysError: Error, Equatable, Sendable {
  case unexpectedResponse
}

/// Adressen und Antwortformat der OpenHolidays API (ADR-0023). Nur reine Logik; das Netz liegt in der App.
///
/// Geprüft am 2026-12-12 gegen https://openholidaysapi.org/swagger/v1/swagger.json und einen echten Abruf:
/// - `GET /SchoolHolidays` liefert ein JSON-Array von `HolidayResponse` mit `startDate`/`endDate` (`yyyy-MM-dd`, beide
///   eingeschlossen), `name` (Liste `{language, text}`), optional `subdivisions`, `groups`, `tags`, `comment`. Geliefert
///   wird jeder Zeitraum, der `validFrom…validTo` überschneidet.
/// - `GET /Groups` liefert `{code, name, subdivisions}` je Gruppe (in Deutschland: Schularten).
///
/// Daten der Quelle: Open Database License (ODbL); die App nennt die Quelle im Blatt, in der Hilfe und in der
/// Datenschutzerklärung.
public enum OpenHolidays {
  /// Basisadresse der Schnittstelle.
  public static let baseURL = "https://openholidaysapi.org"

  /// Kennung des Bundeslands bei der Quelle, z. B. `DE-SN`.
  public static func subdivisionCode(_ state: GermanState) -> String { "DE-" + state.rawValue }

  /// `GET /SchoolHolidays` für ein Bundesland und ein Schuljahr, Namen auf Deutsch.
  public static func schoolHolidaysURL(state: GermanState, window: SchoolYearWindow) -> URL {
    url(
      path: "/SchoolHolidays",
      query: [
        ("countryIsoCode", "DE"), ("subdivisionCode", subdivisionCode(state)), ("languageIsoCode", "DE"),
        ("validFrom", window.from.storageText), ("validTo", window.to.storageText),
      ])
  }

  /// `GET /Groups` für Deutschland, Namen auf Deutsch.
  public static func groupsURL() -> URL {
    url(path: "/Groups", query: [("countryIsoCode", "DE"), ("languageIsoCode", "DE")])
  }

  /// Liest die Antwort von `/SchoolHolidays`. Ein Eintrag ohne lesbare Tage, mit Ende vor Beginn oder ohne Namen macht
  /// die ganze Antwort unbrauchbar: Lieber nichts übernehmen als einen Teil (RISK-20).
  ///
  /// Swift-Hinweis: `throws(OpenHolidaysError)` ist ein typisierter Fehler; der Aufrufer kennt den Typ ohne Umwandlung.
  public static func parseSchoolHolidays(_ data: Data) throws(OpenHolidaysError) -> [SchoolHoliday] {
    let raw: [RawHoliday]
    do {
      raw = try JSONDecoder().decode([RawHoliday].self, from: data)
    } catch {
      throw .unexpectedResponse
    }
    var result: [SchoolHoliday] = []
    for item in raw {
      guard let fromText = item.startDate, let toText = item.endDate,
        let from = CalendarDay(storageText: fromText), let to = CalendarDay(storageText: toText), from <= to,
        let name = germanText(item.name)
      else { throw .unexpectedResponse }
      result.append(
        SchoolHoliday(
          from: from, to: to, name: name,
          subdivisionCodes: (item.subdivisions ?? []).compactMap(\.code),
          groupCodes: (item.groups ?? []).compactMap(\.code),
          isException: (item.tags ?? []).contains("Exception")))
    }
    return result
  }

  /// Liest die Antwort von `/Groups`.
  public static func parseGroups(_ data: Data) throws(OpenHolidaysError) -> [HolidayGroup] {
    let raw: [RawGroup]
    do {
      raw = try JSONDecoder().decode([RawGroup].self, from: data)
    } catch {
      throw .unexpectedResponse
    }
    var result: [HolidayGroup] = []
    for item in raw {
      guard let code = item.code, !code.isEmpty else { throw .unexpectedResponse }
      result.append(
        HolidayGroup(
          code: code, name: germanText(item.name) ?? code,
          subdivisionCodes: (item.subdivisions ?? []).compactMap(\.code)))
    }
    return result
  }

  // MARK: - Intern

  private static func url(path: String, query: [(String, String)]) -> URL {
    var components = URLComponents(string: baseURL + path)!
    components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
    return components.url!
  }

  /// Deutscher Text (Sprachkennung ohne Rücksicht auf Groß- und Kleinschreibung), sonst der erste nicht leere.
  private static func germanText(_ texts: [RawText]?) -> String? {
    let usable = (texts ?? []).filter { !($0.text ?? "").isEmpty }
    let german = usable.first { $0.language?.uppercased() == "DE" }
    return (german ?? usable.first)?.text
  }

  // Swift-Hinweis: Alle Felder optional, damit fehlende oder zusätzliche Felder nicht den ganzen Abruf scheitern
  // lassen; Pflicht ist, was `parseSchoolHolidays` selbst prüft. Unbekannte Felder ignoriert `JSONDecoder` ohnehin.
  private struct RawText: Decodable {
    let language: String?
    let text: String?
  }

  private struct RawReference: Decodable {
    let code: String?
  }

  private struct RawHoliday: Decodable {
    let startDate: String?
    let endDate: String?
    let name: [RawText]?
    let subdivisions: [RawReference]?
    let groups: [RawReference]?
    let tags: [String]?
  }

  private struct RawGroup: Decodable {
    let code: String?
    let name: [RawText]?
    let subdivisions: [RawReference]?
  }
}
