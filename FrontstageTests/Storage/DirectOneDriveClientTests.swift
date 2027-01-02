import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

@Suite struct DirectOneDriveClientTests {
  private static let select = "$select=id,name,size,eTag,webUrl,folder,file,parentReference,fileSystemInfo"

  private static func page(_ names: [String], next: String? = nil) -> String {
    let items = names.map {
      #"{"id":"\#($0)","name":"\#($0)","file":{},"parentReference":{"driveId":"drive-1","id":"root-id","path":"/drive/root:"}}"#
    }
    let link = next.map { #","@odata.nextLink":"\#($0)""# } ?? ""
    return #"{"value":[\#(items.joined(separator: ","))]\#(link)}"#
  }

  @Test("Wurzel: alle Seiten über den Folgelink, mit Bearer-Token (FR-3.5)")
  func rootChildrenFollowsNextLink() async throws {
    let next = "https://graph.microsoft.com/v1.0/me/drive/root/children?$skiptoken=2"
    let server = StubURLProtocol.Server { request in
      request.url?.absoluteString == next ? (200, Self.page(["b.pdf"])) : (200, Self.page(["a.pdf"], next: next))
    }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    let entries = try await client.children(driveID: nil, folderID: nil)
    #expect(entries.map(\.name) == ["a.pdf", "b.pdf"])
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/me/drive/root/children?\(Self.select)&$top=200")
    #expect(server.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer test-token" })
  }

  @Test("Ein Folgelink auf einen fremden Host wird nicht angefragt (NFR-2)")
  func foreignNextLinkIsIgnored() async throws {
    let server = StubURLProtocol.Server { _ in (200, Self.page(["a.pdf"], next: "https://example.com/steal")) }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    let entries = try await client.children(driveID: "drive-1", folderID: "f1")
    #expect(entries.count == 1)
    #expect(server.requests.count == 1)
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/drives/drive-1/items/f1/children?\(Self.select)&$top=200")
  }

  @Test("Ordner über den Pfad; 404 ergibt nil")
  func childrenAtPathMissingIsNil() async throws {
    let server = StubURLProtocol.Server { _ in (404, "{}") }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    #expect(try await client.children(atRootPath: "Englisch/Unit 3") == nil)
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/me/drive/root:/Englisch/Unit%203:/children?\(Self.select)&$top=200")
    #expect(try await client.children(driveID: "drive-1", folderID: "f1", path: "a.frontstage-notizen") == nil)
  }

  @Test("Suche verdoppelt Apostrophe und kodiert den Ausdruck")
  func searchEncodesQuery() async throws {
    let server = StubURLProtocol.Server { _ in (200, Self.page(["Unit 3.pptx"])) }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    let found = try await client.search("Tom's Unit")
    #expect(found.map(\.name) == ["Unit 3.pptx"])
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/me/drive/root/search(q='Tom%27%27s%20Unit')?\(Self.select)&$top=100")
  }

  @Test("Hochladen per PUT in den Elternordner mit text/plain; Löschen, 404 gilt als erledigt")
  func uploadAndDelete() async throws {
    let server = StubURLProtocol.Server { request in
      request.httpMethod == "DELETE" ? (404, "{}") : (201, "{}")
    }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    try await client.upload(
      Data("x".utf8), driveID: "drive-1", parentID: "p1", path: "Test.frontstage-notizen/2026-11-17_8b_englisch_1.json")
    try await client.delete(driveID: "drive-1", itemID: "i1")
    let put = try #require(server.requests.first)
    #expect(put.httpMethod == "PUT")
    #expect(
      put.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/drives/drive-1/items/p1:/Test.frontstage-notizen/2026-11-17_8b_englisch_1.json:/content"
    )
    #expect(put.value(forHTTPHeaderField: "Content-Type") == "text/plain")
    #expect(server.requests.last?.httpMethod == "DELETE")
  }

  @Test("Fehlerstatus beim Hochladen wirft")
  func uploadFailureThrows() async throws {
    let server = StubURLProtocol.Server { _ in (403, "{}") }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    await #expect(throws: GraphError.httpStatus(403)) {
      try await client.upload(Data("x".utf8), driveID: "d", parentID: "p", path: "a.json")
    }
  }

  @Test("Inhalt wird geladen")
  func contentLoads() async throws {
    let server = StubURLProtocol.Server { _ in (200, "PDF") }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    #expect(try await client.content(driveID: "drive-1", itemID: "i1") == Data("PDF".utf8))
    #expect(
      server.requests.first?.url?.absoluteString == "https://graph.microsoft.com/v1.0/drives/drive-1/items/i1/content")
  }

  @Test("Video wird als Datei geladen; ein Fehlerstatus ergibt keinen Inhalt (FR-25)")
  func downloadWritesFile() async throws {
    let server = StubURLProtocol.Server { _ in (200, "FILM") }
    let client = DirectOneDriveClient(tokens: FakeTokens(), session: server.session)
    let file = try await client.download(driveID: "drive-1", itemID: "i1", allowsExpensive: false)
    defer { try? FileManager.default.removeItem(at: file) }
    #expect(try Data(contentsOf: file) == Data("FILM".utf8))
    let broken = StubURLProtocol.Server { _ in (503, "") }
    let failing = DirectOneDriveClient(tokens: FakeTokens(), session: broken.session)
    await #expect(throws: GraphError.httpStatus(503)) {
      try await failing.download(driveID: "drive-1", itemID: "i1", allowsExpensive: true)
    }
  }
}
