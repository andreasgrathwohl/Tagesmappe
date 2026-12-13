import Foundation
import Testing
@testable import FrontstageCore

// Antwortformat der OpenHolidays API, geprüft am 2026-12-12 gegen
// https://openholidaysapi.org/swagger/v1/swagger.json (Schema `HolidayResponse`, `GroupResponse`) und einen echten
// Abruf. Die Proben unten sind erfunden und verkürzt: andere Kennungen und Tage, nur die Felder, die vorkommen.

@Suite("OpenHolidays")
struct OpenHolidaysTests {
  private func d(_ y: Int, _ m: Int, _ day: Int) -> CalendarDay { CalendarDay(year: y, month: m, day: day) }

  /// Drei Einträge im Format von `GET /SchoolHolidays`: einer über den 1. August, einer eintägig, Namen in zwei Sprachen.
  static let sample = """
    [
      {
        "id": "00000000-0000-4000-8000-000000000001",
        "startDate": "2026-07-06",
        "endDate": "2026-08-14",
        "type": "School",
        "name": [{ "language": "EN", "text": "Summer holidays" }, { "language": "DE", "text": "Sommerferien" }],
        "regionalScope": "Regional",
        "temporalScope": "FullDay",
        "nationwide": false,
        "subdivisions": [{ "code": "DE-SN", "shortName": "SN" }]
      },
      {
        "id": "00000000-0000-4000-8000-000000000002",
        "startDate": "2026-10-12",
        "endDate": "2026-10-23",
        "type": "School",
        "name": [{ "language": "DE", "text": "Herbstferien" }],
        "regionalScope": "Regional",
        "temporalScope": "FullDay",
        "nationwide": false,
        "subdivisions": [{ "code": "DE-SN", "shortName": "SN" }]
      },
      {
        "id": "00000000-0000-4000-8000-000000000003",
        "startDate": "2027-05-07",
        "endDate": "2027-05-07",
        "type": "School",
        "name": [{ "language": "DE", "text": "Unterrichtsfreier Tag" }],
        "regionalScope": "Regional",
        "temporalScope": "FullDay",
        "nationwide": false,
        "subdivisions": [{ "code": "DE-SN", "shortName": "SN" }]
      }
    ]
    """

  /// Gruppen (Schularten) und eine Ausnahme für einzelne Orte, wie sie in der Antwort vorkommen.
  static let groupsAndException = """
    [
      {
        "id": "00000000-0000-4000-8000-000000000011",
        "startDate": "2026-10-19",
        "endDate": "2026-10-24",
        "type": "School",
        "name": [{ "language": "DE", "text": "Herbstferien" }],
        "nationwide": false,
        "subdivisions": [{ "code": "DE-MV", "shortName": "MV" }],
        "groups": [{ "code": "DE-MV-ABS", "shortName": "MV-ABS" }, { "code": "DE-MV-BBS", "shortName": "MV-BBS" }]
      },
      {
        "id": "00000000-0000-4000-8000-000000000012",
        "startDate": "2026-10-05",
        "endDate": "2026-10-17",
        "type": "School",
        "name": [{ "language": "DE", "text": "Herbstferien" }],
        "nationwide": false,
        "subdivisions": [{ "code": "DE-SH", "shortName": "SH" }],
        "comment": [{ "language": "DE", "text": "Nur auf einigen Inseln" }],
        "tags": ["Exception"]
      }
    ]
    """

