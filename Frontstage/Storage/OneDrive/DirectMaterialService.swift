import Foundation
import FrontstageCore

/// Zwischenspeicher direkt gewählter PDFs, Bilder und Videos (FR-3.5, FR-25, NFR-1) unter `Caches/DirectMaterial/`: je Datei
/// `<Laufwerk>_<Element>.<endung>` und daneben `.json` mit dem eTag des gespeicherten Stands. Nie in der Ablage
/// (FR-3.4). `Caches` darf das System leeren; dann lädt das nächste Bereithalten neu.
struct DirectMaterialCache: Sendable {
  struct Entry: Equatable, Sendable {
    let url: URL
    let eTag: String
  }

  private struct Metadata: Codable {
    let eTag: String
    let fileExtension: String
    let fetchedAt: Date
  }

  let directory: URL

  static var defaultDirectory: URL {
    URL.cachesDirectory.appending(path: "DirectMaterial", directoryHint: .isDirectory)
  }

  init(directory: URL = DirectMaterialCache.defaultDirectory) {
    self.directory = directory
  }

  /// Gespeicherte Fassung; `nil`, wenn Datei oder Angaben fehlen.
  func entry(for ids: OneDriveIdentifiers) -> Entry? {
    let json = metadataURL(for: ids)
    guard let data = try? Data(contentsOf: json),
      let metadata = try? JSONDecoder().decode(Metadata.self, from: data)
    else { return nil }
    let file = fileURL(for: ids, fileExtension: metadata.fileExtension)
    guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return nil }
    return Entry(url: file, eTag: metadata.eTag)
  }

  /// Ersetzt die Fassung. Erst die Angaben entfernen, dann Datei, dann Angaben schreiben: Bricht es dazwischen ab,
  /// fehlt der Eintrag und wird neu geladen – nie passt ein alter eTag zu einer neuen Datei.
  @discardableResult
  func save(_ data: Data, eTag: String, fileExtension: String, for ids: OneDriveIdentifiers) throws -> URL {
    try store(eTag: eTag, fileExtension: fileExtension, for: ids) { try data.write(to: $0, options: .atomic) }
  }

  /// Wie `save(_:…)`, übernimmt aber eine schon geladene Datei durch Verschieben (Videos).
  @discardableResult
  func save(fileAt source: URL, eTag: String, fileExtension: String, for ids: OneDriveIdentifiers) throws -> URL {
    try store(eTag: eTag, fileExtension: fileExtension, for: ids) { target in
      try? FileManager.default.removeItem(at: target)
      try FileManager.default.moveItem(at: source, to: target)
    }
  }

  /// Entfernt Videos, die vor `limit` geladen wurden: Sie sind groß, und nach drei Wochen ist die Stunde gehalten.
  func removeVideos(fetchedBefore limit: Date) {
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    for json in files where json.pathExtension == "json" {
      guard let data = try? Data(contentsOf: json),
        let metadata = try? JSONDecoder().decode(Metadata.self, from: data),
        metadata.fetchedAt < limit, MaterialFileKind(fileExtension: metadata.fileExtension) == .video
      else { continue }
      try? FileManager.default.removeItem(at: json)
      try? FileManager.default.removeItem(
        at: json.deletingPathExtension().appendingPathExtension(metadata.fileExtension))
    }
  }

  private func store(
    eTag: String, fileExtension: String, for ids: OneDriveIdentifiers, write: (URL) throws -> Void
  ) throws -> URL {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let ext = Self.safeExtension(fileExtension)
    try? FileManager.default.removeItem(at: metadataURL(for: ids))
    let file = fileURL(for: ids, fileExtension: ext)
    try write(file)
    try JSONEncoder().encode(Metadata(eTag: eTag, fileExtension: ext, fetchedAt: .now))
      .write(to: metadataURL(for: ids), options: .atomic)
    return file
  }

  /// Leert den ganzen Zwischenspeicher (Abmelden).
  func removeAll() {
    try? FileManager.default.removeItem(at: directory)
  }

  private func fileURL(for ids: OneDriveIdentifiers, fileExtension: String) -> URL {
    let base = PresentationRenditionStore.baseName(for: ids)
    let name = fileExtension.isEmpty ? base + ".bin" : base + "." + fileExtension
    return directory.appending(path: name, directoryHint: .notDirectory)
  }

  private func metadataURL(for ids: OneDriveIdentifiers) -> URL {
    directory.appending(path: PresentationRenditionStore.baseName(for: ids) + ".json", directoryHint: .notDirectory)
  }

  /// Nur Buchstaben und Ziffern (ASCII), klein; schützt den Dateinamen.
  static func safeExtension(_ text: String) -> String {
    String(text.lowercased().unicodeScalars.filter { $0.isASCII && CharacterSet.alphanumerics.contains($0) }.map(Character.init))
  }
}

