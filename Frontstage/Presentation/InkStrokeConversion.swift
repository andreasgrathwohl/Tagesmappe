import CoreGraphics
import Foundation
import FrontstageCore
import ImageIO
import PencilKit

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// PencilKit-Striche einer Notizseite → PowerPoint-Freihand (`InkStroke`, FR-6.6) samt Ersatzbild.
///
/// Die Zeichnung liegt in Seitenkoordinaten der Fassung (PDF-Punkte, Ursprung oben links, `DrawingGeometry`); die Folie
/// misst `slideSize` EMU (360 000 EMU = 1 cm). Eine Seite der Fassung bildet genau eine Folie ab, also gilt je Achse
/// cm = Punkt × (Folienbreite in cm ÷ Seitenbreite in Punkten).
///
/// Swift-Hinweis: `@MainActor`, weil die Farb- und Bildwege (`UITraitCollection.performAsCurrent`,
/// `NSAppearance.performAsCurrentDrawingAppearance`) Oberflächen-APIs sind; alle Aufrufer laufen ohnehin auf dem
/// Hauptakteur. So kann keine SDK-Kennzeichnung unter strenger Nebenläufigkeitsprüfung den Bau brechen (Final Review
/// Minor 1).
@MainActor enum InkStrokeConversion {
  /// EMU je cm.
  nonisolated static let emuPerCM = 360_000.0
  /// Abstand der Punkte entlang des Strichs in Seitenpunkten (≈ 0,5 mm auf einer 960-pt-Folie).
  static let sampleDistance: CGFloat = 1.5
  /// Ersatzbild, wenn sich keines rendern lässt: 1 × 1 Pixel, ganz durchsichtig (68 Bytes).
  // Swift-Hinweis: `nonisolated` – eine unveränderliche, `Sendable` Konstante darf jeder Akteur lesen (Testhilfen).
  nonisolated static let transparentPixelPNG = Data(
    base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=")
    ?? Data()

  /// Alle Striche der Zeichnung in Folien-cm. Leer, wenn Seite oder Folie keine brauchbare Größe hat – so entsteht nie
  /// ein nicht endlicher Wert (`PresentationInkWriter` würde ihn mit `invalidStroke` ablehnen).
  static func strokes(from drawing: PKDrawing, pageSize: PageSize, slideSize: SlideSize) -> [InkStroke] {
    guard let scale = scale(pageSize: pageSize, slideSize: slideSize) else { return [] }
    return drawing.strokes.compactMap { inkStroke($0, scale: scale) }
  }

  /// cm je Seitenpunkt, je Achse; `nil` bei Größe 0, negativ oder nicht endlich.
  static func scale(pageSize: PageSize, slideSize: SlideSize) -> (x: Double, y: Double)? {
    guard pageSize.width.isFinite, pageSize.height.isFinite, pageSize.width > 0, pageSize.height > 0,
      slideSize.width > 0, slideSize.height > 0
    else { return nil }
    let x = Double(slideSize.width) / emuPerCM / pageSize.width
    let y = Double(slideSize.height) / emuPerCM / pageSize.height
    guard x.isFinite, y.isFinite, x > 0, y > 0 else { return nil }
    return (x, y)
  }

  /// Ein Seitenpunkt in Folien-cm.
  static func slidePoint(_ point: CGPoint, scale: (x: Double, y: Double)) -> (x: Double, y: Double) {
    (Double(point.x) * scale.x, Double(point.y) * scale.y)
  }

  /// Ein Strich: Punkte entlang des Pfads (mit `stroke.transform` in Seitenkoordinaten), Druck aus `force`, Breite
  /// als Mittel der Punktgrößen, Farbe als sRGB-Hex, Textmarker aus `PKInk.InkType.marker`. `nil` ohne brauchbare
  /// Punkte.
  static func inkStroke(_ stroke: PKStroke, scale: (x: Double, y: Double)) -> InkStroke? {
    // Swift-Hinweis: `interpolatedPoints(by: .distance(_:))` liefert Punkte entlang der geglätteten Kurve (so, wie
    // PencilKit sie zeichnet), nicht nur die gespeicherten Kontrollpunkte. Die Orte sind im Raum des Strichs;
    // `stroke.transform` bringt sie in den Raum der Zeichnung (hier: Seitenkoordinaten).
    var samples = Array(stroke.path.interpolatedPoints(by: .distance(sampleDistance)))
    if samples.isEmpty { samples = Array(stroke.path) }
    let transform = stroke.transform
    // Breite wächst mit der Skalierung des Transforms (Wurzel der Determinante = Flächenmaßstab).
    let transformScale = Double((abs(transform.a * transform.d - transform.b * transform.c)).squareRoot())
    var points: [InkPoint] = []
    var widthSum = 0.0
    for sample in samples {
      let location = sample.location.applying(transform)
      let slide = slidePoint(location, scale: scale)
      guard slide.x.isFinite, slide.y.isFinite else { continue }
      points.append(InkPoint(x: slide.x, y: slide.y, pressure: pressure(sample.force)))
      let width = Double(sample.size.width) * transformScale * scale.x
      if width.isFinite, width > 0 { widthSum += width }
    }
    guard !points.isEmpty else { return nil }
    return InkStroke(
      points: points, colorHex: hexColor(stroke.ink.color), widthCM: widthSum / Double(points.count),
      isHighlighter: stroke.ink.inkType == .marker)
  }

  /// `force` (1 = durchschnittlicher Druck, Apple Pencil bis etwa 4) → 0…1, Mitte 0,5; nicht endlich → 0,5.
  static func pressure(_ force: CGFloat) -> Double {
    let value = Double(force) / 2
    guard value.isFinite else { return 0.5 }
    return min(max(value, 0), 1)
  }

  #if os(iOS)
    /// Farbe als `#RRGGBB` (sRGB, Deckkraft entfällt); im hellen Erscheinungsbild aufgelöst wie auf der Seite.
    static func hexColor(_ color: UIColor) -> String {
      hexColor(color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).cgColor)
    }
  #else
    static func hexColor(_ color: NSColor) -> String {
      hexColor(color.cgColor)
    }
  #endif

