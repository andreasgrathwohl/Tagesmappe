import Foundation

/// Wann der Start die Datenbankdateien neu schreibt (`StoreCompactor`).
enum CompactionSchedule {
  /// Seit wann dieses Gerät verschlüsselt schreibt.
  static let sealingSinceKey = "sealing.since"
  private static let lastCompactedKey = "sealing.lastCompacted"
  private static let day: TimeInterval = 86_400

  /// Ein Gerät, das die verschlüsselten Datensätze fertig über iCloud bekommt, stellt selbst nichts um; die alten lesbaren Seiten stehen
  /// trotzdem in seiner Datei, und der Import kann Tage dauern. Deshalb schreibt es die Datei zwei Wochen lang höchstens täglich neu.
  static func noteSealing(defaults: UserDefaults = .standard, now: Date = .now) {
    if defaults.object(forKey: sealingSinceKey) == nil {
      defaults.set(now.timeIntervalSinceReferenceDate, forKey: sealingSinceKey)
      defaults.set(true, forKey: DataStore.compactPendingKey)
    }
  }

  static func isDue(defaults: UserDefaults, now: Date = .now) -> Bool {
    if defaults.bool(forKey: DataStore.compactPendingKey) { return true }
    guard defaults.object(forKey: sealingSinceKey) != nil else { return false }
    let time = now.timeIntervalSinceReferenceDate
    return time - defaults.double(forKey: sealingSinceKey) < 14 * day && time - defaults.double(forKey: lastCompactedKey) > day
  }

  static func noteCompacted(defaults: UserDefaults, now: Date = .now) {
    defaults.removeObject(forKey: DataStore.compactPendingKey)
    defaults.set(now.timeIntervalSinceReferenceDate, forKey: lastCompactedKey)
  }
}
