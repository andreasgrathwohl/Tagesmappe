import SwiftUI

extension Binding where Value: Equatable & Sendable {
  /// Dieselbe Bindung, die aber nur schreibt, wenn sich der Wert wirklich ändert.
  ///
  /// Gebraucht für `MenuBarExtra(isInserted:)` am Mac: SwiftUI setzt bei jeder Aktualisierung der App die
  /// Sichtbarkeit der Menüleisten-Uhr neu, AppKit meldet das per Key-Value-Observing auch bei gleichem Wert, und
  /// SwiftUI schreibt den Wert in die Bindung zurück. Hängt daran `@AppStorage` in der `App`, meldet jeder
  /// Schreibzugriff eine Änderung der UserDefaults, die App wird neu ausgewertet und setzt die Sichtbarkeit wieder:
  /// eine Endlosschleife auf dem Hauptthread, die App hängt gleich beim Start (Mitschnitt vom 2026-12-12).
  /// Ohne Schreibzugriff bei gleichem Wert bricht die Schleife ab; ein echter Wechsel (Lehrkraft nimmt die Uhr mit
  /// ⌘-Ziehen heraus) kommt weiter an.
  ///
  /// Swift-Hinweis: Die Zugriffs-Closures von `Binding(get:set:)` sind `@Sendable`; sie fangen `self` ein, eine
  /// Bindung, die nur bei `Sendable`-Wert selbst `Sendable` ist – daher die Einschränkung `Value: Sendable`.
  func settingOnlyChanges() -> Binding<Value> {
    Binding(
      get: { self.wrappedValue },
      set: { newValue in
        guard newValue != self.wrappedValue else { return }
        self.wrappedValue = newValue
      })
  }
}
