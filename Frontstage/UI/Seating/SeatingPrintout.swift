import CoreGraphics
import FrontstageCore
import SwiftUI

/// Ausdruck eines Sitzplans (Nachtrag „Drucken“ zu Teilplan 28): genau eine Seite A4 quer, Schwarz auf Weiß, mit
/// Klasse und Planname, Raum und Datum, Tafel, Tischflächen und Anzeigenamen. Keine Sitzregeln, kein Geschlecht
/// (FR-22.5, FR-22.7). Namen werden nie geloggt.
///
/// Swift-Hinweis: `ImageRenderer` (iOS 16/macOS 13) zeichnet eine SwiftUI-Ansicht in einen `CGContext`; ein
/// PDF-Kontext (`CGContext(consumer:mediaBox:_:)`) macht daraus eine Vektor-Seite. Er ist an den Main Actor gebunden,
/// deshalb ist `SeatingPrintout` `@MainActor`.
@MainActor
struct SeatingPrintout {
  /// A4 quer in Punkt (1/72 Zoll).
  static let pageSize = CGSize(width: 842, height: 595)
  /// Rand je Seite und Platz für Titel und Untertitel, in Punkt auf der Seite.
  fileprivate static let margin: CGFloat = 36
  fileprivate static let headerHeight: CGFloat = 64
  /// Mindestbreite eines Platzes, damit ein Anzeigename lesbar bleibt.
  private static let minimumSeatWidth: CGFloat = 70

  /// PDF mit einer Seite. `layout` und `names` stehen in den Koordinaten, die gedruckt werden: für die Sicht der
  /// Klasse also schon gedreht (`SeatingDisplay(classViewOf:students:)`); `classView` setzt dann die Tafel nach oben.
  static func pdfData(
    title: String, subtitle: String, layout: SeatingLayout, names: [SeatPosition: String], classView: Bool
  ) -> Data {
    let scale = scaleFactor(for: layout)
    let virtualSize = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
    let page = SeatingPrintPage(
      title: title, subtitle: subtitle, layout: layout, names: names, classView: classView, scale: scale
    )
    .frame(width: virtualSize.width, height: virtualSize.height)

    let renderer = ImageRenderer(content: page)
    renderer.proposedSize = ProposedViewSize(virtualSize)
    let data = NSMutableData()
    renderer.render { size, draw in
      var mediaBox = CGRect(origin: .zero, size: pageSize)
      guard let consumer = CGDataConsumer(data: data as CFMutableData),
        let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
      else { return }
      context.beginPDFPage(nil)
      // Große Räume werden auf einer größeren gedachten Seite gezeichnet und hier auf A4 verkleinert.
      let fit = min(pageSize.width / max(size.width, 1), pageSize.height / max(size.height, 1))
      context.translateBy(
        x: (pageSize.width - size.width * fit) / 2, y: (pageSize.height - size.height * fit) / 2)
      context.scaleBy(x: fit, y: fit)
      draw(context)
      context.endPDFPage()
      context.closePDF()
    }
    return data as Data
  }

  /// Titel „8b – Sitzplan“.
  static func title(className: String, planName: String) -> String {
    [className, planName].filter { !$0.isEmpty }.joined(separator: " – ")
  }

  /// Untertitel: Raum (falls vorhanden) und Datum.
  static func subtitle(roomName: String?, date: Date = .now) -> String {
    let room = roomName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let day = date.formatted(date: .long, time: .omitted)
    return room.isEmpty ? day : "\(room) · \(day)"
  }

  /// 1, wenn der Raum bei `minimumSeatWidth` je Platz auf A4 passt; sonst so groß, dass er passt (die Seite wird
  /// dann größer gezeichnet und beim Schreiben ins PDF verkleinert).
  static func scaleFactor(for layout: SeatingLayout) -> CGFloat {
    let needed = SeatingGridView.minimumSize(of: layout, minimumSeatWidth: minimumSeatWidth)
    let available = CGSize(
      width: pageSize.width - 2 * margin, height: pageSize.height - 2 * margin - headerHeight)
    return max(1, needed.width / available.width, needed.height / available.height)
  }
}

/// Die gedruckte Seite; Schrift und Ränder wachsen mit `scale`, damit sie nach dem Verkleinern gleich groß sind.
private struct SeatingPrintPage: View {
  let title: String
  let subtitle: String
  let layout: SeatingLayout
  let names: [SeatPosition: String]
  let classView: Bool
  let scale: CGFloat

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 4 * scale) {
        Text(verbatim: title)
          .font(.system(size: 20 * scale, weight: .semibold))
        Text(verbatim: subtitle)
          .font(.system(size: 12 * scale))
      }
      .lineLimit(1)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .frame(height: SeatingPrintout.headerHeight * scale, alignment: .topLeading)
      SeatingGridView(layout: layout, names: names, boardAtTop: classView, isPrintout: true)
    }
    .foregroundStyle(.black)
    .padding(SeatingPrintout.margin * scale)
    .background(Color.white)
    .environment(\.colorScheme, .light)
  }
}
