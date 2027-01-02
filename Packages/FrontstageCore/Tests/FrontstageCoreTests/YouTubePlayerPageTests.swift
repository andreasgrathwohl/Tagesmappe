import Foundation
import Testing

@testable import FrontstageCore

@Suite("FR-26: YouTube-Player – Seite, Befehle und Meldungen")
struct YouTubePlayerPageTests {
  private func page() throws -> String {
    let origin = try #require(YouTubePlayerPage.origin(bundleID: "com.Example.App"))
    return try #require(YouTubePlayerPage.html(videoID: "abc-_fghijk", origin: origin))
  }

  @Test("Der Ursprung ist die Kennung der App, klein und ohne Schrägstrich")
  func origin() {
    #expect(YouTubePlayerPage.origin(bundleID: "com.Example.App")?.absoluteString == "https://com.example.app")
    #expect(YouTubePlayerPage.origin(bundleID: "") == nil)
    #expect(YouTubePlayerPage.origin(bundleID: "a'b") == nil)
  }

  @Test(
    "Die Seite trägt alles, was der Player braucht",
    arguments: [
      "https://www.youtube.com/iframe_api",
      "host: 'https://www.youtube-nocookie.com'",
      "videoId: 'abc-_fghijk'",
      "controls: 0", "disablekb: 1", "fs: 0", "playsinline: 1", "rel: 0", "iv_load_policy: 3", "hl: 'de'",
      "origin: 'https://com.example.app'",
      #"<meta name="referrer" content="strict-origin-when-cross-origin">"#,
      "window.frontstage =",
      "window.webkit.messageHandlers.frontstage.postMessage(JSON.stringify(",
    ])
  func pageContains(part: String) throws {
    #expect(try page().contains(part))
  }

  @Test("Nichts startet von selbst")
  func noAutoplayParameter() throws {
    #expect(try !page().contains("autoplay:"))
  }

  @Test(
    "Nur eine Kennung mit elf erlaubten Zeichen kommt in die Seite",
    arguments: ["abc\"><script", "abcdefghij", "abcdefghijkl", "abcdefghij'", "abcdefghijä"])
  func badVideoID(videoID: String) throws {
    let origin = try #require(URL(string: "https://com.example.app"))
    #expect(YouTubePlayerPage.html(videoID: videoID, origin: origin) == nil)
  }

  @Test("Ein fremd gebauter Ursprung wird auf Schema und Rechner gekürzt oder abgelehnt")
  func originInPage() throws {
    let slash = try #require(URL(string: "https://com.example.app/"))
    let html = try #require(YouTubePlayerPage.html(videoID: "abcdefghijk", origin: slash))
    #expect(html.contains("origin: 'https://com.example.app'"))
    let quote = try #require(URL(string: "https://a'b.example"))
    #expect(YouTubePlayerPage.html(videoID: "abcdefghijk", origin: quote) == nil)
  }

  @Test("Unter 200 × 200 Punkt gibt es keinen Player")
  func size() {
    #expect(YouTubePlayerPage.isLargeEnough(width: 200, height: 200))
    #expect(!YouTubePlayerPage.isLargeEnough(width: 199, height: 400))
    #expect(!YouTubePlayerPage.isLargeEnough(width: 400, height: 199))
  }

  @Test(
    "Befehle als JavaScript",
    arguments: [
      (YouTubeCommand.play, "frontstage.play()"),
      (.pause, "frontstage.pause()"),
      (.seek(90), "frontstage.seek(90.0)"),
      (.seek(.nan), "frontstage.seek(0.0)"),
      (.mute, "frontstage.mute()"),
      (.unmute, "frontstage.unmute()"),
    ])
  func scripts(command: YouTubeCommand, script: String) {
    #expect(command.script == script)
  }

  @Test("Jeder Befehl hat in der Seite eine Funktion, die vor dem Player nichts tut")
  func commandsInPage() throws {
    let html = try page()
    for name in ["play", "pause", "seek", "mute", "unmute"] {
      let line = try #require(html.split(separator: "\n").first { $0.contains("\(name): function") })
      #expect(line.contains("{ if (ready) { player."))
    }
  }

  @Test(
    "Meldungen der Seite",
    arguments: [
      (#"{"event":"ready"}"#, YouTubeEvent.ready),
      (#"{"event":"state","value":-1}"#, .state(.unstarted)),
      (#"{"event":"state","value":1}"#, .state(.playing)),
      (#"{"event":"state","value":5}"#, .state(.cued)),
      (#"{"event":"time","value":12.5}"#, .time(12.5)),
      (#"{"event":"error","value":150}"#, .failed(150)),
    ])
  func events(json: String, expected: YouTubeEvent) {
    #expect(YouTubeEvent(json: json) == expected)
  }

  @Test(
    "Unbekanntes wird verworfen",
    arguments: [
      #"{"event":"other"}"#, #"{"event":"state","value":99}"#, #"{"event":"state","value":1.5}"#,
      #"{"event":"state"}"#, #"{"event":"time"}"#, #"{"event":"time","value":"12"}"#, #"{"value":1}"#, "kein JSON", "",
    ])
  func unknownEvents(json: String) {
    #expect(YouTubeEvent(json: json) == nil)
  }
}
