import Foundation
import FrontstageCore

/// Zugang der Anzeige zu den Notiz-Dateien neben einem Dokument (ADR-0011). Die Umsetzung über die Ablage ist
/// `StoragePenNoteFiles`; Tests nehmen `InMemoryPenNoteFiles`. Alle Datei-Arbeit läuft außerhalb des Hauptthreads.
///
/// Die werfenden Methoden werfen ausschließlich `PenNoteWriteError` (Swift kann das in einer `async`-Kette über
/// den Ablage-Zugang hinweg nicht im Typ ausdrücken; Aufrufer fangen `PenNoteWriteError`).
protocol PenNoteFileAccessing: Sendable {
  func read(_ reference: MaterialReference, key: LessonKey) async -> PenNoteFileRead
  /// Liest die Platte neu und behält fremde Seiten; führt `moves` gegen den gelesenen Stand aus (FR-6.5, siehe
  /// `PenNoteFile.merged`); liefert den geschriebenen Stand.
  func write(
    _ file: PenNoteFile, changedPages: Set<Int>, moves: [PenNotePageMove], reference: MaterialReference,
    key: LessonKey
  ) async throws -> PenNoteFile
  /// Entfernt die in die Präsentation übernommenen Seiten (FR-6.6) aus dem gerade gelesenen Plattenstand
  /// (`PenNoteFile.removingCommitted`) und schreibt ihn; andere Seiten und Änderungen anderer Geräte bleiben. Liefert
  /// den geschriebenen Stand, `nil` ohne Datei.
  func removeCommitted(_ pages: [PenNotePage], reference: MaterialReference, key: LessonKey) async throws
    -> PenNoteFile?
  func writePDF(_ data: Data, reference: MaterialReference, key: LessonKey) async throws
  func removePDF(reference: MaterialReference, key: LessonKey) async throws
  /// `nil` = Ort löst auf diesem Gerät nicht auf.
  func existingNotesPaths(for reference: MaterialReference) async -> [String]?
  /// Führt einen Plan aus; `source` und `target` können in verschiedenen Freigaben liegen.
  func apply(
    _ plan: PenNoteRelocationPlan, from source: MaterialReference, to target: MaterialReference,
    combine: @escaping @Sendable (Data, Data) -> Data
  ) async throws
}

/// Umsetzung über die Ablage: je Aufruf ein Zugang zum Ordner des Dokuments, die Arbeit selbst macht
/// `PenNoteFileStore` im `body` (außerhalb des Hauptthreads).
///
/// Swift-Hinweis: Eine `@MainActor`-Klasse ist automatisch `Sendable`; sie hält nur die Ablage, die ihrerseits
/// am Hauptakteur hängt. Die Protokoll-Methoden sind `async` und springen dafür bei Bedarf auf den Hauptakteur.
@MainActor final class StoragePenNoteFiles: PenNoteFileAccessing {
  private let storage: StorageService
  /// Notizen neben direkt gewähltem OneDrive-Material (ADR-0022): über Graph statt über eine Ordnerfreigabe.
  private let graph: GraphPenNoteFiles?

  init(storage: StorageService, graph: GraphPenNoteFiles? = nil) {
    self.storage = storage
    self.graph = graph
  }

  func read(_ reference: MaterialReference, key: LessonKey) async -> PenNoteFileRead {
    if reference.isDirectOneDrive {
      guard let graph else { return PenNoteFileRead.none }
      return await graph.read(reference, key: key)
    }
    do {
      return try await storage.withDocumentLocation(for: reference) { url in
        PenNoteFileStore().read(documentURL: url, key: key)
      }
    } catch StorageReadError.unresolvable {
      // Der Ordner des Dokuments löst auf diesem Gerät nicht auf: keine Notizen bekannt.
      return .none
    } catch {
      return .blocked(.notDownloaded)
    }
  }

  func write(
    _ file: PenNoteFile, changedPages: Set<Int>, moves: [PenNotePageMove], reference: MaterialReference,
    key: LessonKey
  ) async throws -> PenNoteFile {
    if reference.isDirectOneDrive {
      return try await direct().write(file, changedPages: changedPages, moves: moves, reference: reference, key: key)
    }
    do {
      return try await storage.withDocumentLocation(for: reference) { url in
        try PenNoteFileStore().write(file, changedPages: changedPages, moves: moves, documentURL: url, key: key)
      }
    } catch {
      throw Self.writeError(error)
    }
  }

  func removeCommitted(_ pages: [PenNotePage], reference: MaterialReference, key: LessonKey) async throws
    -> PenNoteFile?
  {
    if reference.isDirectOneDrive {
      return try await direct().removeCommitted(pages, reference: reference, key: key)
    }
    do {
      return try await storage.withDocumentLocation(for: reference) { url in
        try PenNoteFileStore().removeCommitted(pages, documentURL: url, key: key)
      }
    } catch {
      throw Self.writeError(error)
    }
  }

  func writePDF(_ data: Data, reference: MaterialReference, key: LessonKey) async throws {
    if reference.isDirectOneDrive {
      return try await direct().writePDF(data, reference: reference, key: key)
    }
    do {
      try await storage.withDocumentLocation(for: reference) { url in
        try PenNoteFileStore().writePDF(data, documentURL: url, key: key)
      }
    } catch {
      throw Self.writeError(error)
    }
  }

  func removePDF(reference: MaterialReference, key: LessonKey) async throws {
    if reference.isDirectOneDrive {
      return try await direct().removePDF(reference: reference, key: key)
    }
    do {
      try await storage.withDocumentLocation(for: reference) { url in
        try PenNoteFileStore().removePDF(documentURL: url, key: key)
      }
    } catch {
      throw Self.writeError(error)
    }
  }

  func existingNotesPaths(for reference: MaterialReference) async -> [String]? {
    if reference.isDirectOneDrive {
      return await graph?.existingNotesPaths(for: reference)
    }
    return try? await storage.withDocumentLocation(for: reference) { url in
      PenNoteFileStore().existingNotesPaths(documentURL: url)
    }
  }

  func apply(
    _ plan: PenNoteRelocationPlan, from source: MaterialReference, to target: MaterialReference,
    combine: @escaping @Sendable (Data, Data) -> Data
  ) async throws {
    switch (source.isDirectOneDrive, target.isDirectOneDrive) {
    case (true, true):
      return try await direct().apply(plan, from: source, to: target, combine: combine)
    case (true, false), (false, true):
      // Zwischen einer Ordnerfreigabe und direkt gewähltem Material wandern keine Notizen (Plan, Entscheidung
      // „Neu verknüpfen“); sie bleiben am alten Ort.
      throw PenNoteWriteError.failed
    case (false, false):
      break
    }
    do {
      try await storage.withDocumentLocations(for: source, and: target) { sourceURL, targetURL in
        try PenNoteFileStore().apply(
          plan, sourceDocumentURL: sourceURL, targetDocumentURL: targetURL, combine: combine)
      }
    } catch {
      throw Self.writeError(error)
    }
  }

  /// Graph-Zugang für direkt gewähltes Material; ohne ihn (Tests ohne Konto) → `.failed`.
  private func direct() throws(PenNoteWriteError) -> GraphPenNoteFiles {
    guard let graph else { throw .failed }
    return graph
  }

  /// `PenNoteWriteError` bleibt; jeder andere Fehler (z. B. nicht auflösbarer Ort) → `.failed`.
  nonisolated private static func writeError(_ error: Error) -> PenNoteWriteError {
    (error as? PenNoteWriteError) ?? .failed
  }
}
