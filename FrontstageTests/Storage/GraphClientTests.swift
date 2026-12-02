import Foundation
import Testing

@testable import Frontstage

@Suite struct GraphClientTests {
  private static let itemJSON = """
    {"id":"01ABC","name":"Vokabeln Unit 4.pptx",
     "webUrl":"https://example-my.sharepoint.com/personal/m_example_com/Documents/Unterricht/Vokabeln%20Unit%204.pptx",
     "parentReference":{"driveId":"b!x","driveType":"business","path":"/drive/root:/Unterricht"}}
    """

  @Test("Element wird decodiert und mit Bearer-Token abgefragt (FR-5.1)")
  func itemDecodesAndSendsBearer() async throws {
    let server = StubURLProtocol.Server { _ in (200, Self.itemJSON) }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)

    let item = try await client.item(atRootPath: "Unterricht/Vokabeln Unit 4.pptx")

    #expect(item?.id == "01ABC")
    #expect(item?.parentReference.driveId == "b!x")
    let request = try #require(server.requests.first)
    #expect(
      request.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/me/drive/root:/Unterricht/Vokabeln%20Unit%204.pptx?$select=id,name,webUrl,parentReference"
    )
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
  }

  @Test("404 ergibt nil, 500 wirft")
  func notFoundIsNilServerErrorThrows() async throws {
    let missing = StubURLProtocol.Server { _ in (404, "{}") }
    let client = GraphClient(tokens: FakeTokens(), session: missing.session)
    #expect(try await client.item(atRootPath: "Weg.pptx") == nil)
    #expect(try await client.childNames(atRootPath: "Weg") == nil)

    let broken = StubURLProtocol.Server { _ in (500, "{}") }
    let failing = GraphClient(tokens: FakeTokens(), session: broken.session)
    await #expect(throws: GraphError.httpStatus(500)) {
      _ = try await failing.item(atRootPath: "Weg.pptx")
    }
  }

  @Test("Abfrage über Laufwerks- und Elementkennung")
  func itemByIdentifiers() async throws {
    let server = StubURLProtocol.Server { _ in (200, Self.itemJSON) }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    _ = try await client.item(driveID: "b!x", itemID: "01ABC")
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/drives/b%21x/items/01ABC?$select=id,name,webUrl,parentReference")
  }

  @Test("eTag über Laufwerks- und Elementkennung; 404 ergibt nil (FR-6.4)")
  func itemETagIsDecoded() async throws {
    let server = StubURLProtocol.Server { _ in (200, #"{"id":"01ABC","eTag":"\"{A1},4\"","cTag":"c","size":10}"#) }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    #expect(try await client.itemETag(driveID: "b!x", itemID: "01ABC") == "\"{A1},4\"")
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/drives/b%21x/items/01ABC?$select=id,eTag,cTag,size")

    let missing = StubURLProtocol.Server { _ in (404, "{}") }
    #expect(try await GraphClient(tokens: FakeTokens(), session: missing.session).itemETag(driveID: "b!x", itemID: "x") == nil)
  }

  @Test("Fassung: Adresse mit format=pdf, Bearer-Token, 60 s Zeitlimit; Fehlerstatus wirft (FR-6.4)")
  func pdfRenditionRequest() async throws {
    let server = StubURLProtocol.Server { _ in (200, "%PDF-1.7") }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    let data = try await client.pdfRendition(driveID: "b!x", itemID: "01ABC")
    #expect(data == Data("%PDF-1.7".utf8))
    let request = try #require(server.requests.first)
    #expect(
      request.url?.absoluteString == "https://graph.microsoft.com/v1.0/drives/b%21x/items/01ABC/content?format=pdf")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    #expect(request.timeoutInterval == 60)

    let failing = StubURLProtocol.Server { _ in (406, "{}") }
    await #expect(throws: GraphError.httpStatus(406)) {
      _ = try await GraphClient(tokens: FakeTokens(), session: failing.session).pdfRendition(driveID: "b!x", itemID: "x")
    }
  }

  @Test("Präsentation selbst: Adresse ohne format, Bearer-Token (Struktur desselben Stands, FR-6.5)")
  func presentationFileRequest() async throws {
    let server = StubURLProtocol.Server { _ in (200, "PK") }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    #expect(try await client.presentationFile(driveID: "b!x", itemID: "01ABC") == Data("PK".utf8))
    let request = try #require(server.requests.first)
    #expect(request.url?.absoluteString == "https://graph.microsoft.com/v1.0/drives/b%21x/items/01ABC/content")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
  }

  @Test("Umleitung zur Fassung geht ohne Authorization weiter, andere Köpfe bleiben (NFR-2)")
  func redirectDropsAuthorization() throws {
    var request = URLRequest(url: try #require(URL(string: "https://example.com/transform/pdf?token=abc")))
    request.setValue("Bearer test-token", forHTTPHeaderField: "Authorization")
    request.setValue("application/pdf", forHTTPHeaderField: "Accept")
    let followed = RedirectWithoutAuthorization.withoutAuthorization(request)
    #expect(followed.value(forHTTPHeaderField: "Authorization") == nil)
    #expect(followed.value(forHTTPHeaderField: "Accept") == "application/pdf")
    #expect(followed.url == request.url)
  }

  @Test("Hochladen: Sitzung mit If-Match und Bearer, Teile per PUT ohne Authorization mit Content-Range (FR-6.6)")
  func replaceContentUsesUploadSession() async throws {
    let server = StubURLProtocol.Server { request in
      if request.httpMethod == "POST" {
        return (200, #"{"uploadUrl":"https://example.com/up/session-1","expirationDateTime":"2026-12-01T10:00:00Z"}"#)
      }
      return (201, #"{"id":"01ABC"}"#)
    }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)

    try await client.replaceContent(Data(repeating: 7, count: 1000), driveID: "b!x", itemID: "01ABC", ifMatch: "\"{A},1\"")

    let requests = server.requests
    #expect(requests.count == 2)
    let session = try #require(requests.first)
    #expect(
      session.url?.absoluteString == "https://graph.microsoft.com/v1.0/drives/b%21x/items/01ABC/createUploadSession")
    #expect(session.httpMethod == "POST")
    #expect(session.value(forHTTPHeaderField: "If-Match") == "\"{A},1\"")
    #expect(session.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    let put = try #require(requests.last)
    #expect(put.httpMethod == "PUT")
    #expect(put.url?.absoluteString == "https://example.com/up/session-1")
    #expect(put.value(forHTTPHeaderField: "Authorization") == nil)
    #expect(put.value(forHTTPHeaderField: "Content-Range") == "bytes 0-999/1000")
  }

  /// Sitzungsantwort der Upload-Attrappe.
  private static let uploadSessionJSON =
    #"{"uploadUrl":"https://example.com/up/session-2","expirationDateTime":"2026-12-01T10:00:00Z"}"#

  @Test("Hochladen über 10 MiB: mehrere PUTs mit fortlaufendem Content-Range, Zwischenteile 202, letzter 201")
  func replaceContentUploadsSeveralChunks() async throws {
    let chunk = GraphClient.uploadChunkSize
    let total = 2 * chunk + 1000
    let server = StubURLProtocol.Server { request in
      if request.httpMethod == "POST" { return (200, Self.uploadSessionJSON) }
      let isLast = request.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(2 * chunk)-") == true
      return isLast ? (201, #"{"id":"01ABC"}"#) : (202, #"{"nextExpectedRanges":[]}"#)
    }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)

    try await client.replaceContent(Data(repeating: 7, count: total), driveID: "b!x", itemID: "01ABC", ifMatch: "e")

    let puts = server.requests.filter { $0.httpMethod == "PUT" }
    #expect(
      puts.map { $0.value(forHTTPHeaderField: "Content-Range") } == [
        "bytes 0-\(chunk - 1)/\(total)",
        "bytes \(chunk)-\(2 * chunk - 1)/\(total)",
        "bytes \(2 * chunk)-\(total - 1)/\(total)",
      ])
    #expect(puts.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil })
    #expect(!server.requests.contains { $0.httpMethod == "DELETE" })
  }

  @Test("Hochladen: Fehler mitten im Hochladen → Sitzung per DELETE verworfen, Fehler geworfen")
  func replaceContentCancelsSessionOnFailure() async throws {
    let chunk = GraphClient.uploadChunkSize
    let total = 2 * chunk + 1000
    let server = StubURLProtocol.Server { request in
      switch request.httpMethod {
      case "POST": return (200, Self.uploadSessionJSON)
      case "DELETE": return (204, "")
      default:
        let isFirst = request.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes 0-") == true
        return isFirst ? (202, #"{"nextExpectedRanges":[]}"#) : (500, #"{"error":{"code":"generalException"}}"#)
      }
    }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)

    await #expect(throws: GraphError.httpStatus(500)) {
      try await client.replaceContent(Data(repeating: 7, count: total), driveID: "b!x", itemID: "01ABC", ifMatch: "e")
    }

    let requests = server.requests
    #expect(requests.map(\.httpMethod) == ["POST", "PUT", "PUT", "DELETE"])
    let delete = try #require(requests.last)
    #expect(delete.url?.absoluteString == "https://example.com/up/session-2")
    #expect(delete.value(forHTTPHeaderField: "Authorization") == nil)
  }

  @Test("Hochladen: 412 bei der Sitzung wird geworfen, nichts hochgeladen")
  func replaceContentThrowsPreconditionFailed() async throws {
    let server = StubURLProtocol.Server { _ in (412, #"{"error":{"code":"resourceModified"}}"#) }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    await #expect(throws: GraphError.httpStatus(412)) {
      try await client.replaceContent(Data([1]), driveID: "b!x", itemID: "01ABC", ifMatch: "e")
    }
    #expect(server.requests.count == 1)
  }

  @Test("Teile: Vielfache von 320 KiB, letzter Rest, nichts bei leerer Datei")
  func uploadRangesAreChunked() {
    #expect(GraphClient.uploadChunkSize == 10 * 1024 * 1024)
    #expect(GraphClient.uploadChunkSize % 327_680 == 0)
    let ranges = GraphClient.uploadRanges(total: 25 * 1024 * 1024, chunkSize: GraphClient.uploadChunkSize)
    #expect(ranges.count == 3)
    #expect(ranges.first == 0..<GraphClient.uploadChunkSize)
    #expect(ranges.last?.upperBound == 25 * 1024 * 1024)
    #expect(GraphClient.uploadRanges(total: 0, chunkSize: 10).isEmpty)
  }

  @Test("Kindernamen werden aus der Seite gelesen")
  func childNamesAreDecoded() async throws {
    let server = StubURLProtocol.Server { _ in (200, #"{"value":[{"name":"a.pdf"},{"name":"b.pptx"}]}"#) }
    let client = GraphClient(tokens: FakeTokens(), session: server.session)
    #expect(try await client.childNames(atRootPath: "Schule/Unterricht") == ["a.pdf", "b.pptx"])
    #expect(
      server.requests.first?.url?.absoluteString
        == "https://graph.microsoft.com/v1.0/me/drive/root:/Schule/Unterricht:/children?$select=name")
  }
}
