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
    /// Folien und Seiten passen nicht zusammen (unsichere Karte): Die Notiz trägt eine Folienkennung, ihre Seite ist
    /// unbekannt. Sie erscheint, sobald Folien und Seiten wieder zusammenpassen.
    case slidesMismatch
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
  /// Seite → Notizseite. Notizen mit `slideID` gehen über die Karte, Notizen ohne `slideID` über `index`.
  /// Ohne sichere Karte werden Notizen mit `slideID` nie an ihrem Index gezeigt – der Index ist nach Umsortieren eine
  /// andere Folie –, sondern zurückgehalten: ohne Karte (Struktur zur Fassung fehlt) als `.structureUnavailable`, bei
  /// unsicherer Karte als `.slidesMismatch`. `unplaced`: Notizen, die keine Seite finden, mit Grund. Sie werden nie
  /// gelöscht.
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
      } else if note.slideID != nil {
        unplaced.append(UnplacedPenNote(page: note, reason: map == nil ? .structureUnavailable : .slidesMismatch))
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

  /// Wohin ein Strich auf der angezeigten Seite `page` geschrieben wird (`assigned`: Seite → Index der Datei,
  /// `pages`: Notizseiten der Datei).
  ///
  /// In eine Notizseite mit `slideID` wird nur geschrieben, wenn die Karte sicher ist und die Folie der Seite genau
  /// diese Kennung hat. Sonst bekommt der Strich eine Notizseite ohne Kennung unter dem Index `page` (damit er auch
  /// ohne Karte auf seiner Seite erscheint). Belegt dort eine Notiz mit `slideID`, muss sie umziehen (`relocate` =
  /// ihr bisheriger Index): Ihr Index ist nur Rückfall, gefunden wird sie über die Kennung. Den Zielindex bestimmt erst
  /// `PenNoteFile.merged(…moves:)` gegen den Plattenstand. Belegt dort eine Notiz ohne Kennung (deren Index ihre
  /// Bedeutung ist), weicht der Strich auf einen freien Index aus.
  public static func placement(
    forPage page: Int, assigned: [Int: Int], pages: [PenNotePage], map: PresentationPageMap?
  ) -> (index: Int, slideID: Int?, relocate: Int?) {
    let sureSlideID = map.flatMap { $0.isReliable ? $0.slide(forPage: page)?.slideID : nil }
    if let index = assigned[page] {
      let note = pages.first { $0.index == index }
      if note?.slideID == nil || note?.slideID == sureSlideID {
        return (index, sureSlideID, nil)
      }
    }
    let used = Set(pages.map(\.index)).union(assigned.values)
    let free = (used.max() ?? page) + 1
    guard let occupant = pages.first(where: { $0.index == page }) else { return (page, sureSlideID, nil) }
    if occupant.slideID != nil, occupant.slideID != sureSlideID {
      return (page, sureSlideID, page)
    }
    return (free, sureSlideID, nil)
  }
}
