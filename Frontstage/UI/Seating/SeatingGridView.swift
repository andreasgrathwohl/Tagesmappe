import FrontstageCore
import SwiftUI

/// Das Raster eines Sitzplans (UI-24, UI-24.1), im Editor, im Blatt der Stunde und am Zweitbildschirm.
///
/// Gezeichnet wird Reihe 0 (vorne) unten, darunter die Leiste „Tafel“: die Lehrersicht. Für die Sicht der Klasse
/// bekommt die Ansicht den gedrehten Aufbau (`SeatingLayout.rotated()`) und `boardAtTop`; vorne steht dann oben,
/// links und rechts sind getauscht. Spalten ohne Platz sind im Belegen schmale Gänge, im „Aufbau“ volle Zellen.
/// Jeder Tisch (`SeatingLayout.tableList`) ist eine zusammenhängende Fläche hinter seinen Plätzen.
struct SeatingGridView: View {
  let layout: SeatingLayout
  /// Anzeigename je belegtem Platz (in den Koordinaten von `layout`).
  let names: [SeatPosition: String]
  var boardAtTop = false
  /// „Aufbau“: Zellen ohne Platz zeigen einen gestrichelten Rahmen und sind tippbar.
  var showsEmptyCells = false
  var selection: SeatPosition?
  /// Plätze mit verletzter Sitzregel (Symbol in Signalfarbe, UI-11).
  var flagged: Set<SeatPosition> = []
  /// Zweitbildschirm: Namen so groß, wie die Kachel zulässt; „frei“ entfällt.
  var largeNames = false
  var onTap: ((SeatPosition) -> Void)?

  @Environment(\.themeStyle) private var theme

  private static let seatSpacing: CGFloat = 2
  private static let aisleWidth: CGFloat = 16
  private static let rowSpacing: CGFloat = 10
  /// Mindestgröße eines Platzes, Breite und Höhe (HIG: 44 × 44 pt).
  private static let minimumTarget: CGFloat = 44