/// Bereithalten, Zustand und Webadresse für direkt gewähltes OneDrive-Material (ADR-0022). Entschieden wird im Kern
/// (`DirectOneDrive.availability`); hier werden Fakten gesammelt und Graph-Aufrufe ausgeführt.
@MainActor final class DirectMaterialService {
  /// Graph-Zugang mit `Files.Read` (auch für die Auswahl).
  let client: any DirectOneDriveAccessing
  let cache: DirectMaterialCache
  private let isSignedIn: @MainActor () -> Bool
  private let isOnline: @MainActor () -> Bool
  /// Zuletzt in OneDrive gesehener eTag je Datei (Sitzung). Weicht er vom gespeicherten ab, ist der Stand veraltet.
  private var remoteETags: [OneDriveIdentifiers: String] = [:]
  /// Dateien, die Graph zuletzt nicht mehr fand (404): „nicht verfügbar“, Neu verknüpfen wird angeboten.
  private var missing: Set<OneDriveIdentifiers> = []
  /// Wann der eTag zuletzt mit OneDrive verglichen wurde (Sitzung, FR-3.8).
  private var checked: [OneDriveIdentifiers: Date] = [:]
  /// Videos, die gerade laden: Wer dasselbe Video öffnet, während es bereitgehalten wird, wartet auf dieses Laden.
  private var videoDownloads: [OneDriveIdentifiers: Task<URL, any Error>] = [:]

  /// So lange bleiben geladene Videos im Zwischenspeicher; länger als der weiteste Zeitraum (`PreloadHorizon`).
  static let videoLifetime: TimeInterval = 21 * 24 * 60 * 60

  init(
    client: any DirectOneDriveAccessing, cache: DirectMaterialCache = DirectMaterialCache(),
    isSignedIn: @escaping @MainActor () -> Bool, isOnline: @escaping @MainActor () -> Bool
  ) {
    self.client = client
    self.cache = cache
    self.isSignedIn = isSignedIn
    self.isOnline = isOnline
  }

  /// Ergebnis eines Zugriffs: die gespeicherte Datei und, falls die Datei in OneDrive umbenannt oder verschoben wurde,
  /// der nachgezogene Verweis (der Aufrufer schreibt ihn an alle Zuordnungen).
  struct Fetched: Equatable {
    let url: URL
    let updated: MaterialReference?
  }

  func cacheState(of reference: MaterialReference) -> DirectCacheState {
    guard let ids = OneDriveIdentifiers(reference), let entry = cache.entry(for: ids) else { return .none }
    if let remote = remoteETags[ids], remote != entry.eTag { return .stale }
    return .current
  }

  /// Letzter Vergleich mit OneDrive; `nil` = seit dem Start der App keiner.
  func checkedAt(_ reference: MaterialReference) -> Date? {
    OneDriveIdentifiers(reference).flatMap { checked[$0] }
  }

  func availability(of reference: MaterialReference) -> MaterialAvailability {
    if isSignedIn(), let ids = OneDriveIdentifiers(reference), missing.contains(ids) {
      return .unavailable(.fileMissing)
    }
    return DirectOneDrive.availability(
      isSignedIn: isSignedIn(), isOnline: isOnline(), needsLocalCopy: reference.fileKind.opensInApp,
      cache: cacheState(of: reference))
  }

  /// Gespeicherte Fassung ohne Netz, nur wenn sie aktuell ist (nie still ein älterer Stand).
  func currentCachedFile(for reference: MaterialReference) -> URL? {
    guard isSignedIn(), let ids = OneDriveIdentifiers(reference), cacheState(of: reference) == .current else {
      return nil
    }
    return cache.entry(for: ids)?.url
  }

