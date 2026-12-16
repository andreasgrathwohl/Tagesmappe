#if os(macOS)
  import AppKit
  import SwiftUI

  /// Unterscheidet am Mac das Hauptfenster vom Hilfefenster: Beide können „Hauptfenster“ (`canBecomeMain`) werden,
  /// für Fensterfoto und „Fenster öffnen, falls keines da ist“ zählt die Hilfe aber nicht.
  @MainActor enum MacWindows {
    /// Das Hilfefenster; `HelpWindowMarker` setzt es. `weak`, damit ein geschlossenes Fenster frei werden kann.
    static weak var helpWindow: NSWindow?

    /// Sichtbare Fenster, die Hauptfenster werden können – ohne die Hilfe.
    static var mainWindows: [NSWindow] {
      NSApp.windows.filter { $0.isVisible && $0.canBecomeMain && $0 !== helpWindow }
    }

    /// Holt die App nach vorn und öffnet das Hauptfenster, falls keines sichtbar ist. Ein `WindowGroup` öffnet bei
    /// jedem Aufruf ein weiteres Fenster, deshalb nur dann.
    static func openMainWindowIfNeeded(_ openWindow: OpenWindowAction) {
      // Swift-Hinweis: `activate()` (macOS 14) holt die App nach vorn, sonst bliebe das Fenster hinter der gerade
      // aktiven App.
      NSApp.activate()
      if mainWindows.isEmpty { openWindow(id: FrontstageApp.mainWindowID) }
    }
  }

  /// Unsichtbare Ansicht, die sich das Fenster merkt, in dem sie liegt.
  ///
  /// Swift-Hinweis: `NSViewRepresentable` bettet eine AppKit-Ansicht in SwiftUI ein; `viewDidMoveToWindow` meldet,
  /// in welchem `NSWindow` sie gelandet ist – SwiftUI selbst verrät das nicht.
  struct HelpWindowMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { MarkerView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class MarkerView: NSView {
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { MacWindows.helpWindow = window }
      }
    }
  }
#endif
