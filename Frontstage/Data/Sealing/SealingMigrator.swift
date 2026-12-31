import Foundation
import FrontstageCore
import SwiftData

/// Verschlüsselt, was noch lesbar gespeichert ist (ADR-0031): einmal beim Einschalten, danach immer dann, wenn ein Gerät mit einer älteren
/// Version noch Lesbares geliefert hat.
///
/// Jeder Schritt speichert für sich. Wird die App dazwischen beendet, bleibt ein gemischter Bestand, der vollständig lesbar ist; der
/// nächste Aufruf macht dort weiter.
extension DataStore {
  static let sealingBatchSize = 200
  /// Beim nächsten Start die Datenbankdateien neu schreiben (`StoreCompactor`).
  nonisolated static let compactPendingKey = "sealing.compactPending"

  /// Anzahl der Datensätze, die noch Lesbares tragen.
  func unsealedRecordCount() throws -> Int {
    guard vault.isSealing else { return 0 }
    var count = 0
    for type in SealedRecords.types { count += try unsealedCount(type) }
    return count
  }

  /// Verschlüsselt höchstens `limit` Datensätze und speichert; Rückgabe: wie viele es waren (0 = fertig).
  ///
  /// `rekeying: false` lässt liegen, was mit einem anderen bekannten Schlüssel verschlüsselt ist. So antwortet eine Fernänderung nie mit
  /// dem Umschreiben: Zwei Geräte, die verschiedene Schlüssel für den älteren halten, trieben sich sonst endlos gegenseitig an.
  @discardableResult
  func sealRemaining(limit: Int = DataStore.sealingBatchSize, rekeying: Bool = true) throws -> Int {
    guard vault.isSealing else { return 0 }
    var sealed = 0
    for type in SealedRecords.types where sealed < limit {
      sealed += try seal(type, limit: limit - sealed, rekeying: rekeying)
    }
    if sealed > 0 {
      try saveAndBump()
      UserDefaults.standard.set(true, forKey: Self.compactPendingKey)
    }
    CompactionSchedule.noteSealing()
    return sealed
  }

  /// Alles verschlüsseln, in Schritten, damit die Oberfläche dazwischen zeichnen kann. `progress` läuft von 0 bis 1.
  func sealEverything(progress: @MainActor (Double) -> Void) async throws {
    let total = try unsealedRecordCount()
    var done = 0
    progress(0)
    while true {
      try Task.checkCancellation()
      let count = try sealRemaining()
      if count == 0 { break }
      done += count
      progress(min(1, Double(done) / Double(max(total, 1))))
      await Task.yield()
    }
    progress(1)
  }

  private func unsealedCount<Record: SealedRecord>(_ type: Record.Type) throws -> Int {
    try modelContext.fetchReadable(FetchDescriptor<Record>()).count { $0.needsSealing() }
  }

  private func seal<Record: SealedRecord>(_ type: Record.Type, limit: Int, rekeying: Bool) throws -> Int {
    let open = try modelContext.fetchReadable(FetchDescriptor<Record>()).filter { $0.needsSealing(rekeying: rekeying) }.prefix(limit)
    for record in open { try record.sealIfNeeded(with: vault) }
    return open.count
  }
}
