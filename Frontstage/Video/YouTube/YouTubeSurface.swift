import FrontstageCore
import SwiftUI
import WebKit

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// Fläche eines YouTube-Videos (FR-26). Über ihr darf nie etwas liegen, auch keine Tippfläche: YouTube verbietet es.
///
/// Es gibt nur einen Player, und er steht an einer Stelle (`isPrimary`): am Smartboard, ohne Smartboard am Gerät. Alle
/// anderen Flächen bleiben ruhig, denn ein Bild vom Player wäre eine Kopie.
struct YouTubeSurface: View {
  let model: YouTubePlaybackModel
  let isPrimary: Bool
  /// Verkleinertes Bild des Smartboards (`SecondScreenPreview`): nur Symbol und „YouTube-Video“.
  var isPreview = false

  @Environment(\.isSecondScreenOutput) private var isOutput

  var body: some View {
    GeometryReader { proxy in
      ZStack {
        Color.black
        if isPrimary {
          player(in: proxy.size)
        } else if isPreview {
          previewLabel(in: proxy.size)
        } else {
          message("youTube.atSmartboard")
        }
      }
      // Auch ein Tipp auf „Abspielen“ oder einen Ausschnitt, solange der Player fehlt: Ohne Bild darf kein Ton laufen.
      .onChange(of: isPrimary && Self.isTooSmall(proxy.size) && model.isPlaying, initial: true) { _, playsUnseen in
        if playsUnseen { model.pause() }
      }
    }
    // Am Gerät nimmt der Player Tipps an („Überspringen“, Logo), am Smartboard nicht.
    .allowsHitTesting(isPrimary && !isOutput)
    .accessibilityHidden(isPreview || isOutput)
  }

  @ViewBuilder private func player(in size: CGSize) -> some View {
    if Self.isTooSmall(size) {
      message("youTube.tooSmall")
    } else if Self.hasArea(size), let webView = shownWebView {
      // Swift-Hinweis: `.id` legt für einen anderen Player eine neue Grundansicht an, statt die alte weiterzuverwenden.
      YouTubePlayerView(webView: webView, model: model)
        .id(ObjectIdentifier(webView))
    }
  }

  /// Auch beim Laden sichtbar: Ohne Fenster kann WebKit die Seite anhalten, dann käme ihr „bereit“ nie. Nach einem
  /// Fehler nicht mehr, damit niemand YouTubes Fehlerbild sieht.
  private var shownWebView: WKWebView? {
    switch model.phase {
    case .loading, .ready: model.webPlayer?.webView
    case .unavailable, .notPlayable, .live, .embeddingBlocked, .closed: nil
    }
  }

  /// Im ersten Durchgang kennt SwiftUI die Größe manchmal noch nicht (0 × 0); das ist nicht „zu klein“.
  private static func hasArea(_ size: CGSize) -> Bool { size.width > 0 && size.height > 0 }

  private static func isTooSmall(_ size: CGSize) -> Bool {
    hasArea(size) && !YouTubePlayerPage.isLargeEnough(width: Double(size.width), height: Double(size.height))
  }

  private func message(_ key: LocalizedStringKey) -> some View {
    Text(key)
      .font(.title3)
      .foregroundStyle(.white)
      .multilineTextAlignment(.center)
      .padding()
  }

  /// Maße wie am Klassenbildschirm: Die Vorschau zeichnet groß und wird dann verkleinert.
  private func previewLabel(in size: CGSize) -> some View {
    let unit = CGFloat(ClassScreenMetrics.unit(width: Double(size.width), height: Double(size.height)))
    return VStack(spacing: 20 * unit) {
      Image(systemName: "play.rectangle")
        .font(.system(size: 140 * unit))
      Text("youTube.preview")
        .font(.system(size: 64 * unit, weight: .semibold))
        .lineLimit(1)
    }
    .foregroundStyle(.white)
  }
}

// MARK: Grundansicht

#if os(iOS)
  typealias YouTubeHostBase = UIView
#else
  typealias YouTubeHostBase = NSView
#endif

/// Trägt den `WKWebView`, solange er hier steht. Beim Umzug gibt es kurz zwei davon, am Gerät und am Smartboard: Die
/// zuletzt erschienene bekommt den Player, und die verschwindende lässt ihn in Ruhe, wenn er schon umgezogen ist.
final class YouTubeHostView: YouTubeHostBase {
  private let webView: WKWebView
  private weak var model: YouTubePlaybackModel?

  init(webView: WKWebView, model: YouTubePlaybackModel) {
    self.webView = webView
    self.model = model
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht verwendet") }

  /// Swift-Hinweis: Eine Ansicht hat immer nur eine übergeordnete; `addSubview` nimmt sie der alten von selbst weg.
  private var holdsWebView: Bool { webView.superview === self }

  /// Holt den Player hierher. Vorher hält er an, damit beim Umzug nichts ungesehen weiterläuft.
  func takeWebView() {
    guard !holdsWebView else { return }
    if webView.superview != nil { model?.surfaceWillMove() }
    webView.frame = bounds
    addSubview(webView)
  }

  /// Gibt den Player frei, wenn er noch hier steht.
  func releaseWebView() {
    guard holdsWebView else { return }
    model?.surfaceWillMove()
    webView.removeFromSuperview()
  }

  #if os(iOS)
    override func willMove(toWindow newWindow: UIWindow?) {
      super.willMove(toWindow: newWindow)
      if holdsWebView, newWindow !== window { model?.surfaceWillMove() }
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window != nil { takeWebView() }
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      if holdsWebView { webView.frame = bounds }
    }
  #else
    override func viewWillMove(toWindow newWindow: NSWindow?) {
      super.viewWillMove(toWindow: newWindow)
      if holdsWebView, newWindow !== window { model?.surfaceWillMove() }
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window != nil { takeWebView() }
    }

    override func layout() {
      super.layout()
      if holdsWebView { webView.frame = bounds }
    }
  #endif
}

#if os(iOS)
  private struct YouTubePlayerView: UIViewRepresentable {
    let webView: WKWebView
    let model: YouTubePlaybackModel

    func makeUIView(context: Context) -> YouTubeHostView { YouTubeHostView(webView: webView, model: model) }

    /// Nichts zu tun: Der Player kommt mit dem Fenster. Hier geholt, risse ihn jedes Neuzeichnen an sich.
    func updateUIView(_ view: YouTubeHostView, context: Context) {}

    static func dismantleUIView(_ view: YouTubeHostView, coordinator: ()) { view.releaseWebView() }
  }
#else
  private struct YouTubePlayerView: NSViewRepresentable {
    let webView: WKWebView
    let model: YouTubePlaybackModel

    func makeNSView(context: Context) -> YouTubeHostView { YouTubeHostView(webView: webView, model: model) }

    /// Nichts zu tun: Der Player kommt mit dem Fenster. Hier geholt, risse ihn jedes Neuzeichnen an sich.
    func updateNSView(_ view: YouTubeHostView, context: Context) {}

    static func dismantleNSView(_ view: YouTubeHostView, coordinator: ()) { view.releaseWebView() }
  }
#endif
