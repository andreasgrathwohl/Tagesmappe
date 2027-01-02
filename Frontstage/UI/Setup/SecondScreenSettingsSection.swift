#if os(macOS)
  import FrontstageCore
  import SwiftUI

  /// Abschnitt „Zweiter Bildschirm“ in Einrichten am Mac (FR-11.11, UI-61): wann der Klassenbildschirm von selbst
  /// erscheint. Gilt für diesen Mac.
  ///
  /// Swift-Hinweis: `@AppStorage` schreibt ein `enum` mit `String`-Rohwert als Text in `UserDefaults`; dort liest ihn
  /// `MacExternalDisplayController`.
  struct SecondScreenSettingsSection: View {
    @AppStorage(MacExternalDisplayController.timingKey) private var timing = MacExternalDisplayController.defaultTiming

    var body: some View {
      Section {
        Picker("secondScreen.timing", selection: $timing) {
          Text("secondScreen.timing.duringLessons").tag(ClassScreenTiming.duringLessons)
          Text("secondScreen.timing.always").tag(ClassScreenTiming.always)
          Text("secondScreen.timing.onRequest").tag(ClassScreenTiming.onRequest)
        }
        .onChange(of: timing) { MacExternalDisplayController.shared.refresh() }
      } header: {
        Text("secondScreen.timing.title")
      } footer: {
        Text("secondScreen.timing.footer")
      }
    }
  }
#endif