  var body: some View {
    GeometryReader { proxy in
      let metrics = Metrics(
        layout: layout, size: proxy.size, compactAisles: !showsEmptyCells, boardHeight: boardHeight)
      // Passt der Raum nicht bei 44 pt je Platz (HIG-Mindestziel), wird gescrollt statt verkleinert.
      ScrollView([.horizontal, .vertical]) {
        VStack(spacing: Self.rowSpacing) {
          if boardAtTop { board }
          // Hinterste Reihe oben, Reihe 0 unten. Die Tischflächen liegen als Hintergrund hinter den Reihen.
          VStack(spacing: Self.rowSpacing) {
            ForEach(Array((0..<layout.rowCount).reversed()), id: \.self) { row in
              HStack(spacing: Self.seatSpacing) {
                ForEach(0..<layout.columnCount, id: \.self) { column in
                  cell(SeatPosition(row: row, column: column), metrics: metrics)
                    .frame(width: metrics.columnWidths[column], height: metrics.cellHeight)
                }
              }
            }
          }
          .background(alignment: .topLeading) { tableSurfaces(metrics: metrics) }
          if !boardAtTop { board }
        }
        .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
    }
  }

  private var boardHeight: CGFloat { largeNames ? 44 : 28 }

  private var board: some View {
    // Beschriftung in Textfarbe, nicht in Grau (UI-28.2); die Fläche trägt die Haarlinie.
    Text("seating.board")
      .font(largeNames ? .title2.weight(.semibold) : .footnote.weight(.semibold))
      .foregroundStyle(theme.text)
      .frame(maxWidth: .infinity, minHeight: boardHeight, maxHeight: boardHeight)
      .background(theme.hairline.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
      .accessibilityAddTraits(.isHeader)
  }

  /// Je Tisch eine Fläche in der Tischfarbe (UI-24) hinter seinen Plätzen: Doppeltisch über zwei Zellen, an den
  /// Seiten eines U senkrecht über zwei Reihen, Gruppe über 2 × 2 bzw. 2 × 3. Jede Fläche ist um `tableInset`
  /// eingezogen, so bleibt zwischen zwei angrenzenden Tischen ein sichtbarer Spalt. Innerhalb eines Tisches
  /// trennen feine Linien die Plätze.
  ///
  /// Swift-Hinweis: Die Flächen liegen per `.background(alignment: .topLeading)` hinter dem Reihenblock und werden
  /// mit `offset` an die aus `Metrics` berechneten Zellrahmen gesetzt; sie nehmen keinen Platz im Layout ein und
  /// fangen keine Tipps ab (`allowsHitTesting(false)`), die Plätze bleiben die Knöpfe.
  private func tableSurfaces(metrics: Metrics) -> some View {
    let tables = layout.tableList.filter { !$0.seats.isEmpty }
    return ZStack(alignment: .topLeading) {
      ForEach(tables, id: \.self) { table in
        let rect = surfaceRect(table, metrics: metrics)
        RoundedRectangle(cornerRadius: 10)
          .fill(theme.accentTint)
          .frame(width: rect.width, height: rect.height)
          .offset(x: rect.minX, y: rect.minY)
      }
      seatDividers(tables, metrics: metrics)
        .fill(theme.hairline)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  /// Einzug jeder Tischfläche je Seite; zusammen mit dem Platzabstand der Spalt zwischen zwei Tischen.
  private static let tableInset: CGFloat = 1.5

  /// Rahmen einer Zelle im Reihenblock (Ursprung oben links; Reihe 0 steht unten).
  private func cellRect(_ position: SeatPosition, metrics: Metrics) -> CGRect {
    let widths = metrics.columnWidths
    let column = min(max(position.column, 0), max(widths.count - 1, 0))
    let x = widths.prefix(column).reduce(0, +) + Self.seatSpacing * CGFloat(column)
    let displayRow = CGFloat(layout.rowCount - 1 - position.row)
    let y = displayRow * (metrics.cellHeight + Self.rowSpacing)
    let width = widths.isEmpty ? 0 : widths[column]
    return CGRect(x: x, y: y, width: width, height: metrics.cellHeight)
  }

  /// Umriss eines Tisches: das Rechteck über alle seine Zellen (samt Abständen dazwischen), eingezogen.
  private func surfaceRect(_ table: SeatingTable, metrics: Metrics) -> CGRect {
    let union = table.seats.dropFirst().reduce(cellRect(table.seats[0], metrics: metrics)) { result, seat in
      result.union(cellRect(seat, metrics: metrics))
    }
    return union.insetBy(dx: Self.tableInset, dy: Self.tableInset)
  }

  /// Feine Trennlinien zwischen benachbarten Plätzen desselben Tisches (in der Mitte des Abstands).
  private func seatDividers(_ tables: [SeatingTable], metrics: Metrics) -> Path {
    let lineWidth: CGFloat = 1
    let margin: CGFloat = 8
    var path = Path()
    for table in tables {
      let seats = Set(table.seats)
      for seat in table.seats {
        let rect = cellRect(seat, metrics: metrics)
        // Rechts daneben, am selben Tisch: senkrechte Linie.
        if seats.contains(SeatPosition(row: seat.row, column: seat.column + 1)) {
          let x = rect.maxX + Self.seatSpacing / 2 - lineWidth / 2
          path.addRect(CGRect(x: x, y: rect.minY + margin, width: lineWidth, height: max(rect.height - 2 * margin, 0)))
        }
        // Eine Reihe weiter hinten (darüber gezeichnet), am selben Tisch: waagerechte Linie.
        if seats.contains(SeatPosition(row: seat.row + 1, column: seat.column)) {
          let y = rect.minY - Self.rowSpacing / 2 - lineWidth / 2
          path.addRect(CGRect(x: rect.minX + margin, y: y, width: max(rect.width - 2 * margin, 0), height: lineWidth))
        }
      }
    }
    return path
  }

  @ViewBuilder
  private func cell(_ position: SeatPosition, metrics: Metrics) -> some View {
    if layout.hasSeat(at: position) {
      seat(position, metrics: metrics)
    } else if showsEmptyCells {
      tappable(position) {
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
          .foregroundStyle(.secondary)
          .contentShape(Rectangle())
      }
      .accessibilityElement()
      .accessibilityLabel(Text("seating.cell.noSeat \(position.row + 1) \(position.column + 1)"))
      .accessibilityAddTraits(.isButton)
    } else {
      Color.clear
    }
  }

  private func seat(_ position: SeatPosition, metrics: Metrics) -> some View {
    let name = names[position]
    let isSelected = selection == position
    return tappable(position) {
      seatFace(name: name, isSelected: isSelected, position: position, metrics: metrics)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityText(position, name: name))
    .accessibilityAddTraits(onTap == nil ? [] : .isButton)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func seatFace(name: String?, isSelected: Bool, position: SeatPosition, metrics: Metrics) -> some View {
    // Die Fläche zeichnet der Tisch (`tableSurfaces`); der Platz trägt nur Namen, Auswahl und Hinweis.
    ZStack {
      Color.clear
      if let name {
        Text(verbatim: name)
          .font(nameFont(metrics: metrics))
          .foregroundStyle(theme.text)
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .truncationMode(.middle)
          .padding(.horizontal, 4)
      } else if !largeNames {
        Text("seating.seat.free")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
    }
    .overlay {
      if isSelected {
        RoundedRectangle(cornerRadius: 10).strokeBorder(theme.accent, lineWidth: 3)
      }
    }
    .overlay(alignment: .topTrailing) {
      if flagged.contains(position) {
        Image(systemName: "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(theme.unavailableSymbol)
          .padding(3)
          .accessibilityHidden(true)
      }
    }
    .opacity(showsEmptyCells && name != nil ? 0.75 : 1)
    .contentShape(Rectangle())
  }

  /// Mit `onTap` ein echter Knopf (Fokus, Tastatur, Full Keyboard Access), sonst nur die Ansicht.
  @ViewBuilder
  private func tappable<Content: View>(_ position: SeatPosition, @ViewBuilder content: () -> Content) -> some View {
    let label = content()
    if let onTap {
      Button { onTap(position) } label: { label }
        .buttonStyle(.plain)
    } else {
      label
    }
  }

  private func nameFont(metrics: Metrics) -> Font {
    // Namen in Textgröße mit Gewicht „mittel“ wie Listentitel (UI-24, UI-28.2); am Smartboard groß und halbfett.
    largeNames
      ? .system(size: max(20, metrics.cellHeight * 0.42), weight: .semibold, design: .rounded)
      : .body.weight(.medium)
  }

  private func accessibilityText(_ position: SeatPosition, name: String?) -> Text {
    let place = String(localized: "seating.cell.seat \(position.row + 1) \(position.column + 1)")
    let who = name ?? String(localized: "seating.seat.free")
    let warning = flagged.contains(position) ? String(localized: "seating.cell.ruleBroken") : ""
    return Text(verbatim: "\(place), \(who)\(warning)")
  }

  /// Spaltenbreiten und Zellhöhe für die verfügbare Fläche.
  private struct Metrics {
    let columnWidths: [CGFloat]
    let cellHeight: CGFloat

    init(layout: SeatingLayout, size: CGSize, compactAisles: Bool, boardHeight: CGFloat) {
      let columns = max(layout.columnCount, 1)
      let rows = max(layout.rowCount, 1)
      let seatColumns = Set(layout.seats.map(\.column))
      let aisles = compactAisles ? (0..<columns).filter { !seatColumns.contains($0) } : []
      let spacing = SeatingGridView.seatSpacing * CGFloat(columns - 1)
      let aisleTotal = SeatingGridView.aisleWidth * CGFloat(aisles.count)
      let wide = max(columns - aisles.count, 1)
      let seatWidth = max(min((size.width - spacing - aisleTotal) / CGFloat(wide), 220), SeatingGridView.minimumTarget)
      columnWidths = (0..<columns).map { aisles.contains($0) ? SeatingGridView.aisleWidth : seatWidth }
      let verticalSpace = size.height - boardHeight - SeatingGridView.rowSpacing * CGFloat(rows)
      cellHeight = max(min(verticalSpace / CGFloat(rows), seatWidth * 0.7), SeatingGridView.minimumTarget)
    }
  }
}
