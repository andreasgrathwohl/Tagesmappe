import Foundation

/// Verankert Notizseiten an Seiten der Fassung: bevorzugt über die Folienkennung, sonst über die Seitenzahl.
public enum PenNoteAnchoring {
  /// Seite → Notizseite. Notizen mit `slideID` gehen über die Karte, Notizen ohne `slideID` oder bei
  /// unsicherer Karte (oder ohne Karte) über `index`. `orphans`: Notizen, die keine Seite finden –
  /// Folie gelöscht, in der Fassung nicht ausgegeben oder Seite schon belegt. Sie werden nie gelöscht.
  public static func resolve(_ pages: [PenNotePage], map: PresentationPageMap?)
    -> (byPage: [Int: PenNotePage], orphans: [PenNotePage])
  {
    var byPage: [Int: PenNotePage] = [:]
    var orphans: [PenNotePage] = []
    var byIndex: [PenNotePage] = []

    // Erst die Notizen mit sicherem Folienbezug: sie haben Vorrang vor der Seitenzahl.
    for note in pages {
      if let map, map.isReliable, let slideID = note.slideID {
        if let page = map.page(forSlideID: slideID), byPage[page] == nil {
          byPage[page] = note
        } else {
          orphans.append(note)
        }
      } else {
        byIndex.append(note)
      }
    }
    for note in byIndex {
      if byPage[note.index] == nil {
        byPage[note.index] = note
      } else {
        orphans.append(note)
      }
    }
    return (byPage, orphans)
  }
}
