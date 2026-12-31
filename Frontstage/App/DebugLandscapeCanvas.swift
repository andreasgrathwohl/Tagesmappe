#if DEBUG && os(iOS)
  import SwiftUI

  /// Zeichnet die ganze App in der Fläche eines iPad 13" im Querformat und verkleinert sie auf die Breite des Fensters
  /// (`-FrontstageLandscapeCanvas YES`). Nur für Bildschirmfotos: Der Simulator übernimmt die Querlage nicht, und die
  /// Regieansicht hat dort eine andere Aufteilung. Tafel und
  /// Material stehen dort im Bild der Klasse (UI-52) und werden mitgezeichnet; Vollbilder außerhalb davon bleiben hochkant.
  ///
  /// Swift-Hinweis: `scaleEffect` ändert nur die Darstellung; Layout und `GeometryReader` rechnen mit den vollen Maßen.
  private struct DebugLandscapeCanvas: ViewModifier {
    private static let size = CGSize(width: 1376, height: 1032)

    func body(content: Content) -> some View {
      if UserDefaults.standard.bool(forKey: "FrontstageLandscapeCanvas") {
        GeometryReader { proxy in
          let scale = proxy.size.width / Self.size.width
          content
            .frame(width: Self.size.width, height: Self.size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: proxy.size.width, height: Self.size.height * scale, alignment: .topLeading)
        }
      } else {
        content
      }
    }
  }

  extension View {
    func debugLandscapeCanvas() -> some View { modifier(DebugLandscapeCanvas()) }
  }
#endif
