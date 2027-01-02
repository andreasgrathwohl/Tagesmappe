import Foundation
import FrontstageCore

@testable import Frontstage

/// Ersatz für den Player von YouTube: merkt sich die Befehle, lädt nichts.
@MainActor final class FakeYouTubeBridge: YouTubePlayerBridge {
  var onEvent: ((YouTubeEvent) -> Void)?
  /// Meldung gleich nach dem Laden; `nil` = die Seite meldet sich nie.
  var answer: YouTubeEvent? = .ready
  private(set) var loaded: [String] = []
  private(set) var sent: [YouTubeCommand] = []
  private(set) var isClosed = false

  func load(videoID: String) {
    loaded.append(videoID)
    if let answer { onEvent?(answer) }
  }

  func send(_ command: YouTubeCommand) { sent.append(command) }

  func close() {
    isClosed = true
    onEvent = nil
  }

  func emit(_ events: YouTubeEvent...) {
    for event in events { onEvent?(event) }
  }

  func forgetSent() { sent = [] }
}

/// Antwort der Data API ohne Netz; zählt die Anfragen.
actor FakeYouTubeTransport: HTTPTransport {
  enum Reply: Sendable {
    case body(String, status: Int = 200)
    case failure(URLError.Code)
  }

  /// Video von zwei Minuten, das überall laufen darf.
  static let playable = video(duration: "PT2M")

  static func video(isEmbeddable: Bool = true, duration: String) -> Reply {
    .body(
      """
      {"items":[{"status":{"embeddable":\(isEmbeddable),"madeForKids":false},"contentDetails":{"duration":"\(duration)"}}]}
      """)
  }

  private var replies: [Reply]
  private(set) var requestCount = 0

  /// Die Antworten der Reihe nach; die letzte gilt für alle weiteren Anfragen.
  init(_ replies: Reply...) { self.replies = replies }

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    requestCount += 1
    guard let reply = replies.first, let url = request.url else { throw URLError(.badURL) }
    if replies.count > 1 { replies.removeFirst() }
    switch reply {
    case .failure(let code):
      throw URLError(code)
    case .body(let text, let status):
      guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
      else { throw URLError(.badServerResponse) }
      return (Data(text.utf8), response)
    }
  }
}

extension YouTubeLookup {
  static func fake(_ transport: FakeYouTubeTransport) -> YouTubeLookup {
    YouTubeLookup(
      configuration: YouTubeConfiguration(apiKey: "test-key", bundleID: "com.example.frontstage"), transport: transport)
  }
}
