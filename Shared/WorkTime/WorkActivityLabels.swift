import FrontstageCore
import SwiftUI

/// Titel und Symbol einer Tätigkeit (UI-18). Liegt in `Shared/`, weil App und Widget-Erweiterung dieselben Wörter und
/// Symbole zeigen; die Farbe steht nur in der App (`WorkActivityStyle.swift`).
///
/// Swift-Hinweis: `LocalizedStringKey` und `String(localized:)` suchen im Hauptbündel des laufenden Prozesses – in der
/// Erweiterung ist das ihr eigenes Bündel. Deshalb nimmt die Erweiterung `Localizable.xcstrings` als Ressource mit.
extension WorkActivity {
  /// Schlüssel `workTime.activity.<raw>` in `Localizable.xcstrings`.
  var titleKey: String { "workTime.activity.\(rawValue)" }

  /// Titel für `Text`.
  var title: LocalizedStringKey { LocalizedStringKey(titleKey) }

  /// Titel als Text (für Diagramme, CSV, Bedienungshilfen).
  var titleText: String { String(localized: String.LocalizationValue(titleKey)) }

  /// Kurzname (`workTime.activity.short.<raw>`, ein Wort wie „Konferenz“) für enge Flächen und Sprache: Widget-Knöpfe,
  /// Siri. Der volle Titel bleibt für Listen, Diagramme und Bedienungshilfen.
  var shortTitleKey: String { "workTime.activity.short.\(rawValue)" }

  var shortTitle: LocalizedStringKey { LocalizedStringKey(shortTitleKey) }

  var shortTitleText: String { String(localized: String.LocalizationValue(shortTitleKey)) }

  var systemImage: String {
    switch self {
    case .teaching: "person.3"
    case .preparation: "book"
    case .grading: "checkmark.circle"
    case .meetings: "person.2"
    case .conversations: "bubble.left.and.bubble.right"
    case .supervision: "eye"
    case .training: "graduationcap"
    case .administration: "folder"
    case .events: "bus"
    case .other: "ellipsis.circle"
    }
  }
}
