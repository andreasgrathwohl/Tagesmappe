import Foundation
import FrontstageCore
import Testing
import WebKit

@testable import Frontstage

/// Steuerung des YouTube-Players (FR-26), ohne Netz und ohne Player.
@MainActor @Suite struct YouTubePlaybackModelTests {
  private let bridge = FakeYouTubeBridge()
  private let clip = VideoClip(title: "Aufbau", start: 10, end: 20)

  private func model(
    _ reply: FakeYouTubeTransport.Reply = FakeYouTubeTransport.playable,
    link: String = "https://youtu.be/abcdefghijk", readyTimeout: Duration = .seconds(20)
  ) throws -> YouTubePlaybackModel {
    YouTubePlaybackModel(
      linkID: UUID(), url: try #require(URL(string: link)), lookup: .fake(FakeYouTubeTransport(reply)), bridge: bridge,
      readyTimeout: readyTimeout)
  }

  private func readyModel(link: String = "https://youtu.be/abcdefghijk") async throws -> YouTubePlaybackModel {
    let model = try model(link: link)
    await model.load()
    try #require(model.phase == .ready)
    return model
  }

  // MARK: Laden

  @Test("FR-26: Laden kennt die Länge und startet nichts")
  func loadStartsNothing() async throws {
    let model = try await readyModel()
    #expect(bridge.loaded == ["abcdefghijk"])
    #expect(model.duration == 120 && model.range == VideoRange(start: 0, end: 120))
    #expect(!model.isPlaying && model.pausesWhenCovered)
    model.seek(to: 30)
    #expect(model.currentTime == 30)
    #expect(bridge.sent.isEmpty)
  }

