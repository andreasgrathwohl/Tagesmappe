import SwiftUI

/// Fehleransicht, wenn sich der Datenspeicher beim Start nicht öffnen lässt (Review 2026-12-03): statt eines
/// Absturzes ein Hinweis, dass die Daten in iCloud bzw. OneDrive nicht betroffen sind, und ein Weg zum
/// erneuten Versuch.
struct DataUnavailableView: View {
  let onRetry: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("app.dataUnavailable", systemImage: "exclamationmark.triangle")
    } description: {
      Text("app.dataUnavailable.message")
    } actions: {
      Button("app.dataUnavailable.retry", action: onRetry)
        .buttonStyle(.borderedProminent)
      HelpButton(topic: .dataLocation)
    }
  }
}
