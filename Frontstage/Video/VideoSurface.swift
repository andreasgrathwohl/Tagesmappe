import AVFoundation
import SwiftUI

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

extension EnvironmentValues {
  /// Diese Ansicht steht auf dem echten Zweitbildschirm, nicht in einer Vorschau (`secondScreenOutput()`).
  @Entry var isSecondScreenOutput = false
}

/// Nur das Bild des Videos, ohne Bedienelemente, eingepasst auf Schwarz.
///
/// `isPrimary`: Diese Fläche bekommt die `AVPlayerLayer` (flüssig, volle Auflösung). Das ist das Smartboard, ohne
/// Smartboard die Anzeige am Gerät; alle übrigen Flächen zeichnen Einzelbilder desselben Players. Bei YouTube gilt
/// `isPrimary` für den Player selbst (`YouTubeSurface`); über diese Fläche darf dann nichts gelegt werden.
struct VideoSurface: View {
  let model: any VideoPlayback
  let isPrimary: Bool
  /// Verkleinertes Bild des Smartboards, nicht die Anzeige am Gerät; nur bei YouTube ein Unterschied.
  var isPreview = false

  var body: some View {
    // Swift-Hinweis: `as?` fragt, welche Klasse hinter `any` steckt. Jeder Player zeichnet sein Bild selbst;
    // bei einem unbekannten bleibt die Fläche schwarz.
    if let youTube = model as? YouTubePlaybackModel {
      YouTubeSurface(model: youTube, isPrimary: isPrimary, isPreview: isPreview)
    } else {
      ZStack {
        Color.black
        if let own = model as? VideoPlaybackModel { ownVideo(own) }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }

  /// Bild einer Datei oder Adresse aus dem `AVPlayer`.
  @ViewBuilder private func ownVideo(_ model: VideoPlaybackModel) -> some View {
    if isPrimary {
      PlayerLayerView(player: model.player)
    } else if let frames = model.frames {
      // Swift-Hinweis: `TimelineView(.animation)` zeichnet laufend neu, hier höchstens 25-mal je Sekunde. Auch im
      // Stand langsam weiter, damit ein Sprung bei angehaltenem Video ankommt.
      TimelineView(.animation(minimumInterval: model.isPlaying ? 1.0 / 25 : 1.0 / 5)) { _ in
        if let image = frames.currentImage() {
          Image(decorative: image, scale: 1)
            .resizable()
            .scaledToFit()
        }
      }
    }
  }
}

#if os(iOS)
  /// Swift-Hinweis: `layerClass` macht die `AVPlayerLayer` zur Grundfläche der Ansicht; sie wächst so von selbst mit.
  private final class PlayerLayerHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
  }

  private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerHostView {
      let view = PlayerLayerHostView()
      view.playerLayer?.videoGravity = .resizeAspect
      view.playerLayer?.player = player
      return view
    }

    func updateUIView(_ view: PlayerLayerHostView, context: Context) {
      if view.playerLayer?.player !== player { view.playerLayer?.player = player }
    }

    /// Den Player loslassen, damit die nächste Fläche ihn bekommt.
    static func dismantleUIView(_ view: PlayerLayerHostView, coordinator: ()) {
      view.playerLayer?.player = nil
    }
  }
#else
  private final class PlayerLayerHostView: NSView {
    let playerLayer = AVPlayerLayer()

    init() {
      super.init(frame: .zero)
      wantsLayer = true
      playerLayer.videoGravity = .resizeAspect
      layer?.addSublayer(playerLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht verwendet") }

    override func layout() {
      super.layout()
      // Ohne Übergang, sonst hinkt das Bild beim Ändern der Fenstergröße hinterher.
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      playerLayer.frame = bounds
      CATransaction.commit()
    }
  }

  private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerLayerHostView {
      let view = PlayerLayerHostView()
      view.playerLayer.player = player
      return view
    }

    func updateNSView(_ view: PlayerLayerHostView, context: Context) {
      if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    static func dismantleNSView(_ view: PlayerLayerHostView, coordinator: ()) {
      view.playerLayer.player = nil
    }
  }
#endif
