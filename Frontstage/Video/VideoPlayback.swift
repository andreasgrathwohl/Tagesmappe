import AVFoundation
import FrontstageCore
import Observation

/// Stand eines geöffneten Videos (FR-25, FR-26).
enum VideoPhase: Equatable {
  case loading
  case ready
  /// Datei oder Adresse ließ sich nicht öffnen (fehlt, offline).
  case unavailable
  /// Die Datei ist da, das System kann sie aber nicht abspielen (Format) oder sie hat kein Bild.
  case notPlayable
  /// Live-Übertragung ohne Ende (FR-26).
  case live
  /// Der Anbieter erlaubt das Abspielen außerhalb seiner Seite nicht (FR-26).
  case embeddingBlocked
  case closed
}

/// Was Anzeige, Bedienung und Smartboard von einem geöffneten Video brauchen: eigene Dateien und Adressen
/// (`VideoPlaybackModel`) sehen darüber genauso aus wie ein Player eines Anbieters (FR-26).
///
/// Swift-Hinweis: `AnyObject` lässt nur Klassen zu (Vergleich mit `===`), `Observable` nur beobachtbare. Ansichten halten
/// `any VideoPlayback`, also „irgendein Objekt mit diesem Protokoll“; sie werden trotzdem neu gezeichnet, weil das Objekt
/// dahinter `@Observable` ist und jedes Lesen selbst vermerkt. `Sendable` steht ausdrücklich dabei: Eine Klasse am
/// Hauptakteur ist es von selbst, `any` davon erst durch das Protokoll (nötig für die Closures eines `Binding`).
@MainActor protocol VideoPlayback: AnyObject, Observable, Sendable {
  var linkID: UUID { get }
  var phase: VideoPhase { get }
  /// Länge des ganzen Videos in Sekunden.
  var duration: Double { get }
  /// Stand in Sekunden, im ganzen Video gezählt.
  var currentTime: Double { get }
  var isPlaying: Bool { get }
  var isMuted: Bool { get }
  /// Gewählter Ausschnitt; `nil` = ganzes Video.
  var activeClipID: UUID? { get }
  /// Bereich, in dem das Abspielen bleibt.
  var range: VideoRange { get }
  /// Bildformat (Breite/Höhe).
  var aspectRatio: Double { get }
  /// Hält an, sobald das Bild verdeckt ist, auch ohne Smartboard: Der Player darf nicht ungesehen weiterlaufen.
  var pausesWhenCovered: Bool { get }

  /// Lädt, ohne abzuspielen.
  func load() async
  /// Beendet Bild und Ton. Danach ist das Objekt verbraucht.
  func close()
  /// Wählt das ganze Video und beginnt am Anfang.
  func playWhole()
  /// Spielt den Ausschnitt von seinem Anfang.
  func play(_ clip: VideoClip)
  /// Hebt die Auswahl auf, ohne zu springen.
  func selectWhole()
  func togglePlayback()
  /// Weiter ab dem Stand.
  func play()
  func pause()
  func skip(by seconds: Double)
  /// Springt auf `time`, nie aus dem gewählten Bereich hinaus.
  func seek(to time: Double)
  func toggleMute()
}

/// Swift-Hinweis: Eine Protokollerweiterung gibt eine Vorgabe, die jede Klasse ohne eigene Fassung übernimmt.
extension VideoPlayback {
  func togglePlayback() {
    if isPlaying { pause() } else { play() }
  }

  func skip(by seconds: Double) {
    seek(to: range.skipping(from: currentTime, by: seconds))
  }
}

/// Der Ton beim Abspielen eines Videos, gleich für jeden Player.
enum VideoAudio {
  /// Nur die Art des Tons, ohne ihn einzuschalten: So nennt das System schon vor dem Abspielen den richtigen Ausgang
  /// (FR-25.2), und Musik aus einer anderen App läuft bis dahin weiter.
  @MainActor static func prepare() {
    #if os(iOS)
      // .playback: Ton auch bei Stummschalter, wie beim Timer-Signal.
      try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    #endif
  }

  @MainActor static func activate() {
    prepare()
    #if os(iOS)
      try? AVAudioSession.sharedInstance().setActive(true)
    #endif
  }
}
