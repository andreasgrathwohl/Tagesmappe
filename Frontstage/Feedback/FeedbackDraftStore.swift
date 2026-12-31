import Foundation
import FrontstageCore

/// Hält den Entwurf einer Rückmeldung nur auf dem Gerät (FR-17.3): `draft.json` plus je Bildschirmfoto
/// `<id>.jpg` und, falls gezeichnet wurde, `<id>.drawing`. Der Ordner ist von Sicherungen ausgenommen.
/// Alles darin ist mit dem Geräteschlüssel verschlüsselt (NFR-5): Bildschirmfotos zeigen oft Klassen und Namen.
///
/// Swift-Hinweis: `@MainActor` bindet die ganze Klasse an den Hauptthread; der Zugriff aus SwiftUI
/// braucht dadurch keine Sperren.
@MainActor
final class FeedbackDraftStore {
  private let directory: URL
  private let sealer: LocalSealer
  private let fileManager = FileManager.default

  /// Application Support/Feedback.
  static let shared = FeedbackDraftStore(
    directory: URL.applicationSupportDirectory.appending(path: "Feedback", directoryHint: .isDirectory))

  /// Legt den Ordner an und nimmt ihn von der Sicherung aus. Misslingt das, arbeitet der Speicher weiter;
  /// `save` meldet den Fehler dann beim Schreiben.
  init(directory: URL, sealer: LocalSealer = .shared) {
    self.directory = directory
    self.sealer = sealer
    try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    var url = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }

  private var draftURL: URL { directory.appending(path: "draft.json", directoryHint: .notDirectory) }
  private var attemptURL: URL { directory.appending(path: "attempt.json", directoryHint: .notDirectory) }
  private func imageURL(_ id: UUID) -> URL {
    directory.appending(path: "\(id.uuidString).jpg", directoryHint: .notDirectory)
  }
  private func markupURL(_ id: UUID) -> URL {
    directory.appending(path: "\(id.uuidString).drawing", directoryHint: .notDirectory)
  }

  private static func imageName(_ id: UUID) -> String { "feedback.image.\(id.uuidString)" }
  private static func markupName(_ id: UUID) -> String { "feedback.markup.\(id.uuidString)" }

  /// Fehlt die Datei oder ist sie unlesbar, gibt es keinen Entwurf (Entscheidung 10).
  func load() -> FeedbackDraft? {
    guard let data = sealer.read(draftURL, name: "feedback.draft") else { return nil }
    return try? JSONDecoder().decode(FeedbackDraft.self, from: data)
  }

  /// Schreibt atomar: ein Abbruch mitten im Schreiben lässt die alte Datei unversehrt.
  func save(_ draft: FeedbackDraft) throws {
    try ensureDirectory()
    try sealer.write(try JSONEncoder().encode(draft), to: draftURL, name: "feedback.draft")
  }

  /// Die Fassung des letzten Sendeversuchs; `discard()` entfernt sie mit. Misslingt das Schreiben, fehlt nur
  /// der Vergleich beim nächsten Versuch.
  func saveAttempt(_ draft: FeedbackDraft) {
    try? ensureDirectory()
    try? sealer.write(try JSONEncoder().encode(draft), to: attemptURL, name: "feedback.attempt")
  }

  func loadAttempt() -> FeedbackDraft? {
    guard let data = sealer.read(attemptURL, name: "feedback.attempt") else { return nil }
    return try? JSONDecoder().decode(FeedbackDraft.self, from: data)
  }

  func storeImage(_ jpeg: Data, for id: UUID) throws {
    try ensureDirectory()
    try sealer.write(jpeg, to: imageURL(id), name: Self.imageName(id))
  }

  func imageData(for id: UUID) -> Data? { sealer.read(imageURL(id), name: Self.imageName(id)) }

  /// `nil` löscht die Zeichnung.
  func storeMarkup(_ data: Data?, for id: UUID) throws {
    guard let data else {
      try removeIfPresent(markupURL(id))
      return
    }
    try ensureDirectory()
    try sealer.write(data, to: markupURL(id), name: Self.markupName(id))
  }

  func markupData(for id: UUID) -> Data? { sealer.read(markupURL(id), name: Self.markupName(id)) }

  /// Ersetzt lesbare Dateien aus einer Version vor der Verschlüsselung.
  func sealLegacyFiles() {
    let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    for file in files {
      guard let data = try? Data(contentsOf: file), !SealedFrame.isSealed(data) else { continue }
      let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent)
      switch (file.lastPathComponent, file.pathExtension, id) {
      case ("draft.json", _, _): try? sealer.write(data, to: file, name: "feedback.draft")
      case ("attempt.json", _, _): try? sealer.write(data, to: file, name: "feedback.attempt")
      case (_, "jpg", let id?): try? sealer.write(data, to: file, name: Self.imageName(id))
      case (_, "drawing", let id?): try? sealer.write(data, to: file, name: Self.markupName(id))
      default: continue
      }
    }
  }

  /// Löscht Bild und Zeichnung; `draft.json` bleibt Sache des Aufrufers (`save`).
  func removeAttachment(_ id: UUID) throws {
    try removeIfPresent(imageURL(id))
    try removeIfPresent(markupURL(id))
  }

  /// Löscht `draft.json` und alle Bilder und Zeichnungen.
  func discard() throws {
    guard fileManager.fileExists(atPath: directory.path) else { return }
    let items = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    for item in items where ["json", "jpg", "drawing"].contains(item.pathExtension) {
      try fileManager.removeItem(at: item)
    }
  }

  private func ensureDirectory() throws {
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  private func removeIfPresent(_ url: URL) throws {
    if fileManager.fileExists(atPath: url.path) { try fileManager.removeItem(at: url) }
  }
}
