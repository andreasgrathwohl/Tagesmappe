import CoreGraphics
import Foundation
import FrontstageCore
import PencilKit
import Testing

@testable import Frontstage

#if os(iOS)
  import UIKit
#endif

@MainActor struct InkStrokeConversionTests {
  /// 16:9-Folie (33,867 cm × 19,05 cm), Fassungsseite 960 × 540 pt.
  static let slideSize = SlideSize(width: 12_192_000, height: 6_858_000)
  static let pageSize = PageSize(width: 960, height: 540)

  static func stroke(_ points: [CGPoint], ink: PKInkingTool.InkType = .pen, color: CGColor, width: CGFloat = 4) -> PKStroke {
    let controlPoints = points.enumerated().map { index, location in
      PKStrokePoint(
        location: location, timeOffset: TimeInterval(index) * 0.1, size: CGSize(width: width, height: width),
        opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
    }
    #if os(iOS)
      let inkColor = UIColor(cgColor: color)
    #else
      let inkColor = NSColor(cgColor: color) ?? .black
    #endif
    return PKStroke(
      ink: PKInk(ink, color: inkColor),
      path: PKStrokePath(controlPoints: controlPoints, creationDate: Date(timeIntervalSince1970: 0)))
  }

  @Test("Seitenpunkt (0,0) und (Seitenbreite, Seitenhöhe) → (0,0) und Foliengröße in cm")
  func cornersMapToSlideCorners() throws {
    let scale = try #require(InkStrokeConversion.scale(pageSize: Self.pageSize, slideSize: Self.slideSize))
    let origin = InkStrokeConversion.slidePoint(.zero, scale: scale)
    let corner = InkStrokeConversion.slidePoint(CGPoint(x: 960, y: 540), scale: scale)
    #expect(origin.x == 0 && origin.y == 0)
    #expect(abs(corner.x - 12_192_000.0 / 360_000) < 1e-9)
    #expect(abs(corner.y - 6_858_000.0 / 360_000) < 1e-9)
  }

  @Test("Leere oder kaputte Größen ergeben nie nicht endliche Werte, sondern keine Striche")
  func zeroSizesProduceNoStrokes() {
    let drawing = PKDrawing(strokes: [
      Self.stroke([CGPoint(x: 10, y: 10), CGPoint(x: 50, y: 50)], color: CGColor(gray: 0, alpha: 1))
    ])
    #expect(InkStrokeConversion.scale(pageSize: PageSize(width: 0, height: 540), slideSize: Self.slideSize) == nil)
    #expect(
      InkStrokeConversion.strokes(from: drawing, pageSize: PageSize(width: 0, height: 0), slideSize: Self.slideSize)
        .isEmpty)
    #expect(
      InkStrokeConversion.strokes(
        from: drawing, pageSize: PageSize(width: .nan, height: 540), slideSize: Self.slideSize
      ).isEmpty)
    #expect(
      InkStrokeConversion.strokes(from: drawing, pageSize: Self.pageSize, slideSize: SlideSize(width: 0, height: 0))
        .isEmpty)
  }

  @Test("Strich: Punkte innerhalb der Folie, Farbe als Hex, Breite in cm, Textmarker erkannt")
  func strokeIsConverted() throws {
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    let drawing = PKDrawing(strokes: [
      Self.stroke([CGPoint(x: 0, y: 0), CGPoint(x: 480, y: 270), CGPoint(x: 960, y: 540)], color: red),
      Self.stroke([CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 100)], ink: .marker, color: red, width: 20),
    ])

    let strokes = InkStrokeConversion.strokes(from: drawing, pageSize: Self.pageSize, slideSize: Self.slideSize)

    #expect(strokes.count == 2)
    let pen = try #require(strokes.first)
    let slideWidth = 12_192_000.0 / 360_000
    let slideHeight = 6_858_000.0 / 360_000
    #expect(pen.points.count >= 2)
    #expect(pen.points.allSatisfy { $0.x >= -0.5 && $0.x <= slideWidth + 0.5 && $0.y >= -0.5 && $0.y <= slideHeight + 0.5 })
    #expect(pen.points.allSatisfy { $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.pressure) })
    #expect(pen.colorHex == "#FF0000")
    #expect(!pen.isHighlighter)
    // Breite ≈ 4 pt × (33,867 cm ÷ 960 pt) ≈ 0,14 cm; PencilKit kann die Größe zwischen Punkten leicht verändern.
    #expect(pen.widthCM > 0.05 && pen.widthCM < 0.3)
    #expect(strokes[1].isHighlighter)
  }

  @Test("Farbe: sRGB-Hex, Grau wird zu RGB")
  func colorsAreHex() {
    #expect(InkStrokeConversion.hexColor(CGColor(srgbRed: 0, green: 0.5, blue: 1, alpha: 1)) == "#0080FF")
    #expect(InkStrokeConversion.hexColor(CGColor(gray: 0, alpha: 1)) == "#000000")
  }

  @Test("Ersatzbild: PNG; ohne Striche ein durchsichtiges Pixel")
  func fallbackIsPNG() {
    let signature = Data([0x89, 0x50, 0x4E, 0x47])
    #expect(InkStrokeConversion.fallbackPNG(PKDrawing()) == InkStrokeConversion.transparentPixelPNG)
    #expect(InkStrokeConversion.transparentPixelPNG.starts(with: signature))
    let drawing = PKDrawing(strokes: [
      Self.stroke([CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 40)], color: CGColor(gray: 0, alpha: 1))
    ])
    #expect(InkStrokeConversion.fallbackPNG(drawing).starts(with: signature))
  }
}
