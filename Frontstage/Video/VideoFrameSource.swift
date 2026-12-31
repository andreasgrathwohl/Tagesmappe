import AVFoundation
import CoreImage
import QuartzCore

/// Liefert das gerade gezeigte Bild eines Videos als Einzelbild. Gebraucht für jede Anzeige neben der einen
/// `AVPlayerLayer`: Laut Apple zeigt bei mehreren Layern an einem Player nur die zuletzt angelegte ein Bild.
///
/// Alle Anzeigen teilen sich ein Bild je Zeitpunkt; gerechnet wird nur, wenn der Player ein neues hat.
@MainActor final class VideoFrameSource {
  /// Längste Seite der Einzelbilder. Reicht für die Fläche am iPad; ein 4K-Bild in voller Größe kostete unnötig Zeit.
  static let maxSide: CGFloat = 1280

  private let transform: CGAffineTransform
  private let output: AVPlayerItemVideoOutput
  private weak var item: AVPlayerItem?
  private let context = CIContext(options: [.cacheIntermediates: false])
  private var last: CGImage?

  init(transform: CGAffineTransform) {
    self.transform = transform
    output = AVPlayerItemVideoOutput(outputSettings: [
      kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
    ])
  }

  func attach(to item: AVPlayerItem) {
    item.add(output)
    self.item = item
  }

  func detach() {
    item?.remove(output)
    item = nil
    last = nil
  }

  /// Aktuelles Bild; zwischen zwei Bildern und im Stand das zuletzt gelieferte.
  func currentImage() -> CGImage? {
    guard item != nil else { return nil }
    let time = output.itemTime(forHostTime: CACurrentMediaTime())
    guard output.hasNewPixelBuffer(forItemTime: time),
      let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
    else { return last }
    if let image = makeImage(from: buffer) { last = image }
    return last
  }

  private func makeImage(from buffer: CVPixelBuffer) -> CGImage? {
    var image = Self.upright(CIImage(cvPixelBuffer: buffer), transform: transform)
    let scale = min(1, Self.maxSide / max(image.extent.width, image.extent.height, 1))
    if scale < 1 { image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
    return context.createCGImage(image, from: image.extent)
  }

  /// Dreht ein Bild so, wie die Aufnahme gemeint ist, und legt es wieder an den Ursprung.
  ///
  /// `preferredTransform` rechnet mit dem Ursprung oben links, Core Image unten links. Deshalb die y-Achse vorher und
  /// nachher spiegeln; sonst stünde ein hochkant gefilmtes Video auf dem Kopf.
  static func upright(_ image: CIImage, transform: CGAffineTransform) -> CIImage {
    guard !transform.isIdentity else { return image }
    let flip = CGAffineTransform(scaleX: 1, y: -1)
    let turned = image.transformed(by: flip.concatenating(transform).concatenating(flip))
    return turned.transformed(
      by: CGAffineTransform(translationX: -turned.extent.origin.x, y: -turned.extent.origin.y))
  }
}
