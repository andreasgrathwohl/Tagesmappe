import SwiftUI

/// Kachel (UI-9, UI-10): deckend getönte, kontinuierlich gerundete Fläche; kein Rahmen, kein Schatten (UI-5).
struct TileButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    TileBody(configuration: configuration)
  }

  /// Swift-Hinweis: `@Environment` funktioniert in einer `View`, nicht direkt im Style – daher der Umweg.
  private struct TileBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.themeStyle) private var style
    #if os(macOS)
      @State private var isHovering = false
    #endif

    var body: some View {
      configuration.label
        .background(
          RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.accentTint)
        )
        #if os(macOS)
          // Zeiger über der Kachel: dezente Verdichtung der Tönung, nur am Mac (UI-26). Kein Rahmen, kein Schatten
          // (UI-5). Swift-Hinweis: `onHover` meldet Betreten und Verlassen des Zeigers; am iPad ohne Zeiger bleibt es
          // still, daher der Block nur für den Mac.
          .overlay {
            RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
              .fill(style.accent.opacity(isHovering ? 0.08 : 0))
              .allowsHitTesting(false)
          }
          .onHover { isHovering = $0 }
        #endif
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
  }
}

/// Kapsel-Aktion (UI-9, UI-14): getönte Kapsel, Beschriftung in Akzent, mindestens 44 pt hoch.
struct CapsuleActionButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    CapsuleBody(configuration: configuration)
  }

  private struct CapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.themeStyle) private var style
    #if os(macOS)
      @State private var isHovering = false
    #endif

    var body: some View {
      configuration.label
        .scaledFont(.action)
        .foregroundStyle(style.accent)
        .padding(.horizontal, 16)
        // Nur bei umbrechender Beschriftung zu sehen; eine Zeile bleibt 44 pt hoch.
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(Capsule().fill(style.accentTint))
        #if os(macOS)
          // Wie bei der Kachel: dezente Hover-Tönung nur am Mac (UI-26).
          .overlay {
            Capsule().fill(style.accent.opacity(isHovering ? 0.08 : 0)).allowsHitTesting(false)
          }
          .onHover { isHovering = $0 }
        #endif
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
  }
}
