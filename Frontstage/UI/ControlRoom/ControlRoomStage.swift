import FrontstageCore
import SwiftUI

/// Was in der Regieansicht an der Stelle des Klassenbilds steht (UI-52): nichts Eigenes, die Tafel oder ein Material.
///
/// Ein Wechsel geht nie an der offenen Tafel oder Anzeige vorbei: `leave(then:)` bittet sie zu schließen, sie sichert
/// ihre Striche und meldet sich mit `didClose(_:)`, erst dann folgt der nächste Schritt. Scheitert das Sichern, bleibt sie
/// stehen, und es geht nichts verloren.
///
/// Swift-Hinweis: `@Observable` zeichnet jede Ansicht neu, die eine der Eigenschaften gelesen hat. Der gemerkte Schritt
/// (`next`) steuert nichts Sichtbares und ist deshalb ausgenommen.
@MainActor @Observable final class ControlRoomStage {
  enum Content: Equatable {
    case viewer(UUID)
    case board(LessonKey)
  }

  private(set) var content: Content?
  /// Stunde, in der `content` geöffnet wurde. Solange etwas offen ist, bleibt die Regieansicht bei ihr: Der Gong nimmt
  /// niemandem die Tafel weg.
  private(set) var hostKey: LessonKey?
  /// Mit „Heute“ verlassen; bis zur Rückkehr steht die Stundenbühne da, obwohl ein Bildschirm verbunden ist.
  var isLeft = false
  /// Zählt hoch, wenn die offene Tafel oder Anzeige schließen soll.
  private(set) var leaveRequest = 0
  /// Inhalt, den „Dunkel“ gerade nicht abdeckt: Frage, Laden und Fehler eines YouTube-Videos stehen nur am Gerät, und
  /// über dem Player darf nichts liegen (FR-26).
  var exemptFromDark: Content?
  /// Gilt nur für das, was wirklich offen ist; eine verspätete Meldung der vorigen Anzeige zählt nicht.
  var isExemptFromDark: Bool { content != nil && exemptFromDark == content }
  @ObservationIgnored private var next: (@MainActor () -> Void)?

  init() {}

  func show(_ new: Content, host: LessonKey) {
    isLeft = false
    guard new != content else { return }
    leave { [weak self] in
      self?.content = new
      self?.hostKey = host
    }
  }

  /// Schließt, was offen ist, und führt danach `next` aus; ist nichts offen, sofort.
  func leave(then next: @escaping @MainActor () -> Void) {
    guard content != nil else {
      next()
      return
    }
    self.next = next
    leaveRequest += 1
  }

  /// Tafel oder Anzeige `closed` hat gesichert und den Bildschirm freigegeben. Kommt die Meldung verspätet (etwa nach der
  /// Übergabe an PowerPoint) und steht längst etwas anderes da, zählt sie nicht: Sonst verschwände die neue Tafel.
  func didClose(_ closed: Content) {
    guard content == closed else { return }
    let step = next
    abandon()
    step?()
  }

  /// Die Regieansicht ist weg (schmale Breite, anderer Bereich); die Ansichten sichern dann selbst beim Verschwinden.
  func abandon() {
    next = nil
    content = nil
    hostKey = nil
    exemptFromDark = nil
  }
}

extension EnvironmentValues {
  /// Aufteilung der Regieansicht; `nil` = Tafel und Anzeige stehen als Vollbild oder Blatt mit eigener Leiste.
  ///
  /// Swift-Hinweis: `@Entry` legt Schlüssel und Vorgabewert der Umgebung in einer Zeile an.
  @Entry var controlRoomMetrics: ControlRoomMetrics? = nil
}

extension View {
  /// Setzt die Ansicht genau auf ein Rechteck der Regieansicht.
  ///
  /// Swift-Hinweis: `offset` verschiebt auch die Tippfläche; Bezug ist die linke obere Ecke des umgebenden `ZStack`.
  func placed(in slot: ControlRoomMetrics.Slot, alignment: Alignment = .center) -> some View {
    frame(width: slot.width, height: slot.height, alignment: alignment)
      .offset(x: slot.x, y: slot.y)
  }
}

/// Bild und Werkzeugzeile an ihren festen Plätzen. Klassenbild, Tafel, Anzeige und Video nutzen dieselbe Form; so springt
/// beim Wechsel nichts.
struct ControlRoomSlots<Picture: View, Tools: View>: View {
  private let metrics: ControlRoomMetrics
  private let picture: Picture
  private let tools: Tools

  init(metrics: ControlRoomMetrics, @ViewBuilder picture: () -> Picture, @ViewBuilder tools: () -> Tools) {
    self.metrics = metrics
    self.picture = picture()
    self.tools = tools()
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      picture
        .frame(width: metrics.picture.width, height: metrics.picture.height)
        .clipped()
        .contentShape(Rectangle())
        .placed(in: metrics.picture)
      tools.placed(in: metrics.tools, alignment: .top)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}
