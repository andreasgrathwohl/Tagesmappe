import Foundation
import FrontstageCore

/// Stiftnotizen neben direkt gewähltem OneDrive-Material (ADR-0011, ADR-0022, FR-3.5).
///
/// Je Vorgang werden der Notiz-Ordner und – wenn nötig – die Notiz-PDFs des Dokuments in einen temporären Ordner
/// gespiegelt. `PenNoteFileStore` arbeitet unverändert darauf (Zusammenführen fremder Seiten, Ausweichnamen,
/// Umbenennen). Danach lädt die App nur die Unterschiede hoch bzw. löscht sie (`DirectOneDrive.mirrorChanges`: nur
/// Notiz-Pfade, nie das Original – es wird gar nicht erst geladen). Schreiben braucht `Files.ReadWrite`; fehlt die
/// Zustimmung oder antwortet Graph mit 403, meldet die Methode `PenNoteWriteError.notWritable`, und die Notizen
/// bleiben im Ersatz in den App-Daten (`PenNoteStore`).
///
/// Swift-Hinweis: Eine `@MainActor`-Klasse ist automatisch `Sendable`; die blockierende Dateiarbeit von
/// `PenNoteFileStore` läuft in `Task.detached` abseits des Hauptthreads.
@MainActor final class GraphPenNoteFiles {
  private let client: any DirectOneDriveAccessing
  private let stagingRoot: URL
  /// Zuletzt gelesener oder geschriebener Stand je Stunde: Ohne Netz zeigt die Anzeige ihn, statt das Zeichnen zu
  /// sperren.
  private let lastKnown: DirectPenNoteCache

  /// `client` mit Schreibrecht (`Files.ReadWrite`, `DataLocationTokenProvider`).
  init(
    client: any DirectOneDriveAccessing,
    stagingRoot: URL = FileManager.default.temporaryDirectory.appending(
      path: "DirectPenNotes", directoryHint: .isDirectory),
    lastKnown: DirectPenNoteCache = DirectPenNoteCache()
  ) {
    self.client = client
    self.stagingRoot = stagingRoot
    self.lastKnown = lastKnown
  }

  /// Das Dokument gibt es in OneDrive nicht (mehr).
  private struct DocumentMissing: Error {}

  /// Ort des Dokuments in OneDrive und seine vorhandenen Notiz-Dateien.
  private struct Location {
    let driveID: String
    let parentID: String
    let fileName: String
    let folderExists: Bool
    let folderID: String?
    /// `<Notiz-Ordner>/<Datei>` bzw. `<Notiz-PDF>` → Kennung.
    let files: [String: String]
  }

  // MARK: Zugang (über `StoragePenNoteFiles`)

  func read(_ reference: MaterialReference, key: LessonKey) async -> PenNoteFileRead {
    do {
      let read = try await withMirror(reference, includePDFs: false, writes: false) { url in
        PenNoteFileStore().read(documentURL: url, key: key)
      }
      switch read {
      case .notes(let file, let path): await remember(file, path: path, for: reference, key: key)
      case .none: lastKnown.remove(for: reference, key: key)
      case .blocked: break
      }
      return read
    } catch is DocumentMissing {
      return .none
    } catch MicrosoftAccountError.interactionRequired {
      // Ohne Zustimmung zu `Files.ReadWrite` liegt nichts neben dem Dokument: zeichnen geht, das Schreiben meldet
      // `.notWritable`, und die Notizen bleiben in den App-Daten (AK-102).
      return .none
    } catch GraphError.httpStatus(403) {
      return .none
    } catch {
      // Ohne Netz: der zuletzt bekannte Stand. War die Stunde auf diesem Gerät noch nie offen, beginnt sie leer; das
      // Schreiben scheitert vorläufig, die Striche warten in den App-Daten und werden später seitenweise abgeglichen
      // (`PenNoteStore.reconcileFallback`). Zeichnen im Unterricht darf nicht am Netz hängen (NFR-1).
      let lastKnown = lastKnown
      return await Task.detached { lastKnown.read(for: reference, key: key) }.value ?? PenNoteFileRead.none
    }
  }

  /// Merkt den Stand abseits des Hauptthreads: Während des Schreibens mit dem Stift läuft das nach jeder Pause.
  private func remember(_ file: PenNoteFile, path: String, for reference: MaterialReference, key: LessonKey) async {
    let lastKnown = lastKnown
    await Task.detached { lastKnown.save(file, path: path, for: reference, key: key) }.value
  }

  func write(
    _ file: PenNoteFile, changedPages: Set<Int>, moves: [PenNotePageMove], reference: MaterialReference,
    key: LessonKey
  ) async throws -> PenNoteFile {
    let written = try await mapped {
      try await self.withMirror(reference, includePDFs: false, writes: true) { url in
        try PenNoteFileStore().write(file, changedPages: changedPages, moves: moves, documentURL: url, key: key)
      }
    }
    await remember(written, path: "", for: reference, key: key)
    return written
  }

