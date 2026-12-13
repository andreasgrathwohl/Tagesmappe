import SwiftUI

extension EnvironmentValues {
  /// Schließt die umgebende Anzeige oder Tafel, wenn sie nicht als Sheet oder Vollbild gezeigt, sondern eingebettet
  /// wird. Ohne Wert greift das übliche `dismiss()`.
  ///
  /// Swift-Hinweis: `@Entry` legt Schlüssel und Vorgabewert der Umgebung in einer Zeile an; ein optionaler
  /// Verschluss braucht dafür den ausdrücklichen Vorgabewert `nil`.
  @Entry var closePresentation: (@MainActor () -> Void)? = nil
}
