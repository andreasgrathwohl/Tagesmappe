import AVFoundation
import CoreGraphics
import FrontstageCore
import Observation

/// Spielt ein Video ganz oder in einem Ausschnitt (FR-25, FR-25.1). Ein Objekt je geöffnetem Video; Smartboard, Anzeige
/// am Gerät und Vorschau zeigen denselben Player, damit Bild und Ton nie auseinanderlaufen.
///
/// Swift-Hinweis: `AVPlayer` steuert das Abspielen, `AVPlayerItem` ist das geladene Video mit Zeit und Endpunkt.
@MainActor @Observable final class VideoPlaybackModel {
  enum Phase: Equatable {
    case loading
    case ready
    /// Datei oder Adresse ließ sich nicht öffnen (fehlt, offline).
    case unavailable
    /// Die Datei ist da, das System kann sie aber nicht abspielen (Format) oder sie hat kein Bild.
    case notPlayable
    /// Live-Übertragung ohne Ende (FR-26).
    case live
    case closed
  }

  let linkID: UUID
  private(set) var phase: Phase = .loading
  /// Länge des ganzen Videos in Sekunden.
  private(set) var duration: Double = 0
  /// Stand in Sekunden, im ganzen Video gezählt.
  private(set) var currentTime: Double = 0
  private(set) var isPlaying = false
  private(set) var isMuted = false
  /// Gewählter Ausschnitt; `nil` = ganzes Video.
  private(set) var activeClipID: UUID?
  /// Bereich, in dem das Abspielen bleibt.
  private(set) var range = VideoRange(start: 0, end: 0)
  /// Bildformat (Breite/Höhe) nach der Drehung.
  private(set) var aspectRatio: Double = 16.0 / 9.0

  @ObservationIgnored let player = AVPlayer()
  /// Einzelbilder für alle Anzeigen außer der einen mit `AVPlayerLayer`; `nil` bis zum Laden.
  private(set) var frames: VideoFrameSource?

  @ObservationIgnored private let openFile: @MainActor () async throws -> any VideoSource
  @ObservationIgnored private var file: (any VideoSource)?
  /// Format des Streams steht noch aus.
  @ObservationIgnored private var needsAspectRatio = false
  @ObservationIgnored private var timeObserver: Any?
  @ObservationIgnored private var notificationTokens: [any NSObjectProtocol] = []
  /// Ziel des letzten Sprungs; bis er fertig ist, gilt diese Zeit statt der des Players.
  @ObservationIgnored private var pendingSeek: Double?
  @ObservationIgnored private var seekCount = 0
  /// Abspielen, sobald der laufende Sprung fertig ist. Sofort gestartet, stünde der Player noch hinter dem neuen Ende
  /// und hielte gleich wieder an.
  @ObservationIgnored private var playsAfterSeek = false

  init(linkID: UUID, openFile: @escaping @MainActor () async throws -> any VideoSource) {
    self.linkID = linkID
    self.openFile = openFile
  }

  /// Verschwindet das Objekt ohne `close()`, endet der Dateizugriff trotzdem, und der Player verliert seine Beobachter.
  ///
  /// Swift-Hinweis: `isolated deinit` läuft am Hauptakteur; ein gewöhnliches `deinit` dürfte den Player nicht anfassen.
  isolated deinit { tearDown() }

  // MARK: Laden

  /// Öffnet die Datei und prüft, ob sie abspielbar ist. Startet nicht von selbst: Die Lehrkraft entscheidet, wann.
  func load() async {
    guard phase == .loading, file == nil else { return }
    let opened: any VideoSource
    do {
      opened = try await openFile()
    } catch {
      if phase == .loading { phase = .unavailable }
      return
    }
    // „Fertig“ während des Ladens: Zugriff gleich wieder beenden.
    guard phase == .loading else {
      opened.close()
      return
    }
    file = opened
    let info: VideoInfo
    do throws(VideoLoadFailure) {
      info = try await VideoInfo.read(from: opened.url)
    } catch {
      guard phase == .loading else { return }
      releaseFile()
      phase = failedPhase(error)
      return
    }
    guard phase == .loading else { return }
    duration = info.duration
    if let ratio = info.aspectRatio { aspectRatio = ratio } else { needsAspectRatio = true }
    range = VideoRange(start: 0, end: info.duration)
    let item = AVPlayerItem(asset: AVURLAsset(url: opened.url))
    let source = VideoFrameSource(transform: info.transform)
    source.attach(to: item)
    frames = source
    player.actionAtItemEnd = .pause
    // Das Smartboard ist ein eigener Bildschirm der App. Mit externer Wiedergabe schickte das System das Video selbst
    // per AirPlay und ersetzte unser Bild dort.
    player.allowsExternalPlayback = false
    player.replaceCurrentItem(with: item)
    let isReady = await waitUntilReady(item)
    // „Fertig“ während des Wartens: `close()` hat schon aufgeräumt.
    guard phase == .loading else { return }
    guard isReady else {
      // Ohne Fehler ist die Wartezeit abgelaufen: bei einer Adresse zu langsam, bei einer Datei nicht abspielbar.
      let failure =
        item.status == .unknown && !opened.url.isFileURL ? VideoLoadFailure.unreachable : VideoLoadFailure(item.error)
      frames?.detach()
      frames = nil
      tearDown()
      phase = failedPhase(failure)
      return
    }
    observePlayer(item)
    readAspectRatio()
    prepareAudio()
    phase = .ready
  }

