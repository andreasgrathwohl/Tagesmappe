import Foundation
import FrontstageCore

/// Schlüssel für die Data API aus der Info.plist und die Kennung der App (FR-26). Ohne Schlüssel (CI, eigener Bau)
/// öffnen YouTube-Links im Browser.
struct YouTubeConfiguration: Equatable, Sendable {
  let apiKey: String
  let bundleID: String

  static var current: YouTubeConfiguration? {
    YouTubeConfiguration(
      infoValue: Bundle.main.object(forInfoDictionaryKey: "FrontstageYouTubeKey") as? String,
      bundleID: Bundle.main.bundleIdentifier)
  }
}

/// Swift-Hinweis: Ein `init` in einer Erweiterung lässt dem `struct` auch das automatische `init(apiKey:bundleID:)`.
extension YouTubeConfiguration {
  /// `nil`, wenn der Schlüssel fehlt, leer ist oder Xcode `$(…)` nicht ersetzt hat.
  init?(infoValue: String?, bundleID: String?) {
    guard let key = infoValue?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty, !key.contains("$("),
      let bundleID, !bundleID.isEmpty
    else { return nil }
    self.init(apiKey: key, bundleID: bundleID)
  }
}

/// Fragt Google vor dem Abspielen nach einem Video (FR-26) und merkt sich die Antwort, bis die App endet. Nichts davon
/// kommt auf die Platte; so gibt es keine Löschfrist.
@MainActor final class YouTubeLookup {
  private let configuration: YouTubeConfiguration
  private let transport: any HTTPTransport
  private var known: [String: YouTubeVideoStatus] = [:]

  /// Swift-Hinweis: Eine `URLSession` mit `.ephemeral` hält Zwischenspeicher und Cookies nur im Arbeitsspeicher;
  /// `URLSession.shared` legte die Antwort auch auf die Platte.
  init(
    configuration: YouTubeConfiguration,
    transport: any HTTPTransport = URLSessionTransport(session: URLSession(configuration: .ephemeral))
  ) {
    self.configuration = configuration
    self.transport = transport
  }

  /// `nil`, wenn es das Video nicht gibt oder es privat ist. Wirft ohne Netz und bei jeder Antwort außer 200.
  func status(of videoID: String) async throws -> YouTubeVideoStatus? {
    if let status = known[videoID] { return status }
    let request = YouTubeVideoStatus.request(
      videoID: videoID, apiKey: configuration.apiKey, bundleID: configuration.bundleID)
    let (data, response) = try await transport.send(request)
    // Bewusst ohne Inhalt der Antwort: Sie kann die Anfrage wiederholen.
    guard response.statusCode == 200 else { throw URLError(.badServerResponse) }
    let status = try YouTubeVideoStatus.read(data)
    // Nur Fertiges merken: Ein privates Video kann freigegeben werden, und eine Live-Sendung bekommt nach dem Ende eine Länge.
    if let status, status.duration != nil { known[videoID] = status }
    return status
  }
}
