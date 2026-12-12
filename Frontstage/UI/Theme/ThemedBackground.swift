import SwiftUI

/// Färbt den Grund eines `List`/`Form` im gewählten Grundton (UI-8).
///
/// Swift-Hinweis: `.scrollContentBackground(.hidden)` blendet den Systemgrund von `List`/`Form` aus,
/// erst dann sieht man das `.background` dahinter. Beim Grundton „System“ bleibt alles unverändert,
/// damit gruppierte Listen ihre Systemfarben behalten (HIG color, dark mode). Zeilenhintergründe
/// bleiben Systemzellen.
private struct ThemedBackgroundModifier: ViewModifier {
  /// Detailspalte einer `NavigationSplitView`: Der Grund läuft unter die Glasspalte (UI-28.3).
  let extendsUnderSidebar: Bool
  @Environment(\.themeStyle) private var style

  @ViewBuilder
  func body(content: Content) -> some View {
    if style.usesSystemNeutrals {
      content
    } else if extendsUnderSidebar {
      content
        .scrollContentBackground(.hidden)
        .extendedThemedBackground()
    } else {
      content
        .scrollContentBackground(.hidden)
        .background(style.background)
    }
  }
}

/// Listenspalte einer `NavigationSplitView` unter iPadOS/macOS 26 (UI-28.3): Das System zeichnet die Spalte als
/// schwebendes Glas. Die Liste bekommt deshalb keinen eigenen deckenden Grund mehr – auch beim Grundton „System“
/// nicht –, damit das Glas den Grund der Detailspalte darunter zeigt.
private struct GlassColumnModifier: ViewModifier {
  func body(content: Content) -> some View {
    content.scrollContentBackground(.hidden)
  }
}

/// Grund der Detailspalte, der unter die schwebende Glasspalte weiterläuft (UI-28.3).
///
/// Swift-Hinweis: `backgroundExtensionEffect()` (iOS/macOS 26) spiegelt eine Ansicht über ihre Grenzen hinaus unter
/// Seitenleiste und Inspector; Apple rät, ihn sparsam und nur an **einer** Hintergrundansicht zu setzen. Bei einer
/// Fläche in einer Farbe ist die Spiegelung dieselbe Farbe – der warme Grund (UI-8) liegt so ohne Kante unter dem Glas.
private struct ExtendedBackgroundModifier: ViewModifier {
  @Environment(\.themeStyle) private var style

  func body(content: Content) -> some View {
    content.background {
      Rectangle()
        .fill(style.background)
        .backgroundExtensionEffect()
        .ignoresSafeArea()
    }
  }
}

extension View {
  /// Ohne Systemneutrale: `.scrollContentBackground(.hidden)` und `.background(themeStyle.background)`; mit: unverändert.
  /// `extendsUnderSidebar`: in einer Detailspalte läuft der Grund unter die Glasspalte (UI-28.3).
  func themedBackground(extendsUnderSidebar: Bool = false) -> some View {
    modifier(ThemedBackgroundModifier(extendsUnderSidebar: extendsUnderSidebar))
  }

  /// Liste in der Glasspalte: ohne eigenen Grund (UI-28.3).
  func glassColumnBackground() -> some View {
    modifier(GlassColumnModifier())
  }

  /// Detailspalte: Grundton, der unter die Glasspalte weiterläuft (UI-28.3).
  func extendedThemedBackground() -> some View {
    modifier(ExtendedBackgroundModifier())
  }
}
