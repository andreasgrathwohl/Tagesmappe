import Foundation
import OSLog
import SQLite3

/// Schreibt die Datenbankdatei nach dem Einschalten der Verschlüsselung einmal neu: SQLite gibt geleerte Felder nur zur Wiederverwendung
/// frei, der alte lesbare Text stünde sonst weiter in der Datei.
///
/// Nur aufrufen, solange kein Container offen ist, also beim Start der App.
enum StoreCompactor {
  static let pendingKey = "sealing.compactPending"

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "sealing")

  static func compactIfPending(_ url: URL, defaults: UserDefaults = .standard) {
    guard defaults.bool(forKey: pendingKey) else { return }
    // Scheitert es, versucht es der nächste Start noch einmal.
    if compact(url) { defaults.removeObject(forKey: pendingKey) }
  }

  @discardableResult
  static func compact(_ url: URL) -> Bool {
    guard FileManager.default.fileExists(atPath: url.path) else { return true }
    var database: OpaquePointer?
    defer { sqlite3_close(database) }
    guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { return false }
    // Zweimal abgleichen: vorher, damit VACUUM den letzten Stand sieht, danach, damit das Protokoll (`-wal`) geleert wird.
    for statement in ["PRAGMA wal_checkpoint(TRUNCATE)", "VACUUM", "PRAGMA wal_checkpoint(TRUNCATE)"] {
      let code = sqlite3_exec(database, statement, nil, nil, nil)
      guard code == SQLITE_OK else {
        logger.error("Datenbank nicht neu geschrieben (SQLite \(code, privacy: .public))")
        return false
      }
    }
    return true
  }
}
