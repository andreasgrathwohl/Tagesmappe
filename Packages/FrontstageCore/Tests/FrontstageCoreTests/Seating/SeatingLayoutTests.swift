import Foundation
import Testing

@testable import FrontstageCore

@Suite("Seating Layout") struct SeatingLayoutTests {
  @Test func layoutParses() {
    let parsed = SeatingLayout(text: "xx.xx/xx.xx")
    #expect(parsed?.rowCount == 2)
    #expect(parsed?.columnCount == 5)
    #expect(parsed?.seats.count == 8)
    #expect(parsed?.frontRow == 0)
    #expect(parsed?.text == "xx.xx/xx.xx")
    #expect(SeatingLayout(text: "../xx")?.frontRow == 1)
    #expect(SeatingLayout(text: "../..")?.frontRow == nil)
    #expect(SeatingLayout(text: "xa") == nil)
    #expect(SeatingLayout(text: "xx/x") == nil)
    #expect(SeatingLayout(text: "") == nil)
    #expect(SeatingLayout(text: Array(repeating: "x", count: 11).joined(separator: "/")) == nil)
    #expect(SeatingLayout(text: String(repeating: "x", count: 15)) == nil)
    #expect(SeatingLayout(text: Array(repeating: "x", count: 10).joined(separator: "/"))?.rowCount == 10)
  }

  @Test func seatsAreSorted() {
    let seats = layout("x.x/xx.").seats
    #expect(seats == [seat(0, 0), seat(0, 2), seat(1, 0), seat(1, 1)])
    #expect(layout("x.x").hasSeat(at: seat(0, 2)))
    #expect(!layout("x.x").hasSeat(at: seat(0, 1)))
    #expect(!layout("x.x").hasSeat(at: seat(3, 0)))
  }

  @Test func neighborsStopAtAisle() {
    let aisle = layout("xx.xx")
    #expect(aisle.neighbors(of: seat(0, 1)) == [seat(0, 0)])
    #expect(aisle.neighbors(of: seat(0, 3)) == [seat(0, 4)])
    #expect(layout("xxx").neighbors(of: seat(0, 1)) == [seat(0, 0), seat(0, 2)])
    #expect(!layout("xx/xx").neighbors(of: seat(0, 0)).contains(seat(1, 0)))
  }

  @Test func tablesAreRuns() {
    let tables = layout("xx.x./xxx..").tables()
    #expect(tables.map(\.count) == [2, 1, 3])
    #expect(tables[0] == [seat(0, 0), seat(0, 1)])
    #expect(tables[2] == [seat(1, 0), seat(1, 1), seat(1, 2)])
  }

  @Test func toggleAndRotate() {
    #expect(SeatingLayout(rows: 1, columns: 3).toggled(at: seat(0, 2)).text == "..x")
    #expect(SeatingLayout(rows: 2, columns: 2).text == "../..")
    #expect(layout("x.").toggled(at: seat(0, 0)).text == "..")
    #expect(layout("x.").toggled(at: seat(5, 5)).text == "x.")
    #expect(layout("x../..x").rotated().text == "x../..x")
    #expect(layout("xx./...").rotated().text == ".../.xx")
    #expect(layout("x../...").rotated(seat(0, 0)) == seat(1, 2))
  }
}
