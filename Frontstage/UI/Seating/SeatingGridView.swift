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
  /// Ausdruck (`SeatingPrintout`): Schwarz auf Weiß unabhängig vom Erscheinungsbild, ohne Scrollen (die Druckseite
  /// gibt die Fläche vor), freie Plätze ohne „frei“.
  var isPrintout = false
  /// `false` in der Vorschau der Klassenseite (UI-38): Sie liegt selbst in einer scrollenden Seite und gibt dem Raster
  /// genug Fläche; ein zweiter Rollbereich darin finge am Mac das Scrollrad ab.
  var scrolls = true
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
      if isPrintout || !scrolls {
        // Swift-Hinweis: `ImageRenderer` zeichnet keine Ansichten aus UIKit/AppKit, ein `ScrollView` bliebe leer.
        // Die Druckseite ist ohnehin so groß gewählt, dass alles hineinpasst (`SeatingPrintout`).
        rows(metrics: metrics)
          .frame(width: proxy.size.width, height: proxy.size.height)
      } else {
        // Passt der Raum nicht bei 44 pt je Platz (HIG-Mindestziel), wird gescrollt statt verkleinert.
        ScrollView([.horizontal, .vertical]) {
          rows(metrics: metrics)
            .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
      }
    }
  }

  /// Tafel und Reihen; hinterste Reihe oben, Reihe 0 unten. Die Tischflächen liegen als Hintergrund hinter den Reihen.
  private func rows(metrics: Metrics) -> some View {
    VStack(spacing: Self.rowSpacing) {
      if boardAtTop { board }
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
  }

  // MARK: - Farben (Bildschirm: Erscheinungsbild; Ausdruck: Schwarz auf Weiß)

  private var textColor: Color { isPrintout ? .black : theme.text }
  private var surfaceColor: Color { isPrintout ? Color(white: 0.9) : theme.accentTint }
  private var hairlineColor: Color { isPrintout ? Color(white: 0.55) : theme.hairline }

  /// Höhe der Leiste „Tafel“; `SeatingPrintout` rechnet damit die nötige Seitengröße aus.
  static func boardHeight(largeNames: Bool) -> CGFloat { largeNames ? 44 : 28 }

  /// Platzbedarf des Rasters (ohne Ränder) bei `minimumSeatWidth` je Platz und 44 pt Zellhöhe – für den Ausdruck.
  static func minimumSize(of layout: SeatingLayout, minimumSeatWidth: CGFloat) -> CGSize {
    let columns = max(layout.columnCount, 1)
    let rows = max(layout.rowCount, 1)
    let seatColumns = Set(layout.seats.map(\.column))
    let aisles = (0..<columns).filter { !seatColumns.contains($0) }.count
    let width =
      minimumSeatWidth * CGFloat(columns - aisles) + aisleWidth * CGFloat(aisles) + seatSpacing * CGFloat(columns - 1)
    let height = boardHeight(largeNames: false) + (minimumTarget + rowSpacing) * CGFloat(rows)
    return CGSize(width: width, height: height)
  }

  private var boardHeight: CGFloat { Self.boardHeight(largeNames: largeNames) }

  private var board: some View {
    // Beschriftung in Textfarbe, nicht in Grau (UI-28.2); die Fläche trägt die Haarlinie.
    Text("seating.board")
      .font(largeNames ? .title2.weight(.semibold) : .footnote.weight(.semibold))
      .foregroundStyle(textColor)
      .frame(maxWidth: .infinity, minHeight: boardHeight, maxHeight: boardHeight)
      .background(hairlineColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
      .accessibilityAddTraits(.isHeader)
  }

  /// Je Tisch eine Fläche in der Tischfarbe (UI-24) hinter seinen Plätzen: Doppeltisch über zwei Zellen, an den
  /// Seiten eines U senkrecht über zwei Reihen, Gruppe über 2 × 2 bzw. 2 × 3. Jede Fläche ist um `tableInset`
  /// eingezogen, so bleibt zwischen zwei angrenzenden Tischen ein sichtbarer Spalt. Innerhalb eines Tisches
  /// trennen feine Linien die Plätze.
  ///
  /// Swift-Hinweis: Die Flächen liegen per `.background(alignment: .topLeading)` hinter dem Reihenblock und sind
  /// Pfade in den aus `Metrics` berechneten Zellkoordinaten; sie nehmen keinen Platz im Layout ein und
  /// fangen keine Tipps ab (`allowsHitTesting(false)`), die Plätze bleiben die Knöpfe.
  private func tableSurfaces(metrics: Metrics) -> some View {
    let tables = layout.tableList.filter { !$0.seats.isEmpty }
    return ZStack(alignment: .topLeading) {
      ForEach(tables, id: \.self) { table in
        surfacePath(table, metrics: metrics)
          .fill(surfaceColor)
      }
      seatDividers(tables, metrics: metrics)
        .fill(hairlineColor)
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

  /// Ecken der Tischflächen (UI-10), kontinuierlich wie die übrigen Kacheln.
  private static let tableCornerRadius: CGFloat = 10

  /// Umriss eines Tisches. Füllt er sein Begrenzungsrechteck ganz aus (Einzel-, Doppel-, volle Gruppe), ist er ein
  /// abgerundetes Rechteck darüber. Sonst (z. B. eine Gruppe, aus der im „Aufbau“ ein Platz entfernt wurde: L oder U)
  /// die Vereinigung der eingezogenen Zellen und der Brücken zwischen orthogonal benachbarten Plätzen desselben
  /// Tisches – so deckt die Fläche nie eine Zelle ohne Platz oder einen fremden Tisch.
  ///
  /// Swift-Hinweis: `Path.union(_:)` (iOS 17/macOS 14) vereinigt Umrisse geometrisch; anders als mehrere
  /// übereinandergelegte Füllungen wird eine halbdurchsichtige Tischfarbe an Überlappungen nicht dunkler.
  private func surfacePath(_ table: SeatingTable, metrics: Metrics) -> Path {
    let inset = Self.tableInset
    let radius = Self.tableCornerRadius
    let rows = Set(table.seats.map(\.row))
    let columns = Set(table.seats.map(\.column))
    let bounds = table.seats.dropFirst().reduce(cellRect(table.seats[0], metrics: metrics)) { result, seat in
      result.union(cellRect(seat, metrics: metrics))
    }
    if table.seats.count == rows.count * columns.count,
      let minRow = rows.min(), let maxRow = rows.max(), let minColumn = columns.min(), let maxColumn = columns.max(),
      maxRow - minRow + 1 == rows.count, maxColumn - minColumn + 1 == columns.count
    {
      return Path(
        roundedRect: bounds.insetBy(dx: inset, dy: inset), cornerRadius: radius, style: .continuous)
    }
    let seats = Set(table.seats)
    var shape = Path()
    for seat in table.seats {
      let rect = cellRect(seat, metrics: metrics).insetBy(dx: inset, dy: inset)
      shape = shape.union(Path(roundedRect: rect, cornerRadius: radius, style: .continuous))
      // Brücke nach rechts: über die volle Höhe, damit die einander zugewandten Ecken eckig zusammenlaufen.
      if seats.contains(SeatPosition(row: seat.row, column: seat.column + 1)) {
        let next = cellRect(SeatPosition(row: seat.row, column: seat.column + 1), metrics: metrics)
          .insetBy(dx: inset, dy: inset)
        let bridge = CGRect(
          x: rect.maxX - radius, y: rect.minY, width: next.minX - rect.maxX + 2 * radius, height: rect.height)
        shape = shape.union(Path(bridge))
      }
      // Brücke zur Reihe dahinter (darüber gezeichnet), über die volle Breite.
      if seats.contains(SeatPosition(row: seat.row + 1, column: seat.column)) {
        let above = cellRect(SeatPosition(row: seat.row + 1, column: seat.column), metrics: metrics)
          .insetBy(dx: inset, dy: inset)
        let bridge = CGRect(
          x: rect.minX, y: above.maxY - radius, width: rect.width, height: rect.minY - above.maxY + 2 * radius)
        shape = shape.union(Path(bridge))
      }
      // Kreuzung: Gehören der Platz, sein rechter Nachbar und beide Plätze dahinter zum Tisch, bliebe zwischen den
      // beiden Brücken ein Loch (Spaltenabstand × Reihenabstand); das Kreuzungsstück schließt es.
      let rightSeat = SeatPosition(row: seat.row, column: seat.column + 1)
      let aboveSeat = SeatPosition(row: seat.row + 1, column: seat.column)
      let aboveRightSeat = SeatPosition(row: seat.row + 1, column: seat.column + 1)
      if seats.contains(rightSeat), seats.contains(aboveSeat), seats.contains(aboveRightSeat) {
        let next = cellRect(rightSeat, metrics: metrics).insetBy(dx: inset, dy: inset)
        let upper = cellRect(aboveSeat, metrics: metrics).insetBy(dx: inset, dy: inset)
        let crossing = CGRect(
          x: rect.maxX - radius, y: upper.maxY - radius,
          width: next.minX - rect.maxX + 2 * radius, height: rect.minY - upper.maxY + 2 * radius)
        shape = shape.union(Path(crossing))
      }
    }
    return shape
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
          .foregroundStyle(textColor)
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .truncationMode(.middle)
          .padding(.horizontal, 4)
      } else if !largeNames, !isPrintout {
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
