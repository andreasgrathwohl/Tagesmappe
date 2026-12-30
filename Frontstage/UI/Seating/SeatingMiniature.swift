import FrontstageCore
import SwiftUI

/// Verkleinerter Sitzplan **ohne Namen** (UI-38): Plätze als kleine Flächen, darunter die Tafel – Lehrersicht wie im
/// Editor (UI-24). Für die Klassenübersicht und die Kacheln weiterer Sitzpläne; belegte Plätze sind kräftig, freie
/// zurückgenommen. Reiner Schmuck für VoiceOver, die Angaben stehen als Text daneben.
struct SeatingMiniature: View {
  let plan: SeatingPlan

  @Environment(\.themeStyle) private var theme

  var body: some View {
    let occupied = Set(plan.arrangement.seats.keys)
    let seats = plan.layout.seats
    VStack(spacing: 6) {
      ZStack {
        shape(seats.filter { !occupied.contains($0) }).fill(theme.accent.opacity(0.22))
        shape(seats.filter { occupied.contains($0) }).fill(theme.accent.opacity(0.75))
      }
      Capsule()
        .fill(theme.accent.opacity(0.4))
        .frame(width: 64, height: 4)
    }
    .accessibilityHidden(true)
  }

  private func shape(_ seats: [SeatPosition]) -> SeatingMiniatureShape {
    SeatingMiniatureShape(seats: seats, columns: plan.layout.columnCount, rows: plan.layout.rowCount)
  }
}

/// Umriss der Plätze, eingepasst und mittig; Reihe 0 (vorne) unten.
///
/// Swift-Hinweis: Eine `Shape` bekommt ihre Fläche erst beim Zeichnen (`path(in:)`) – so passt sich die Miniatur ohne
/// `GeometryReader` jeder Kachelgröße an.
struct SeatingMiniatureShape: Shape {
  let seats: [SeatPosition]
  let columns: Int
  let rows: Int

  /// Höhe eines Platzes im Verhältnis zu seiner Breite.
  private static let ratio: CGFloat = 0.7
  /// Größte Breite eines Platzes, damit ein kleiner Raum nicht klobig wirkt.
  private static let maxSeatWidth: CGFloat = 28

  func path(in rect: CGRect) -> Path {
    var path = Path()
    guard columns > 0, rows > 0 else { return path }
    let width = min(
      rect.width / CGFloat(columns), rect.height / (CGFloat(rows) * Self.ratio), Self.maxSeatWidth)
    let height = width * Self.ratio
    let left = rect.midX - width * CGFloat(columns) / 2
    let top = rect.midY - height * CGFloat(rows) / 2
    let inset = width * 0.06
    for seat in seats {
      let cell = CGRect(
        x: left + width * CGFloat(seat.column), y: top + height * CGFloat(rows - 1 - seat.row),
        width: width, height: height)
      path.addRoundedRect(
        in: cell.insetBy(dx: inset, dy: inset), cornerSize: CGSize(width: width * 0.15, height: width * 0.15))
    }
    return path
  }
}
