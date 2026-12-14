#if os(iOS)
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
  struct PreparedShareButton: View {
    let titleKey: LocalizedStringKey
    var systemImage = "square.and.arrow.up"
    /// Erzeugt die Datei und gibt ihren Ort zurück.
    let prepare: @MainActor () async throws -> URL

    @State private var isPreparing = false
    @State private var failed = false
    @State private var anchor = HandOffAnchor()
    @State private var controller: UIViewController?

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
        HandOffAnchorReader { resolved, owner in
          anchor = resolved
          controller = owner
        }
      )
      .alert(Text("share.failed"), isPresented: $failed) {
        Button("dayView.ok", role: .cancel) {}
      }
      .accessibilityValue(isPreparing ? Text("share.preparing") : Text(verbatim: ""))
    }

    private func start() {
      guard !isPreparing else { return }
      isPreparing = true
      Task { @MainActor in
        defer { isPreparing = false }
        do {
          let url = try await prepare()
          present(url)
        } catch {
          failed = true
        }
      }
    }

    /// Zeigt den Teilen-Dialog über dem obersten offenen Bildschirm, am iPad als Popover am Knopf.
    private func present(_ url: URL) {
      guard var top = controller else { return }
      while let next = top.presentedViewController { top = next }
      let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
      if let popover = activity.popoverPresentationController {
        if let view = anchor.view {
          popover.sourceView = view
          popover.sourceRect = anchor.rect
        } else {
          popover.sourceView = top.view
          popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        }
      }
      top.present(activity, animated: true)
    }
  }
#endif
