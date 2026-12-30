import Testing

@testable import FrontstageCore

/// Treffer-Regel des Schnellzugriffs (FR-23.3).
@Suite("QuickAccessSearch (FR-23.3)")
struct QuickAccessSearchTests {
  private func item(_ id: Int, _ title: String, _ subtitle: String = "", days: Int = 0) -> QuickAccessEntry<Int> {
    QuickAccessEntry(id: id, title: title, subtitle: subtitle, dayDistance: days)
  }

  @Test("„8b eng“ findet „8b · Englisch“, die Reihenfolge der Wörter ist egal")
  func wordPrefixes() {
    let entries = [item(1, "8b · Englisch"), item(2, "9c · Englisch"), item(3, "8b · Deutsch")]
    #expect(QuickAccessSearch.matches(for: "8b eng", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "ENG 8B", in: entries) == [1])
  }

  @Test("Nur Wortanfänge zählen, nicht die Wortmitte")
  func onlyPrefixes() {
    let entries = [item(1, "Arbeitsblatt Vokabeln")]
    #expect(QuickAccessSearch.matches(for: "vok", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "blatt", in: entries).isEmpty)
  }

  @Test("Umlautpunkte, ß und Akzente zählen nicht")
  func folding() {
    let entries = [item(1, "Übung Größen"), item(2, "Résumé schreiben")]
    #expect(QuickAccessSearch.matches(for: "ubung", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "grossen", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "Größ", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "resume", in: entries) == [2])
  }

  @Test("Unterstrich, Bindestrich und Punkt trennen Wörter im Dateinamen")
  func fileNames() {
    let entries = [item(1, "Unit3_Test-Vorlage.pdf")]
    #expect(QuickAccessSearch.matches(for: "test", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "vorl", in: entries) == [1])
  }

  @Test("Leere Eingabe, Leerzeichen und reine Satzzeichen ergeben keine Treffer")
  func emptyQuery() {
    let entries = [item(1, "Arbeitsblatt")]
    for query in ["", "   ", "\n", " · "] {
      #expect(QuickAccessSearch.matches(for: query, in: entries).isEmpty)
    }
  }

  @Test("Jedes Wort muss vorkommen, im Titel oder im Untertitel")
  func everyWordCounts() {
    let entries = [item(1, "Arbeitsblatt", "8b · Englisch"), item(2, "Arbeitsblatt", "9c · Deutsch")]
    #expect(QuickAccessSearch.matches(for: "arbeits 8b", in: entries) == [1])
    #expect(QuickAccessSearch.matches(for: "arbeits 7a", in: entries).isEmpty)
  }

  @Test("Titeltreffer stehen vor Untertiteltreffern, auch wenn ihr Tag weiter weg ist")
  func titleBeforeSubtitle() {
    let entries = [item(1, "Folien", "Englisch"), item(2, "Englisch-Test", "8b", days: 20)]
    #expect(QuickAccessSearch.matches(for: "engl", in: entries) == [2, 1])
  }

  @Test("Bei Gleichstand der nähere Tag; gleich weit weg zuerst der kommende, dann die Eingabereihenfolge")
  func nearerDayFirst() {
    let entries = [
      item(1, "Test", days: -5), item(2, "Test", days: 7), item(3, "Test", days: 1), item(4, "Test", days: 5),
      item(5, "Test", days: 5),
    ]
    #expect(QuickAccessSearch.matches(for: "test", in: entries) == [3, 4, 5, 1, 2])
  }

  @Test("Höchstens acht Treffer je Aufruf")
  func limit() {
    let entries = (1...12).map { item($0, "Test", days: $0) }
    #expect(QuickAccessSearch.matches(for: "test", in: entries) == Array(1...8))
    #expect(QuickAccessSearch.matches(for: "test", in: entries, limit: 2) == [1, 2])
  }
}
