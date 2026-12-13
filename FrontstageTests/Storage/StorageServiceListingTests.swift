import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Attrappe: kein Verweis im Speicher.
@MainActor private final class EmptyReferenceStore: MaterialReferenceStore {
  func linkedReferences(for keys: [LessonKey]) throws -> [(key: LessonKey, reference: MaterialReference)] { [] }
  func folderGrantNames() throws -> Set<String> { [] }
  func replaceReferences(atLocation locationKey: String, with reference: MaterialReference) throws -> Int { 0 }
}

/// Attrappe: übergibt nie wirklich.
@MainActor private final class IdleHandOff: DocumentHandingOff {
  func handOff(_ file: ScopedFile, anchor: HandOffAnchor) async -> Bool {
    file.close()
    return true
  }
  func openOfficeURI(_ uri: String, limit: Duration) async -> Bool? { false }
  func isInstalled(_ app: OfficeApp) -> Bool { false }
  func openWebAddress(_ url: URL) async -> Bool { false }
}

/// Attrappe: fordert nie wirklich an.
private struct IdleDownloader: FileDownloading {
  func requestDownload(of url: URL) async {}
}

/// Ordnerinhalt einer Freigabe für das Materialregal (UI-29.3, FR-4.3).
@MainActor @Suite struct StorageServiceListingTests {
  let root: URL
  let folder: URL
  let grants: FolderGrantStore
  private let store = EmptyReferenceStore()
  private let handOff = IdleHandOff()

  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "storage-listing-\(UUID().uuidString)", directoryHint: .isDirectory)
    folder = root.appending(path: "Unterricht", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: folder.appending(path: "8b", directoryHint: .isDirectory), withIntermediateDirectories: true)
    for name in ["Vokabeln Unit 4.pptx", "Arbeitsblatt Brüche.pdf", ".versteckt.pdf", "8b/Lösung Brüche.pdf"] {
      try Data("x".utf8).write(to: folder.appending(path: name, directoryHint: .notDirectory))
    }
    grants = FolderGrantStore(fileURL: root.appending(path: "FolderGrants.json", directoryHint: .notDirectory))
    _ = try grants.add(folderURL: folder, name: "Unterricht")
  }

  private func makeService() -> StorageService {
    let server = StubURLProtocol.Server { _ in (404, "{}") }
    let account = MicrosoftAccount(signedInUsernameForTesting: nil)
    let resolver = MaterialResolver(grants: grants)
    let oneDrive = OneDriveService(
      account: account, graph: GraphClient(tokens: FakeTokens(), session: server.session),
      grants: grants, resolver: resolver)
    return StorageService(
      grants: grants, references: store, resolver: resolver,
      prefetcher: Prefetcher(resolver: resolver, store: store, downloader: IdleDownloader()),
      network: NetworkMonitor(isOnline: true), account: account, oneDrive: oneDrive, handOff: handOff,
      uriForm: .webStyle, preparationLimit: .seconds(1), handOverLimit: .seconds(1))
  }

  @Test("Regal: eine Ebene, nur Dateien, ohne versteckte, nach Namen sortiert")
  func listsFilesOfGrantOneLevel() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let service = makeService()
    let grant = try #require(service.grants.first)
    let names = try service.files(in: grant).map(\.lastPathComponent)
    #expect(names == ["Arbeitsblatt Brüche.pdf", "Vokabeln Unit 4.pptx"])
  }

  @Test("Regal: Freigabe ohne Ordner meldet einen Fehler statt einer leeren Liste")
  func missingFolderThrows() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let service = makeService()
    let grant = try #require(service.grants.first)
    try FileManager.default.removeItem(at: folder)
    #expect(throws: (any Error).self) { try service.files(in: grant) }
  }
}
