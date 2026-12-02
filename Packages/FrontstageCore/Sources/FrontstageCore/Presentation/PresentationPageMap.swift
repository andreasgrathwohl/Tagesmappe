import Foundation

/// Zuordnung der Seiten der Fassung (PDF) zu den Folien (FR-6.5).
///
/// Die Fassung weiß nicht, ob ausgeblendete Folien mit ausgegeben wurden. Stimmt die Seitenzahl mit der
/// Zahl aller Folien überein, gilt „alle“; mit der Zahl der sichtbaren, gilt „nur sichtbare“. Passt
/// keines von beiden, ist die Zuordnung unsicher und die Notizen hängen weiter an der Seitenzahl.
/// Seiten sind 0-basiert wie `PenNotePage.index`.
public struct PresentationPageMap: Hashable, Sendable {
  public enum Basis: Sendable {
    case allSlides, visibleSlides, pageIndex
  }

  public let basis: Basis
  public let pageCount: Int
  /// Folien in Seitenreihenfolge; bei `.pageIndex` leer.
  private let pageSlides: [PresentationSlide]
  /// Kennungen aller Folien der Struktur, auch ausgeblendeter.
  private let knownSlideIDs: Set<Int>

  public init(pageCount: Int, structure: PresentationStructure) {
    self.pageCount = pageCount
    knownSlideIDs = Set(structure.slides.map(\.slideID))
    let visible = structure.slides.filter { !$0.isHidden }
    // Ohne ausgeblendete Folien sind beide Lesarten gleich; „alle“ gewinnt.
    if pageCount == structure.slides.count {
      basis = .allSlides
      pageSlides = structure.slides
    } else if pageCount == visible.count {
      basis = .visibleSlides
      pageSlides = visible
    } else {
      basis = .pageIndex
      pageSlides = []
    }
  }

  public var isReliable: Bool { basis != .pageIndex }

  /// Folie der Seite; `nil` bei unsicherer Zuordnung oder außerhalb der Seiten.
  public func slide(forPage page: Int) -> PresentationSlide? {
    pageSlides.indices.contains(page) ? pageSlides[page] : nil
  }

  /// Gibt es die Folie in der Präsentation (auch ausgeblendet)?
  public func containsSlide(withID id: Int) -> Bool { knownSlideIDs.contains(id) }

  /// Seite der Folie; `nil` bei unsicherer Zuordnung, unbekannter oder (bei „nur sichtbare“) ausgeblendeter Folie.
  public func page(forSlideID id: Int) -> Int? {
    pageSlides.firstIndex(where: { $0.slideID == id })
  }
}
