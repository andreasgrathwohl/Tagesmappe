import SwiftUI

/// Bewegung beim Blättern von Tag und Woche (UI-28.11): Der neue Inhalt schiebt sich von der Seite des gedrückten
/// Pfeils herein, der alte zur anderen Seite hinaus. Bei „Bewegung reduzieren“ blendet er nur über (UI-14).
///
/// Swift-Hinweis: `.push(from:)` ist ein eingebauter Übergang (Verschieben plus Überblenden). Er greift, wenn eine
/// Ansicht mit neuer Identität (`.id(…)`) in einer Animation erscheint bzw. verschwindet; ein `ZStack` als Rahmen
/// hält alte und neue Fassung während des Wechsels nebeneinander.
enum PagingMotion {
  /// Kurz und ohne Federn: Blättern ist eine häufige Handlung (UI-14).
  static let animation = Animation.smooth(duration: 0.25)

  static func transition(from edge: Edge, reduceMotion: Bool) -> AnyTransition {
    reduceMotion ? .opacity : .push(from: edge)
  }
}

/// Rahmen für blätterbaren Inhalt: neue Identität je Seite, Übergang mit Richtung. Bewusst ohne Beschnitt: Listen und
/// Detail laufen unter Leisten und die Glasspalte (UI-28.3); ein `.clipped()` schnitte sie an der sicheren Fläche ab.
struct PagingContainer<Page: Hashable, Content: View>: View {
  let page: Page
  let edge: Edge
  let content: () -> Content

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  // Swift-Hinweis: Ausdrücklicher Initialisierer, damit er trotz der privaten Umgebungseigenschaft aus anderen Dateien
  // erreichbar ist; `@ViewBuilder` am Parameter erlaubt die nachgestellte Closure mit mehreren Ansichten.
  init(page: Page, edge: Edge, @ViewBuilder content: @escaping () -> Content) {
    self.page = page
    self.edge = edge
    self.content = content
  }

  var body: some View {
    ZStack {
      content()
        .id(page)
        .transition(PagingMotion.transition(from: edge, reduceMotion: reduceMotion))
    }
  }
}
