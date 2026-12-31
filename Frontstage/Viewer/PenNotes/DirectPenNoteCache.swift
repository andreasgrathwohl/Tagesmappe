import CryptoKit
import Foundation
import FrontstageCore

/// Zuletzt bekannte Stiftnotizen neben direkt gewähltem OneDrive-Material, damit die Anzeige sie ohne Netz zeigt
/// (NFR-1). Liegt im Zwischenspeicher des direkten Materials und verschwindet deshalb beim Abmelden mit ihm
/// (`DirectMaterialService.signedOut`, ADR-0022). Maßgeblich bleibt immer die Datei in OneDrive.
/// Verschlüsselt mit dem Geräteschlüssel (NFR-5).
struct DirectPenNoteCache: Sendable {
  private static let sealingName = "penNotes.cache"

  let directory: URL
  private let sealer: LocalSealer

  private struct Entry: Codable {
    let path: String
    let file: PenNoteFile
  }

  init(
    directory: URL = DirectMaterialCache.defaultDirectory.appending(path: "PenNotes", directoryHint: .isDirectory),
    sealer: LocalSealer = .shared
  ) {
    self.directory = directory
    self.sealer = sealer
  }

  func read(for reference: MaterialReference, key: LessonKey) -> PenNoteFileRead? {
    guard let url = url(for: reference, key: key), let data = sealer.read(url, name: Self.sealingName),
      let entry = try? JSONDecoder().decode(Entry.self, from: data)
    else { return nil }
    return .notes(entry.file, path: entry.path)
  }

  func save(_ file: PenNoteFile, path: String, for reference: MaterialReference, key: LessonKey) {
    guard let url = url(for: reference, key: key), let data = try? JSONEncoder().encode(Entry(path: path, file: file))
    else { return }
    // Nur ein Zwischenspeicher: Scheitert das Schreiben, fehlt der Stand beim nächsten Öffnen ohne Netz.
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? sealer.write(data, to: url, name: Self.sealingName)
  }

  func remove(for reference: MaterialReference, key: LessonKey) {
    guard let url = url(for: reference, key: key) else { return }
    try? FileManager.default.removeItem(at: url)
  }

  /// Alle Stunden eines Dokuments (nach Schieben oder Neu verknüpfen).
  func removeAll(for reference: MaterialReference) {
    guard let folder = folder(for: reference) else { return }
    try? FileManager.default.removeItem(at: folder)
  }

  /// Lesbare Einträge aus einer Version vor der Verschlüsselung; sie entstehen beim nächsten Öffnen neu.
  func removeLegacyFiles() {
    let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
    for file in files where file.pathExtension == "json" {
      if let data = try? Data(contentsOf: file), !SealedFrame.isSealed(data) { try? FileManager.default.removeItem(at: file) }
    }
  }

  private func folder(for reference: MaterialReference) -> URL? {
    guard let ids = OneDriveIdentifiers(reference) else { return nil }
    return directory.appending(path: PresentationRenditionStore.baseName(for: ids), directoryHint: .isDirectory)
  }

  /// Der Speichertext der Stunde enthält Zeichen, die in Dateinamen stören; der Hash ist eindeutig und kurz.
  private func url(for reference: MaterialReference, key: LessonKey) -> URL? {
    let name = SHA256.hash(data: Data(key.storageText.utf8)).map { String(format: "%02x", $0) }.joined()
    return folder(for: reference)?.appending(path: name + ".json", directoryHint: .notDirectory)
  }
}