  /// `CGColor` → `#RRGGBB` in sRGB; Werte außerhalb 0…1 (erweitertes sRGB) begrenzt; unbekannt → Schwarz.
  static func hexColor(_ color: CGColor) -> String {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let converted = color.converted(to: space, intent: .defaultIntent, options: nil),
      let components = converted.components, components.count >= 3
    else { return "#000000" }
    let bytes = components.prefix(3).map { component -> Int in
      let value = Double(component)
      guard value.isFinite else { return 0 }
      return Int((min(max(value, 0), 1) * 255).rounded())
    }
    return "#" + bytes.map { String(format: "%02X", $0) }.joined()
  }

  /// Ersatzbild der Striche als PNG mit durchsichtigem Grund (`mc:Fallback`, für Programme ohne Freihand). Ausschnitt
  /// = Begrenzung der Zeichnung; ohne Striche oder wenn das Rendern scheitert, ein durchsichtiges Pixel.
  /// `PKDrawing.image(from:scale:)` gibt es auf iPad (`UIImage`) und Mac (`NSImage`).
  static func fallbackPNG(_ drawing: PKDrawing) -> Data {
    let bounds = drawing.bounds
    guard !drawing.strokes.isEmpty, !bounds.isNull, !bounds.isInfinite, bounds.width > 0, bounds.height > 0 else {
      return transparentPixelPNG
    }
    #if os(iOS)
      var image: CGImage?
      // Hell rendern: schwarze Tinte bliebe sonst im Dunkelmodus nicht schwarz.
      UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
        image = drawing.image(from: bounds, scale: 2).cgImage
      }
    #else
      var image: CGImage?
      NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
        image = drawing.image(from: bounds, scale: 2).cgImage(forProposedRect: nil, context: nil, hints: nil)
      }
    #endif
    guard let image, let png = pngData(image) else { return transparentPixelPNG }
    return png
  }

  private static func pngData(_ image: CGImage) -> Data? {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
      return nil
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
  }
}
