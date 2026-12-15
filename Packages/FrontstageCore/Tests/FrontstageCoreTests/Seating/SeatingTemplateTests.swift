import Testing

@testable import FrontstageCore

@Suite struct SeatingTemplateTests {
  @Test func testRowsDefaultMatchesLegacyText() throws {
    let layout = try #require(SeatingTemplate.rows(rowCount: 4, tablesPerRow: 4).layout(kind: .double))
    #expect(layout.text == "xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx")
    #expect(layout.tablesText != nil)
    #expect(layout.frontRows == nil)
  }

  @Test func testRowsSingleTablesGapEveryTwo() throws {
    let layout = try #require(SeatingTemplate.rows(rowCount: 1, tablesPerRow: 4).layout(kind: .single))
    #expect(layout.text == "xx.xx")
    #expect(layout.tableList.count == 4)
    #expect(layout.tablesText != nil)
  }

  @Test func testUShapeDouble() throws {
    let layout = try #require(SeatingTemplate.uShape(backTables: 3, sideTables: 2).layout(kind: .double))
    #expect(layout.columnCount == 6)
    #expect(layout.rowCount == 5)
    #expect(layout.seats.count == 14)
    #expect(layout.frontRows == 2)
    #expect(layout.tablesText != nil)
    let vertical = layout.tableList.filter { $0.orientation == .vertical }
    #expect(vertical.count == 4)
    #expect(vertical.allSatisfy { $0.kind == .double })
  }

  @Test func testUShapeWithInnerFits() throws {
    let template = SeatingTemplate.uShapeWithInner(
      backTables: 5, sideTables: 3, innerRows: 2, innerTablesPerRow: 2)
    let layout = try #require(template.layout(kind: .double))
    #expect(layout.tablesText != nil)
    let inner = layout.seats.filter { $0.row < 2 && $0.column >= 2 && $0.column <= layout.columnCount - 3 }
    #expect(inner.count == 8)
  }

  @Test func testGroupsSix() throws {
    let layout = try #require(SeatingTemplate.groups(groupCount: 5, seatsPerGroup: 6).layout(kind: .double))
    #expect(layout.seats.count == 30)
    #expect(layout.tableList.count == 5)
    #expect(layout.tableList.allSatisfy { $0.kind == .group })
    #expect(layout.rowCount == 5)  // 2 Gruppenzeilen mit Gangreihe
    #expect(layout.tablesText != nil)
  }

  @Test func testTemplateTooLargeReturnsNil() {
    #expect(SeatingTemplate.uShape(backTables: 8, sideTables: 1).layout(kind: .double) == nil)
    #expect(SeatingTemplate.uShape(backTables: 3, sideTables: 5).layout(kind: .double) == nil)
    #expect(SeatingTemplate.groups(groupCount: 4, seatsPerGroup: 5).layout(kind: .double) == nil)
    #expect(SeatingTemplate.rows(rowCount: 0, tablesPerRow: 3).layout(kind: .double) == nil)
  }

  @Test func testSeatCountMatchesLayout() {
    let templates: [SeatingTemplate] = [
      .rows(rowCount: 3, tablesPerRow: 3), .uShape(backTables: 3, sideTables: 2),
      .groups(groupCount: 4, seatsPerGroup: 4), .uShape(backTables: 8, sideTables: 1),
    ]
    for template in templates {
      for kind in TableKind.allCases {
        #expect(template.seatCount(kind: kind) == template.layout(kind: kind)?.seats.count)
      }
    }
  }
}