  /// Aktuelle Fassung im Zwischenspeicher. Online: Element abfragen (eTag, Name, Ort), bei neuem eTag neu laden.
  /// Offline oder bei einem Netzfehler: nur eine aktuelle gespeicherte Fassung. `nil` = nicht erreichbar.
  /// `allowsExpensive: false` lädt ein Video nicht über Mobilfunk (Bereithalten).
  func localFile(for reference: MaterialReference, allowsExpensive: Bool = true) async -> Fetched? {
    guard isSignedIn(), let ids = OneDriveIdentifiers(reference) else { return nil }
    if isOnline() {
      do {
        guard let remote = try await client.entry(driveID: ids.driveID, itemID: ids.itemID) else {
          missing.insert(ids)
          return nil
        }
        missing.remove(ids)
        let eTag = remote.eTag ?? ""
        remoteETags[ids] = eTag
        checked[ids] = Date()
        let updated = DirectOneDrive.updated(reference, name: remote.name, parentPath: remote.parentPath)
        if let cached = cache.entry(for: ids), !eTag.isEmpty, cached.eTag == eTag {
          return Fetched(url: cached.url, updated: updated)
        }
        let current = updated ?? reference
        let url: URL
        if current.fileKind == .video {
          url = try await downloadVideo(
            ids, eTag: eTag, fileExtension: current.fileExtension, allowsExpensive: allowsExpensive)
        } else {
          let data = try await client.content(driveID: ids.driveID, itemID: ids.itemID)
          url = try cache.save(data, eTag: eTag, fileExtension: current.fileExtension, for: ids)
        }
        return Fetched(url: url, updated: updated)
      } catch {
        // Netz- oder Anmeldefehler: wie offline weiter.
      }
    }
    guard let url = currentCachedFile(for: reference) else { return nil }
    return Fetched(url: url, updated: nil)
  }

  /// Lädt ein Video in den Zwischenspeicher. Läuft für dieselbe Datei schon ein Laden, wird darauf gewartet; scheitert
  /// es (etwa weil das Bereithalten Mobilfunk meidet), lädt dieser Aufruf selbst.
  ///
  /// Swift-Hinweis: Der `Task` läuft unabhängig vom Aufrufer weiter. Schließt die Lehrkraft die Anzeige, ist das Video
  /// beim nächsten Öffnen trotzdem da.
  private func downloadVideo(
    _ ids: OneDriveIdentifiers, eTag: String, fileExtension: String, allowsExpensive: Bool
  ) async throws -> URL {
    if let running = videoDownloads[ids], let url = try? await running.value,
      let cached = cache.entry(for: ids), !eTag.isEmpty, cached.eTag == eTag
    {
      return url
    }
    let client = self.client
    let cache = self.cache
    let task = Task { () async throws -> URL in
      let file = try await client.download(
        driveID: ids.driveID, itemID: ids.itemID, allowsExpensive: allowsExpensive)
      defer { try? FileManager.default.removeItem(at: file) }
      return try cache.save(fileAt: file, eTag: eTag, fileExtension: fileExtension, for: ids)
    }
    videoDownloads[ids] = task
    defer { if videoDownloads[ids] == task { videoDownloads[ids] = nil } }
    return try await task.value
  }

  /// Hält PDFs, Bilder und Videos bereit (heute, nächster Unterrichtstag, beim Zuordnen). Videos kommen zuletzt, damit
  /// ein großes Video die Arbeitsblätter nicht aufhält, und nur ohne Mobilfunk. Liefert Paare (alt, neu) für
  /// Verweise, deren Datei in OneDrive umbenannt oder verschoben wurde. `onItem` läuft nach jeder Datei (Fortschritt).
  func prefetch(
    _ references: [MaterialReference], onItem: (MaterialReference) -> Void = { _ in }
  ) async -> [(old: MaterialReference, new: MaterialReference)] {
    guard isSignedIn(), isOnline() else { return [] }
    var updates: [(old: MaterialReference, new: MaterialReference)] = []
    var seen: Set<String> = []
    cache.removeVideos(fetchedBefore: Date(timeIntervalSinceNow: -Self.videoLifetime))
    let direct = references.filter { $0.isDirectOneDrive && $0.fileKind.opensInApp }
    for reference in direct.filter({ $0.fileKind != .video }) + direct.filter({ $0.fileKind == .video }) {
      guard seen.insert(reference.fileIdentity).inserted else { continue }
      if let fetched = await localFile(for: reference, allowsExpensive: false), let new = fetched.updated {
        updates.append((reference, new))
      }
      onItem(reference)
    }
    return updates
  }

  /// Webadresse der Datei (OneDrive-App oder Browser); `nil` ohne Anmeldung, Netz oder Treffer.
  func webAddress(for reference: MaterialReference) async -> URL? {
    guard isSignedIn(), isOnline(), let ids = OneDriveIdentifiers(reference),
      let remote = try? await client.entry(driveID: ids.driveID, itemID: ids.itemID),
      let address = remote.webUrl, let url = URL(string: address), url.scheme == "https"
    else { return nil }
    return url
  }

  /// Nach dem Abmelden: Zwischenspeicher leeren und vergessen, was Graph gemeldet hat (ADR-0022, Teilplan 22).
  func signedOut() {
    cache.removeAll()
    remoteETags = [:]
    missing = []
    checked = [:]
  }
}
