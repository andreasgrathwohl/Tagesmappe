import Foundation

/// Eine Notizseite, die keine Seite der Fassung findet – sie wird nie gelöscht, die Oberfläche meldet sie.
public struct UnplacedPenNote: Hashable, Sendable {
  public enum Reason: Hashable, Sendable {
    /// Die Folie gibt es in der Präsentation nicht mehr.
    case slideRemoved
    /// Die Folie gibt es, sie ist ausgeblendet und in der Fassung nicht ausgegeben.
    case slideHidden
    /// Die Seite ist schon von einer anderen Notiz belegt.
    case pageTaken
    /// Zur gezeigten Fassung fehlt die Struktur der Präsentation: Die Notiz trägt eine Folienkennung, ihre Seite ist
    /// unbekannt. Sie erscheint, sobald die Präsentation vollständig geladen ist.
    case structureUnavailable
  }

  public let page: PenNotePage
  public let reason: Reason

  public init(page: PenNotePage, reason: Reason) {
    self.page = page
    self.reason = reason
  }
}

/// Verankert Notizseiten an Seiten der Fassung: bevorzugt über die Folienkennung, sonst über die Seitenzahl.
public enum PenNoteAnchoring {
  /// Seite → Notizseite. Notizen mit `slideID` gehen über die Karte, Notizen ohne `slideID` oder bei
  /// unsicherer Karte über `index`. Ohne Karte (`nil` = Struktur zur Fassung fehlt) werden Notizen mit `slideID`
  /// nicht an ihrem Index gezeigt – der Index ist nach Umsortieren eine andere Folie –, sondern als
  /// `.structureUnavailable` gemeldet. `unplaced`: Notizen, die keine Seite finden, mit Grund (Folie entfernt,
  /// Folie ausgeblendet, Seite schon belegt, Struktur fehlt). Sie werden nie gelöscht.
  public static func resolve(_ pages: [PenNotePage], map: PresentationPageMap?)
    -> (byPage: [Int: PenNotePage], unplaced: [UnplacedPenNote])
  {
    var byPage: [Int: PenNotePage] = [:]
    var unplaced: [UnplacedPenNote] = []
    var byIndex: [PenNotePage] = []

    // Erst die Notizen mit sicherem Folienbezug: sie haben Vorrang vor der Seitenzahl.
    for note in pages {
      if let map, map.isReliable, let slideID = note.slideID {
        if let page = map.page(forSlideID: slideID) {
          if byPage[page] == nil {
            byPage[page] = note
          } else {
            unplaced.append(UnplacedPenNote(page: note, reason: .pageTaken))
          }
        } else {
          let reason: UnplacedPenNote.Reason = map.containsSlide(withID: slideID) ? .slideHidden : .slideRemoved
          unplaced.append(UnplacedPenNote(page: note, reason: reason))
        }
      } else if map == nil, note.slideID != nil {
        unplaced.append(UnplacedPenNote(page: note, reason: .structureUnavailable))
      } else {
        byIndex.append(note)
      }
    }
    for note in byIndex {
      if byPage[note.index] == nil {
        byPage[note.index] = note
      } else {
        unplaced.append(UnplacedPenNote(page: note, reason: .pageTaken))
      }
    }
    return (byPage, unplaced)
  }

  /// Index der Notizseite in der Datei für eine angezeigte Seite: der schon zugeordnete (`assigned`: Seite →
  /// Index), sonst die Seitenzahl, wenn kein Eintrag der Datei sie belegt, sonst der nächste Index nach dem
  /// höchsten belegten. So überschreibt eine neue Notiz nie eine verschobene oder verwaiste Notizseite.
  public static func fileIndex(forPage page: Int, assigned: [Int: Int], usedIndices: Set<Int>) -> Int {
    if let index = assigned[page] { return index }
    let used = usedIndices.union(assigned.values)
    guard used.contains(page) else { return page }
    return (used.max() ?? page) + 1
  }
}
