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
    /// Zeile der Materialliste (UI-52): ohne Fläche, getrennt durch Linien.
    @Environment(\.isMaterialListRow) private var isListRow
    #if os(macOS)
      @State private var isHovering = false
    #endif

    var body: some View {
      configuration.label
        .background(
          RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
            .fill(isListRow ? Color.clear : style.accentTint)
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

extension EnvironmentValues {
  /// Kapseln füllen die Breite, damit sie in einer schmalen Spalte untereinander gleich breit stehen (UI-42).
  @Entry var capsuleFillsWidth = false
}

/// Kapsel-Aktion (UI-9, UI-14): getönte Kapsel, Beschriftung in Akzent, mindestens 44 pt hoch (am Mac 32 pt, UI-42).
struct CapsuleActionButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    CapsuleBody(configuration: configuration)
  }

  private struct CapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.themeStyle) private var style
    @Environment(\.capsuleFillsWidth) private var fillsWidth
    #if os(macOS)
      @State private var isHovering = false
    #endif

    var body: some View {
      configuration.label
        .scaledFont(.action)
        .foregroundStyle(style.accent)
        .padding(.horizontal, 16)
        // Nur bei umbrechender Beschriftung zu sehen; eine Zeile bleibt in der Mindesthöhe.
        .padding(.vertical, 8)
        .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: DayViewLayout.controlHeight)
        .background(Capsule().fill(style.accentTint))
        #if os(macOS)
          .contentShape(Capsule())
          // Swift-Hinweis: `.focusEffect` bestimmt nur die Form des Fokusrings, sonst läge er eckig um die Kapsel.
          .contentShape(.focusEffect, Capsule())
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

#if os(macOS)
  /// Anklickbare Zeile in einer Kachel (UI-41): ohne Fläche, unter dem Zeiger getönt – sonst sieht man ihr nicht an,
  /// dass sie sich öffnen lässt. Die Tönung ragt seitlich über den Text hinaus, damit er bündig bleibt.
  struct RowButtonStyle: ButtonStyle {
    static let inset: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
      RowBody(configuration: configuration)
    }

    private struct RowBody: View {
      let configuration: ButtonStyleConfiguration
      @Environment(\.themeStyle) private var style
      @State private var isHovering = false

      var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
          .padding(.horizontal, RowButtonStyle.inset)
          .background(shape.fill(style.accent.opacity(isHovering ? 0.1 : 0)))
          .contentShape(shape)
          .contentShape(.focusEffect, shape)
          .onHover { isHovering = $0 }
          .opacity(configuration.isPressed ? 0.7 : 1)
          .padding(.horizontal, -RowButtonStyle.inset)
      }
    }
  }
#endif
