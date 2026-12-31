import Testing

@testable import FrontstageCore

@Suite("DayView ControlRoomMetrics")
struct ControlRoomMetricsTests {
  /// iPad 13 Zoll quer: 1376 × 1032 pt, Statusleiste 24 pt.
  @Test("UI-52: 13 Zoll quer – Bild in voller Breite, Maße des Entwurfs")
  func largeLandscape() {
    let metrics = ControlRoomMetrics(width: 1376, height: 1032 - 24)
    #expect(metrics.picture == .init(x: 0, y: 50, width: 1376, height: 774))
    #expect(metrics.modes.y == 838)
    #expect(metrics.modes.height == 72)
    #expect(metrics.tools.y == 924)
    #expect(metrics.tools.height == 64)
    #expect(!metrics.stacksTools)
  }

  @Test("UI-52: Mit höherer Statusleiste bleibt das Bild voll breit, nur die Abstände schrumpfen")
  func largeLandscapeTallStatusBar() {
    let metrics = ControlRoomMetrics(width: 1376, height: 1032 - 32)
    #expect(metrics.picture.width == 1376)
    #expect(metrics.tools.maxY <= 1032 - 32 - 16)
  }

  @Test("UI-52: 11 Zoll quer – das Bild wird kleiner, die Bedienung bleibt")
  func smallLandscape() {
    let metrics = ControlRoomMetrics(width: 1210, height: 834 - 24)
    #expect(metrics.picture.width < 1210)
    #expect(metrics.picture.height > 580)
    #expect(metrics.modes.height == 72)
    #expect(metrics.tools.height >= 64)
    #expect(metrics.tools.maxY <= 834 - 24)
    // Mittig.
    #expect(abs(metrics.picture.x * 2 + metrics.picture.width - 1210) < 0.001)
  }

  @Test("UI-52: Hochformat – Bild voll breit, zwei Zeilen darunter")
  func portrait() {
    let metrics = ControlRoomMetrics(width: 1032, height: 1376 - 24)
    #expect(metrics.picture.width == 1032)
    #expect(metrics.stacksTools)
    #expect(!ControlRoomMetrics(width: 1032, height: 860).stacksTools)
  }

  @Test("UI-52: Bild immer 16:9, Bereiche überlappen nie", arguments: [1.0, 1.3, 3.0])
  func neverOverlaps(textScale: Double) {
    for (width, height) in [(1376.0, 1008.0), (1210, 810), (1032, 1352), (834, 1186), (744, 1109), (700, 700)] {
      let metrics = ControlRoomMetrics(width: width, height: height, textScale: textScale)
      #expect(abs(metrics.picture.width / metrics.picture.height - ControlRoomMetrics.pictureRatio) < 0.001)
      #expect(metrics.header.maxY <= metrics.picture.y)
      #expect(metrics.picture.maxY < metrics.modes.y)
      #expect(metrics.modes.maxY < metrics.tools.y)
      #expect(metrics.tools.maxY <= height)
    }
  }
}
