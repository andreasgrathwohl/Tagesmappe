import SwiftUI

/// Wechsel in einen Bereich der App als Umgebungswert (`showSetup`, `showPreparation`); `RootView` setzt ihn.
///
/// Bewusst ein vergleichbarer Typ statt einer nackten Closure: Closures kann SwiftUI nicht vergleichen und hält sie bei
/// jedem Durchreichen der Umgebung für geändert. Am Mac lief die App dadurch beim Öffnen einer Stunde in eine
/// Endlosschleife (gemessen am 2026-12-29): Der `NavigationStack` mit der Bühne reichte die Umgebung neu durch, `DayView`
/// und `OverviewView` galten deshalb als geändert und bauten den Stapel neu. Gleich ist die Aktion, wenn sie in denselben
/// Bereich führt; die Closure setzt nur die Auswahl des eigenen Fensters und veraltet deshalb nicht.
///
/// Swift-Hinweis: Mit `callAsFunction` lässt sich ein Wert wie eine Funktion aufrufen – `showSetup()` bleibt an allen
/// Stellen gleich (so macht es SwiftUI selbst mit `dismiss()`).
struct ShowSectionAction: Equatable {
  /// Ziel; `nil` ist die Vorgabe ohne `RootView` (Vorschauen, Tests) und tut nichts.
  let section: AppSection?
  private let action: @MainActor () -> Void

  init() {
    section = nil
    action = {}
  }

  init(_ section: AppSection, action: @escaping @MainActor () -> Void) {
    self.section = section
    self.action = action
  }

  @MainActor func callAsFunction() { action() }

  static func == (lhs: ShowSectionAction, rhs: ShowSectionAction) -> Bool { lhs.section == rhs.section }
}

extension EnvironmentValues {
  /// Wechselt in den Bereich „Einrichten“ (z. B. um einen Ordner freizugeben). Setzt `RootView`.
  ///
  /// Swift-Hinweis: `@Entry` legt Schlüssel und Vorgabewert der Umgebung in einer Zeile an.
  @Entry var showSetup = ShowSectionAction()
  /// Wechselt in den Bereich „Vorbereiten“ (Knopf „In der Woche öffnen“ der Übersicht, UI-29.1). Setzt `RootView`.
  @Entry var showPreparation = ShowSectionAction()
}