  func removeCommitted(_ pages: [PenNotePage], reference: MaterialReference, key: LessonKey) async throws
    -> PenNoteFile?
  {
    let written = try await mapped {
      try await self.withMirror(reference, includePDFs: false, writes: true) { url in
        try PenNoteFileStore().removeCommitted(pages, documentURL: url, key: key)
      }
    }
    if let written { await remember(written, path: "", for: reference, key: key) }
    return written
  }

  func writePDF(_ data: Data, reference: MaterialReference, key: LessonKey) async throws {
    try await mapped {
      try await self.withMirror(reference, includePDFs: true, writes: true) { url in
        try PenNoteFileStore().writePDF(data, documentURL: url, key: key)
      }
    }
  }

  func removePDF(reference: MaterialReference, key: LessonKey) async throws {
    try await mapped {
      try await self.withMirror(reference, includePDFs: true, writes: true) { url in
        try PenNoteFileStore().removePDF(documentURL: url, key: key)
      }
    }
  }

  func existingNotesPaths(for reference: MaterialReference) async -> [String]? {
    try? await withMirror(reference, includePDFs: true, writes: false) { url in
      PenNoteFileStore().existingNotesPaths(documentURL: url)
    }
  }

  /// Umbenennen beim Schieben (dasselbe Dokument) oder Neu verknüpfen zwischen zwei direkt gewählten Dokumenten.
  func apply(
    _ plan: PenNoteRelocationPlan, from source: MaterialReference, to target: MaterialReference,
    combine: @escaping @Sendable (Data, Data) -> Data
  ) async throws {
    // Danach gehören die Notizen zu anderen Stunden oder Dokumenten: nichts Altes behalten.
    defer {
      lastKnown.removeAll(for: source)
      lastKnown.removeAll(for: target)
    }
    try await mapped {
      if source.fileIdentity == target.fileIdentity {
        try await self.withMirror(source, includePDFs: true, writes: true) { url in
          try PenNoteFileStore().apply(plan, sourceDocumentURL: url, targetDocumentURL: url, combine: combine)
        }
      } else {
        try await self.withTwoMirrors(source, target, plan: plan, combine: combine)
      }
    }
  }

  // MARK: Spiegel

  /// Lädt die Notiz-Dateien in einen temporären Ordner, ruft `body` mit der Dokument-URL dort (die Datei selbst
  /// liegt nicht darin) und gleicht danach ab, wenn `writes`. Der temporäre Ordner wird in jedem Fall entfernt.
  private func withMirror<T: Sendable>(
    _ reference: MaterialReference, includePDFs: Bool, writes: Bool,
    _ body: @escaping @Sendable (URL) throws -> T
  ) async throws -> T {
    let location = try await locate(reference, includePDFs: includePDFs)
    let directory = stagingRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let before = try await stage(location, in: directory)
    let documentURL = directory.appending(path: location.fileName, directoryHint: .notDirectory)
    let result = try await Task.detached { try body(documentURL) }.value
    if writes { try await sync(location, directory: directory, before: before) }
    return result
  }

