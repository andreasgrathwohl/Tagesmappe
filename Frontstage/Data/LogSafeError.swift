import Foundation

/// Beschreibt einen Fehler für das Protokoll, ohne Inhalte preiszugeben (ADR-0021, FR-22.7).
///
/// Ein SwiftData- oder Core-Data-Fehler kann im `userInfo` das betroffene Objekt samt Attributwerten tragen
/// (etwa den Anzeigenamen eines Schülers); `String(describing:)` und `localizedDescription` gäben das wörtlich
/// ins öffentliche Protokoll. Hier kommt nur Unbedenkliches heraus:
/// - eigene Fehler-Enums: Typ und Fallname, ohne zugehörige Werte (`RemoteDataFolderError.preconditionFailed`),
/// - alle anderen Fehler: Domain und Code (`NSCocoaErrorDomain 1570`) – nie `userInfo`, nie `localizedDescription`.
enum LogSafeError {
  static func describe(_ error: any Error) -> String {
    let typeName = String(describing: type(of: error))
    // Swift-Hinweis: `Mirror` liest die Struktur eines Werts. Bei einem Enum-Fall mit zugehörigen Werten hat er
    // genau ein Kind, dessen Beschriftung der Fallname ist; die Werte selbst werden hier nie gelesen.
    let mirror = Mirror(reflecting: error)
    if mirror.displayStyle == .enum {
      if let label = mirror.children.first?.label { return "\(typeName).\(label)" }
      // Fall ohne Werte: `String(describing:)` ergibt den Fallnamen – aber nur, solange der Typ keine eigene
      // Beschreibung mitbringt (die könnte beliebigen Text enthalten). Sonst genügt der Typname.
      if !(error is CustomStringConvertible), !(error is CustomDebugStringConvertible),
        !(error is TextOutputStreamable)
      {
        return "\(typeName).\(String(describing: error))"
      }
      return typeName
    }
    // Swift-Hinweis: Jeder Fehler lässt sich als `NSError` lesen; Swift-Typen bekommen dabei ihren Typnamen als
    // Domain. `userInfo` und `localizedDescription` werden bewusst nicht angefasst.
    let nsError = error as NSError
    return "\(nsError.domain) \(nsError.code)"
  }
}
