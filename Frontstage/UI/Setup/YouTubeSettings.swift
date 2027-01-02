import SwiftUI

/// Erlaubnis für YouTube unter „Einrichten“ (FR-26): zurücknehmen und nachlesen. Erteilt wird sie nur bei der Frage vor einem
/// Video, weil dort steht, was dabei geschieht. Leer ohne Schlüssel: Dann öffnen YouTube-Links im Browser.
struct YouTubeSettingsSection: View {
  var body: some View {
    let access = YouTubeAccess.shared
    if access.isAvailable {
      Section("youTube.settings.title") {
        if access.isAllowed {
          Text("youTube.settings.allowed")
          Button("youTube.settings.withdraw") { access.withdraw() }
        } else {
          Text("youTube.settings.notAllowed")
        }
        YouTubeLegalLinks()
      }
    }
  }
}