  /// Zwei Dokumente zugleich. Das Ziel wird zuerst abgeglichen, die Quelle danach bereinigt – bricht es dazwischen
  /// ab, liegen Notizen doppelt, aber keine geht verloren.
  private func withTwoMirrors(
    _ source: MaterialReference, _ target: MaterialReference, plan: PenNoteRelocationPlan,
    combine: @escaping @Sendable (Data, Data) -> Data
  ) async throws {
    let from = try await locate(source, includePDFs: true)
    let to = try await locate(target, includePDFs: true)
    let root = stagingRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: root) }
    let sourceDirectory = root.appending(path: "source", directoryHint: .isDirectory)
    let targetDirectory = root.appending(path: "target", directoryHint: .isDirectory)
    let beforeSource = try await stage(from, in: sourceDirectory)
    let beforeTarget = try await stage(to, in: targetDirectory)
    let sourceURL = sourceDirectory.appending(path: from.fileName, directoryHint: .notDirectory)
    let targetURL = targetDirectory.appending(path: to.fileName, directoryHint: .notDirectory)
    try await Task.detached {
      try PenNoteFileStore().apply(plan, sourceDocumentURL: sourceURL, targetDocumentURL: targetURL, combine: combine)
    }.value
    try await sync(to, directory: targetDirectory, before: beforeTarget)
    try await sync(from, directory: sourceDirectory, before: beforeSource)
  }

  /// Dokument in OneDrive finden und seine Notiz-Dateien auflisten. Der Notiz-Ordner wird über seinen Pfad neben dem
  /// Dokument gelesen (eine Anfrage); die Geschwister nur, wenn Notiz-PDFs gebraucht werden.
  private func locate(_ reference: MaterialReference, includePDFs: Bool) async throws -> Location {
    guard let ids = OneDriveIdentifiers(reference) else { throw DocumentMissing() }
    guard let entry = try await client.entry(driveID: ids.driveID, itemID: ids.itemID), !entry.isFolder,
      let parentID = entry.parentID
    else { throw DocumentMissing() }
    let fileName = entry.name.precomposedStringWithCanonicalMapping
    let folder = PenNoteFileLayout.notesFolderName(documentFileName: fileName)
    var files: [String: String] = [:]
    var folderID: String?
    let children = try await client.children(driveID: ids.driveID, folderID: parentID, path: folder)
    for child in children ?? [] where !child.isFolder {
      folderID = folderID ?? child.parentID
      files[folder + "/" + child.name.precomposedStringWithCanonicalMapping] = child.id
    }
    if includePDFs {
      for sibling in try await client.children(driveID: ids.driveID, folderID: parentID) {
        let name = sibling.name.precomposedStringWithCanonicalMapping
        if sibling.isFolder, name == folder {
          folderID = sibling.id
        } else if !sibling.isFolder, PenNoteFileLayout.notesPDFSuffix(name, documentFileName: fileName) != nil {
          files[name] = sibling.id
        }
      }
    }
    return Location(
      driveID: ids.driveID, parentID: parentID, fileName: fileName, folderExists: children != nil,
      folderID: folderID, files: files)
  }

  /// Lädt die bekannten Notiz-Dateien nach `directory`; liefert den Stand vor der Arbeit (Pfad → Inhalt).
  private func stage(_ location: Location, in directory: URL) async throws -> [String: Data] {
    let fileManager = FileManager.default
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    if location.folderExists {
      let folder = PenNoteFileLayout.notesFolderName(documentFileName: location.fileName)
      try fileManager.createDirectory(
        at: directory.appending(path: folder, directoryHint: .isDirectory), withIntermediateDirectories: true)
    }
    var before: [String: Data] = [:]
    for (path, id) in location.files where PenNoteFileLayout.isNotesPath(path, documentFileName: location.fileName) {
      let data = try await client.content(driveID: location.driveID, itemID: id)
      let url = Self.url(for: path, in: directory)
      try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url, options: .atomic)
      before[path] = data
    }
    return before
  }

  /// Lädt Neues und Geändertes hoch, löscht Verschwundenes; hat `PenNoteFileStore` den Notiz-Ordner entfernt,
  /// verschwindet er auch in OneDrive.
  private func sync(_ location: Location, directory: URL, before: [String: Data]) async throws {
    let after = Self.snapshot(directory, documentFileName: location.fileName)
    let changes = DirectOneDrive.mirrorChanges(before: before, after: after, documentFileName: location.fileName)
    for path in changes.uploads {
      guard let data = after[path] else { continue }
      try await client.upload(data, driveID: location.driveID, parentID: location.parentID, path: path)
    }
    for path in changes.deletions {
      guard let id = location.files[path] else { continue }
      try await client.delete(driveID: location.driveID, itemID: id)
    }
    let folder = PenNoteFileLayout.notesFolderName(documentFileName: location.fileName)
    let folderPath = directory.appending(path: folder, directoryHint: .isDirectory).path(percentEncoded: false)
    if let folderID = location.folderID, !FileManager.default.fileExists(atPath: folderPath) {
      try await client.delete(driveID: location.driveID, itemID: folderID)
    }
  }

  /// Dateien im Spiegel: oben liegende Dateien und die Dateien im Notiz-Ordner, Pfade relativ zum Spiegel (NFC).
  nonisolated static func snapshot(_ directory: URL, documentFileName: String) -> [String: Data] {
    let fileManager = FileManager.default
    let folder = PenNoteFileLayout.notesFolderName(documentFileName: documentFileName)
    var result: [String: Data] = [:]
    let names = (try? fileManager.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
    for name in names {
      let url = directory.appending(path: name, directoryHint: .inferFromPath)
      var isDirectory: ObjCBool = false
      guard fileManager.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory) else {
        continue
      }
      let normalized = name.precomposedStringWithCanonicalMapping
      if isDirectory.boolValue {
        guard normalized == folder else { continue }
        let inner = (try? fileManager.contentsOfDirectory(atPath: url.path(percentEncoded: false))) ?? []
        for child in inner {
          if let data = try? Data(contentsOf: url.appending(path: child, directoryHint: .notDirectory)) {
            result[folder + "/" + child.precomposedStringWithCanonicalMapping] = data
          }
        }
      } else if let data = try? Data(contentsOf: url) {
        result[normalized] = data
      }
    }
    return result
  }

  private static func url(for path: String, in directory: URL) -> URL {
    var url = directory
    for component in path.split(separator: "/") {
      url = url.appending(path: String(component), directoryHint: .inferFromPath)
    }
    return url
  }

  /// Fehlende Zustimmung oder 403 → `.notWritable` (Ersatz in den App-Daten); `PenNoteWriteError` bleibt; alles
  /// andere (offline, Dokument fehlt, Serverfehler) → `.failed` (später erneut).
  private func mapped<T>(_ body: () async throws -> T) async throws -> T {
    do {
      return try await body()
    } catch let error as PenNoteWriteError {
      throw error
    } catch MicrosoftAccountError.interactionRequired {
      throw PenNoteWriteError.notWritable
    } catch GraphError.httpStatus(403) {
      throw PenNoteWriteError.notWritable
    } catch {
      throw PenNoteWriteError.failed
    }
  }
}
