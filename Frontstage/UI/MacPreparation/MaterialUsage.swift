import Foundation
import FrontstageCore

/// „Wo ist die Datei schon verwendet?“ im Materialregal (UI-29.3). Plattformneutral und ohne SwiftData, damit der
/// Test im Testziel läuft; die Ansicht reicht nur die Paare aus Stundenschlüssel und Verweis herein.
enum MaterialUsage {
  /// Zuordnung `locationKey → Stunden` (nach Datum, dann Schlüsseltext sortiert). Verglichen wird über
  /// `MaterialReference.locationKey`, wie bei „dieselbe Datei“ in `DataStore.assign`.
  static func make(links: [(key: LessonKey, reference: MaterialReference)]) -> [String: [LessonKey]] {
    var result: [String: [LessonKey]] = [:]
    for link in links {
      let location = link.reference.locationKey
      // Dieselbe Stunde nur einmal je Ort.
      if result[location]?.contains(link.key) == true { continue }
      result[location, default: []].append(link.key)
    }
    return result.mapValues { keys in
      keys.sorted { lhs, rhs in
        lhs.date != rhs.date ? lhs.date < rhs.date : lhs.storageText < rhs.storageText
      }
    }
  }

  /// Anzeige einer Zeile: höchstens `limit` Namen („8b Mathe“), der Rest als Zahl. Mehrere Stunden derselben Klasse
  /// und desselben Fachs (andere Tage) zählen einmal.
  struct Summary: Equatable {
    let names: [String]
    let more: Int
  }

  static func summary(_ keys: [LessonKey], limit: Int = 2) -> Summary? {
    var seen = Set<String>()
    var labels: [String] = []
    for key in keys {
      let id = key.schoolClass.normalized + "|" + key.subject.normalized
      if seen.insert(id).inserted { labels.append(label(key)) }
    }
    guard !labels.isEmpty else { return nil }
    return Summary(names: Array(labels.prefix(limit)), more: max(labels.count - limit, 0))
  }

  /// „8b Mathe“. Das Fach im Schlüssel ist klein geschrieben (siehe `LessonKey.init?(storageText:)`), daher
  /// der erste Buchstabe groß.
  private static func label(_ key: LessonKey) -> String {
    let subject = key.subject.display
    return key.schoolClass.normalized + " " + subject.prefix(1).uppercased() + subject.dropFirst()
  }
}

/// Pfad der aktuellen Regal-Ansicht in einer Zeile: „Unterricht“ bzw. „OneDrive › Ordner › Unterordner“ (UI-29.3).
enum MaterialShelfPath {
  static func text(root: String, folders: [String]) -> String {
    ([root] + folders).joined(separator: " › ")
  }
}
