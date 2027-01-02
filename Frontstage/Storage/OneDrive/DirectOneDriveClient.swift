import Foundation
import FrontstageCore

/// Graph-Zugriffe für direkt gewähltes OneDrive-Material (ADR-0022, FR-3.5): Auswahl, Inhalte, Notiz-Dateien.
/// Austauschbar für Tests.
protocol DirectOneDriveAccessing: Sendable {
  /// Kinder eines Ordners, alle Seiten; `driveID`/`folderID` `nil` = Wurzel des eigenen OneDrive.
  func children(driveID: String?, folderID: String?) async throws -> [OneDriveEntry]
  /// Kinder des Ordners `path` ab der Wurzel des eigenen OneDrive (`""` = Wurzel); 404 → `nil`.
  func children(atRootPath path: String) async throws -> [OneDriveEntry]?
  /// Kinder des Ordners `path` relativ zum Ordner `folderID` (z. B. der Notiz-Ordner neben dem Dokument); 404 → `nil`.
  func children(driveID: String, folderID: String, path: String) async throws -> [OneDriveEntry]?
  /// Suche im ganzen eigenen OneDrive; die erste Seite genügt.
  func search(_ query: String) async throws -> [OneDriveEntry]
  /// Element mit eTag und Elternordner; 404 → `nil`.
  func entry(driveID: String, itemID: String) async throws -> OneDriveEntry?
  /// Inhalt der Datei.
  func content(driveID: String, itemID: String) async throws -> Data
  /// Lädt die Datei auf die Platte statt in den Arbeitsspeicher (Videos, FR-25). Ergebnis ist eine temporäre Datei, die
  /// dem Aufrufer gehört. `allowsExpensive: false` lädt nicht über Mobilfunk oder einen Hotspot.
  func download(driveID: String, itemID: String, allowsExpensive: Bool) async throws -> URL
  /// Legt eine Datei unter `path` relativ zum Ordner `parentID` an oder ersetzt sie (Notiz-Dateien, `Files.ReadWrite`).
  func upload(_ data: Data, driveID: String, parentID: String, path: String) async throws
  /// Legt das Element in den Papierkorb; 404 gilt als erledigt.
  func delete(driveID: String, itemID: String) async throws
}

extension DirectOneDriveAccessing {
  /// Vorgabe über `content` (Tests); der echte Zugang lädt unmittelbar auf die Platte.
  func download(driveID: String, itemID: String, allowsExpensive: Bool) async throws -> URL {
    let data = try await content(driveID: driveID, itemID: itemID)
    let url = FileManager.default.temporaryDirectory.appending(
      path: "download-\(UUID().uuidString)", directoryHint: .notDirectory)
    try data.write(to: url)
    return url
  }
}

/// Umsetzung über Graph v1.0. Das Token geht nur an `graph.microsoft.com` (NFR-2): Folgelinks auf andere Hosts werden
/// nicht angefragt, Inhalte folgen der 302-Umleitung ohne `Authorization` (`RedirectWithoutAuthorization`).
///
/// Belege (Context7, Graph-Doku, 2026-12-12): `children` in Seiten zu 200 mit `@odata.nextLink`; `search(q='…')`;
/// `PUT …/items/{parent-id}:/{filename}:/content` bis 250 MB mit `Content-Type: text/plain`; `DELETE` legt in den
/// Papierkorb.
struct DirectOneDriveClient: DirectOneDriveAccessing {
  private static let base = "https://graph.microsoft.com/v1.0"
  static let select = "$select=id,name,size,eTag,webUrl,folder,file,parentReference,fileSystemInfo"
  /// Höchstens so viele Seiten je Ordner (je 200 Einträge); schützt vor endlosen Folgelinks.
  private static let maxPages = 25

  private let tokens: any AccessTokenProviding
  private let session: URLSession

  init(tokens: any AccessTokenProviding, session: URLSession = .shared) {
    self.tokens = tokens
    self.session = session
  }

  func children(driveID: String?, folderID: String?) async throws -> [OneDriveEntry] {
    let address: String
    if let driveID, let folderID {
      address = "\(Self.base)/drives/\(seg(driveID))/items/\(seg(folderID))/children?\(Self.select)&$top=200"
    } else {
      address = "\(Self.base)/me/drive/root/children?\(Self.select)&$top=200"
    }
    return try await allPages(from: address) ?? []
  }

  func children(atRootPath path: String) async throws -> [OneDriveEntry]? {
    let trimmed = Self.encodePath(path)
    guard !trimmed.isEmpty else { return try await children(driveID: nil, folderID: nil) }
    return try await allPages(from: "\(Self.base)/me/drive/root:/\(trimmed):/children?\(Self.select)&$top=200")
  }

