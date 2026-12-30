#if os(iOS)
  import OSLog
  import SwiftUI
  import UIKit

  /// Teilen-Knopf am iPad, der die Datei **zuerst** vorbereitet und erst dann den Teilen-Dialog öffnet.
  ///
  /// Mit `ShareLink` und einer erst beim Teilen erzeugten Datei wartete das System ohne jede Rückmeldung, bis die Datei
  /// fertig war – die App wirkte eingefroren. Hier zeigt der Knopf solange „Wird vorbereitet …“ mit einer Drehscheibe
  /// und ist gesperrt; misslingt das Vorbereiten, kommt eine Meldung. Die schwere Arbeit lagert `prepare` selbst vom
  /// Haupt-Thread aus (`Task.detached`), damit die Oberfläche bedienbar bleibt.
  ///
  /// Swift-Hinweis: `ShareLink` lässt sich nicht aus Code auslösen. Deshalb öffnet der Knopf den Teilen-Dialog von
  /// UIKit (`UIActivityViewController`) selbst – am iPad als Popover am Knopf, dessen Ort `HandOffAnchorReader` liefert.
  /// In einer Werkzeugleiste kann dieser Ort fehlen, etwa wenn das System den Knopf in das Menü „…“ legt. Der Dialog und
  /// die Fehlermeldung hängen deshalb am Fenster, nicht am Knopf; ohne Ort steht das Popover in der Mitte.
  struct PreparedShareButton: View {
    let titleKey: LocalizedStringKey
    var systemImage = "square.and.arrow.up"
    /// Erzeugt die Datei und gibt ihren Ort zurück.
    let prepare: @MainActor () async throws -> URL

    @State private var isPreparing = false
    @State private var anchor = HandOffAnchor()

    var body: some View {
      Button {
        start()
      } label: {
        if isPreparing {
          Label {
            Text("share.preparing")
          } icon: {
            ProgressView()
          }
        } else {
          Label(titleKey, systemImage: systemImage)
        }
      }
      .disabled(isPreparing)
      .background(
        HandOffAnchorReader { resolved, _ in anchor = resolved }
      )
      .accessibilityValue(isPreparing ? Text("share.preparing") : Text(verbatim: ""))
    }

    private func start() {
      guard !isPreparing else { return }
      isPreparing = true
      Task { @MainActor in
        defer { isPreparing = false }
        do {
          let url = try await prepare()
          await present(UIActivityViewController(activityItems: [url], applicationActivities: nil))
        } catch {
          Self.logger.error("Vorbereiten fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
          let alert = UIAlertController(
            title: String(localized: "share.failed"), message: nil, preferredStyle: .alert)
          alert.addAction(UIAlertAction(title: String(localized: "dayView.ok"), style: .cancel))
          await present(alert)
        }
      }
    }

    /// Zeigt `presented` über dem obersten offenen Bildschirm, ein Popover am Knopf.
    private func present(_ presented: UIViewController) async {
      guard let window = anchor.view?.window ?? Self.activeWindow, let root = window.rootViewController else {
        Self.logger.error("Kein Fenster für den Teilen-Dialog")
        return
      }
      // Schließt gerade das Menü, aus dem der Tipp kam, nimmt UIKit noch keinen neuen Dialog an (höchstens 1 s warten).
      var attempts = 20
      while Self.top(of: root).isBeingDismissed, attempts > 0 {
        try? await Task.sleep(for: .milliseconds(50))
        attempts -= 1
      }
      let top = Self.top(of: root)
      if let popover = presented.popoverPresentationController {
        if let view = anchor.view, view.window != nil {
          popover.sourceView = view
          popover.sourceRect = view.bounds
        } else {
          popover.sourceView = top.view
          popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
          popover.permittedArrowDirections = []
        }
      }
      top.present(presented, animated: true)
    }

    private static func top(of root: UIViewController) -> UIViewController {
      var top = root
      while let next = top.presentedViewController { top = next }
      return top
    }

    /// Das Fenster vor der Lehrkraft, nie das des Zweitbildschirms.
    private static var activeWindow: UIWindow? {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .filter { $0.session.role == .windowApplication }
      let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
      return scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
    }

    private static let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "Frontstage", category: "share")
  }
#endif