  @Test(
    "FR-26: Was nicht laufen darf, lädt den Player nie",
    arguments: [
      (FakeYouTubeTransport.video(isEmbeddable: false, duration: "PT2M"), VideoPhase.embeddingBlocked),
      (FakeYouTubeTransport.video(duration: "P0D"), .live),
      (.body(#"{"items":[]}"#), .unavailable),
      (.body("{}", status: 403), .unavailable),
      (.failure(.notConnectedToInternet), .unavailable),
    ] as [(FakeYouTubeTransport.Reply, VideoPhase)])
  func refusedBeforeLoading(reply: FakeYouTubeTransport.Reply, phase: VideoPhase) async throws {
    let model = try model(reply)
    await model.load()
    #expect(model.phase == phase)
    #expect(bridge.loaded.isEmpty)
  }

  @Test(
    "FR-26: Fehler des Players, beim Laden und später beim Abspielen",
    arguments: [
      (101, VideoPhase.embeddingBlocked), (150, .embeddingBlocked), (2, .unavailable), (5, .unavailable),
      (100, .unavailable), (153, .unavailable),
    ] as [(Int, VideoPhase)])
  func playerErrors(code: Int, phase: VideoPhase) async throws {
    bridge.answer = .failed(code)
    let model = try model()
    await model.load()
    #expect(model.phase == phase && bridge.isClosed)

    let laterBridge = FakeYouTubeBridge()
    let later = YouTubePlaybackModel(
      linkID: UUID(), url: try #require(URL(string: "https://youtu.be/abcdefghijk")),
      lookup: .fake(FakeYouTubeTransport(FakeYouTubeTransport.playable)), bridge: laterBridge)
    await later.load()
    later.playWhole()
    laterBridge.emit(.failed(code))
    #expect(later.phase == phase && !later.isPlaying && laterBridge.isClosed)
  }

  @Test("FR-26: Meldet sich der Player nicht, endet das Laden nach der Frist")
  func timesOut() async throws {
    bridge.answer = nil
    let model = try model(readyTimeout: .milliseconds(100))
    await model.load()
    #expect(model.phase == .unavailable && bridge.isClosed)
  }

  @Test("FR-26: „Fertig“ oder ein Abbruch während des Ladens")
  func endsWhileLoading() async throws {
    bridge.answer = nil
    let closed = try model()
    let loading = Task { await closed.load() }
    while bridge.loaded.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
    closed.close()
    await loading.value
    #expect(closed.phase == .closed && bridge.isClosed)

    let cancelled = try model()
    let task = Task { await cancelled.load() }
    while bridge.loaded.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
    task.cancel()
    await task.value
    #expect(cancelled.phase == .unavailable)
  }

  // MARK: Ausschnitte und Zeiten

  @Test("FR-26: Ein Ausschnitt hält am Ende an; erneut abgespielt beginnt er vorn")
  func clipStopsAtItsEnd() async throws {
    let model = try await readyModel()
    model.play(clip)
    #expect(bridge.sent == [.seek(10), .play])
    #expect(model.isPlaying && model.activeClipID == clip.id)
    bridge.emit(.state(.playing), .time(10), .time(19.9))
    #expect(model.isPlaying)
    bridge.forgetSent()
    bridge.emit(.time(20.05), .time(20.15))
    #expect(bridge.sent == [.pause])
    #expect(!model.isPlaying && model.currentTime == 20)
    bridge.emit(.state(.paused))
    bridge.forgetSent()
    model.play()
    #expect(bridge.sent == [.seek(10), .play])
  }

  @Test("FR-26: Ein zweiter Ausschnitt startet, auch wenn noch die alte Zeit gemeldet wird")
  func earlierClipAfterLaterOne() async throws {
    let model = try await readyModel()
    model.play(VideoClip(start: 60, end: 90))
    bridge.emit(.state(.playing), .time(60), .time(70))
    bridge.forgetSent()
    model.play(clip)
    bridge.emit(.time(70.1), .time(70.2))
    #expect(bridge.sent == [.seek(10), .play])
    #expect(model.isPlaying && model.currentTime == 10)
    bridge.emit(.time(9.5), .time(11))
    #expect(model.isPlaying && model.currentTime == 11)
  }

  @Test("FR-26: Die Startzeit im Link ist der Anfang für das ganze Video")
  func linkStart() async throws {
    let model = try await readyModel(link: "https://youtu.be/abcdefghijk?t=90")
    model.play()
    #expect(bridge.sent == [.seek(90), .play])
    model.play(clip)
    bridge.forgetSent()
    model.playWhole()
    #expect(bridge.sent == [.seek(90), .play])
    #expect(model.activeClipID == nil && model.currentTime == 90)
  }

  @Test("FR-26: Endet das Video selbst, endet auch ein Ausschnitt bis zum Schluss")
  func endOfVideo() async throws {
    let model = try await readyModel()
    model.playWhole()
    bridge.emit(.state(.playing), .time(0.1), .time(119), .state(.ended))
    #expect(!model.isPlaying && model.currentTime == 120)
    // Ein Sprung nach dem Ende startete das Video; er bleibt deshalb gemerkt.
    bridge.forgetSent()
    model.seek(to: 50)
    #expect(bridge.sent.isEmpty)
    model.play()
    #expect(bridge.sent == [.seek(50), .play])

    model.play(VideoClip(start: 100, end: 120))
    bridge.emit(.state(.playing), .time(100), .time(119), .state(.ended))
    #expect(!model.isPlaying)
    bridge.forgetSent()
    model.play()
    #expect(bridge.sent == [.seek(100), .play])
  }

  // MARK: Anhalten

  @Test("FR-26: Puffern gilt als Abspielen; beim Umzug hält der Player an und behält die Stelle")
  func movingPauses() async throws {
    let model = try await readyModel()
    model.play(clip)
    bridge.emit(.state(.playing), .time(10), .time(12), .state(.paused))
    #expect(!model.isPlaying)
    bridge.emit(.state(.buffering))
    #expect(model.isPlaying)
    bridge.forgetSent()
    model.surfaceWillMove()
    #expect(bridge.sent == [.pause])
    #expect(!model.isPlaying && model.currentTime == 12)
  }

  @Test("FR-26: Läuft der Player trotz „Anhalten“ los, hält ihn die App noch einmal an")
  func pausesAgain() async throws {
    let model = try await readyModel()
    model.playWhole()
    bridge.emit(.state(.unstarted), .state(.buffering))
    #expect(model.isPlaying)
    model.pause()
    bridge.forgetSent()
    bridge.emit(.state(.buffering), .state(.playing))
    #expect(bridge.sent == [.pause] && !model.isPlaying)
    // Bestätigt: Ein Tipp in den Player zählt wieder.
    bridge.emit(.state(.paused), .state(.playing))
    #expect(bridge.sent == [.pause] && model.isPlaying)
  }

  @Test("FR-26: Nach dem Neuladen der Seite steht das Video; „Weiter“ springt an dieselbe Stelle")
  func reloadKeepsPosition() async throws {
    let model = try await readyModel()
    model.toggleMute()
    model.playWhole()
    bridge.emit(.state(.playing), .time(0.1), .time(40))
    bridge.forgetSent()
    bridge.emit(.ready)
    #expect(!model.isPlaying && model.currentTime == 40)
    #expect(bridge.sent == [.mute])
    bridge.forgetSent()
    model.play()
    #expect(bridge.sent == [.seek(40), .play])
  }

  @Test("FR-26: Im Player selbst gestartet, springt er zur Stelle der App")
  func startedInPlayer() async throws {
    let model = try await readyModel(link: "https://youtu.be/abcdefghijk?t=90")
    bridge.emit(.state(.buffering), .state(.playing))
    #expect(bridge.sent == [.seek(90)] && model.isPlaying)
  }

  @Test("FR-26: Beim Umzug gewinnt die neue Fläche; die alte nimmt ihr den Player nicht weg")
  func newestHostKeepsPlayer() async throws {
    let model = try await readyModel()
    model.playWhole()
    let webView = WKWebView()
    let device = YouTubeHostView(webView: webView, model: model)
    let smartboard = YouTubeHostView(webView: webView, model: model)
    device.takeWebView()
    #expect(webView.superview === device && model.isPlaying)
    smartboard.takeWebView()
    #expect(webView.superview === smartboard && !model.isPlaying)
    bridge.forgetSent()
    device.releaseWebView()
    smartboard.takeWebView()
    smartboard.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
    #expect(webView.superview === smartboard && bridge.sent.isEmpty)
    smartboard.releaseWebView()
    #expect(webView.superview == nil && bridge.sent == [.pause])
    // Die Flächen halten das Modell nur schwach; es muss bis hierher leben.
    withExtendedLifetime(model) {}
  }
}
