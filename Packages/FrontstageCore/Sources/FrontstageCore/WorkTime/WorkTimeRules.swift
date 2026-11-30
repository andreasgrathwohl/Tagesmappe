import Foundation

/// Regeln für Arbeitszeit-Einträge, ohne Uhr und ohne Speicher.
public enum WorkTimeRules {
  /// Ab dieser Laufzeit (10 h) fragt die App, ob das Stoppen vergessen wurde.
  public static let forgottenThreshold: TimeInterval = 36_000

  /// Läuft und länger als die Schwelle.
  public static func isProbablyForgotten(_ entry: WorkTimeEntry, now: Date) -> Bool {
    entry.isRunning && entry.duration(now: now) > forgottenThreshold
  }

  /// Ohne Ende gültig; sonst muss das Ende nach dem Beginn liegen.
  public static func isValid(start: Date, end: Date?) -> Bool {
    guard let end else { return true }
    return end > start
  }

  /// Ids der anderen Einträge, die sich zeitlich mit `entry` überschneiden (Berührung am Rand
  /// zählt nicht). Laufende Einträge enden für den Vergleich bei `now`.
  public static func overlapping(
    _ entry: WorkTimeEntry, in others: [WorkTimeEntry], now: Date
  ) -> [UUID] {
    let aEnd = entry.end ?? now
    return others.filter { other in
      other.id != entry.id && other.start < aEnd && entry.start < (other.end ?? now)
    }.map(\.id)
  }
}
