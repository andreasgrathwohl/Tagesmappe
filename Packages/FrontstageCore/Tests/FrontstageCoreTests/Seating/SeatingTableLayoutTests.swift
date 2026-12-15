import Foundation
import Testing

@testable import FrontstageCore

@Suite("Seating Table Layout") struct SeatingTableLayoutTests {
  private func tabled(_ text: String, _ tables: String, front: Int? = nil) -> SeatingLayout {
    SeatingLayout(text: text, tablesText: tables, frontRows: front)!
  }

  @Test func roundTripTablesText() {
    let text = "dh:0.0,0.1;sh:0.3;sv:2.0"
    let result = tabled("xx.x/..../x...", text)
    #expect(result.tablesText == text)
    #expect(result.tableList.count == 3)
  }

  @Test func withoutTablesBehavesAsBefore() {
    let plain = layout("xx.xx/xx.xx")
    #expect(plain.tablesText == nil)
    #expect(plain.neighbors(of: seat(0, 0)) == [seat(0, 1)])
    #expect(plain.tables().count == 4)
    #expect(plain.isFront(seat(0, 3)))
    #expect(!plain.isFront(seat(1, 0)))
    #expect(layout("x.x").tableList.map(\.kind) == [.single, .single])
    #expect(layout("xxx").tableList.map(\.kind) == [.double])
  }

  @Test func invalidTablesTextFallsBack() {
    // Kennung auf leerer Zelle
    let onEmpty = SeatingLayout(text: "xx.x", tablesText: "dh:0.0,0.1;sh:0.2;sh:0.3", frontRows: nil)
    #expect(onEmpty != nil)
    #expect(onEmpty?.tablesText == nil)
    // Platz ohne Tisch (ältere App hat Platz eingeschaltet)
    let uncovered = SeatingLayout(text: "xxx", tablesText: "dh:0.0,0.1", frontRows: nil)
    #expect(uncovered != nil)
    #expect(uncovered?.tablesText == nil)
    // unlesbar
    #expect(SeatingLayout(text: "xx", tablesText: "kaputt", frontRows: nil)?.tablesText == nil)
    // nicht zusammenhängend
    #expect(SeatingLayout(text: "x.x", tablesText: "dh:0.0,0.2", frontRows: nil)?.tablesText == nil)
    // frontRows außerhalb 1...rowCount
    #expect(SeatingLayout(text: "xx/xx", tablesText: nil, frontRows: 0)?.frontRows == nil)
    #expect(SeatingLayout(text: "xx/xx", tablesText: nil, frontRows: 11)?.frontRows == nil)
    #expect(SeatingLayout(text: "xx/xx", tablesText: nil, frontRows: 2)?.frontRows == 2)
    // ungültiger Aufbau bleibt nil
    #expect(SeatingLayout(text: "xa", tablesText: nil, frontRows: nil) == nil)
  }

  @Test func neighborsOnUSideAndCorner() {
    // U: Hinterreihe 3 (zwei Doppeltische), Seiten in Spalte 0 und 3 (je ein senkrechter Doppeltisch)
    let u = tabled("..../x..x/x..x/xxxx", "dv:1.0,2.0;dv:1.3,2.3;dh:3.0,3.1;dh:3.2,3.3")
    #expect(u.neighbors(of: seat(1, 0)).contains(seat(2, 0)))
    #expect(u.neighbors(of: seat(2, 0)).contains(seat(1, 0)))
    #expect(u.neighbors(of: seat(2, 0)).contains(seat(3, 0)))
    #expect(u.neighbors(of: seat(3, 0)).contains(seat(2, 0)))
    #expect(u.neighbors(of: seat(3, 1)).contains(seat(3, 0)))
    #expect(u.neighbors(of: seat(3, 1)).contains(seat(3, 2)))
    // an der rechten Seite: Platz darüber und darunter, nicht quer in den Raum
    let side = u.neighbors(of: seat(2, 3))
    #expect(side.contains(seat(1, 3)))
    #expect(side.contains(seat(3, 3)))
  }

  @Test func rowsFrontBackAreNotNeighbors() {
    let rows = tabled("xx/xx", "dh:0.0,0.1;dh:1.0,1.1")
    #expect(!rows.neighbors(of: seat(0, 0)).contains(seat(1, 0)))
    #expect(rows.neighbors(of: seat(0, 0)) == [seat(0, 1)])
  }

