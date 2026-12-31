import CoreGraphics
import Foundation
import FrontstageCore

/// Vorschaubild der Tafel-Kachel (UI-49): die erste Seite mit Inhalt, klein gezeichnet, samt Zahl der Seiten.
struct BoardThumbnail {
  let image: CGImage
  let pageCount: Int
}

/// Erzeugt die Vorschaubilder und hält sie im Arbeitsspeicher; gezeichnet wird nur, wenn sich die Seite geändert hat.
///
/// Swift-Hinweis: `NSCache` nimmt nur Objekte und gibt sie bei Speicherdruck selbst frei – daher die Hülle `Entry`.
@MainActor final class BoardThumbnails {
  static let shared = BoardThumbnails()

  private final class Entry {
    let page: BoardPageSnapshot
    let image: CGImage

    init(page: BoardPageSnapshot, image: CGImage) {
      self.page = page
      self.image = image
    }
  }

  /// Trägt das Bild über die Grenze des Hauptakteurs. `CGImage` ist unveränderlich; die Hülle macht das für die strikte
  /// Nebenläufigkeitsprüfung ausdrücklich (wie in `MaterialThumbnails`).
  private final class ImageBox: @unchecked Sendable {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
  }

  private let cache = NSCache<NSString, Entry>()

  private init() { cache.countLimit = 24 }

  /// `nil`, solange nichts auf der Tafel steht oder sich die Seite nicht zeichnen lässt.
  func thumbnail(for key: LessonKey, store: DataStore) async -> BoardThumbnail? {
    guard let preview = try? BoardStore(store: store).preview(for: key) else { return nil }
    let page = preview.page
    let cacheKey = key.storageText as NSString
    if let entry = cache.object(forKey: cacheKey), entry.page == page {
      return BoardThumbnail(image: entry.image, pageCount: preview.pageCount)
    }
    // Swift-Hinweis: `Task.detached` läuft nicht auf dem Hauptakteur; das Zeichnen hält die Oberfläche nicht auf.
    let box = await Task.detached(priority: .utility) { Self.render(page).map { ImageBox($0) } }.value
    guard let box else { return nil }
    cache.setObject(Entry(page: page, image: box.image), forKey: cacheKey)
    return BoardThumbnail(image: box.image, pageCount: preview.pageCount)
  }

  nonisolated private static func render(_ page: BoardPageSnapshot) -> CGImage? {
    let size = CGSize(width: BoardGeometry.canvasSize.width / 2, height: BoardGeometry.canvasSize.height / 2)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    // `BoardPageRenderer` erwartet den Ursprung oben links, ein Bitmap-Kontext hat ihn unten links.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    BoardPageRenderer.draw(page, in: context, size: size)
    return context.makeImage()
  }
}
