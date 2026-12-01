import Foundation
import Testing

@testable import FrontstageCore

@Suite("PresentationPageMap") struct PresentationPageMapTests {
  static func structure() throws -> PresentationStructure {
    try PresentationStructure.read(OPCPackage(data: OPCPackageTests.fixtureData()))
  }

  @Test("Seitenzahl bestimmt die Zuordnung: alle, nur sichtbare, sonst Seitenzahl")
  func mappingRules() throws {
    let structure = try Self.structure()

    let all = PresentationPageMap(pageCount: 3, structure: structure)
    #expect(all.basis == .allSlides)
    #expect(all.isReliable)
    #expect(all.slide(forPage: 1)?.slideID == 257)
    #expect(all.page(forSlideID: 258) == 2)

    let visible = PresentationPageMap(pageCount: 2, structure: structure)
    #expect(visible.basis == .visibleSlides)
    #expect(visible.slide(forPage: 1)?.slideID == 258)
    #expect(visible.page(forSlideID: 258) == 1)
    #expect(visible.page(forSlideID: 257) == nil)

    let unsure = PresentationPageMap(pageCount: 5, structure: structure)
    #expect(unsure.basis == .pageIndex)
    #expect(!unsure.isReliable)
    #expect(unsure.slide(forPage: 0) == nil)
    #expect(unsure.page(forSlideID: 256) == nil)
    #expect(all.slide(forPage: 3) == nil)
  }
}