  /// Verschwindet die Anzeige beim Laden, bricht SwiftUI die Aufgabe ab. Das sagt nichts über das Format; „nicht abspielbar“
  /// öffnete sonst eine andere App.
  private func failedPhase(_ failure: VideoLoadFailure) -> Phase {
    if Task.isCancelled { return .unavailable }
    switch failure {
    case .unreachable: return .unavailable
    case .format: return .notPlayable
    case .live: return .live
    }
  }

  /// Bei einem Stream steht die Bildgröße manchmal erst nach dem ersten Bild fest.
  private func readAspectRatio() {
    guard needsAspectRatio, let size = player.currentItem?.presentationSize, size.width > 0, size.height > 0
    else { return }
    aspectRatio = Double(size.width / size.height)
    needsAspectRatio = false
  }

  /// Ein Sprung vor `readyToPlay` lässt AVFoundation mit einer Ausnahme abbrechen, die Swift nicht abfangen kann.
  /// `false` bei einem Fehler oder nach 20 Sekunden.
  private func waitUntilReady(_ item: AVPlayerItem) async -> Bool {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(20)
    while phase == .loading, item.status == .unknown, clock.now < end {
      try? await Task.sleep(for: .milliseconds(20))
      if Task.isCancelled { break }
    }
    return item.status == .readyToPlay
  }

  /// Beendet Bild, Ton und Dateizugriff. Danach ist das Objekt verbraucht.
  func close() {
    guard phase != .closed else { return }
    phase = .closed
    isPlaying = false
    frames?.detach()
    frames = nil
    tearDown()
  }

  /// Nur unbeobachtete Eigenschaften: Läuft auch beim Freigeben des Objekts.
  private func tearDown() {
    player.pause()
    if let timeObserver { player.removeTimeObserver(timeObserver) }
    timeObserver = nil
    for token in notificationTokens { NotificationCenter.default.removeObserver(token) }
    notificationTokens = []
    player.replaceCurrentItem(with: nil)
    releaseFile()
  }

  private func releaseFile() {
    file?.close()
    file = nil
  }

  // MARK: Bedienen

  /// Wählt das ganze Video und beginnt am Anfang.
  func playWhole() {
    guard phase == .ready else { return }
    start(VideoRange(start: 0, end: duration), clipID: nil)
  }

  /// Spielt den Ausschnitt von seinem Anfang; außerhalb des Videos geschieht nichts.
  func play(_ clip: VideoClip) {
    guard phase == .ready, let clipRange = clip.range(in: duration) else { return }
    start(clipRange, clipID: clip.id)
  }

  /// Stellt einen Ausschnitt bereit, ohne ihn abzuspielen (Bearbeiten, Vorauswahl).
  func cue(_ clip: VideoClip) {
    guard phase == .ready, let clipRange = clip.range(in: duration) else { return }
    pause()
    apply(clipRange, clipID: clip.id)
    seek(to: clipRange.start)
  }

  /// Hebt die Auswahl auf, ohne zu springen: Ab dem Stand ist wieder das ganze Video erreichbar (Bearbeiten).
  func selectWhole() {
    guard phase == .ready else { return }
    apply(VideoRange(start: 0, end: duration), clipID: nil)
  }

  func togglePlayback() {
    if isPlaying { pause() } else { play() }
  }

  /// Weiter ab dem Stand; am Ende des Bereichs wieder von seinem Anfang.
  func play() {
    guard phase == .ready else { return }
    if range.isAtEnd(currentTime) { seek(to: range.start) }
    activateAudio()
    if pendingSeek == nil { player.play() } else { playsAfterSeek = true }
    isPlaying = true
  }

  func pause() {
    guard phase == .ready else { return }
    playsAfterSeek = false
    player.pause()
    isPlaying = false
  }

  func skip(by seconds: Double) {
    seek(to: range.skipping(from: currentTime, by: seconds))
  }

  /// Springt genau auf `time`, nie aus dem gewählten Bereich hinaus.
  func seek(to time: Double) {
    guard phase == .ready else { return }
    let target = range.clamped(time)
    currentTime = target
    pendingSeek = target
    seekCount += 1
    let number = seekCount
    let player = player
    Task { [weak self] in
      _ = await player.seek(to: Self.cmTime(target), toleranceBefore: .zero, toleranceAfter: .zero)
      self?.seekFinished(number)
    }
  }

