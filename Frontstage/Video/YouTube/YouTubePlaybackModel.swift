import Foundation
import FrontstageCore
import Observation

/// Verbindung zum eingebetteten Player; Tests setzen einen Ersatz ohne Netz ein.
@MainActor protocol YouTubePlayerBridge: AnyObject {
  var onEvent: ((YouTubeEvent) -> Void)? { get set }
  func load(videoID: String)
  func send(_ command: YouTubeCommand)
  /// Beendet Bild und Ton sofort; ein zweiter Aufruf tut nichts.
  func close()
}

/// Spielt ein YouTube-Video ganz oder in einem Ausschnitt (FR-26). Ein Player je geöffnetem Video, der zwischen Gerät und
/// Smartboard umzieht.
///
/// `seekTo` kann ein Video starten, das noch nicht läuft. Deshalb geht ein Sprung nur dann an den Player, wenn er schon
/// gestartet ist; sonst merkt sich das Modell die Stelle, und `play()` springt zuerst dorthin.
@MainActor @Observable final class YouTubePlaybackModel: VideoPlayback {
  let linkID: UUID
  private(set) var phase: VideoPhase = .loading
  private(set) var duration: Double = 0
  /// Gilt ab dem Tipp, auch beim Puffern und während Werbung: „Anhalten“ muss dann erreichbar sein.
  private(set) var isPlaying = false
  private(set) var isMuted = false
  private(set) var activeClipID: UUID?
  /// YouTube nennt kein Format; der Player setzt selbst schwarze Ränder.
  let aspectRatio: Double = 16.0 / 9.0
  let pausesWhenCovered = true

  private var timeline = YouTubeTimeline(duration: 0)
  var range: VideoRange { timeline.range }
  var currentTime: Double { timeline.currentTime }

  @ObservationIgnored private let url: URL
  @ObservationIgnored private let lookup: YouTubeLookup
  @ObservationIgnored private let bridge: any YouTubePlayerBridge
  @ObservationIgnored private let readyTimeout: Duration
  /// Startzeit aus dem Link (`t=90`): Anfang für „Ganzes Video“.
  @ObservationIgnored private let linkStart: Double
  @ObservationIgnored private var isLoadStarted = false
  /// Der Player steht nicht bei `currentTime`: noch nie gestartet, zu Ende gelaufen oder neu geladen.
  @ObservationIgnored private var needsSeek = true
  /// Die App hat angehalten, der Player hat es noch nicht bestätigt.
  @ObservationIgnored private var awaitsPause = false

  init(
    linkID: UUID, url: URL, lookup: YouTubeLookup, bridge: any YouTubePlayerBridge,
    readyTimeout: Duration = .seconds(20)
  ) {
    self.linkID = linkID
    self.url = url
    self.lookup = lookup
    self.bridge = bridge
    self.readyTimeout = readyTimeout
    linkStart = WebAddress.youTubeStart(url) ?? 0
  }

  /// Swift-Hinweis: `isolated deinit` läuft am Hauptakteur; ein gewöhnliches `deinit` dürfte den Player nicht anfassen.
  isolated deinit { bridge.close() }

  /// Der echte Player für die Anzeige; `nil` bei einem Ersatz in Tests.
  var webPlayer: YouTubeWebPlayer? { bridge as? YouTubeWebPlayer }

  // MARK: Laden

  /// Fragt zuerst den Status ab. Erst wenn das Video laufen darf, lädt der Player.
  func load() async {
    guard phase == .loading, !isLoadStarted else { return }
    isLoadStarted = true
    guard let videoID = WebAddress.youTubeVideoID(url) else { return fail(.unavailable) }
    let status: YouTubeVideoStatus?
    do {
      status = try await lookup.status(of: videoID)
    } catch {
      if phase == .loading { fail(.unavailable) }
      return
    }
    // „Fertig“ während der Abfrage.
    guard phase == .loading else { return }
    guard let status, !Task.isCancelled else { return fail(.unavailable) }
    guard status.isEmbeddable else { return fail(.embeddingBlocked) }
    guard let length = status.duration else { return fail(.live) }
    duration = length
    timeline = YouTubeTimeline(duration: length)
    timeline.jump(to: beginning)
    bridge.onEvent = { [weak self] event in self?.handle(event) }
    bridge.load(videoID: videoID)
    await waitWhileLoading()
    // Keine Meldung in der Frist (Schulnetz sperrt YouTube) oder Aufgabe abgebrochen.
    if phase == .loading { fail(.unavailable) }
  }

  private func waitWhileLoading() async {
    let clock = ContinuousClock()
    let end = clock.now + readyTimeout
    while phase == .loading, clock.now < end {
      try? await Task.sleep(for: .milliseconds(20))
      if Task.isCancelled { return }
    }
  }

