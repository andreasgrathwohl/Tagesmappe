import Foundation
import FrontstageCore

/// Liefert ein Zugriffstoken für Microsoft Graph (still, ohne Oberfläche).
protocol AccessTokenProviding: Sendable {
  func accessToken() async throws -> String
  /// `forceRefresh`: ein zwischengespeichertes Token übergehen und ein neues holen (nach HTTP 401).
  func accessToken(forceRefresh: Bool) async throws -> String
}

/// Swift-Hinweis: Eine Vorgabe-Implementierung in einer Protokoll-Erweiterung erfüllt die Anforderung für alle
/// Lieferanten, die sie nicht selbst haben (etwa die Attrappen der Tests); sie erneuert nicht erzwungen.
/// Weil die Methode im Protokoll selbst steht, ruft ein Aufruf über `any AccessTokenProviding` die eigene
/// Fassung eines Lieferanten auf, wenn er eine hat (`DataLocationTokenProvider`).
extension AccessTokenProviding {
  func accessToken(forceRefresh: Bool) async throws -> String { try await accessToken() }
}

enum GraphError: Error, Equatable {
  /// Ungültige Adresse oder keine HTTP-Antwort.
  case invalidResponse
  /// Unerwarteter HTTP-Status (404 wird nicht geworfen, sondern ergibt `nil`).
  case httpStatus(Int)
}

/// Schmaler Graph-Client. Lesend mit `Files.Read`; `replaceContent` (Übernehmen, FR-6.6) braucht einen Token-Lieferanten
/// mit `Files.ReadWrite`. Das Token geht nur an `graph.microsoft.com` (NFR-2).
struct GraphClient: Sendable {
  private static let base = "https://graph.microsoft.com/v1.0"
  private let tokens: any AccessTokenProviding
  private let session: URLSession

  init(tokens: any AccessTokenProviding, session: URLSession = .shared) {
    self.tokens = tokens
    self.session = session
  }

  /// `GET /me/drive/root:/{path}`; 404 ergibt `nil`.
  func item(atRootPath path: String) async throws -> OneDriveItem? {
    let address = "\(Self.base)/me/drive/root:/\(Self.encode(path))?$select=id,name,webUrl,parentReference"
    return try await get(address, as: OneDriveItem.self)
  }

  /// `GET /drives/{driveID}/items/{itemID}`; 404 ergibt `nil`.
  func item(driveID: String, itemID: String) async throws -> OneDriveItem? {
    let address =
      "\(Self.base)/drives/\(OfficeAddress.encodeSegment(driveID))/items/\(OfficeAddress.encodeSegment(itemID))?$select=id,name,webUrl,parentReference"
    return try await get(address, as: OneDriveItem.self)
  }

  /// eTag der Datei (`GET /drives/{driveID}/items/{itemID}?$select=id,eTag,cTag,size`); 404 ergibt `nil`.
  /// Ändert sich die Datei, ändert sich der eTag – daran erkennt die App eine veraltete Folien-Fassung (FR-6.4).
  func itemETag(driveID: String, itemID: String) async throws -> String? {
    let address =
      "\(Self.base)/drives/\(OfficeAddress.encodeSegment(driveID))/items/\(OfficeAddress.encodeSegment(itemID))?$select=id,eTag,cTag,size"
    return try await get(address, as: ETagOnly.self)?.eTag
  }

  /// Folien-Fassung als PDF (`GET …/content?format=pdf`, FR-6.4). Graph antwortet mit 302 auf eine
  /// vorab berechtigte Adresse beim Umwandlungsdienst; dorthin geht die Anfrage **ohne** `Authorization`
  /// (`RedirectWithoutAuthorization`), das Token bleibt bei `graph.microsoft.com` (NFR-2). Zeitlimit 60 s.
  /// Jeder Status außer 2xx wirft `GraphError.httpStatus`, auch 404.
  func pdfRendition(driveID: String, itemID: String) async throws -> Data {
    try await download(
      "\(Self.base)/drives/\(OfficeAddress.encodeSegment(driveID))/items/\(OfficeAddress.encodeSegment(itemID))/content?format=pdf")
  }

