/// Ein durchsuchbarer Eintrag des Schnellzugriffs (`QuickAccess`, FR-23.3): Material, Unterrichtsstunde oder Bereich.
public struct QuickAccessEntry<ID: Hashable & Sendable>: Hashable, Sendable {
  public let id: ID
  public let title: String
  public let subtitle: String
  /// Tage bis zum Eintrag: 0 = heute, negativ = vergangen. Einträge ohne Tag nehmen 0.
  public let dayDistance: Int

  public init(id: ID, title: String, subtitle: String, dayDistance: Int = 0) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.dayDistance = dayDistance
  }
}

/// Treffer-Regel des Schnellzugriffs (FR-23.3): Jedes Wort der Eingabe muss am Anfang eines Wortes im Titel oder
/// Untertitel stehen. Groß- und Kleinschreibung, Umlautpunkte, ß und Akzente zählen nicht (`HelpText`).
public enum QuickAccessSearch {
  /// Höchstzahl der Treffer je Gruppe.
  public static let groupLimit = 8

  /// Kennungen der Treffer in dieser Ordnung: je mehr Wörter im Titel stehen, desto weiter vorn; dann der nähere Tag,
  /// bei gleichem Abstand der kommende vor dem vergangenen; sonst die Reihenfolge der Einträge. Ohne ein Wort in der
  /// Eingabe keine Treffer.
  ///
  /// Swift-Hinweis: `<ID>` macht die Funktion generisch – sie arbeitet mit jeder Kennung (UUID, Stunde, Bereich) und
  /// gibt genau diesen Typ zurück.
  public static func matches<ID>(
    for query: String, in entries: [QuickAccessEntry<ID>], limit: Int = QuickAccessSearch.groupLimit
  ) -> [ID] {
    let queryWords = HelpText.words(query)
    guard !queryWords.isEmpty else { return [] }

    var hits: [(rank: [Int], id: ID)] = []
    for (index, entry) in entries.enumerated() {
      let titleWords = HelpText.words(entry.title)
      let subtitleWords = HelpText.words(entry.subtitle)
      var outsideTitle = 0
      var matchesAll = true
      for word in queryWords where !titleWords.contains(where: { $0.hasPrefix(word) }) {
        outsideTitle += 1
        if !subtitleWords.contains(where: { $0.hasPrefix(word) }) {
          matchesAll = false
          break
        }
      }
      guard matchesAll else { continue }
      hits.append(([outsideTitle, abs(entry.dayDistance), entry.dayDistance < 0 ? 1 : 0, index], entry.id))
    }
    // Der Index als letztes Glied macht die Ordnung vollständig: `sorted` ist nicht stabil garantiert.
    return hits.sorted { $0.rank.lexicographicallyPrecedes($1.rank) }.prefix(max(limit, 0)).map(\.id)
  }
}
