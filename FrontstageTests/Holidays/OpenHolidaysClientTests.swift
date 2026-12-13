import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Merkt sich die Anfragen und liefert eine vorbereitete Antwort (ohne Netz).
private actor HolidayFakeTransport: HTTPTransport {
  enum Reply {
    case body(String, status: Int = 200)
    case failure(URLError.Code)
  }

  private let reply: Reply
  private(set) var requests: [URLRequest] = []

  init(_ reply: Reply) { self.reply = reply }

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    requests.append(request)
    switch reply {
    case .failure(let code):
      throw URLError(code)
    case .body(let text, let status):
      guard let url = request.url,
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
      else { throw URLError(.badURL) }
      return (Data(text.utf8), response)
    }
  }
}

/// Abruf bei der OpenHolidays API (FR-7.1, ADR-0023). Die Antworten sind erfundene, verkürzte Proben im Format der API.
@Suite struct OpenHolidaysClientTests {
  private let window = SchoolYearWindow(startYear: 2026)

  private let sample = """
    [{"id":"00000000-0000-4000-8000-000000000002","startDate":"2026-10-12","endDate":"2026-10-23","type":"School",
      "name":[{"language":"DE","text":"Herbstferien"}],"nationwide":false,
      "subdivisions":[{"code":"DE-SN","shortName":"SN"}]}]
    """

  @Test("Fragt nur Land, Bundesland und Schuljahr ab und liest die Antwort")
  func requestsStateAndWindow() async throws {
    let transport = HolidayFakeTransport(.body(sample))
    let client = OpenHolidaysClient(transport: transport)

    let holidays = try await client.schoolHolidays(state: .saxony, window: window)

    #expect(holidays.map(\.name) == ["Herbstferien"])
    #expect(holidays.first?.from == CalendarDay(year: 2026, month: 10, day: 12))
    let request = try #require(await transport.requests.first)
    let url = try #require(request.url)
    #expect(url.host == "openholidaysapi.org")
    #expect(url.path == "/SchoolHolidays")
    let query = Set(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
    #expect(
      query == [
        URLQueryItem(name: "countryIsoCode", value: "DE"), URLQueryItem(name: "subdivisionCode", value: "DE-SN"),
        URLQueryItem(name: "languageIsoCode", value: "DE"), URLQueryItem(name: "validFrom", value: "2026-08-01"),
        URLQueryItem(name: "validTo", value: "2027-07-31"),
      ])
    #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
  }

  @Test("Status 500 wird zu .server")
  func serverErrorIsReported() async {
    let client = OpenHolidaysClient(transport: HolidayFakeTransport(.body("{}", status: 500)))
    await #expect(throws: HolidayFetchError.server(status: 500)) {
      try await client.schoolHolidays(state: .saxony, window: window)
    }
  }

  @Test("Keine Verbindung wird zu .network")
  func networkErrorIsReported() async {
    let client = OpenHolidaysClient(transport: HolidayFakeTransport(.failure(.notConnectedToInternet)))
    await #expect(throws: HolidayFetchError.network) {
      try await client.schoolHolidays(state: .saxony, window: window)
    }
  }

  @Test("Unlesbare Antwort wird zu .unexpectedResponse (RISK-20)")
  func brokenJSONIsReported() async {
    let client = OpenHolidaysClient(transport: HolidayFakeTransport(.body(#"{"error":"kaputt"}"#)))
    await #expect(throws: HolidayFetchError.unexpectedResponse) {
      try await client.schoolHolidays(state: .saxony, window: window)
    }
  }

  @Test("Schularten werden mit deutschem Namen gelesen")
  func groupsAreRead() async throws {
    let body = """
      [{"code":"DE-MV-ABS","shortName":"ABS","name":[{"language":"DE","text":"Allgemeinbildende Schulen"}],
        "subdivisions":[{"code":"DE-MV","shortName":"MV"}]}]
      """
    let transport = HolidayFakeTransport(.body(body))
    let groups = try await OpenHolidaysClient(transport: transport).groups()
    #expect(groups.map(\.code) == ["DE-MV-ABS"])
    #expect(groups.map(\.name) == ["Allgemeinbildende Schulen"])
    let request = try #require(await transport.requests.first)
    #expect(request.url?.path == "/Groups")
  }
}
