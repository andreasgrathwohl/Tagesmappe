import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Abfrage des Status bei Google (FR-26), ohne Netz.
@MainActor @Suite struct YouTubeLookupTests {
  private let videoID = "abcdefghijk"

  @Test("FR-26: Dasselbe Video wird nur einmal abgefragt")
  func remembersAnswer() async throws {
    let transport = FakeYouTubeTransport(FakeYouTubeTransport.playable)
    let lookup = YouTubeLookup.fake(transport)
    let first = try await lookup.status(of: videoID)
    let second = try await lookup.status(of: videoID)
    #expect(first?.duration == 120 && first == second)
    #expect(await transport.requestCount == 1)
  }

  @Test("FR-26: Ein Fehler wird nicht gemerkt, auch nicht „gibt es nicht“ oder „live“")
  func retriesAfterFailure() async throws {
    let transport = FakeYouTubeTransport(
      .failure(.notConnectedToInternet), .body("{}", status: 403), .body(#"{"items":[]}"#),
      FakeYouTubeTransport.video(duration: "P0D"), FakeYouTubeTransport.playable)
    let lookup = YouTubeLookup.fake(transport)
    await #expect(throws: URLError.self) { _ = try await lookup.status(of: videoID) }
    await #expect(throws: URLError.self) { _ = try await lookup.status(of: videoID) }
    let missing = try await lookup.status(of: videoID)
    #expect(missing == nil)
    let live = try await lookup.status(of: videoID)
    #expect(live != nil && live?.duration == nil)
    let playable = try await lookup.status(of: videoID)
    #expect(playable?.duration == 120)
    #expect(await transport.requestCount == 5)
  }

  @Test("FR-26: Ohne Schlüssel gibt es keine Einrichtung, auch nicht mit nicht ersetztem Platzhalter")
  func configurationNeedsKey() {
    let bundleID = "com.example.frontstage"
    #expect(YouTubeConfiguration(infoValue: nil, bundleID: bundleID) == nil)
    #expect(YouTubeConfiguration(infoValue: " ", bundleID: bundleID) == nil)
    #expect(YouTubeConfiguration(infoValue: "$(YOUTUBE_API_KEY)", bundleID: bundleID) == nil)
    #expect(YouTubeConfiguration(infoValue: "test-key", bundleID: nil) == nil)
    #expect(YouTubeConfiguration(infoValue: "test-key", bundleID: bundleID)?.apiKey == "test-key")
  }
}