  @Test func adjacentSingleTablesAreNeighbors() {
    let singles = tabled("xx", "sh:0.0;sh:0.1")
    #expect(singles.neighbors(of: seat(0, 0)) == [seat(0, 1)])
  }

  @Test func groupAllNeighbors() {
    let group = tabled("xx/xx", "gh:0.0,0.1,1.0,1.1")
    #expect(group.neighbors(of: seat(0, 0)) == [seat(0, 1), seat(1, 0), seat(1, 1)])
  }

  @Test func toggleKeepsTables() {
    // Doppeltisch: ein Platz aus -> Einzeltisch
    let double = tabled("xx.", "dh:0.0,0.1")
    #expect(double.toggled(at: seat(0, 0)).tablesText == "sh:0.1")
    // leeren Platz einschalten -> neuer waagerechter Einzeltisch
    let added = double.toggled(at: seat(0, 2))
    #expect(added.tablesText == "dh:0.0,0.1;sh:0.2")
    #expect(added.tableList.last?.kind == .single)
    #expect(added.tableList.last?.orientation == .horizontal)
    // Tisch zerfällt: Teile mit >= 2 Plätzen behalten Art und Ausrichtung, einzelne werden Einzeltisch
    let long = tabled("xxxxx", "gh:0.0,0.1,0.2,0.3,0.4")
    #expect(long.toggled(at: seat(0, 1)).tablesText == "sh:0.0;gh:0.2,0.3,0.4")
    #expect(long.toggled(at: seat(0, 2)).tablesText == "gh:0.0,0.1;gh:0.3,0.4")
    // ohne Tischangaben bleibt es ohne
    #expect(layout("xx").toggled(at: seat(0, 0)).tablesText == nil)
  }

  @Test func rotatedRotatesTablesAndFront() {
    let plan = tabled("xx./..x", "dh:0.0,0.1;sv:1.2", front: 1)
    let turned = plan.rotated()
    #expect(turned.tablesText == "sv:0.0;dh:1.1,1.2")
    #expect(turned.frontRows == nil)
    #expect(turned.text == "x../.xx")
  }

  @Test func isFrontWithFrontRows() {
    let plan = tabled("xx/xx/xx", "dh:0.0,0.1;dh:1.0,1.1;dh:2.0,2.1", front: 2)
    #expect(plan.isFront(seat(0, 0)))
    #expect(plan.isFront(seat(1, 1)))
    #expect(!plan.isFront(seat(2, 0)))
  }

  @Test func withTablesBuildsCellsFromTables() {
    let base = SeatingLayout(rows: 2, columns: 3)
    let built = base.withTables(
      [SeatingTable(seats: [seat(1, 1), seat(1, 0)], orientation: .horizontal, kind: .double)], frontRows: 1)
    #expect(built.text == ".../xx.")
    #expect(built.tablesText == "dh:1.0,1.1")
    #expect(built.frontRows == 1)
    #expect(built.rowCount == 2 && built.columnCount == 3)
  }

  @Test func withTablesRejectsInvalidTables() {
    let base = SeatingLayout(rows: 2, columns: 4)
    let overlap = base.withTables(
      [
        SeatingTable(seats: [seat(0, 0), seat(0, 1)], orientation: .horizontal, kind: .double),
        SeatingTable(seats: [seat(0, 1), seat(0, 2)], orientation: .horizontal, kind: .double),
      ], frontRows: nil)
    #expect(overlap.tablesText == nil)
    let split = base.withTables(
      [SeatingTable(seats: [seat(0, 0), seat(0, 2)], orientation: .horizontal, kind: .double)], frontRows: 5)
    #expect(split.tablesText == nil)
    #expect(split.frontRows == nil)
    let empty = base.withTables([SeatingTable(seats: [], orientation: .horizontal, kind: .single)], frontRows: nil)
    #expect(empty.tablesText == nil)
  }

  @Test func endsOfOneTableAreNotNeighbors() {
    let row = tabled("xxx", "dh:0.0,0.1,0.2")
    #expect(!row.neighbors(of: seat(0, 0)).contains(seat(0, 2)))
    #expect(row.neighbors(of: seat(0, 1)) == [seat(0, 0), seat(0, 2)])
  }
}