  @Test("Adresse der Abfrage je Bundesland und Schuljahr")
  func schoolHolidaysURL() {
    let url = OpenHolidays.schoolHolidaysURL(state: .saxony, window: SchoolYearWindow(startYear: 2026))
    #expect(
      url.absoluteString
        == "https://openholidaysapi.org/SchoolHolidays?countryIsoCode=DE&subdivisionCode=DE-SN&languageIsoCode=DE"
        + "&validFrom=2026-08-01&validTo=2027-07-31")
    #expect(OpenHolidays.groupsURL().absoluteString == "https://openholidaysapi.org/Groups?countryIsoCode=DE&languageIsoCode=DE")
    #expect(OpenHolidays.subdivisionCode(.mecklenburgWesternPomerania) == "DE-MV")
  }

  @Test("Antwortformat: Tage, deutscher Name, Land; unbekannte Felder stören nicht")
  func parsesResponseFormat() throws {
    let holidays = try OpenHolidays.parseSchoolHolidays(Data(Self.sample.utf8))
    #expect(holidays.count == 3)
    #expect(holidays[0].from == d(2026, 7, 6))
    #expect(holidays[0].to == d(2026, 8, 14))
    #expect(holidays[0].name == "Sommerferien")
    #expect(holidays[0].subdivisionCodes == ["DE-SN"])
    #expect(holidays[0].groupCodes.isEmpty)
    #expect(!holidays[0].isException)
    #expect(holidays[2].from == holidays[2].to)
    #expect(holidays[2].name == "Unterrichtsfreier Tag")
  }

  @Test("Gruppen, Ausnahme-Tag und Kommentar")
  func parsesGroupsTagsAndComments() throws {
    let holidays = try OpenHolidays.parseSchoolHolidays(Data(Self.groupsAndException.utf8))
    #expect(holidays[0].groupCodes == ["DE-MV-ABS", "DE-MV-BBS"])
    #expect(!holidays[0].isException)
    #expect(holidays[1].isException)
    #expect(holidays[1].subdivisionCodes == ["DE-SH"])
  }

  @Test("Name ohne deutsche Fassung: die erste")
  func nameFallsBackToFirst() throws {
    let json = """
      [{"id":"x","startDate":"2026-10-12","endDate":"2026-10-23","type":"School","nationwide":false,
        "name":[{"language":"EN","text":"Autumn holidays"}]}]
      """
    let holidays = try OpenHolidays.parseSchoolHolidays(Data(json.utf8))
    #expect(holidays.first?.name == "Autumn holidays")
    #expect(holidays.first?.subdivisionCodes == [])
  }

  @Test("Leere Antwort ist eine leere Liste")
  func emptyArray() throws {
    #expect(try OpenHolidays.parseSchoolHolidays(Data("[]".utf8)).isEmpty)
  }

  @Test(
    "Unerwartete Antwort wird abgelehnt",
    arguments: [
      #"{"title":"Bad Request","status":400}"#,
      #"[{"endDate":"2026-10-23","name":[{"language":"DE","text":"Herbstferien"}]}]"#,
      #"[{"startDate":"2026-13-01","endDate":"2026-10-23","name":[{"language":"DE","text":"Herbstferien"}]}]"#,
      #"[{"startDate":"2026-10-23","endDate":"2026-10-12","name":[{"language":"DE","text":"Herbstferien"}]}]"#,
      #"[{"startDate":"2026-10-12","endDate":"2026-10-23","name":[]}]"#,
      "kein JSON",
    ])
  func rejectsUnexpectedResponse(json: String) {
    #expect(throws: OpenHolidaysError.unexpectedResponse) {
      try OpenHolidays.parseSchoolHolidays(Data(json.utf8))
    }
  }

  @Test("Gruppen aus GET /Groups: Kennung, deutscher Name, Länder")
  func parsesGroups() throws {
    let json = """
      [
        {"code":"DE-MV-ABS","shortName":"MV-ABS","category":[{"language":"DE","text":"Schulart"}],
         "name":[{"language":"DE","text":"Allgemeinbildende Schulen"}],"subdivisions":[{"code":"DE-MV","shortName":"MV"}]},
        {"code":"DE-MV-BBS","shortName":"MV-BBS",
         "name":[{"language":"EN","text":"Vocational schools"},{"language":"DE","text":"Berufliche Schulen"}],
         "subdivisions":[{"code":"DE-MV","shortName":"MV"}]}
      ]
      """
    let groups = try OpenHolidays.parseGroups(Data(json.utf8))
    #expect(groups.map(\.code) == ["DE-MV-ABS", "DE-MV-BBS"])
    #expect(groups.map(\.name) == ["Allgemeinbildende Schulen", "Berufliche Schulen"])
    #expect(groups[0].subdivisionCodes == ["DE-MV"])
    #expect(throws: OpenHolidaysError.unexpectedResponse) { try OpenHolidays.parseGroups(Data("{}".utf8)) }
  }
}
