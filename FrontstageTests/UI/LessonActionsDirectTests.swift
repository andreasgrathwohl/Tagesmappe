import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Zuordnen und Neu verknüpfen mit direkt aus OneDrive gewähltem Material (FR-3.5, ADR-0022).
@MainActor @Suite struct LessonActionsDirectTests {
  private let data: DataStore
  private let storage = FakeStorage()
  private let key: LessonKey
  private let actions: LessonActions

  init() throws {
    data = try makeStore()
    try Fixtures.seed(data, [Fixtures.entry(.tuesday, 5, "8b", "Englisch")])
    key = Fixtures.key(.tue17, "8b", "Englisch")
    actions = LessonActions(store: data, storage: storage)
  }

  private func direct(_ id: String, _ name: String) -> MaterialReference {
    DirectOneDrive.reference(driveID: "drive-1", itemID: id, name: name, parentPath: "/drive/root:/Englisch")!
  }

  @Test("Gewählter OneDrive-Verweis wird zugeordnet und bereitgehalten (AK-100)")
  func assignReferencesAddsLinksAndPrefetches() async throws {
    let sheet = direct("item-1", "Vokabeltest 8b.pdf")
    let items = try await actions.assign(references: [sheet], to: key)
    #expect(items.count == 1)
    let stored = try #require(try data.materialLinkItems(for: key).first?.reference)
    #expect(stored.isDirectOneDrive)
    #expect(stored.oneDriveItemID == "item-1")
    #expect(storage.assigned == [[sheet]])
  }

  @Test("Neu verknüpfen auf einen gewählten OneDrive-Verweis")
  func relinkToDirectReference() async throws {
    let old = direct("item-1", "Vokabeltest 8b.pdf")
    let item = try #require(try await actions.assign(references: [old], to: key).first)
    let new = direct("item-2", "Vokabeltest 8b neu.pdf")
    #expect(try actions.relink(item, to: new) == new)
    #expect(storage.directRelinks.map { $0.new } == [new])
  }

  @Test("FR-3.9: Datei aus dem Finder ergibt denselben Verweis wie die aus dem Regal; ein zweites Mal bleibt es bei einer")
  func finderFileEqualsShelfReference() async throws {
    let sheet = direct("item-1", "Vokabeltest 8b.pdf")
    let url = URL(filePath: "/CloudStorage/OneDrive-Personal/Englisch/Vokabeltest 8b.pdf")
    storage.oneDriveReferences[url] = sheet
    #expect(await MaterialDrop.assign([.file(url)], to: key, actions: actions) == nil)
    #expect(await MaterialDrop.assign([.reference(sheet)], to: key, actions: actions) == nil)
    #expect(try data.materialLinkItems(for: key).map(\.reference) == [sheet])
  }

  @Test("FR-3.9: Steht die Datei schon über die Freigabe an der Stunde, bleibt diese Zuordnung")
  func grantedLinkStays() async throws {
    let url = URL(filePath: "/Unterricht/Vokabeltest 8b.pdf")
    let first = try await actions.assign(fileURLs: [url], to: key)
    storage.oneDriveReferences[url] = direct("item-1", "Vokabeltest 8b.pdf")
    let second = try await actions.assign(fileURLs: [url], to: key)
    #expect(first.map(\.id) == second.map(\.id))
    #expect(try data.materialLinkItems(for: key).count == 1)
  }
}
