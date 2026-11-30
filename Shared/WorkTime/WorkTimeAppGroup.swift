import Foundation
import FrontstageCore

/// Zugriff auf den Schnappschuss der Arbeitszeit in der App-Gruppe (FR-20.7, ADR-0018): Die App schreibt, Widget
/// und Live-Aktivität lesen. Liegt in `Shared/` und wird in App und Erweiterungen übersetzt.
///
/// Die Gruppenkennung steht im Info.plist-Schlüssel `FrontstageAppGroup` (Build-Einstellung `APP_GROUP_ID`). Fehlt
/// sie oder ist sie nicht aufgelöst, liest `readSnapshot()` `nil` und `write(_:)` tut nichts – nie ein Absturz.
///
/// Swift-Hinweis: `UserDefaults(suiteName:)` öffnet die gemeinsamen Einstellungen der App-Gruppe. Ohne passendes
/// Entitlement liefert es trotzdem ein Objekt, das dann nur im eigenen Prozess gilt; das Widget sieht dann eben
/// keinen Schnappschuss und zeigt „Öffne Frontstage einmal“.
struct WorkTimeAppGroup {
  /// Schlüssel im Info.plist von App und Erweiterungen.
  static let infoKey = "FrontstageAppGroup"

  private let defaults: UserDefaults?

  /// Gruppe aus dem Info.plist von `bundle`.
  init(bundle: Bundle = .main) {
    let identifier = bundle.object(forInfoDictionaryKey: Self.infoKey) as? String
    self.init(defaults: Self.groupIdentifier(identifier).flatMap { UserDefaults(suiteName: $0) })
  }

  /// Für Tests: eigene `UserDefaults`; `nil` steht für „keine App-Gruppe“.
  init(defaults: UserDefaults?) {
    self.defaults = defaults
  }

  /// `nil` bei fehlendem, leerem oder nicht aufgelöstem Wert (`$(APP_GROUP_ID)` wörtlich).
  static func groupIdentifier(_ raw: String?) -> String? {
    guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty,
      !trimmed.contains("$(")
    else { return nil }
    return trimmed
  }

  /// Der zuletzt geschriebene Schnappschuss; `nil` ohne Gruppe, ohne Daten oder bei unlesbaren Daten.
  func readSnapshot() -> WorkTimeSnapshot? {
    WorkTimeSnapshot.decoded(from: defaults?.data(forKey: WorkTimeSnapshot.defaultsKey))
  }

  /// Schreibt den Schnappschuss; ohne Gruppe nichts.
  func write(_ snapshot: WorkTimeSnapshot) {
    guard let defaults, let data = try? snapshot.encoded() else { return }
    defaults.set(data, forKey: WorkTimeSnapshot.defaultsKey)
  }
}