  func close() {
    guard phase != .closed else { return }
    phase = .closed
    isPlaying = false
    bridge.close()
  }

  private func fail(_ failure: VideoPhase) {
    phase = failure
    isPlaying = false
    bridge.close()
  }

  // MARK: Bedienen

  func playWhole() {
    guard phase == .ready else { return }
    start(VideoRange(start: 0, end: duration), clipID: nil)
  }

  func play(_ clip: VideoClip) {
    guard phase == .ready, let clipRange = clip.range(in: duration) else { return }
    start(clipRange, clipID: clip.id)
  }

  func selectWhole() {
    guard phase == .ready else { return }
    timeline.select(VideoRange(start: 0, end: duration))
    activeClipID = nil
  }

  func play() {
    guard phase == .ready else { return }
    VideoAudio.activate()
    awaitsPause = false
    isPlaying = true
    movePlayerToCurrentTime()
    bridge.send(.play)
  }

  /// Geht immer an den Player, auch wenn er nach Stand der App schon steht: Unbemerkt darf nichts weiterlaufen.
  func pause() {
    guard phase == .ready else { return }
    if isPlaying {
      isPlaying = false
      awaitsPause = true
    }
    bridge.send(.pause)
  }

  func seek(to time: Double) {
    guard phase == .ready else { return }
    timeline.jump(to: time)
    if !needsSeek { bridge.send(.seek(currentTime)) }
  }

  func toggleMute() {
    isMuted.toggle()
    if phase == .ready { bridge.send(isMuted ? .mute : .unmute) }
  }

  /// Der Player wechselt die Fläche oder verlässt das Fenster: anhalten, die Stelle bleibt.
  func surfaceWillMove() { pause() }

  // MARK: Intern

  private func start(_ newRange: VideoRange, clipID: UUID?) {
    timeline.select(newRange)
    activeClipID = clipID
    timeline.jump(to: beginning)
    needsSeek = true
    play()
  }

  /// Anfang des gewählten Bereichs; beim ganzen Video die Startzeit aus dem Link, wenn sie im Video liegt.
  private var beginning: Double {
    activeClipID == nil && !range.isAtEnd(linkStart) ? linkStart : range.start
  }

  /// Vor dem Abspielen: am Ende zurück an den Anfang, und den Player dorthin bringen, wo die App steht.
  private func movePlayerToCurrentTime() {
    if range.isAtEnd(currentTime) {
      timeline.jump(to: beginning)
      needsSeek = true
    }
    guard needsSeek else { return }
    needsSeek = false
    timeline.jump(to: currentTime)
    bridge.send(.seek(currentTime))
  }

  private func handle(_ event: YouTubeEvent) {
    switch (event, phase) {
    case (.failed(let code), .loading), (.failed(let code), .ready):
      // 101 und 150: Einbetten nicht erlaubt. Kommt oft erst beim Abspielen.
      fail(code == 101 || code == 150 ? .embeddingBlocked : .unavailable)
    case (.ready, .loading):
      VideoAudio.prepare()
      phase = .ready
      if isMuted { bridge.send(.mute) }
    case (.ready, .ready):
      // WebKit hat den Prozess beendet und die Seite neu geladen: Der Player steht wieder am Anfang.
      isPlaying = false
      awaitsPause = false
      needsSeek = true
      if isMuted { bridge.send(.mute) }
    case (.state(let state), .ready):
      stateChanged(to: state)
    case (.time(let seconds), .ready):
      let isAtEnd = timeline.report(seconds)
      // Bis der Player steht, kommen noch Meldungen hinter dem Ende.
      if isAtEnd, isPlaying { pause() }
    default:
      break
    }
  }

  private func stateChanged(to state: YouTubeState) {
    switch state {
    case .playing where awaitsPause:
      // Beim Puffern angehalten, und der Player lief trotzdem los.
      bridge.send(.pause)
    case .buffering where awaitsPause:
      break
    case .playing:
      isPlaying = true
      // Direkt im Player gestartet: Er beginnt bei 0, die App steht vielleicht woanders.
      if needsSeek { movePlayerToCurrentTime() }
    case .buffering:
      isPlaying = true
    case .paused:
      awaitsPause = false
      isPlaying = false
    case .ended:
      awaitsPause = false
      isPlaying = false
      // Auch ein Ausschnitt bis zum Schluss endet hier. Steht noch ein Sprung aus, ist die Meldung veraltet.
      let end = range.end
      _ = timeline.report(end)
      needsSeek = true
    case .unstarted, .cued:
      // Kommt auch nach dem Tipp, etwa vor Werbung.
      break
    }
  }
}
