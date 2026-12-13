import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Ziehen aus dem Materialregal oder dem Finder auf eine Karte des Wochenrasters (UI-29.3, FR-4.3).
@MainActor @Suite struct MaterialDropTests {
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

  private func names() throws -> [String] {
    try data.materialLinkItems(for: key).map(\.reference.displayName)
  }

  @Test("Datei außerhalb der Freigaben: Hinweis, keine Zuordnung")
  func dropFileOutsideGrantsShowsNotice() async throws {
    let rejected = URL(filePath: "/Fremd/Arbeitsblatt Brüche.pdf")
    storage.rejectURLs = [rejected]
    let notice = await MaterialDrop.assign([.file(rejected)], to: key, actions: actions)
    #expect(notice == .outsideGrantedFolders)
    #expect(try names().isEmpty)
    #expect(storage.assigned.isEmpty)
  }

  @Test("OneDrive-Verweis aus dem Regal wird der Stunde zugeordnet")
  func referenceDropAssigns() async throws {
    let reference = Fixtures.reference("Vokabeln Unit 4.pptx", .presentation)
    let notice = await MaterialDrop.assign([.reference(reference)], to: key, actions: actions)
    #expect(notice == nil)
    #expect(try names() == [reference.displayName])
    #expect(storage.assigned.count == 1)
    #expect(storage.pickedFileCalls == 0)
  }

  @Test("Dateien und Verweise in einem Zug: beide Wege, kein Hinweis")
  func mixedDropAssignsBoth() async throws {
    let reference = Fixtures.reference("Vokabeln Unit 4.pptx", .presentation)
    let notice = await MaterialDrop.assign(
      [.file(URL(filePath: "/Unterricht/Arbeitsblatt Brüche.pdf")), .reference(reference)], to: key,
      actions: actions)
    #expect(notice == nil)
    #expect(try names().count == 2)
    #expect(storage.assigned.count == 2)
  }
}

/// Hinweise des OneDrive-Teils im Regal: abgemeldet oder offline ist eine ruhige Zeile, kein Fehler (Review Focus 5).
@Suite struct MaterialShelfNoticeTests {
  @Test("Abgemeldet und offline werden zu Hinweisen, eine Liste nicht")
  func oneDriveStatesBecomeNotices() {
    #expect(MaterialShelfNotice(.signInRequired) == .signedOut)
    #expect(MaterialShelfNotice(.offline) == .offline)
    #expect(MaterialShelfNotice(.entries([])) == nil)
    #expect(MaterialShelfNotice(.loading) == nil)
  }
}

/// „Wo ist die Datei schon verwendet?“ und Pfadzeile des Regals (UI-29.3).
@Suite struct MaterialUsageTests {
  private func link(_ day: CalendarDay, _ cls: String, _ subject: String, _ file: String)
    -> (key: LessonKey, reference: MaterialReference)
  {
    (key: Fixtures.key(day, cls, subject), reference: Fixtures.reference(file, .pdf))
  }

  @Test("Zuordnung je Ort, nach Datum sortiert, dieselbe Stunde nur einmal")
  func groupsByLocation() {
    let usage = MaterialUsage.make(links: [
      link(.wed18, "9c", "Englisch", "Blatt.pdf"),
      link(.tue17, "8b", "Mathe", "Blatt.pdf"),
      link(.tue17, "8b", "Mathe", "BLATT.pdf"),  // gleicher Ort, andere Schreibweise
      link(.tue17, "8b", "Mathe", "Anderes.pdf"),
    ])
    let sheet = Fixtures.reference("Blatt.pdf", .pdf).locationKey
    #expect(usage[sheet] == [Fixtures.key(.tue17, "8b", "Mathe"), Fixtures.key(.wed18, "9c", "Englisch")])
    #expect(usage.count == 2)
    #expect(usage[Fixtures.reference("Unbenutzt.pdf", .pdf).locationKey] == nil)
  }

  @Test("Anzeige: höchstens zwei Namen, Rest als Zahl; gleiche Klasse und Fach zählen einmal")
  func summaryLimitsNames() {
    let keys = [
      Fixtures.key(.tue17, "8b", "Mathe"), Fixtures.key(.wed18, "8b", "Mathe"),
      Fixtures.key(.wed18, "9c", "Englisch"), Fixtures.key(.thu19, "10a", "Physik"),
    ]
    #expect(MaterialUsage.summary(keys) == .init(names: ["8b Mathe", "9c Englisch"], more: 1))
    #expect(MaterialUsage.summary(Array(keys.prefix(2))) == .init(names: ["8b Mathe"], more: 0))
    #expect(MaterialUsage.summary([]) == nil)
  }

  @Test("Fach aus dem Speichertext ist klein geschrieben, die Anzeige nicht")
  func summaryCapitalizesSubject() throws {
    let key = try #require(LessonKey(storageText: Fixtures.key(.tue17, "8b", "Englisch").storageText))
    #expect(MaterialUsage.summary([key])?.names == ["8b Englisch"])
  }

  @Test("Pfadzeile: Freigabe oder OneDrive mit Unterordnern")
  func pathText() {
    #expect(MaterialShelfPath.text(root: "Unterricht", folders: []) == "Unterricht")
    #expect(MaterialShelfPath.text(root: "OneDrive", folders: ["Mathe", "Q1"]) == "OneDrive › Mathe › Q1")
  }
}
