import Foundation

/// Fachfarbe der Mac-Oberfläche (UI-29): ein fester Index 0…5 aus dem Fachnamen, abgeleitet statt gespeichert
/// (kein Modellfeld, ADR-0020). Die App ordnet jedem Index eine Farbe zu.
///
/// Gleiche Fachnamen ergeben auf jedem Gerät und in jeder Sitzung denselben Index: gerechnet wird FNV-1a mit 32 Bit
/// über den klein geschriebenen, getrimmten UTF-8-Text. `String.hashValue` wäre ungeeignet, weil Swift ihn je
/// Programmstart neu würfelt.
public enum SubjectTint {
  /// Anzahl der Fachfarben.
  public static let count = 6

  /// Index der Fachfarbe in `0..<count`.
  public static func index(for subject: String) -> Int {
    let normalized = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var hash: UInt32 = 2_166_136_261
    for byte in normalized.utf8 {
      hash ^= UInt32(byte)
      // Swift-Hinweis: `&*` multipliziert mit Überlauf (modulo 2^32); das normale `*` bräche bei Überlauf ab.
      hash = hash &* 16_777_619
    }
    return Int(hash % UInt32(count))
  }
}