  /// Die Präsentation selbst (`GET …/content`), aus demselben Stand wie die Fassung: Daraus liest die App die
  /// Folienstruktur (FR-6.5). Umleitung, Zeitlimit und Fehler wie bei `pdfRendition`.
  func presentationFile(driveID: String, itemID: String) async throws -> Data {
    try await download(
      "\(Self.base)/drives/\(OfficeAddress.encodeSegment(driveID))/items/\(OfficeAddress.encodeSegment(itemID))/content")
  }

  /// Lädt einen Inhalt; folgt der 302-Umleitung ohne `Authorization`. 2xx → Rumpf, sonst `GraphError.httpStatus`.
  private func download(_ address: String) async throws -> Data {
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    var request = URLRequest(url: url, timeoutInterval: Self.renditionTimeout)
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    // Swift-Hinweis: `data(for:delegate:)` hängt den Delegate nur an diese eine Aufgabe; die geteilte Sitzung
    // bleibt unverändert. Er bekommt die Umleitung zu sehen, bevor ihr gefolgt wird.
    let (data, response) = try await session.data(for: request, delegate: RedirectWithoutAuthorization())
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    guard (200..<300).contains(http.statusCode) else { throw GraphError.httpStatus(http.statusCode) }
    return data
  }

  /// Zeitlimit der Umwandlung; danach öffnet die App die Präsentation wie bisher.
  static let renditionTimeout: TimeInterval = 60

  // MARK: Schreiben (FR-6.6, `Files.ReadWrite`)

  /// Teilgröße beim Hochladen: 10 MiB = 32 × 320 KiB. Graph verlangt Vielfache von 320 KiB (327 680 Bytes) und
  /// höchstens 60 MiB je Anfrage; 10 MiB ist die empfohlene Größe (Referenz `driveItem: createUploadSession`).
  static let uploadChunkSize = 32 * 327_680

