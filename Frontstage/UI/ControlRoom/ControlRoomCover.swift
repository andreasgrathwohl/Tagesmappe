#if os(iOS)
  import SwiftUI

  /// Die Regieansicht liegt über der ganzen Oberfläche, nicht im Bereich „Heute“ (UI-52.1): Innerhalb von `TabView` zeigte
  /// iPadOS im Querformat statt der ausgeblendeten Leiste seine Seitenleiste und ließ im Hochformat ihren Platz frei
  /// (gemessen in Lauf 53005388337).
  ///
  /// Swift-Hinweis: Eine Preference trägt einen Wert von unten nach oben durch den Ansichtsbaum, umgekehrt zur Umgebung.
  /// `DayView` meldet so ihre Regieansicht, `RootView` zeichnet sie über allem. Der Zustand bleibt in `DayView`.
  struct ControlRoomCover {
    let content: AnyView
  }

  struct ControlRoomCoverKey: PreferenceKey {
    static var defaultValue: ControlRoomCover? { nil }

    static func reduce(value: inout ControlRoomCover?, nextValue: () -> ControlRoomCover?) {
      value = value ?? nextValue()
    }
  }

  /// Immer deckend, auch beim Grundton „System“: Darunter liegt „Heute“.
  private struct CoverBackground: View {
    @Environment(\.themeStyle) private var style

    var body: some View { style.background.ignoresSafeArea() }
  }

  extension View {
    /// Zeichnet die gemeldete Regieansicht über dieser Ansicht.
    /// - Parameter isActive: `false`, solange ein anderer Bereich gewählt ist; ein versteckter Bereich meldet seinen
    ///   letzten Stand womöglich weiter.
    func controlRoomCover(isActive: Bool) -> some View {
      overlayPreferenceValue(ControlRoomCoverKey.self) { cover in
        ZStack {
          if isActive, let cover {
            cover.content
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .background { CoverBackground() }
              .accessibilityElement(children: .contain)
              // VoiceOver liest nur die Regieansicht, nicht „Heute“ darunter.
              .accessibilityAddTraits(.isModal)
              .transition(.opacity)
          }
        }
        .animation(.smooth(duration: 0.2), value: isActive && cover != nil)
      }
    }
  }
#endif
