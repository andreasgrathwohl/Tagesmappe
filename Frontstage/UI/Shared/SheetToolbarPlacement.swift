import SwiftUI

extension ToolbarItemPlacement {
  /// Weitere Knöpfe eines Blatts neben „Fertig“ und „Abbrechen“.
  ///
  /// Ein Blatt am Mac hat keine Werkzeugleiste, nur eine Knopfzeile unten: Knöpfe mit `.primaryAction` lässt macOS dort
  /// ersatzlos weg. In der Anzeige fehlten so Blättern, Lösung und Hilfe.
  static var sheetAction: ToolbarItemPlacement {
    #if os(macOS)
      .automatic
    #else
      .primaryAction
    #endif
  }
}
