import Foundation
import FrontstageCore

/// Fehler beim Abruf des Ferienkalenders (FR-7.1).
enum HolidayFetchError: Error, Equatable {
  /// Keine Verbindung oder Zeitüberschreitung.
  case network
  /// Der Dienst hat mit einem anderen Status als 200 geantwortet.
  case server(status: Int)
  /// Die Antwort hat eine unerwartete Form (RISK-20).
  case unexpectedResponse
}

/// Quelle der Schulferien; in Tests ersetzt, damit sie ohne Netz laufen.
protocol SchoolHolidaySource: Sendable {
  /// Ferien eines Bundeslands, die das Schuljahr überschneiden, ungefiltert (Filter: `HolidayImport`).
  func schoolHolidays(state: GermanState, window: SchoolYearWindow) async throws(HolidayFetchError) -> [SchoolHoliday]
  /// Schularten mit deutschen Namen (für Länder, deren Ferien Gruppen tragen).
  func groups() async throws(HolidayFetchError) -> [HolidayGroup]
}

/// Abruf bei der OpenHolidays API (ADR-0023). Einziger Host: `openholidaysapi.org`. Es gehen nur Land, Bundesland und
/// Zeitraum hinaus; keine Kennung des Geräts, keine Nutzerdaten (NFR-2).
struct OpenHolidaysClient: SchoolHolidaySource {
  private let transport: any HTTPTransport

  init(transport: any HTTPTransport = URLSessionTransport()) {
    self.transport = transport
  }

  func schoolHolidays(state: GermanState, window: SchoolYearWindow) async throws(HolidayFetchError)
    -> [SchoolHoliday]
  {
    let data = try await fetch(OpenHolidays.schoolHolidaysURL(state: state, window: window))
    do {
      return try OpenHolidays.parseSchoolHolidays(data)
    } catch {
      throw .unexpectedResponse
    }
  }

  func groups() async throws(HolidayFetchError) -> [HolidayGroup] {
    let data = try await fetch(OpenHolidays.groupsURL())
    do {
      return try OpenHolidays.parseGroups(data)
    } catch {
      throw .unexpectedResponse
    }
  }

  /// Swift-Hinweis: `HTTPTransport.send` wirft untypisiert; das `do/catch` übersetzt in den typisierten Fehler.
  private func fetch(_ url: URL) async throws(HolidayFetchError) -> Data {
    var request = URLRequest(url: url, timeoutInterval: 20)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let result: (Data, HTTPURLResponse)
    do {
      result = try await transport.send(request)
    } catch {
      throw .network
    }
    guard result.1.statusCode == 200 else { throw .server(status: result.1.statusCode) }
    return result.0
  }
}