  func toggleMute() {
    isMuted.toggle()
    player.isMuted = isMuted
  }

  // MARK: Intern

  private func start(_ newRange: VideoRange, clipID: UUID?) {
    pause()
    apply(newRange, clipID: clipID)
    seek(to: newRange.start)
    play()
  }

  private func apply(_ newRange: VideoRange, clipID: UUID?) {
    range = newRange
    activeClipID = clipID
    // Das ganze Video endet von selbst; ein gesetztes Ende knapp vor dem letzten Bild schnitte es ab.
    player.currentItem?.forwardPlaybackEndTime = clipID == nil ? .invalid : Self.cmTime(newRange.end)
  }

  private func seekFinished(_ number: Int) {
    guard phase == .ready, number == seekCount else { return }
    pendingSeek = nil
    if playsAfterSeek {
      playsAfterSeek = false
      player.play()
    }
  }

  /// Nur die Art des Tons, ohne ihn einzuschalten: So nennt das System schon vor dem Abspielen den richtigen Ausgang
  /// (FR-25.2), und Musik aus einer anderen App läuft bis dahin weiter.
  private func prepareAudio() {
    #if os(iOS)
      // .playback: Ton auch bei Stummschalter, wie beim Timer-Signal.
      try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    #endif
  }

  private func activateAudio() {
    prepareAudio()
    #if os(iOS)
      try? AVAudioSession.sharedInstance().setActive(true)
    #endif
  }

  /// Swift-Hinweis: Die Rückrufe von AVFoundation und `NotificationCenter` sind nicht an den Hauptakteur gebunden, auch
  /// wenn sie auf der Hauptwarteschlange laufen. `MainActor.assumeIsolated` sagt dem Compiler, was `queue: .main` zusichert.
  private func observePlayer(_ item: AVPlayerItem) {
    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(value: 1, timescale: 10), queue: .main
    ) { [weak self] time in
      let seconds = time.seconds
      MainActor.assumeIsolated { self?.timeChanged(seconds) }
    }
    let center = NotificationCenter.default
    notificationTokens = [
      center.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: .main) {
        [weak self] _ in MainActor.assumeIsolated { self?.rateChanged() }
      },
      center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) {
        [weak self] _ in MainActor.assumeIsolated { self?.reachedEnd() }
      },
    ]
  }

  private func timeChanged(_ seconds: Double) {
    guard phase == .ready else { return }
    readAspectRatio()
    guard pendingSeek == nil, seconds.isFinite else { return }
    currentTime = range.clamped(seconds)
  }

  /// Auch das System hält an, etwa bei einem Anruf oder wenn Kopfhörer abgezogen werden.
  private func rateChanged() {
    guard phase == .ready else { return }
    isPlaying = playsAfterSeek || player.rate != 0
  }

  private func reachedEnd() {
    // Ein Sprung kurz vor dem Ende gilt, die ältere Meldung nicht mehr.
    guard phase == .ready, pendingSeek == nil else { return }
    isPlaying = false
    currentTime = range.end
  }

  private static func cmTime(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }
}

/// Was vor dem Abspielen über das Video bekannt sein muss.
struct VideoInfo: Sendable {
  let duration: Double
  /// Drehung aus der Aufnahme (hochkant gefilmt).
  let transform: CGAffineTransform
  /// `nil` bei einem Stream: Er nennt sein Format erst beim Abspielen.
  let aspectRatio: Double?

  /// Swift-Hinweis: `load(…)` liest die Angaben außerhalb des Hauptthreads aus der Datei.
  nonisolated static func read(from url: URL) async throws(VideoLoadFailure) -> VideoInfo {
    let asset = AVURLAsset(url: url)
    do {
      let (isPlayable, length) = try await asset.load(.isPlayable, .duration)
      guard isPlayable else { throw VideoLoadFailure.format }
      if length.isIndefinite { throw VideoLoadFailure.live }
      guard length.seconds.isFinite, length.seconds > 0 else { throw VideoLoadFailure.format }
      guard let track = try await asset.loadTracks(withMediaType: .video).first else {
        // Streams (HLS) haben hier nie Spuren; bei einer Datei heißt es: nur Ton.
        guard url.pathExtension.lowercased() == "m3u8" else { throw VideoLoadFailure.format }
        return VideoInfo(duration: length.seconds, transform: .identity, aspectRatio: nil)
      }
      let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
      let shown = CGRect(origin: .zero, size: size).applying(transform)
      let ratio = shown.height > 0 ? shown.width / shown.height : 0
      return VideoInfo(
        duration: length.seconds, transform: transform, aspectRatio: ratio > 0 ? Double(ratio) : 16.0 / 9.0)
    } catch let failure as VideoLoadFailure {
      throw failure
    } catch {
      throw VideoLoadFailure(error)
    }
  }
}
