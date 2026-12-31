import FrontstageCore
import SwiftUI

/// Verkleinertes Bild dessen, was der Zweitbildschirm zeigt: dieselbe Ansicht (kein Bildschirmfoto), aspect-fit in die
/// angebotene Fläche (FR-11.5). Weicht das Format der Fläche vom Format des Bildschirms ab, bleibt links und rechts bzw.
/// oben und unten ein Rand in der Hintergrundfarbe des Systems – die Lehrkraft sieht, was die Klasse sieht.
///
/// Ohne Form, Rahmenlinie und Punkt: Die setzt der Aufrufer, ebenso die Größe (feste Fläche in der Leiste, Bildformat
/// des Bildschirms in der Regieansicht), Tipp-Aktion und VoiceOver-Texte.
struct SecondScreenPreview: View {
  let state: SecondScreenState
  /// Farbe des Randes bei abweichendem Format; `nil` = zweite Hintergrundfarbe des Systems.
  let letterbox: Color?

  /// Feste virtuelle Breite, in der der Klassenbildschirm gezeichnet wird. Seine Maße wachsen mit der Fläche
  /// (`ClassScreenMetrics`); so stimmen die Verhältnisse mit dem echten Bildschirm überein.
  private static let virtualWidth = CGFloat(ClassScreenMetrics.referenceWidth)

  init(state: SecondScreenState, letterbox: Color? = nil) {
    self.state = state
    self.letterbox = letterbox
  }

  var body: some View {
    // Swift-Hinweis: `GeometryReader` meldet die angebotene Größe; ohne festen Rahmen des Aufrufers nimmt er allen
    // Platz, den er bekommt. Seine Kinder liegen oben links – der innere `frame` füllt deshalb die ganze Fläche und
    // mittelt das Bild darin.
    GeometryReader { proxy in
      let ratio = CGFloat(state.screenAspectRatio)
      let virtualHeight = Self.virtualWidth / ratio
      let scale = min(proxy.size.width / Self.virtualWidth, proxy.size.height / virtualHeight)
      SecondScreenRootView(state: state)
        .frame(width: Self.virtualWidth, height: virtualHeight)
        // Swift-Hinweis: `scaleEffect` verkleinert nur die Darstellung, nicht den Platzbedarf im Layout; erst der
        // äußere `frame` legt die tatsächliche Größe fest und mittelt die verkleinerte Fläche darin.
        .scaleEffect(scale)
        .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .background(letterbox ?? Self.letterboxColor)
  }

  /// Hintergrund des Randes bei abweichendem Format: die zweite Hintergrundfarbe des Systems.
  private static var letterboxColor: Color {
    #if os(iOS)
      Color(uiColor: .secondarySystemBackground)
    #else
      Color(nsColor: .windowBackgroundColor)
    #endif
  }
}
