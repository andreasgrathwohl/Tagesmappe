import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Merkt sich ersetzte Verweise (Nachziehen nach Umbenennen, Neu verknüpfen).
@MainActor private final class DirectReferenceStore: MaterialReferenceStore {
  var replaced: [(locationKey: String, reference: MaterialReference)] = []
  func linkedReferences(for keys: [LessonKey]) throws -> [(key: LessonKey, reference: MaterialReference)] { [] }
  func folderGrantNames() throws -> Set<String> { [] }
  func replaceReferences(atLocation locationKey: String, with reference: MaterialReference) throws -> Int {
    replaced.append((locationKey, reference))
    return 1
  }
}

/// Übergabe-Attrappe: zählt Webadressen und Datei-Übergaben.
@MainActor private final class WebSpyHandOff: DocumentHandingOff {
  var webAddresses: [URL] = []
  var fileHandOffs = 0
  func handOff(_ file: ScopedFile, anchor: HandOffAnchor) async -> Bool {
    fileHandOffs += 1
    file.close()
    return true
  }
  func openOfficeURI(_ uri: String, limit: Duration) async -> Bool? { false }
  func isInstalled(_ app: OfficeApp) -> Bool { false }
  func openWebAddress(_ url: URL) async -> Bool {
    webAddresses.append(url)
    return true
  }
}

private struct SilentDownloader: FileDownloading {
  func requestDownload(of url: URL) async {}
}

@MainActor @Suite struct StorageServiceDirectTests {
  let drive = FakeDirectOneDrive()
  private let store = DirectReferenceStore()
  private let spy = WebSpyHandOff()
  let cacheDirectory = FileManager.default.temporaryDirectory.appending(
    path: "storage-direct-\(UUID().uuidString)", directoryHint: .isDirectory)

  private func makeService(signedIn: Bool = true, online: Bool = true) -> StorageService {
    let grants = FolderGrantStore(
      fileURL: cacheDirectory.appending(path: "grants.json", directoryHint: .notDirectory))
    let account = MicrosoftAccount(signedInUsernameForTesting: signedIn ? "lehrkraft@example.com" : nil)
    let resolver = MaterialResolver(grants: grants)
    let server = StubURLProtocol.Server { _ in (404, "{}") }
    let network = NetworkMonitor(isOnline: online)
    let service = StorageService(
      grants: grants, references: store, resolver: resolver,
      prefetcher: Prefetcher(resolver: resolver, store: store, downloader: SilentDownloader()),
      network: network, account: account,
      oneDrive: OneDriveService(
        account: account, graph: GraphClient(tokens: FakeTokens(), session: server.session), grants: grants,
        resolver: resolver),
      handOff: spy, uriForm: .webStyle, preparationLimit: .seconds(1), handOverLimit: .seconds(1))
    service.directMaterial = DirectMaterialService(
      client: drive, cache: DirectMaterialCache(directory: cacheDirectory.appending(path: "cache")),
      isSignedIn: { account.isSignedIn }, isOnline: { network.isOnline })
    return service
  }

  private func reference(_ id: String, _ path: String) -> MaterialReference {
    let parts = path.split(separator: "/").map(String.init)
    return DirectOneDrive.reference(
      driveID: FakeDirectOneDrive.driveID, itemID: id, name: parts.last!,
      parentPath: "/drive/root:/" + parts.dropLast().joined(separator: "/"))!
  }