  /// Ersetzt den Inhalt einer vorhandenen Datei, **nur** wenn sie noch den Stand `ifMatch` hat (FR-6.6).
  ///
  /// 1. `POST /drives/{d}/items/{i}/createUploadSession` mit Bearer, `If-Match` und
  ///    `{"item":{"@microsoft.graph.conflictBehavior":"replace"}}` → `uploadUrl`. Passt der eTag nicht, antwortet
  ///    Graph mit `412 Precondition Failed`.
  /// 2. Inhalt in Teilen (`uploadChunkSize`) der Reihe nach per `PUT` an `uploadUrl`, mit `Content-Range`, **ohne**
  ///    `Authorization` (die Adresse ist vorab berechtigt; ein Token dort kann 401 ergeben, NFR-2). Zwischenteile
  ///    → 202, letzter Teil → 200/201.
  ///
  /// Jeder andere Status wirft `GraphError.httpStatus` (412 auch beim letzten Teil, 423 bei gesperrter Datei); eine
  /// begonnene Sitzung wird dann verworfen (`DELETE uploadUrl`, Fehler dabei egal).
  func replaceContent(_ data: Data, driveID: String, itemID: String, ifMatch: String) async throws {
    guard !data.isEmpty else { throw GraphError.invalidResponse }
    let address =
      "\(Self.base)/drives/\(OfficeAddress.encodeSegment(driveID))/items/\(OfficeAddress.encodeSegment(itemID))/createUploadSession"
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(ifMatch, forHTTPHeaderField: "If-Match")
    request.httpBody = Data(#"{"item":{"@microsoft.graph.conflictBehavior":"replace"}}"#.utf8)
    let (body, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    guard (200..<300).contains(http.statusCode) else { throw GraphError.httpStatus(http.statusCode) }
    let uploadSession = try JSONDecoder().decode(UploadSession.self, from: body)
    guard let uploadURL = URL(string: uploadSession.uploadUrl), uploadURL.scheme == "https" else {
      throw GraphError.invalidResponse
    }

    do {
      for range in Self.uploadRanges(total: data.count, chunkSize: Self.uploadChunkSize) {
        var put = URLRequest(url: uploadURL, timeoutInterval: Self.renditionTimeout)
        put.httpMethod = "PUT"
        put.setValue(
          "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(data.count)", forHTTPHeaderField: "Content-Range")
        // `Content-Length` setzt URLSession selbst aus dem Rumpf (der Kopf gehört zu den von ihr verwalteten).
        // Swift-Hinweis: `Data`-Indizes beginnen bei einem Ausschnitt nicht bei 0; daher von `startIndex` aus zählen.
        put.httpBody = data.subdata(in: (data.startIndex + range.lowerBound)..<(data.startIndex + range.upperBound))
        let (_, reply) = try await session.data(for: put)
        guard let status = (reply as? HTTPURLResponse)?.statusCode else { throw GraphError.invalidResponse }
        let isLast = range.upperBound == data.count
        let expected = isLast ? [200, 201] : [202]
        guard expected.contains(status) else { throw GraphError.httpStatus(status) }
      }
    } catch {
      await cancelUploadSession(uploadURL)
      throw error
    }
  }

  /// Teilbereiche zum Hochladen, der Reihe nach; alle außer dem letzten genau `chunkSize` groß.
  static func uploadRanges(total: Int, chunkSize: Int) -> [Range<Int>] {
    guard total > 0, chunkSize > 0 else { return [] }
    return stride(from: 0, to: total, by: chunkSize).map { $0..<min($0 + chunkSize, total) }
  }

  /// Verwirft eine Upload-Sitzung (ohne Token); ein Fehler ist egal, Graph räumt sie sonst nach Ablauf auf.
  private func cancelUploadSession(_ uploadURL: URL) async {
    var request = URLRequest(url: uploadURL)
    request.httpMethod = "DELETE"
    _ = try? await session.data(for: request)
  }

  private struct UploadSession: Decodable {
    let uploadUrl: String
  }

  /// Namen der Kinder eines Ordners (nur die erste Seite genügt für den Vergleich); 404 ergibt `nil`.
  func childNames(atRootPath path: String) async throws -> [String]? {
    let address = "\(Self.base)/me/drive/root:/\(Self.encode(path)):/children?$select=name"
    return try await get(address, as: ChildrenPage.self)?.value.map(\.name)
  }

  // MARK: Intern

  private struct ETagOnly: Decodable {
    let eTag: String?
  }

  private struct ChildrenPage: Decodable {
    struct Child: Decodable { let name: String }
    let value: [Child]
  }

  /// Je Segment kodiert (NFC), damit Leerzeichen, Umlaute und `#` im Pfad nicht die Adresse verändern.
  private static func encode(_ path: String) -> String {
    path.split(separator: "/", omittingEmptySubsequences: true)
      .map { OfficeAddress.encodeSegment(String($0)) }
      .joined(separator: "/")
  }

  private func get<Value: Decodable>(_ address: String, as type: Value.Type) async throws -> Value? {
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    var request = URLRequest(url: url)
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    switch http.statusCode {
    case 200..<300: return try JSONDecoder().decode(Value.self, from: data)
    case 404: return nil
    default: throw GraphError.httpStatus(http.statusCode)
    }
  }
}

/// Folgt Umleitungen, entfernt aber den Kopf `Authorization`: Die vorab berechtigte Adresse der Fassung liegt nicht
/// bei Graph, und das Graph-Token darf nur an `graph.microsoft.com` gehen (NFR-2).
///
/// `@unchecked Sendable` wie `ProgressDelegate`: `NSObject` ist nicht als `Sendable` gekennzeichnet; die Klasse hat
/// keine Eigenschaften.
///
/// Swift-Hinweis: Die `async`-Form der Delegate-Methode ist die von Swift erzeugte Fassung der Objective-C-Methode
/// mit `completionHandler`; der zurückgegebene Request wird ausgeführt, `nil` hieße „nicht folgen“.
final class RedirectWithoutAuthorization: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest
  ) async -> URLRequest? {
    Self.withoutAuthorization(request)
  }

  /// Dieselbe Anfrage ohne `Authorization`.
  static func withoutAuthorization(_ request: URLRequest) -> URLRequest {
    var copy = request
    copy.setValue(nil, forHTTPHeaderField: "Authorization")
    return copy
  }
}
