#if os(iOS)
  import SwiftUI
  import UIKit

  /// Schalter „Andere Geräte melden“ (FR-20.14): Vorgabe aus; die Erlaubnis des Systems wird erst beim Einschalten
  /// erfragt, wie bei „Abends erinnern“.
  struct RemoteStartNoticeSection: View {
    @AppStorage(RemoteStartNotice.enabledKey) private var isEnabled = false
    @State private var isDenied = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init() {}

    var body: some View {
      Section {
        Toggle("workTime.remoteStart.toggle", isOn: enabledBinding)
        if isDenied {
          InlineErrorLabel(Text("review.reminder.denied"))
          Button("review.reminder.openSettings") {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
          }
        }
      } footer: {
        Text("workTime.remoteStart.footer")
      }
      .task(id: scenePhase) {
        // `isDenied`: Nach der Rückkehr aus den Systemeinstellungen soll der Hinweis verschwinden.
        if scenePhase == .active, isEnabled || isDenied { isDenied = await ReviewReminder.shared.isDenied() }
      }
    }

    private var enabledBinding: Binding<Bool> {
      Binding(
        get: { isEnabled },
        set: { wanted in
          isEnabled = wanted
          isDenied = false
          Task { @MainActor in
            if wanted, await !ReviewReminder.shared.requestPermission() {
              // Ohne Erlaubnis käme nie eine Mitteilung: Der Schalter soll das nicht vortäuschen.
              isEnabled = false
              isDenied = true
            }
            WorkTimeSurfaces.shared.refresh()
          }
        })
    }
  }
#endif
