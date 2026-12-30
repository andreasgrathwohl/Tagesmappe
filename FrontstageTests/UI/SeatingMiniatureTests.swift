import CoreGraphics
import FrontstageCore
import SwiftUI
import Testing

@testable import Frontstage

@Suite struct SeatingMiniatureTests {
  private let rect = CGRect(x: 0, y: 0, width: 200, height: 100)

  @Test("UI-38: Reihe 0 steht in der Miniatur unten, alles bleibt in der Fläche")
  func frontRowIsAtTheBottom() {
    let front = SeatingMiniatureShape(seats: [SeatPosition(row: 0, column: 0)], columns: 2, rows: 3).path(in: rect)
    let back = SeatingMiniatureShape(seats: [SeatPosition(row: 2, column: 0)], columns: 2, rows: 3).path(in: rect)
    #expect(front.boundingRect.minY > back.boundingRect.maxY)
    #expect(rect.contains(front.boundingRect))
    #expect(rect.contains(back.boundingRect))
  }

  @Test("UI-38: Der größte Raum passt in die Kachel, ein leerer Raum zeichnet nichts")
  func fitsLargestRoom() {
    let columns = SeatingLayout.maxColumns
    let rows = SeatingLayout.maxRows
    let corners = [SeatPosition(row: 0, column: 0), SeatPosition(row: rows - 1, column: columns - 1)]
    let path = SeatingMiniatureShape(seats: corners, columns: columns, rows: rows).path(in: rect)
    #expect(rect.contains(path.boundingRect))
    #expect(SeatingMiniatureShape(seats: [], columns: 0, rows: 0).path(in: rect).isEmpty)
  }
}