  func children(driveID: String, folderID: String, path: String) async throws -> [OneDriveEntry]? {
    let address =
      "\(Self.base)/drives/\(seg(driveID))/items/\(seg(folderID)):/\(Self.encodePath(path)):/children?\(Self.select)&$top=200"
    return try await allPages(from: address)
  }

  func search(_ query: String) async throws -> [OneDriveEntry] {
    // OData: ein Apostroph im Text wird verdoppelt, danach wird der Ausdruck kodiert.
    let escaped = query.replacingOccurrences(of: "'", with: "''")
    let address = "\(Self.base)/me/drive/root/search(q='\(seg(escaped))')?\(Self.select)&$top=100"
    let page = try await get(address, as: OneDriveEntryPage.self)
    return page?.value ?? []
  }

  func entry(driveID: String, itemID: String) async throws -> OneDriveEntry? {
    try await get("\(Self.base)/drives/\(seg(driveID))/items/\(seg(itemID))?\(Self.select)", as: OneDriveEntry.self)
  }

  func content(driveID: String, itemID: String) async throws -> Data {
    let address = "\(Self.base)/drives/\(seg(driveID))/items/\(seg(itemID))/content"
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    var request = URLRequest(url: url, timeoutInterval: GraphClient.renditionTimeout)
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    let (data, response) = try await session.data(for: request, delegate: RedirectWithoutAuthorization())
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    guard (200..<300).contains(http.statusCode) else { throw GraphError.httpStatus(http.statusCode) }
    return data
  }

  /// Swift-Hinweis: `download(for:)` legt die Datei selbst an und räumt sie nicht auf; wer die URL bekommt, verschiebt
  /// oder löscht sie.
  func download(driveID: String, itemID: String, allowsExpensive: Bool) async throws -> URL {
    let address = "\(Self.base)/drives/\(seg(driveID))/items/\(seg(itemID))/content"
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    // Die Frist gilt je Pause zwischen zwei Datenpaketen, nicht für das ganze Laden.
    var request = URLRequest(url: url, timeoutInterval: GraphClient.renditionTimeout)
    request.allowsExpensiveNetworkAccess = allowsExpensive
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    let (file, response) = try await session.download(for: request, delegate: RedirectWithoutAuthorization())
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      try? FileManager.default.removeItem(at: file)
      guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
      throw GraphError.httpStatus(http.statusCode)
    }
    return file
  }

  func upload(_ data: Data, driveID: String, parentID: String, path: String) async throws {
    let address =
      "\(Self.base)/drives/\(seg(driveID))/items/\(seg(parentID)):/\(Self.encodePath(path)):/content"
    guard let url = URL(string: address) else { throw GraphError.invalidResponse }
    var request = URLRequest(url: url, timeoutInterval: GraphClient.renditionTimeout)
    request.httpMethod = "PUT"
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    // Laut Referenz Pflicht, unabhängig vom Inhalt.
    request.setValue("text/plain", forHTTPHeaderField: "Content-Type")
    request.httpBody = data
    let (_, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    guard (200..<300).contains(http.statusCode) else { throw GraphError.httpStatus(http.statusCode) }
  }

  func delete(driveID: String, itemID: String) async throws {
    guard let url = URL(string: "\(Self.base)/drives/\(seg(driveID))/items/\(seg(itemID))") else {
      throw GraphError.invalidResponse
    }
    var request = URLRequest(url: url)
    request.httpMethod = "DELETE"
    request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization")
    let (_, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw GraphError.invalidResponse }
    guard (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
      throw GraphError.httpStatus(http.statusCode)
    }
  }

  // MARK: Intern

  /// Folgt `@odata.nextLink`, solange er bei Graph bleibt; 404 der ersten Seite → `nil`.
  private func allPages(from address: String) async throws -> [OneDriveEntry]? {
    guard let first = try await get(address, as: OneDriveEntryPage.self) else { return nil }
    var entries = first.value
    var next = first.nextLink
    var pages = 1
    while let link = next, Self.isGraphAddress(link), pages < Self.maxPages {
      guard let page = try await get(link, as: OneDriveEntryPage.self) else { break }
      entries += page.value
      next = page.nextLink
      pages += 1
    }
    return entries
  }

  /// Nur Adressen bei Graph bekommen das Token.
  static func isGraphAddress(_ address: String) -> Bool {
    address.hasPrefix("https://graph.microsoft.com/")
  }

  private func get<Value: Decodable>(_ address: String, as type: Value.Type) async throws -> Value? {
    guard Self.isGraphAddress(address), let url = URL(string: address) else { throw GraphError.invalidResponse }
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

  private func seg(_ text: String) -> String { OfficeAddress.encodeSegment(text) }

  /// Je Segment kodiert (NFC), leere Teile entfallen.
  static func encodePath(_ path: String) -> String {
    path.split(separator: "/", omittingEmptySubsequences: true)
      .map { OfficeAddress.encodeSegment(String($0)) }
      .joined(separator: "/")
  }
}
