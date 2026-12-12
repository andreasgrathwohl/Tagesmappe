import Foundation
import Testing

@testable import FrontstageCore

@Suite("DirectOneDrive")
struct DirectOneDriveTests {
  private func direct(_ path: String, item: String = "item-1") -> MaterialReference {
    let name = path.split(separator: "/").last.map(String.init) ?? path
    let ext = (name as NSString).pathExtension
    return MaterialReference(
      folderGrantName: DirectOneDrive.grantName, relativePath: path,
      displayName: (name as NSString).deletingPathExtension, fileKind: MaterialFileKind(fileExtension: ext),
      oneDriveItemID: item, oneDriveDriveID: "drive-1")
  }

  // MARK: Verweis

  @Test("Verweis aus einem Element: Pfad ab der Wurzel, fester Name, Kennungen (ADR-0022)")
  func directReferenceFromItem() throws {
    let reference = try #require(
      DirectOneDrive.reference(
        driveID: "drive-1", itemID: "item-1", name: "Vokabeltest 8b.pdf", parentPath: "/drive/root:/Englisch/Unit%203"))
    #expect(reference.folderGrantName == "OneDrive (direkt)")
    #expect(reference.relativePath == "Englisch/Unit 3/Vokabeltest 8b.pdf")
    #expect(reference.displayName == "Vokabeltest 8b")
    #expect(reference.fileKind == .pdf)
    #expect(reference.oneDriveItemID == "item-1")
    #expect(reference.oneDriveDriveID == "drive-1")
    #expect(reference.isDirectOneDrive)
  }

  @Test("Datei in der Wurzel und unbekannter Elternpfad ergeben nur den Namen")
  func directReferenceAtRoot() throws {
    let atRoot = try #require(
      DirectOneDrive.reference(driveID: "d", itemID: "i", name: "Unit 3.pptx", parentPath: "/drive/root:"))
    #expect(atRoot.relativePath == "Unit 3.pptx")
    let unknown = try #require(DirectOneDrive.reference(driveID: "d", itemID: "i", name: "Unit 3.pptx", parentPath: nil))
    #expect(unknown.relativePath == "Unit 3.pptx")
    #expect(DirectOneDrive.reference(driveID: "", itemID: "i", name: "x.pdf", parentPath: nil) == nil)
    #expect(DirectOneDrive.reference(driveID: "d", itemID: "i", name: "", parentPath: nil) == nil)
  }

  @Test("Ein direkter Verweis kodiert nur die bekannten sechs Felder (ADR-0020)")
  func directReferenceEncodesKnownKeysOnly() throws {
    let data = try JSONEncoder().encode(direct("Englisch/Vokabeltest 8b.pdf"))
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(
      Set(object.keys)
        == ["folderGrantName", "relativePath", "displayName", "fileKind", "oneDriveItemID", "oneDriveDriveID"])
  }

  @Test("Der feste Name gilt ohne Groß-/Kleinschreibung, NFC und Leerraum als reserviert")
  func reservedNameIgnoresCaseAndNFC() {
    #expect(DirectOneDrive.isReservedName("OneDrive (direkt)"))
    #expect(DirectOneDrive.isReservedName("  onedrive (DIREKT) "))
    #expect(!DirectOneDrive.isReservedName("OneDrive"))
    let grant = MaterialReference(
      folderGrantName: "Schule", relativePath: "a.pdf", displayName: "a", fileKind: .pdf, oneDriveItemID: "x",
      oneDriveDriveID: "y")
    #expect(!grant.isDirectOneDrive)
  }

  @Test("Umbenennen und Verschieben in OneDrive ziehen Pfad, Anzeigename und Dateiart nach")
  func updatedFollowsRenameAndMove() throws {
    let old = direct("Englisch/Vokabeltest 8b.pdf")
    let new = try #require(
      DirectOneDrive.updated(old, name: "Vokabeltest 9c.pdf", parentPath: "/drive/root:/Archiv"))
    #expect(new.relativePath == "Archiv/Vokabeltest 9c.pdf")
    #expect(new.displayName == "Vokabeltest 9c")
    #expect(new.oneDriveItemID == old.oneDriveItemID)
    #expect(new.folderGrantName == DirectOneDrive.grantName)
  }

  @Test("Unveränderter Ort ergibt nil; ein Verweis über eine Freigabe wird nie umgeschrieben")
  func updatedUnchangedIsNil() {
    let old = direct("Englisch/Vokabeltest 8b.pdf")
    #expect(DirectOneDrive.updated(old, name: "Vokabeltest 8b.pdf", parentPath: "/drive/root:/Englisch") == nil)
    // Ohne Elternpfad (fremdes Laufwerk) bleibt der Ordner, nur der Name zählt.
    #expect(DirectOneDrive.updated(old, name: "Vokabeltest 8b.pdf", parentPath: nil) == nil)
    let grant = MaterialReference(folderGrantName: "Schule", relativePath: "a.pdf", displayName: "a", fileKind: .pdf)
    #expect(DirectOneDrive.updated(grant, name: "b.pdf", parentPath: "/drive/root:") == nil)
  }

  @Test("Ordner eines Verweises ab der Wurzel")
  func folderPathOfReference() {
    #expect(DirectOneDrive.folderPath(of: direct("Englisch/Unit 3/a.pdf")) == "Englisch/Unit 3")
    #expect(DirectOneDrive.folderPath(of: direct("a.pdf")) == "")
  }

  // MARK: Zustand

  @Test("Abgemeldet: nicht verfügbar mit Grund grantMissing, auch mit Zwischenspeicher")
  func notSignedInIsGrantMissing() {
    for cache in [DirectCacheState.none, .current, .stale] {
      #expect(
        DirectOneDrive.availability(isSignedIn: false, isOnline: true, needsLocalCopy: true, cache: cache)
          == .unavailable(.grantMissing))
    }
  }

  @Test("Offline mit bekannt veraltetem Stand: älterer Stand, nie still aktuell (NFR-1)")
  func staleCacheOfflineIsNotCurrent() {
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: false, needsLocalCopy: true, cache: .stale)
        == .onDevice(isCurrent: false))
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: true, needsLocalCopy: true, cache: .stale)
        == .downloading(progress: nil))
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: false, needsLocalCopy: true, cache: .current)
        == .onDevice(isCurrent: true))
  }

  @Test("Ohne Kopie: online wird geladen, offline nicht verfügbar")
  func missingCacheOnlineDownloads() {
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: true, needsLocalCopy: true, cache: .none)
        == .downloading(progress: nil))
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: false, needsLocalCopy: true, cache: .none)
        == .unavailable(.notDownloadedOffline))
  }

  @Test("Office-Dateien brauchen keine Kopie: Zustand folgt dem Netz")
  func officeWithoutCopyFollowsNetwork() {
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: true, needsLocalCopy: false, cache: .none)
        == .onDevice(isCurrent: true))
    #expect(
      DirectOneDrive.availability(isSignedIn: true, isOnline: false, needsLocalCopy: false, cache: .none)
        == .unavailable(.notDownloadedOffline))
  }

  // MARK: Öffnen-Weg

  private func context(_ kind: MaterialFileKind, ext: String, availability: MaterialAvailability, online: Bool = true)
    -> OpenContext
  {
    OpenContext(
      fileKind: kind, officeApp: OfficeApp(fileExtension: ext), availability: availability, isOnline: online,
      isMicrosoftSignedIn: true, isOfficeAppInstalled: false, oneDriveDocumentURL: nil)
  }

  @Test("Andere Datei ohne Cloud-Dokument öffnet die Webadresse statt einer Kopie")
  func routeOtherKindOpensWebAddress() {
    let route = DirectOneDrive.route(
      context(.document, ext: "docx", availability: .onDevice(isCurrent: true)), isSignedIn: true)
    #expect(route == .webAddress)
  }

  @Test("Abgemeldet oder offline öffnet eine andere Datei nicht")
  func routeSignedOutUnavailable() {
    #expect(
      DirectOneDrive.route(context(.other, ext: "zip", availability: .onDevice(isCurrent: true)), isSignedIn: false)
        == .route(.unavailable(.grantMissing)))
    #expect(
      DirectOneDrive.route(
        context(.other, ext: "zip", availability: .onDevice(isCurrent: true), online: false), isSignedIn: true)
        == .route(.unavailable(.notDownloadedOffline)))
  }

  @Test("PDF und Präsentation folgen dem Router")
  func routeViewerKeepsRouter() {
    #expect(
      DirectOneDrive.route(context(.pdf, ext: "pdf", availability: .downloading(progress: nil)), isSignedIn: true)
        == .route(.waitForDownload(then: .viewer)))
    var presentation = context(.presentation, ext: "pptx", availability: .onDevice(isCurrent: true))
    presentation.presentationInApp = true
    #expect(DirectOneDrive.route(presentation, isSignedIn: true) == .route(.presentationViewer))
    var cloud = context(.document, ext: "docx", availability: .onDevice(isCurrent: true))
    cloud.isOfficeAppInstalled = true
    cloud.oneDriveDocumentURL = "https://d.docs.live.net/ABC/a.docx"
    #expect(DirectOneDrive.route(cloud, isSignedIn: true) == .route(.officeCloud(documentURL: "https://d.docs.live.net/ABC/a.docx")))
  }

  // MARK: Spiegel der Notizen

  private let doc = "Vokabeltest 8b.pdf"
  private let lessonFile = "Vokabeltest 8b.frontstage-notizen/2026-11-17_8b_englisch_1.json"

  @Test("Neue und geänderte Notiz-Dateien werden hochgeladen, gleiche nicht")
  func mirrorDiffUploadsChangedAndNew() {
    let pdf = "Vokabeltest 8b – Notizen 8b 2026-11-17.pdf"
    let changes = DirectOneDrive.mirrorChanges(
      before: [lessonFile: Data([1]), pdf: Data([2])],
      after: [lessonFile: Data([1, 2]), pdf: Data([2]), "Vokabeltest 8b.frontstage-notizen": Data()],
      documentFileName: doc)
    #expect(changes.uploads == [lessonFile])
    #expect(changes.deletions.isEmpty)
  }

  @Test("Verschwundene Notiz-Dateien werden gelöscht")
  func mirrorDiffDeletesRemoved() {
    let pdf = "Vokabeltest 8b – Notizen 8b 2026-11-17.pdf"
    let changes = DirectOneDrive.mirrorChanges(
      before: [lessonFile: Data([1]), pdf: Data([2])], after: [lessonFile: Data([1])], documentFileName: doc)
    #expect(changes.uploads.isEmpty)
    #expect(changes.deletions == [pdf])
  }

  @Test("Der Abgleich verwirft jeden Pfad außerhalb der Notizen, auch das Original (FR-3.4)")
  func mirrorDiffIgnoresForeignPaths() {
    let changes = DirectOneDrive.mirrorChanges(
      before: ["Andere.pdf": Data([1])],
      after: [doc: Data([9]), "../x.json": Data([1]), "Fremd.frontstage-notizen/2026-11-17_8b_englisch_1.json": Data([1])],
      documentFileName: doc)
    #expect(changes.uploads.isEmpty)
    #expect(changes.deletions.isEmpty)
  }

  // MARK: Auswahl

  @Test("Eine Graph-Seite mit Ordner, Datei und Folgelink wird gelesen")
  func entryPageDecodesGraphJSON() throws {
    let json = """
      {"value":[
        {"id":"f1","name":"Englisch","folder":{"childCount":3},
         "parentReference":{"driveId":"drive-1","id":"root-id","path":"/drive/root:"}},
        {"id":"i1","name":"Vokabeltest 8b.pdf","size":1200,"eTag":"\\"{E1},2\\"","file":{"mimeType":"application/pdf"},
         "webUrl":"https://example.com/i1",
         "parentReference":{"driveId":"drive-1","id":"f1","path":"/drive/root:/Englisch"}}
      ],"@odata.nextLink":"https://graph.microsoft.com/v1.0/next"}
      """
    let page = try JSONDecoder().decode(OneDriveEntryPage.self, from: Data(json.utf8))
    #expect(page.nextLink == "https://graph.microsoft.com/v1.0/next")
    #expect(page.value.count == 2)
    #expect(page.value[0].isFolder)
    #expect(page.value[0].childCount == 3)
    #expect(page.value[1].isFolder == false)
    #expect(page.value[1].eTag == "\"{E1},2\"")
    #expect(page.value[1].parentDriveID == "drive-1")
    #expect(page.value[1].parentID == "f1")
    #expect(page.value[1].parentPath == "/drive/root:/Englisch")
    #expect(page.value[1].fileKind == .pdf)
    let reference = page.value[1].directReference
    #expect(reference?.relativePath == "Englisch/Vokabeltest 8b.pdf")
    #expect(page.value[0].directReference == nil)
  }

  private func entry(_ name: String, folder: Bool = false) -> OneDriveEntry {
    OneDriveEntry(
      id: name, name: name, isFolder: folder, childCount: nil, size: nil, eTag: nil, webUrl: nil,
      parentDriveID: "drive-1", parentID: "p", parentPath: "/drive/root:")
  }

  @Test("Ordner zuerst, Zahlen numerisch, Notiz-Ordner ausgeblendet")
  func listingFoldersFirstAndHidesNotesFolders() {
    let sorted = OneDriveListing.sorted(
      [
        entry("Unit 10.pdf"), entry("unit 2.pdf"), entry("Zeugnisse", folder: true),
        entry("Vokabeltest 8b.frontstage-notizen", folder: true), entry("Arbeitsblätter", folder: true),
      ], kinds: nil)
    #expect(sorted.map(\.name) == ["Arbeitsblätter", "Zeugnisse", "unit 2.pdf", "Unit 10.pdf"])
  }

  @Test("Mit Dateiarten bleiben Ordner und passende Dateien")
  func listingFiltersKinds() {
    let sorted = OneDriveListing.sorted(
      [entry("a.pdf"), entry("b.pptx"), entry("c.png"), entry("Ordner", folder: true)], kinds: [.pdf, .image])
    #expect(sorted.map(\.name) == ["Ordner", "a.pdf", "c.png"])
  }
}
