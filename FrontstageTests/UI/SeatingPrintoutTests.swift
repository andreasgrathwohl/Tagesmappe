import Foundation
import FrontstageCore
import PDFKit
import Testing

@testable import Frontstage

/// Ausdruck eines Sitzplans (Nachtrag „Drucken“ zu Teilplan 28): eine Seite A4 quer.
@MainActor @Suite struct SeatingPrintoutTests {
  // Erfundene Namen (Datenhygiene).
  private let names: [SeatPosition: String] = [
    SeatPosition(row: 0, column: 0): "Max M.", SeatPosition(row: 1, column: 4): "Lena K.",
  ]

  private func assertOneA4LandscapePage(_ data: Data) throws {
    #expect(!data.isEmpty)
    let document = try #require(PDFDocument(data: data))
    #expect(document.pageCount == 1)
    let page = try #require(document.page(at: 0))
    let box = page.bounds(for: .mediaBox)
    #expect(abs(box.width - 842) < 0.5)
    #expect(abs(box.height - 595) < 0.5)
  }

  @Test("Ausdruck: genau eine Seite A4 quer, nicht leer (Lehrersicht und Sicht der Klasse)")
  func testPrintoutIsOneA4LandscapePage() throws {
    let layout = try #require(SeatingLayout(text: "xx.xx/xx.xx"))
    let teacher = SeatingPrintout.pdfData(
      title: SeatingPrintout.title(className: "8b", planName: "Sitzplan"),
      subtitle: SeatingPrintout.subtitle(roomName: "Raum 101"), layout: layout, names: names, classView: false)
    try assertOneA4LandscapePage(teacher)

    let classView = SeatingPrintout.pdfData(
      title: "8b – Sitzplan", subtitle: "", layout: layout.rotated(), names: [:], classView: true)
    try assertOneA4LandscapePage(classView)
  }

  @Test("Ausdruck: ein großer Raum passt auf dieselbe eine Seite (verkleinert)")
  func largeRoomStaysOnOnePage() throws {
    let row = String(repeating: "x", count: SeatingLayout.maxColumns)
    let text = Array(repeating: row, count: SeatingLayout.maxRows).joined(separator: "/")
    let layout = try #require(SeatingLayout(text: text))
    #expect(SeatingPrintout.scaleFactor(for: layout) > 1)
    try assertOneA4LandscapePage(
      SeatingPrintout.pdfData(title: "9c – Test", subtitle: "", layout: layout, names: [:], classView: false))
  }

  @Test("Titel „Klasse – Plan“, Untertitel mit Raum und Datum")
  func titleAndSubtitle() {
    #expect(SeatingPrintout.title(className: "8b", planName: "Sitzplan") == "8b – Sitzplan")
    let date = Date(timeIntervalSince1970: 0)
    let day = date.formatted(date: .long, time: .omitted)
    #expect(SeatingPrintout.subtitle(roomName: "Raum 101", date: date) == "Raum 101 · \(day)")
    #expect(SeatingPrintout.subtitle(roomName: "  ", date: date) == day)
    #expect(SeatingPrintout.subtitle(roomName: nil, date: date) == day)
  }
}
