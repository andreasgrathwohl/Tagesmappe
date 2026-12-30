import SwiftUI

extension View {
  /// Seite unter „Einrichten“ am Mac: höchstens 720 pt breit und mittig (UI-39). In einem breiten Fenster stünden
  /// Beschriftung und Wert eines gruppierten `Form` sonst weit auseinander. Am iPad unverändert.
  ///
  /// Vor `themedBackground()` anwenden, damit der Grund die ganze Fläche füllt.
  @ViewBuilder func settingsPageWidth() -> some View {
    #if os(macOS)
      frame(maxWidth: 720).frame(maxWidth: .infinity)
    #else
      self
    #endif
  }
}
