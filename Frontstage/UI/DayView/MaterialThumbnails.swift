import CoreGraphics
import Foundation
import FrontstageCore
import QuickLookThumbnailing

/// Vorschaubilder der Material-Kacheln (UI-28.6): erste Seite oder Folie über Quick Look, mit kleinem Speicher im
/// Arbeitsspeicher. Nur für Dateien, die aktuell auf dem Gerät liegen; alles andere bleibt ohne Bild.
///
/// Swift-Hinweis: `NSCache` gibt Einträge bei Speicherdruck selbst frei und nimmt nur Objekte – daher die Hülle
/// `Entry`. Der Schlüssel ist der Ort des Materials; das Änderungsdatum der Datei entscheidet, ob ein gespeichertes
/// Bild noch gilt, damit eine geänderte Datei nicht mit altem Bild erscheint.
@MainActor final class MaterialThumbnails {
  static let shared = MaterialThumbnails()

  private final class Entry {
    let image: CGImage
    let modified: Date?

    init(image: CGImage, modified: Date?) {
      self.image = image
      self.modified = modified
    }
  }

  /// Trägt das Bild aus dem Rückruf von Quick Look zurück. `CGImage` ist unveränderlich; die Hülle macht das für
  /// die strikte Nebenläufigkeitsprüfung ausdrücklich.
  private final class ImageBox: @unchecked Sendable {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
  }

  private let cache = NSCache<NSString, Entry>()

  private init() {
    // Ein Tag mit acht Stunden und je drei bis vier Materialien, dazu Blättern in benachbarte Tage.
    cache.countLimit = 80
  }

  /// Zuletzt erzeugtes Bild, ohne die Datei anzufassen – für den ersten Aufbau der Kachel ohne Flackern.
  func cachedImage(for reference: MaterialReference) -> CGImage? {
    cache.object(forKey: reference.locationKey as NSString)?.image
  }

  /// Bild der ersten Seite in höchstens `size` Punkten. Öffnet den Zugriff auf die Freigabe nur für die Dauer der
  /// Erzeugung; `nil`, wenn die Datei nicht auflösbar ist oder Quick Look kein Bild liefert.
  func image(
    for reference: MaterialReference, storage: StorageService, size: CGSize, scale: CGFloat
  ) async -> CGImage? {
    guard let file = storage.readableFile(for: reference) else { return nil }
    defer { file.close() }
    let key = reference.locationKey as NSString
    let modified = try? file.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    if let entry = cache.object(forKey: key), entry.modified == modified { return entry.image }
    guard let box = await Self.generate(url: file.url, size: size, scale: scale) else { return nil }
    cache.setObject(Entry(image: box.image, modified: modified), forKey: key)
    return box.image
  }

  /// Swift-Hinweis: Die Fassung mit Rückruf statt der `async`-Fassung, weil dann kein nicht-`Sendable`-Objekt von
  /// Quick Look die Grenze des Hauptakteurs überquert; nur das Bild in der Hülle kommt zurück. `nonisolated`, weil
  /// Quick Look den Rückruf auf einer eigenen Warteschlange aufruft: Ein vom Hauptakteur geerbter Rückruf würde unter
  /// Swift 6 zur Laufzeit die Isolation prüfen und abstürzen.
  nonisolated private static func generate(url: URL, size: CGSize, scale: CGFloat) async -> ImageBox? {
    let request = QLThumbnailGenerator.Request(
      fileAt: url, size: size, scale: scale, representationTypes: .thumbnail)
    return await withCheckedContinuation { continuation in
      QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
        continuation.resume(returning: representation.map { ImageBox($0.cgImage) })
      }
    }
  }
}
