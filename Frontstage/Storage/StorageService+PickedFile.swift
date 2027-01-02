import Foundation
import FrontstageCore

/// Dateien aus dem Finder oder der Dateiauswahl (FR-3.9): Liegt die Datei im eigenen OneDrive, entsteht derselbe Verweis wie
/// beim Wählen im Materialregal (ADR-0022). Der Abgleich selbst steht im Kern (`PickedOneDriveFile`).
extension StorageService {
  /// So lange darf die Suche in OneDrive höchstens dauern; danach gilt der Weg über die Ordnerfreigabe.
  static let pickedFileLimit: Duration = .seconds(10)

  /// Verweis für eine neue Zuordnung: OneDrive, wenn die Datei dort sicher gefunden wird, sonst über die Ordnerfreigabe;
  /// `nil` = weder noch.
  func assignableReference(forPickedFile url: URL) async -> MaterialReference? {
    if let direct = await oneDriveReference(forPickedFile: url) { return direct }
    return reference(forPickedFile: url)
  }

  /// Orte, unter denen diese Datei zugeordnet sein kann: über die Freigabe und direkt aus OneDrive. Nur für Anzeigen –
  /// der OneDrive-Ort folgt allein aus dem Pfad und ist nicht geprüft.
  func possibleLocationKeys(forFile url: URL) -> [String] {
    var keys: [String] = []
    if let granted = reference(forPickedFile: url) { keys.append(granted.locationKey) }
    if let picked = Self.pickedOneDriveFile(url),
      let direct = DirectOneDrive.reference(
        driveID: "-", itemID: "-", name: picked.fileName, parentPath: "root:/" + Self.percentEncoded(picked.folderPath))
    {
      keys.append(direct.locationKey)
    }
    return keys
  }

  private func oneDriveReference(forPickedFile url: URL) async -> MaterialReference? {
    guard isMicrosoftSignedIn, isOnline, let client = directOneDrive, let picked = Self.pickedOneDriveFile(url)
    else { return nil }
    // Swift-Hinweis: Frist über `FirstOutcome` statt `withTaskGroup`, weil die Token-Abfrage nicht abbrechbar ist
    // (Begründung bei `fetchItem`).
    return await withCheckedContinuation { (continuation: CheckedContinuation<MaterialReference?, Never>) in
      let outcome = FirstOutcome(continuation)
      outcome.adopt(
        Task { @MainActor in
          // Abseits des Hauptthreads: Ein Dateizugriff in der Cloud-Ablage kann warten. Gelesen werden nur Angaben zur Datei,
          // das lädt sie nicht herunter.
          let file = await Task.detached { Self.fingerprint(of: url) }.value
          let entries = (try? await client.children(atRootPath: picked.folderPath)) ?? []
          outcome.finish(picked.entry(among: entries, size: file.size, modified: file.modified)?.directReference)
        })
      outcome.adopt(
        Task { @MainActor in
          // Abbruch (Ergebnis kam zuerst) darf keine Frist melden.
          guard (try? await Task.sleep(for: Self.pickedFileLimit)) != nil else { return }
          outcome.finish(nil)
        })
    }
  }

  private static func pickedOneDriveFile(_ url: URL) -> PickedOneDriveFile? {
    guard url.isFileURL else { return nil }
    return PickedOneDriveFile(path: url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false))
  }

  private static func percentEncoded(_ path: String) -> String {
    path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
  }

  nonisolated private static func fingerprint(of url: URL) -> (size: Int?, modified: Date?) {
    // Dateien aus der Dateiauswahl sind in der Sandbox erst danach lesbar; bei gezogenen Dateien schadet es nicht.
    let isScoped = url.startAccessingSecurityScopedResource()
    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
    return (values?.fileSize, values?.contentModificationDate)
  }
}
