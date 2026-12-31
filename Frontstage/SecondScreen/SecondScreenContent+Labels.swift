import FrontstageCore
import SwiftUI

/// Beschriftungen und Symbole der Inhalte des Zweitbildschirms, gemeinsam für die Leiste am iPad, die Regieansicht und
/// die Bedienung am Mac.
extension SecondScreenContent {
  /// Beschriftung im Menü und Name für VoiceOver.
  var titleKey: LocalizedStringKey {
    switch self {
    case .classScreen: "secondScreen.mode.classScreen"
    case .material: "secondScreen.mode.material"
    case .board: "secondScreen.mode.board"
    case .seatingPlan: "secondScreen.mode.seatingPlan"
    case .dark: "secondScreen.mode.dark"
    }
  }

  /// Dieselbe Beschriftung als `LocalizedStringResource`, um daraus einen `String` zu bilden.
  var titleResource: LocalizedStringResource {
    switch self {
    case .classScreen: "secondScreen.mode.classScreen"
    case .material: "secondScreen.mode.material"
    case .board: "secondScreen.mode.board"
    case .seatingPlan: "secondScreen.mode.seatingPlan"
    case .dark: "secondScreen.mode.dark"
    }
  }

  /// Kurzes Wort unter dem Symbol in der runden Leiste (UI-30.2).
  var shortTitleKey: LocalizedStringKey {
    switch self {
    case .classScreen: "secondScreen.short.classScreen"
    case .material: "secondScreen.short.material"
    case .board: "secondScreen.short.board"
    case .seatingPlan: "secondScreen.short.seatingPlan"
    case .dark: "secondScreen.short.dark"
    }
  }

  /// Gehört zum Kauf (FR-13): Ohne Freischaltung bliebe die Fläche der Klasse leer, der Knopf trägt ein Schloss.
  var needsUnlock: Bool { SecondScreenRendering.resolve(self, isUnlocked: false) == .neutral }

  /// SF Symbol des Knopfs in der runden Leiste.
  var symbolName: String {
    switch self {
    case .classScreen: "person.3"
    case .material: "rectangle.on.rectangle"
    case .board: "pencil.tip"
    case .seatingPlan: "rectangle.grid.3x2"
    case .dark: "moon.fill"
    }
  }
}