  @Test("Direktes PDF öffnet in der Anzeige aus dem Zwischenspeicher, ohne Freigabe (AK-100)")
  func directPDFOpensInViewer() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf", data: Data("PDF".utf8))
    let outcome = await makeService().open(reference(id, "Englisch/Vokabeltest 8b.pdf"), anchor: HandOffAnchor())
    guard case .showInViewer(let file) = outcome else {
      Issue.record("erwartet: Anzeige, war \(outcome)")
      return
    }
    #expect(try Data(contentsOf: file.url) == Data("PDF".utf8))
    file.close()
  }

  @Test("Andere Datei öffnet die Webadresse, nie eine Datei-Übergabe (FR-3.4)")
  func otherFileOpensWebAddress() async throws {
    let id = drive.addFile("Englisch/Liste.txt")
    let outcome = await makeService().open(reference(id, "Englisch/Liste.txt"), anchor: HandOffAnchor())
    guard case .handedOff = outcome else {
      Issue.record("erwartet: übergeben, war \(outcome)")
      return
    }
    #expect(spy.webAddresses.map(\.absoluteString) == ["https://onedrive.example.com/\(id)"])
    #expect(spy.fileHandOffs == 0)
  }

  @Test("Abgemeldet: nicht verfügbar mit grantMissing (AK-103)")
  func signedOutIsUnavailable() async throws {
    let id = drive.addFile("Vokabeltest 8b.pdf")
    let outcome = await makeService(signedIn: false).open(reference(id, "Vokabeltest 8b.pdf"), anchor: HandOffAnchor())
    guard case .unavailable(.grantMissing) = outcome else {
      Issue.record("erwartet: grantMissing, war \(outcome)")
      return
    }
  }

  @Test("Bereithalten beim Zuordnen lädt das PDF und zieht einen verschobenen Verweis nach (AK-104)")
  func didAssignPrefetchesAndFollowsMove() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf")
    let old = reference(id, "Englisch/Vokabeltest 8b.pdf")
    drive.move(itemID: id, toFolderPath: "Archiv", name: "Vokabeltest 9c.pdf")
    let sut = makeService()
    await sut.didAssign([old])
    #expect(drive.contentCalls == 1)
    #expect(store.replaced.first?.locationKey == old.locationKey)
    #expect(store.replaced.first?.reference.relativePath == "Archiv/Vokabeltest 9c.pdf")
  }

  @Test("Abmelden leert den Zwischenspeicher; Zuordnungen bleiben unangetastet")
  func signOutClearsCache() async throws {
    let id = drive.addFile("Vokabeltest 8b.pdf")
    let pdf = reference(id, "Vokabeltest 8b.pdf")
    let sut = makeService()
    await sut.didAssign([pdf])
    let file = sut.readableFile(for: pdf)
    #expect(file != nil)
    file?.close()
    sut.didSignOutOfMicrosoft()
    #expect(sut.directMaterial?.cache.entry(for: OneDriveIdentifiers(pdf)!) == nil)
    #expect(store.replaced.isEmpty)
  }

  // MARK: Vorladen (FR-3.8)

  @Test("Vorladen: fehlend, geladen und geprüft, dann neuere Version nachgeladen (AK-230, AK-231)")
  func preloadComparesVersions() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf", data: Data("v1".utf8))
    let pdf = reference(id, "Englisch/Vokabeltest 8b.pdf")
    let sut = makeService()
    sut.refreshPreloadStates(for: [pdf])
    #expect(sut.preloadSummary(for: [pdf]).ready == 0)
    await sut.preload([pdf])
    #expect(sut.preloadSummary(for: [pdf]).isComplete)
    #expect(sut.preloadSummary(for: [pdf]).checkedAt != nil)
    #expect(!sut.isPreloading)
    await sut.preload([pdf])
    #expect(drive.contentCalls == 1)
    drive.setData(Data("v2".utf8), itemID: id)
    await sut.preload([pdf])
    #expect(drive.contentCalls == 2)
    let file = try #require(sut.readableFile(for: pdf))
    #expect(try Data(contentsOf: file.url) == Data("v2".utf8))
    file.close()
  }

  @Test("Neuere Version gesehen, Laden gescheitert: veraltet statt geladen")
  func preloadReportsOutdated() async throws {
    let id = drive.addFile("Vokabeltest 8b.pdf", data: Data("v1".utf8))
    let pdf = reference(id, "Vokabeltest 8b.pdf")
    let sut = makeService()
    await sut.preload([pdf])
    drive.setData(Data("v2".utf8), itemID: id)
    drive.contentFailure = URLError(.networkConnectionLost)
    await sut.preload([pdf])
    // Online heißt „wird geladen“, also fehlend; nie „bereit“.
    #expect(sut.preloadSummary(for: [pdf]).ready == 0)
    #expect(sut.preloadSummary(for: [pdf]).open.count == 1)
  }

  @Test("Zwei Aufträge zugleich: beide fertig, jede Datei einmal geladen")
  func concurrentPreloadsShareOneRun() async throws {
    let first = drive.addFile("a.pdf"), second = drive.addFile("b.pdf")
    let a = reference(first, "a.pdf"), b = reference(second, "b.pdf")
    let sut = makeService()
    async let one: Void = sut.preload([a])
    async let two: Void = sut.preload([a, b])
    _ = await (one, two)
    #expect(sut.preloadSummary(for: [a, b]).isComplete)
    #expect(drive.contentCalls == 2)
  }

  @Test("Word direkt aus OneDrive zählt als „nur mit Netz“")
  func documentNeedsNetwork() async throws {
    let id = drive.addFile("Arbeitsblatt.docx")
    let sut = makeService()
    let word = reference(id, "Arbeitsblatt.docx")
    await sut.preload([word])
    #expect(sut.preloadSummary(for: [word]).needsNetwork == 1)
    #expect(sut.preloadSummary(for: [word]).total == 0)
  }

  // MARK: Dateien aus dem Finder (FR-3.9)

  /// Legt die Datei dort an, wo OneDrive sie am Mac synchronisiert.
  private func localFile(_ path: String, data: Data, root: String = "OneDrive-Personal") throws -> URL {
    let url = cacheDirectory.appending(path: "Library/CloudStorage/\(root)/\(path)", directoryHint: .notDirectory)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url)
    return url
  }

  @Test("FR-3.9: Datei aus dem OneDrive-Ordner ergibt denselben Verweis wie aus dem Regal, auch mit Umlauten")
  func finderFileBecomesDirectReference() async throws {
    let data = Data("PDF".utf8)
    let id = drive.addFile("Übungen/Brüche 8b.pdf", data: data)
    let url = try localFile("U\u{0308}bungen/Bru\u{0308}che 8b.pdf", data: data)
    let service = makeService()
    let shelf = try #require(try await drive.children(atRootPath: "Übungen")?.first?.directReference)
    let picked = try #require(await service.assignableReference(forPickedFile: url))
    #expect(picked == shelf)
    #expect(picked.oneDriveItemID == id)
    #expect(service.possibleLocationKeys(forFile: url) == [shelf.locationKey])
  }

  @Test("FR-3.9: Abgemeldet, offline, anderer Inhalt, anderes Konto, nicht hochgeladen oder Fehler: kein OneDrive-Verweis")
  func finderFileFallsBack() async throws {
    let data = Data("PDF".utf8)
    drive.addFile("Englisch/Blatt.pdf", data: data)
    let url = try localFile("Englisch/Blatt.pdf", data: data)
    #expect(await makeService(signedIn: false).assignableReference(forPickedFile: url) == nil)
    #expect(await makeService(online: false).assignableReference(forPickedFile: url) == nil)
    let changed = try localFile("Englisch/Blatt.pdf", data: Data("andere Fassung".utf8), root: "OneDrive-Persönlich")
    #expect(await makeService().assignableReference(forPickedFile: changed) == nil)
    let school = try localFile("Englisch/Blatt.pdf", data: data, root: "OneDrive-Musterschule")
    #expect(await makeService().assignableReference(forPickedFile: school) == nil)
    let fresh = try localFile("Englisch/Neu.pdf", data: data)
    #expect(await makeService().assignableReference(forPickedFile: fresh) == nil)
    drive.failure = URLError(.timedOut)
    #expect(await makeService().assignableReference(forPickedFile: url) == nil)
  }

  @Test("FR-3.9: Andere Größe online, aber gleiche Änderungszeit (SharePoint): derselbe Verweis")
  func finderFileMatchesByDate() async throws {
    drive.driveType = "business"
    let id = drive.addFile("Folien.pptx", data: Data("von SharePoint ergänzt".utf8))
    let url = try localFile("Folien.pptx", data: Data("lokal".utf8), root: "OneDrive-Musterschule")
    let modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    drive.setModified(modified, itemID: id)
    #expect(await makeService().assignableReference(forPickedFile: url)?.oneDriveItemID == id)
  }
}
