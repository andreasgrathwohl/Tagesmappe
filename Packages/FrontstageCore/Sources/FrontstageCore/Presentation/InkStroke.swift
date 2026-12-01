import Foundation

/// Ein Punkt eines Strichs auf der Folie: `x`/`y` in cm vom linken oberen Folienrand, `pressure` 0…1.
public struct InkPoint: Hashable, Sendable {
  public var x: Double
  public var y: Double
  public var pressure: Double

  public init(x: Double, y: Double, pressure: Double) {
    self.x = x
    self.y = y
    self.pressure = pressure
  }
}

/// Ein Strich, wie er als PowerPoint-Freihand geschrieben wird (FR-6.6).
public struct InkStroke: Hashable, Sendable {
  public var points: [InkPoint]
  /// Farbe als `#RRGGBB`.
  public var colorHex: String
  /// Strichbreite in cm.
  public var widthCM: Double
  /// Textmarker: wird halbtransparent geschrieben.
  public var isHighlighter: Bool

  public init(points: [InkPoint], colorHex: String, widthCM: Double, isHighlighter: Bool) {
    self.points = points
    self.colorHex = colorHex
    self.widthCM = widthCM
    self.isHighlighter = isHighlighter
  }
}
