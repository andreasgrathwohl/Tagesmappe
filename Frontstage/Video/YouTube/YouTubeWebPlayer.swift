import FrontstageCore
import Observation
import WebKit

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// Der YouTube-Player in einem `WKWebView` (FR-26). Steuert und meldet über die Seite aus `YouTubePlayerPage`.
///
/// Swift-Hinweis: `@Observable`, damit `YouTubeSurface` neu zeichnet, sobald es den `WKWebView` gibt.
@MainActor @Observable final class YouTubeWebPlayer: YouTubePlayerBridge {
  private static let handlerName = "frontstage"

  /// Entsteht erst beim Laden: Vorher gibt es nichts zu zeigen, und ein leerer `WKWebView` wäre weiß.
  private(set) var webView: WKWebView?
  @ObservationIgnored var onEvent: ((YouTubeEvent) -> Void)?

  @ObservationIgnored private let bundleID: String
  /// Seite und Basisadresse, auch zum Neuladen.
  @ObservationIgnored private var page: (html: String, origin: URL)?
  /// Der `WKWebView` hält seine Delegates nur schwach, deshalb hier.
  @ObservationIgnored private var relay: YouTubeWebRelay?

  init(bundleID: String) {
    self.bundleID = bundleID
  }

  func load(videoID: String) {
    guard webView == nil else { return }
    guard let origin = YouTubePlayerPage.origin(bundleID: bundleID),
      let html = YouTubePlayerPage.html(videoID: videoID, origin: origin)
    else {
      // Wie „ungültiger Parameter“ der IFrame-API, sonst liefe nur die Wartezeit ab.
      onEvent?(.failed(2))
      return
    }
    let relay = YouTubeWebRelay(player: self)
    let created = WKWebView(frame: .zero, configuration: Self.configuration(relay: relay))
    created.navigationDelegate = relay
    created.uiDelegate = relay
    created.underPageBackgroundColor = .black
    #if os(iOS)
      created.isOpaque = false
      created.backgroundColor = .black
      created.scrollView.backgroundColor = .black
      created.scrollView.isScrollEnabled = false
      // Die Seite füllt die ganze Fläche, auch unter Statusleiste und Rand des Smartboards.
      created.scrollView.contentInsetAdjustmentBehavior = .never
    #endif
    self.relay = relay
    page = (html, origin)
    webView = created
    // Die Basisadresse setzt den `Referer`; ohne ihn meldet YouTube Fehler 153.
    created.loadHTMLString(html, baseURL: origin)
  }

  private static func configuration(relay: YouTubeWebRelay) -> WKWebViewConfiguration {
    let configuration = WKWebViewConfiguration()
    // Cookies und Zwischenspeicher nur im Arbeitsspeicher.
    configuration.websiteDataStore = .nonPersistent()
    // Der Tipp liegt auf den Tasten der App, nicht auf der Seite; WebKit ließe das Abspielen sonst nicht zu.
    configuration.mediaTypesRequiringUserActionForPlayback = []
    // Wie bei eigenen Videos: Das System schickte das Video sonst selbst per AirPlay und ersetzte das Bild am Smartboard.
    configuration.allowsAirPlayForMediaPlayback = false
    // Neue Fenster (Browser) nur nach einem Tipp, nie von einer Werbung allein.
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
    #if os(iOS)
      configuration.allowsInlineMediaPlayback = true
    #endif
    configuration.userContentController.add(relay, name: handlerName)
    return configuration
  }

  func send(_ command: YouTubeCommand) {
    guard let webView else { return }
    webView.evaluateJavaScript(command.script, completionHandler: nil)
    guard command == .pause else { return }
    // Beides nötig: Das Skript ist der Weg, den YouTube vorsieht, und hält den Stand des Players richtig. Dass es auch eine
    // Werbung anhält, ist nicht belegt, und ohne Fenster liefe ihr Ton weiter. Deshalb hält WebKit dazu jedes Medium der
    // Seite an. Es sperrt nichts (anders als `setAllMediaPlaybackSuspended`): `playVideo()` startet danach wieder.
    webView.pauseAllMediaPlayback(completionHandler: nil)
  }

  func close() {
    onEvent = nil
    guard let webView else { return }
    webView.navigationDelegate = nil
    webView.uiDelegate = nil
    // `userContentController` hält den Empfänger stark.
    webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.handlerName)
    webView.stopLoading()
    // Die leere Seite beendet den Ton sofort, nicht erst beim Freigeben.
    webView.loadHTMLString("", baseURL: nil)
    webView.removeFromSuperview()
    self.webView = nil
    relay = nil
    page = nil
  }

  // MARK: Meldungen des WKWebView

  fileprivate func received(_ body: Any) {
    guard let json = body as? String, let event = YouTubeEvent(json: json) else { return }
    onEvent?(event)
  }

  /// WebKit hat den Prozess beendet, Bild und Ton sind weg. Die neue Seite meldet sich mit einem zweiten `ready`.
  fileprivate func processEnded() {
    guard let webView, let page else { return }
    onEvent?(.state(.paused))
    webView.loadHTMLString(page.html, baseURL: page.origin)
  }

  /// Nur die eigene Seite darf den Hauptrahmen füllen.
  fileprivate func isOwnPage(_ url: URL) -> Bool {
    url.absoluteString == "about:blank" || url.host?.lowercased() == page?.origin.host
  }

  fileprivate func openInBrowser(_ url: URL?) {
    guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return }
    #if os(iOS)
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
    #else
      NSWorkspace.shared.open(url)
    #endif
  }
}

/// Zwischenempfänger: `WKUserContentController` hält ihn stark, er den Player nur schwach. Sonst hielten sich Player und
/// `WKWebView` gegenseitig fest, und der Ton liefe nach dem Schließen weiter.
///
/// Swift-Hinweis: Delegates von WebKit müssen von `NSObject` erben; alle drei Protokolle gelten am Hauptakteur.
@MainActor private final class YouTubeWebRelay: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
  private weak var player: YouTubeWebPlayer?

  init(player: YouTubeWebPlayer) {
    self.player = player
  }

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    // Der Empfänger ist auch in den Rahmen von YouTube und der Werbung erreichbar; es zählt nur die eigene Seite.
    guard message.frameInfo.isMainFrame else { return }
    player?.received(message.body)
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
  ) {
    // Ohne Zielrahmen will die Seite ein neues Fenster; das entscheidet `createWebViewWith`.
    guard let frame = navigationAction.targetFrame, frame.isMainFrame, let url = navigationAction.request.url,
      let player, !player.isOwnPage(url)
    else {
      decisionHandler(.allow)
      return
    }
    decisionHandler(.cancel)
    player.openInBrowser(url)
  }

  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    player?.openInBrowser(navigationAction.request.url)
    return nil
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    player?.processEnded()
  }
}
