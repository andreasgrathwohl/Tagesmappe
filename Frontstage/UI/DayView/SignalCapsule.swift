import SwiftUI

/// Gelbe Kapsel „Jetzt“ / „Am Smartboard“ (UI-12): Fläche `#FFC94A`, Wort `#1F1A14` in beiden Modi
/// (etwa 11:1), Gelb nie als große Fläche und nie als Linie. Kapselwechsel überblendet kurz (UI-14), kein Pulsieren.
///
/// Seit UI-28.1 trägt „Jetzt“ die Restzeit: in der Liste „Jetzt · 23 Min.“, im Detailkopf größer
/// „Jetzt · noch 23 Min.“. Die Zahl wechselt im 30-s-Takt ohne Animation.
struct SignalCapsule: View {
  enum Kind: Equatable {
    /// Die Stunde läuft jetzt; `remainingMinutes` fehlt, wenn die Stunde keine Uhrzeit hat.
    case now(remainingMinutes: Int?)
    /// Das Material steht auf dem Zweitbildschirm.
    case onSmartboard
  }

  /// Listen- oder Detailgröße (UI-28.1: im Detail größer als in der Liste).
  enum Size {
    case list
    case detail
    /// Kopfzeile der Regieansicht (UI-52): kurz wie in der Liste, so groß wie die Schrift daneben.
    case header
  }

  /// Feste Farben, unabhängig von Modus und Akzent (UI-12).
  static let fill = Color(.sRGB, red: 255.0 / 255, green: 201.0 / 255, blue: 74.0 / 255, opacity: 1)
  static let word = Color(.sRGB, red: 31.0 / 255, green: 26.0 / 255, blue: 20.0 / 255, opacity: 1)

  let kind: Kind
  let size: Size

  init(_ kind: Kind, size: Size = .list) {
    self.kind = kind
    self.size = size
  }

  var body: some View {
    label
      .scaledFont(textScale, weight: .medium, tabular: true)
      .foregroundStyle(Self.word)
      // Swift-Hinweis: `.identity` schaltet jede Inhaltsanimation ab – die Restzeit springt still um (UI-28.1),
      // auch wenn ein anderer Zustand der Zeile gerade animiert.
      .contentTransition(.identity)
      .padding(.horizontal, size == .list ? 8 : 12)
      .padding(.vertical, size == .list ? 2 : 4)
      .background(Capsule().fill(Self.fill))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(accessibilityText)
  }

  private var textScale: TypeScale {
    switch size {
    case .list: .listMeta
    case .detail: .detailCapsule
    case .header: .topic
    }
  }

  private var label: Text {
    switch (kind, size) {
    case (.now(let minutes?), .list), (.now(let minutes?), .header): Text("dayView.now.short \(minutes)")
    case (.now(let minutes?), .detail): Text("dayView.now.remaining \(minutes)")
    case (.now(nil), _): Text("dayView.now")
    case (.onSmartboard, _): Text("dayView.onSmartboard")
    }
  }

  private var accessibilityText: Text {
    switch kind {
    case .now(let minutes?): Text("dayView.now.remaining.accessibility \(minutes)")
    case .now(nil): Text("dayView.now.accessibility")
    case .onSmartboard: Text("dayView.onSmartboard.accessibility")
    }
  }
}
