import SwiftUI

/// Schriftskala (UI-6, UI-28.2, UI-28.8): Größe in Punkt, Gewicht und der Systemstil, an dem Dynamic Type die
/// Größe skaliert. Seit UI-28.2 ist das Gewicht zweites Rangmittel neben der Größe; Grau bleibt ausgeschlossen.
/// Am Mac gilt eine eigene, kleinere Skala (UI-28.8), weil macOS kein Dynamic Type kennt und dort 13 pt der
/// Fließtext ist.
enum TypeScale {
  case detailTitle
  case materialName
  case topic
  case listTitle
  case action
  /// Die große Kapsel „Jetzt · noch 23 Min.“ im Detailkopf (UI-28.1).
  case detailCapsule
  case detailMeta
  case listMeta
  case fileType

  var size: CGFloat {
    #if os(macOS)
      switch self {
      case .detailTitle: 26
      case .materialName, .topic: 15
      case .listTitle, .action, .detailCapsule: 13
      case .detailMeta: 12
      case .listMeta, .fileType: 11
      }
    #else
      switch self {
      case .detailTitle: 34
      case .materialName, .topic: 20
      case .listTitle: 18
      case .action, .detailCapsule: 15
      case .detailMeta, .listMeta: 13
      case .fileType: 11
      }
    #endif
  }

  /// Gewicht je Stufe (UI-28.2): Detailtitel halbfett, Listentitel, Materialnamen und Aktionen mittel, alles
  /// andere normal. Zeiten und Restzeit bekommen „mittel“ an der Stelle selbst (`scaledFont(_:weight:)`).
  var weight: Font.Weight {
    switch self {
    case .detailTitle: .semibold
    case .materialName, .listTitle, .action, .detailCapsule: .medium
    case .topic, .detailMeta, .listMeta, .fileType: .regular
    }
  }

  var textStyle: Font.TextStyle {
    switch self {
    case .detailTitle: .largeTitle
    case .materialName, .topic: .title3
    case .listTitle: .body
    case .action, .detailCapsule: .subheadline
    case .detailMeta, .listMeta: .footnote
    case .fileType: .caption2
    }
  }
}

/// Setzt die Schrift in der Skalagröße, skaliert mit Dynamic Type. Das Schriftdesign bleibt offen und kommt
/// aus dem Kontext (UI-7: `.fontDesign(.rounded)` an der Wurzel).
///
/// Swift-Hinweis: `@ScaledMetric(relativeTo:)` skaliert einen Zahlenwert wie den genannten Textstil; der
/// Stil steht erst im `init` fest, daher wird der Wrapper dort mit `_size = ScaledMetric(...)` gesetzt.
/// `.system(size:weight:)` ohne `design:` lässt das Design offen, sodass `.fontDesign(...)` aus dem Kontext greift.
/// `Font.monospacedDigit()` setzt Tabellenziffern an der Schrift selbst – sie gelten so für jeden Text darunter.
private struct ScaledFontModifier: ViewModifier {
  @ScaledMetric private var size: CGFloat
  private let weight: Font.Weight
  private let tabular: Bool

  init(scale: TypeScale, weight: Font.Weight?, tabular: Bool) {
    _size = ScaledMetric(wrappedValue: scale.size, relativeTo: scale.textStyle)
    self.weight = weight ?? scale.weight
    self.tabular = tabular
  }

  func body(content: Content) -> some View {
    let font = Font.system(size: size, weight: weight)
    content.font(tabular ? font.monospacedDigit() : font)
  }
}

extension View {
  /// Schrift der Stufe `scale`; `weight` überschreibt das Gewicht der Stufe, `tabular` setzt Tabellenziffern
  /// (Uhrzeiten, Restzeit, Kalenderwochen; UI-7, UI-28.2).
  func scaledFont(_ scale: TypeScale, weight: Font.Weight? = nil, tabular: Bool = false) -> some View {
    modifier(ScaledFontModifier(scale: scale, weight: weight, tabular: tabular))
  }
}
