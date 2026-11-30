import FrontstageCore
import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// Darstellung einer Tätigkeit (UI-18): Titel, Symbol und feste Farbe.
///
/// Farben nach dem `dataviz`-Vorgehen: Die acht Tätigkeiten zwischen Unterricht und Sonstiges tragen die acht
/// kategorialen Plätze der geprüften Standardpalette in fester Reihenfolge (hell und dunkel je eigene Stufe,
/// gegen den warmen Grund geprüft). Unterricht trägt den Akzent (UI-18), Sonstiges ein warmes Grau – „Sonstiges“
/// ist der Sammelplatz, keine neunte Farbe. Farbe steht nie allein: immer mit dem Wort, in fester Reihenfolge.
///
/// Hell nachgedunkelt (HIG-Gutachten M-9): Orange, Aqua, Gelb und Magenta lagen als Grafikelement unter 3:1
/// (WCAG 1.4.11) gegen Weiß und die hellen Grundtöne (Gelb `#F2A600` nur 2,0:1). Sie behalten Farbton und
/// Sättigung der Palette (HLS), nur die Helligkeit ist so weit gesenkt, dass jeder Platz gegen `#FFFFFF`,
/// `#FBF8F2`, `#F7F9FC` und `#F6F9F9` mindestens 3:1 erreicht. Die dunklen Stufen erfüllen das bereits
/// (≥ 5:1 gegen alle dunklen Grundtöne) und bleiben.
extension WorkActivity {
  /// Schlüssel `workTime.activity.<raw>` in `Localizable.xcstrings`.
  var titleKey: String { "workTime.activity.\(rawValue)" }

  /// Titel für `Text`.
  var title: LocalizedStringKey { LocalizedStringKey(titleKey) }

  /// Titel als Text (für Diagramme, CSV, Bedienungshilfen).
  var titleText: String { String(localized: String.LocalizationValue(titleKey)) }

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

  /// Feste Farbe der Tätigkeit; Unterricht folgt dem Akzent des Erscheinungsbilds.
  func color(_ style: ThemeStyle) -> Color {
    switch self {
    case .teaching: style.accent
    case .preparation: WorkActivityColor.dynamic(light: 0x257DE0, dark: 0x338CED)  // Platz 1 Blau
    case .grading: WorkActivityColor.dynamic(light: 0xF36218, dark: 0xE76624)  // Platz 2 Orange (hell vorher 0xF47230)
    case .meetings: WorkActivityColor.dynamic(light: 0x00A182, dark: 0x00A888)  // Platz 3 Aqua (hell vorher 0x00B894)
    case .conversations: WorkActivityColor.dynamic(light: 0xBF8300, dark: 0xD28E05)  // Platz 4 Gelb (hell vorher 0xF2A600)
    case .supervision: WorkActivityColor.dynamic(light: 0xEA5F98, dark: 0xE24D8B)  // Platz 5 Magenta (hell vorher 0xEE7FAC)
    case .training: WorkActivityColor.dynamic(light: 0x008A17, dark: 0x0AAC23)  // Platz 6 Grün
    case .administration: WorkActivityColor.dynamic(light: 0x6A4CE2, dark: 0x9887EF)  // Platz 7 Violett
    case .events: WorkActivityColor.dynamic(light: 0xEC4647, dark: 0xEB6263)  // Platz 8 Rot
    case .other: WorkActivityColor.dynamic(light: 0x857B70, dark: 0x998F84)  // warmes Grau
    }
  }
}

/// Feste Farben mit eigener Stufe für hell und dunkel.
enum WorkActivityColor {
  /// Swift-Hinweis: Wie in `ThemeStyle` eine dynamische Farbe – das System fragt bei jedem Wechsel von hell und
  /// dunkel neu nach; die Closure fängt nur zwei Zahlen ein und ist damit `Sendable`.
  static func dynamic(light: UInt32, dark: UInt32) -> Color {
    #if canImport(UIKit)
      return Color(
        uiColor: UIColor { traits in
          let hex = traits.userInterfaceStyle == .dark ? dark : light
          return UIColor(red: red(hex), green: green(hex), blue: blue(hex), alpha: 1)
        })
    #else
      return Color(
        nsColor: NSColor(name: nil) { appearance in
          let match = appearance.bestMatch(from: [.aqua, .darkAqua])
          let hex = match == .darkAqua ? dark : light
          return NSColor(srgbRed: red(hex), green: green(hex), blue: blue(hex), alpha: 1)
        })
    #endif
  }

  private static func red(_ hex: UInt32) -> CGFloat { CGFloat((hex >> 16) & 0xFF) / 255 }
  private static func green(_ hex: UInt32) -> CGFloat { CGFloat((hex >> 8) & 0xFF) / 255 }
  private static func blue(_ hex: UInt32) -> CGFloat { CGFloat(hex & 0xFF) / 255 }
}
