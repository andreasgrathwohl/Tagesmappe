import Foundation

/// Fachfarbe der Mac-Oberfläche (UI-29): ein fester Index 0…5 aus dem Fachnamen, abgeleitet statt gespeichert
/// (kein Modellfeld, ADR-0020). Die App ordnet jedem Index eine Farbe zu.
///
/// Vorrangig gilt `index(for:among:)`: die Position des Fachs unter den angezeigten Fächern. So bekommen bis zu sechs
/// Fächer einer Lehrkraft immer verschiedene Farben. Kosten: Kommt ein Fach dazu, können sich Farben verschieben.
/// `index(for:)` ist der Rückfall für ein Fach außerhalb dieser Liste.
public enum SubjectTint {
  /// Anzahl der Fachfarben.
  public static let count = 6

  /// Index der Fachfarbe in `0..<count` aus dem Fachnamen allein.
  ///
  /// Gleiche Fachnamen ergeben auf jedem Gerät und in jeder Sitzung denselben Index: gerechnet wird FNV-1a mit 32 Bit
  /// über den normalisierten UTF-8-Text. `String.hashValue` wäre ungeeignet, weil Swift ihn je Programmstart neu
  /// würfelt. Verschiedene Fächer können denselben Index bekommen (etwa „Mathe“ und „Englisch“).
  public static func index(for subject: String) -> Int {
    var hash: UInt32 = 2_166_136_261
    for byte in normalized(subject).utf8 {
      hash ^= UInt32(byte)
      // Swift-Hinweis: `&*` multipliziert mit Überlauf (modulo 2^32); das normale `*` bräche bei Überlauf ab.
      hash = hash &* 16_777_619
    }
    return Int(hash % UInt32(count))
  }

  /// Index der Fachfarbe als Position von `subject` unter den alphabetisch sortierten, eindeutigen `subjects`
  /// (modulo `count`). Ist `subject` nicht darunter, gilt `index(for:)`.
  public static func index(for subject: String, among subjects: [String]) -> Int {
    let key = normalized(subject)
    // Swift-Hinweis: `Set` entfernt Doppelte; `sorted()` ergibt danach eine feste Reihenfolge.
    let ordered = Set(subjects.map(normalized)).sorted()
    guard let position = ordered.firstIndex(of: key) else { return index(for: subject) }
    return position % count
  }

  /// Getrimmt, klein geschrieben und in Unicode-Normalform C, damit ein zerlegtes „ä“ (a + Trema) dem
  /// zusammengesetzten gleicht.
  static func normalized(_ subject: String) -> String {
    subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().precomposedStringWithCanonicalMapping
  }
}
