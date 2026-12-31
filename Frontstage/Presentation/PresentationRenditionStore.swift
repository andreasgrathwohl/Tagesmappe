import Foundation
import FrontstageCore

/// Laufwerks- und Elementkennung einer Datei in OneDrive (aus `MaterialReference` oder über Graph gefunden).
struct OneDriveIdentifiers: Hashable, Sendable {
  let driveID: String
  let itemID: String

  /// Die im Verweis gespeicherten Kennungen; `nil`, wenn eine fehlt oder leer ist.
  init?(_ reference: MaterialReference) {
    guard let driveID = reference.oneDriveDriveID, !driveID.isEmpty,
      let itemID = reference.oneDriveItemID, !itemID.isEmpty
    else { return nil }
    self.init(driveID: driveID, itemID: itemID)
  }

  init(driveID: String, itemID: String) {
    self.driveID = driveID
    self.itemID = itemID
  }
}

/// Zwischenspeicher der Folien-Fassungen (FR-6.4, FR-3.4: nie eine Datei in der Ablage) unter
/// `Caches/Presentations/`: je Präsentation `<driveID>_<itemID>.pdf` und daneben `.json` mit eTag, Zeitpunkt und der
/// Folienstruktur **desselben** Stands (FR-6.5; `nil`, wenn sie sich nicht laden ließ). Die Angaben
/// sind mit dem Geräteschlüssel verschlüsselt; das PDF ist Unterrichtsmaterial und bleibt lesbar (NFR-5, ADR-0032).
///
/// `Caches` darf das System bei Platzmangel leeren; dann holt die App die Fassung beim nächsten Öffnen neu.
/// Arbeitet synchron mit Dateien und ist `Sendable` – große Schreibvorgänge laufen beim Aufrufer abseits des
/// Hauptthreads.
struct PresentationRenditionStore: Sendable {
  struct Entry: Equatable, Sendable {
    let url: URL
    let eTag: String
    let fetchedAt: Date
    let structure: PresentationStructure?
  }

  /// Swift-Hinweis: Ein optionales Feld wird beim Decodieren mit `decodeIfPresent` gelesen; ältere Dateien ohne
  /// `structure` bleiben lesbar.
  private struct Metadata: Codable {
    let eTag: String
    let fetchedAt: Date
    let structure: PresentationStructure?
  }

  private static let sealingName = "rendition"

  let directory: URL
  private let sealer: LocalSealer

  static var defaultDirectory: URL {
    URL.cachesDirectory.appending(path: "Presentations", directoryHint: .isDirectory)
  }

  init(directory: URL = PresentationRenditionStore.defaultDirectory, sealer: LocalSealer = .shared) {
    self.directory = directory
    self.sealer = sealer
  }

  /// Die gespeicherte Fassung; `nil`, wenn PDF oder Angaben fehlen oder unlesbar sind.
  func entry(for ids: OneDriveIdentifiers) -> Entry? {
    let (pdf, json) = urls(for: ids)
    guard FileManager.default.fileExists(atPath: pdf.path(percentEncoded: false)),
      let data = sealer.read(json, name: Self.sealingName),
      let metadata = try? JSONDecoder().decode(Metadata.self, from: data)
    else { return nil }
    return Entry(url: pdf, eTag: metadata.eTag, fetchedAt: metadata.fetchedAt, structure: metadata.structure)
  }

  /// Ersetzt die Fassung. Erst das PDF, dann die Angaben: Bricht es dazwischen ab, passt der alte eTag nicht
  /// zum neuen PDF, und die nächste Abfrage holt die Fassung erneut – nie umgekehrt.
  @discardableResult
  func save(
    _ pdfData: Data, eTag: String, fetchedAt: Date, structure: PresentationStructure?, for ids: OneDriveIdentifiers
  ) throws -> Entry {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let (pdf, json) = urls(for: ids)
    try? FileManager.default.removeItem(at: json)
    try pdfData.write(to: pdf, options: .atomic)
    try writeMetadata(Metadata(eTag: eTag, fetchedAt: fetchedAt, structure: structure), to: json)
    return Entry(url: pdf, eTag: eTag, fetchedAt: fetchedAt, structure: structure)
  }

  /// Ergänzt die Struktur zu einer vorhandenen Fassung (gleicher eTag), deren Struktur beim Holen fehlte.
  @discardableResult
  func saveStructure(_ structure: PresentationStructure, to entry: Entry, for ids: OneDriveIdentifiers) throws -> Entry {
    let (_, json) = urls(for: ids)
    try writeMetadata(Metadata(eTag: entry.eTag, fetchedAt: entry.fetchedAt, structure: structure), to: json)
    return Entry(url: entry.url, eTag: entry.eTag, fetchedAt: entry.fetchedAt, structure: structure)
  }

  private func writeMetadata(_ metadata: Metadata, to url: URL) throws {
    try sealer.write(try JSONEncoder().encode(metadata), to: url, name: Self.sealingName)
  }

  /// Dateiname ohne Endung: Kennungen mit Zeichen außerhalb von Buchstaben, Ziffern und `-!.` ersetzt durch `_`.
  static func baseName(for ids: OneDriveIdentifiers) -> String {
    "\(safe(ids.driveID))_\(safe(ids.itemID))"
  }

  private static func safe(_ text: String) -> String {
    String(
      text.unicodeScalars.map { scalar -> Character in
        let allowed = (scalar.isASCII && CharacterSet.alphanumerics.contains(scalar)) || "-!.".unicodeScalars.contains(scalar)
        return allowed ? Character(scalar) : "_"
      })
  }

  private func urls(for ids: OneDriveIdentifiers) -> (pdf: URL, json: URL) {
    let base = Self.baseName(for: ids)
    return (
      directory.appending(path: base + ".pdf", directoryHint: .notDirectory),
      directory.appending(path: base + ".json", directoryHint: .notDirectory)
    )
  }
}
