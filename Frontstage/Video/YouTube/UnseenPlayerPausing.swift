import SwiftUI

#if os(macOS)
  import AppKit
#endif

/// Hält einen Player mit `pausesWhenCovered` an, sobald die App ausgeblendet oder ihr Fenster minimiert ist (FR-26). Ob das
/// gilt, entscheidet `SecondScreenState.pauseUnseenPlayer`; hier kommen nur die Meldungen des Systems an.
///
/// Swift-Hinweis: `scenePhase` liest nur dieser Modifier. Ändert sie sich, rechnet SwiftUI nur ihn neu, nicht die Ansicht
/// darunter mit ihrem `NavigationStack`.
private struct UnseenPlayerPausing: ViewModifier {
  let model: (any VideoPlayback)?

  #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
  #endif

  func body(content: Content) -> some View {
    #if os(iOS)
      content.onChange(of: scenePhase) { _, phase in
        if phase == .background, let model { SecondScreenState.shared.pauseUnseenPlayer(model, hidden: .app) }
      }
    #else
      content.background(MacHidingObserver(model: model))
    #endif
  }
}

extension View {
  /// Hält `model` an, sobald es niemand mehr sieht; eigene Videos laufen weiter.
  func pausesUnseenPlayer(_ model: (any VideoPlayback)?) -> some View {
    modifier(UnseenPlayerPausing(model: model))
  }
}

#if os(macOS)
  /// Unsichtbare Ansicht, die ihr Fenster kennt: `scenePhase` meldet am Mac weder ⌘H noch das Minimieren verlässlich.
  private struct MacHidingObserver: NSViewRepresentable {
    let model: (any VideoPlayback)?

    func makeNSView(context: Context) -> ObserverView {
      let view = ObserverView()
      view.model = model
      view.startObserving()
      return view
    }

    func updateNSView(_ view: ObserverView, context: Context) { view.model = model }

    final class ObserverView: NSView {
      weak var model: (any VideoPlayback)?

      /// Swift-Hinweis: Mit `selector` statt Block endet die Beobachtung von selbst, sobald es die Ansicht nicht mehr gibt.
      func startObserving() {
        let center = NotificationCenter.default
        center.addObserver(
          self, selector: #selector(appDidHide(_:)), name: NSApplication.didHideNotification, object: nil)
        center.addObserver(
          self, selector: #selector(windowDidMiniaturize(_:)), name: NSWindow.didMiniaturizeNotification, object: nil)
      }

      @objc private func appDidHide(_ notification: Notification) {
        if let model { SecondScreenState.shared.pauseUnseenPlayer(model, hidden: .app) }
      }

      @objc private func windowDidMiniaturize(_ notification: Notification) {
        guard let model, let minimized = notification.object as? NSWindow, isInside(minimized) else { return }
        SecondScreenState.shared.pauseUnseenPlayer(model, hidden: .window)
      }

      /// Ein Blatt hat ein eigenes Fenster, minimiert wird aber das, an dem es hängt; „Ausschnitte“ ist ein Blatt am Blatt.
      private func isInside(_ minimized: NSWindow) -> Bool {
        var candidate = window
        while let current = candidate {
          if current === minimized { return true }
          candidate = current.sheetParent
        }
        return false
      }
    }
  }
#endif
