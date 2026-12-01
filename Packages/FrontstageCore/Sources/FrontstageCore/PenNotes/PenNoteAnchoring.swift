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
  /// unsicherer Karte (oder ohne Karte) über `index`. `unplaced`: Notizen, die keine Seite finden,
  /// mit Grund (Folie entfernt, Folie ausgeblendet, Seite schon belegt). Sie werden nie gelöscht.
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
}
