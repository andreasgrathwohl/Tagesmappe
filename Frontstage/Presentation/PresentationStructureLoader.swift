import Foundation
import FrontstageCore

/// Liest die Struktur einer Präsentation (Folien mit Kennung, ausgeblendet, Größe, Sprechernotizen); Tests setzen
/// einen Ersatz ein.
protocol PresentationStructureLoading: Sendable {
  /// `nil`, wenn die Datei nicht auf dem Gerät liegt oder sich nicht lesen lässt – die Notizen hängen dann an der
  /// Seitenzahl.
  func structure(for reference: MaterialReference) async -> PresentationStructure?
}

/// Liest die lokale PPTX über die Ablage, nur lesend (`StorageService.withFileURL`, koordiniert, abseits des
/// Hauptthreads). Liegt die Datei nicht aktuell auf dem Gerät, wird sie bewusst nicht erst geladen: Das Herunterladen
/// würde die Anzeige aufhalten, die Fassung kommt ohnehin aus OneDrive.
struct PresentationStructureLoader: PresentationStructureLoading {
  /// Swift-Hinweis: `StorageService` ist `@MainActor` und damit `Sendable`; die Aufrufe springen auf den Hauptakteur,
  /// das Lesen selbst läuft in `withFileURL` abseits davon.
  private let storage: StorageService

  init(storage: StorageService) {
    self.storage = storage
  }

  func structure(for reference: MaterialReference) async -> PresentationStructure? {
    guard await storage.isOnDevice(reference) else { return nil }
    return try? await storage.withFileURL(for: reference) { url in
      try PresentationStructure.read(OPCPackage(data: Data(contentsOf: url)))
    }
  }
}
