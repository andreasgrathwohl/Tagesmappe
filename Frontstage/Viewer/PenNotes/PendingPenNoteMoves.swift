import Foundation
import FrontstageCore
import OSLog

/// Warteliste der Umbenennungen von Notiz-Dateien (ADR-0011): `Application Support/PenNotes/pending-moves.json`,
/// aus Sicherungen ausgenommen und nur auf diesem Gerät (wird nie abgeglichen).
///
/// Ein Eintrag steht dort, **bevor** die erste Datei angefasst wird; bricht die App oder die Verbindung ab,
/// holt der nächste Durchgang den Rest nach. Die Datei enthält nur Verweis und Schlüsseltexte – keine Inhalte. Weil
/// darin Klassen und Dateinamen stehen, ist sie mit dem Geräteschlüssel verschlüsselt (NFR-5).
@MainActor final class PendingPenNoteMoves {
  /// Ein ausstehender Umzug derselben Datei von Stunde `fromKeyText` nach `toKeyText`.
  struct Entry: Codable, Hashable, Sendable {
    var id: UUID
    var folderGrantName: String
    var relativePath: String
    var displayName: String
    var fileKindRaw: String
    var fromKeyText: String
    var toKeyText: String

    init(id: UUID = UUID(), move: PenNoteMove) {
      self.id = id
      folderGrantName = move.reference.folderGrantName
      relativePath = move.reference.relativePath
      displayName = move.reference.displayName
      fileKindRaw = move.reference.fileKind.rawValue
      fromKeyText = move.from.storageText
      toKeyText = move.to.storageText
    }

    /// Verweis auf die Datei; die OneDrive-Kennungen werden bewusst nicht gespeichert (Ort über Freigabe + Pfad).
    var reference: MaterialReference {
      let kind =
        MaterialFileKind(rawValue: fileKindRaw)
        ?? MaterialFileKind(fileExtension: (displayName as NSString).pathExtension)
      return MaterialReference(
        folderGrantName: folderGrantName, relativePath: relativePath, displayName: displayName, fileKind: kind)
    }
  }

  private static let sealingName = "penNotes.moves"

  private let fileURL: URL
  private let sealer: LocalSealer
  private var entries: [Entry] = []
  /// Es gibt eine Warteliste, aber der Schlüsselbund ist gerade nicht lesbar.
  private var isWaitingForKey = false

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "PenNotes")

  static var defaultFileURL: URL {
    let base =
      (try? FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
      ?? FileManager.default.temporaryDirectory
    return base.appending(path: "PenNotes", directoryHint: .isDirectory).appending(path: "pending-moves.json")
  }

  init(fileURL: URL = PendingPenNoteMoves.defaultFileURL, sealer: LocalSealer = .shared) {
    self.fileURL = fileURL
    self.sealer = sealer
    guard let stored = try? Data(contentsOf: fileURL) else { return }
    read(stored)
    // Aus einer Version vor der Verschlüsselung: gleich ersetzen.
    if !SealedFrame.isSealed(stored) { save() }
  }

  /// Eine unlesbare Datei gilt als leere Warteliste. Inzwischen Angehängtes steht hinter dem Gespeicherten.
  private func read(_ stored: Data) {
    isWaitingForKey = sealer.isLocked(stored)
    if let data = sealer.open(stored, name: Self.sealingName) {
      entries = ((try? JSONDecoder().decode([Entry].self, from: data)) ?? []) + entries
    }
  }

  private func readIfWaiting() {
    if isWaitingForKey, let stored = try? Data(contentsOf: fileURL) { read(stored) }
  }

  /// Ausstehende Umzüge in der Reihenfolge, in der sie entstanden sind.
  func load() -> [Entry] {
    readIfWaiting()
    return entries
  }

  /// Hängt Umzüge an und speichert sofort (synchron), bevor eine Datei angefasst wird.
  func append(_ moves: [PenNoteMove]) {
    guard !moves.isEmpty else { return }
    entries += moves.map { Entry(move: $0) }
    save()
  }

  func remove(_ entry: Entry) {
    entries.removeAll { $0.id == entry.id }
    save()
  }

  private func save() {
    readIfWaiting()
    do {
      try FileManager.default.createDirectory(
        at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try sealer.write(try JSONEncoder().encode(entries), to: fileURL, name: Self.sealingName)
      var url = fileURL
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try url.setResourceValues(values)
    } catch {
      // Der Stand im Speicher bleibt gültig; der nächste Durchgang läuft damit weiter.
      Self.logger.error("Warteliste der Notiz-Umzüge nicht gespeichert")
    }
  }
}
