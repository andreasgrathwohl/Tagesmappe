import FrontstageCore
import SwiftUI
import Testing

@testable import Frontstage

@Suite struct SecondScreenRenderingTests {
  @Test("AK-40: ohne Kauf neutrale Fläche statt Klassenbildschirm, Material und Dunkel bleiben frei")
  func respectsUnlock() {
    #expect(SecondScreenRendering.resolve(.classScreen, isUnlocked: false) == .neutral)
    #expect(SecondScreenRendering.resolve(.material, isUnlocked: false) == .material)
    #expect(SecondScreenRendering.resolve(.board, isUnlocked: false) == .neutral)
    #expect(SecondScreenRendering.resolve(.dark, isUnlocked: false) == .dark)
    #expect(SecondScreenRendering.resolve(.classScreen, isUnlocked: true) == .classScreen)
    #expect(SecondScreenRendering.resolve(.board, isUnlocked: true) == .board)
  }

  @Test("FR-22.6: Sitzplan nur mit Kauf, sonst neutrale Fläche")
  func seatingPlanNeedsUnlock() {
    #expect(SecondScreenRendering.resolve(.seatingPlan, isUnlocked: false) == .neutral)
    #expect(SecondScreenRendering.resolve(.seatingPlan, isUnlocked: true) == .seatingPlan)
  }

  /// In der Vorschau steht „YouTube-Video“ mittig in der Fläche des Players und wächst mit ihr. Das zeigt, wo der Player
  /// liegt: Ein Streifen über dem Player ließe die Beschriftung, wo sie ohne Timer ist.
  @MainActor @Test("FR-26: Player- und Timer-Rahmen überlappen sich nicht")
  func timerBelowYouTube() async throws {
    let idleImage = try #require(try await renderYouTube(isTimerRunning: false, isUnlocked: true))
    let runningImage = try #require(try await renderYouTube(isTimerRunning: true, isUnlocked: true))
    let idle = try #require(TestImages.brightRows(idleImage, above: Self.stripTop))
    let running = try #require(TestImages.brightRows(runningImage, above: Self.stripTop))
    // Die Fläche endet 84 Punkte höher: Ihre Mitte rückt um 42 nach oben, und die Beschriftung schrumpft auf 456/540.
    let shift = Double(idle.lowerBound + idle.upperBound - running.lowerBound - running.upperBound) / 2
    #expect(abs(shift - 42) < 6)
    #expect(Double(running.count) < Double(idle.count) * 0.9)
  }

  @MainActor @Test("FR-13, FR-26: Ohne Kauf läuft das Video, der Timer fehlt")
  func youTubeWithoutUnlock() async throws {
    let idleImage = try #require(try await renderYouTube(isTimerRunning: false, isUnlocked: true))
    let lockedImage = try #require(try await renderYouTube(isTimerRunning: true, isUnlocked: false))
    let idle = try #require(TestImages.brightRows(idleImage, above: 540))
    #expect(TestImages.brightRows(lockedImage, above: 540) == idle)
  }

  /// Oberkante des Streifens bei 540 Zeilen.
  private static let stripTop = 456

  /// Vorschau des Zweitbildschirms mit 960 × 540 Pixeln; derselbe Aufbau wie am Smartboard.
  @MainActor private func renderYouTube(isTimerRunning: Bool, isUnlocked: Bool) async throws -> CGImage? {
    let url = try #require(URL(string: "https://youtu.be/abcdefghijk"))
    let state = SecondScreenState()
    state.openVideo(
      YouTubePlaybackModel(
        linkID: UUID(), url: url, lookup: .fake(FakeYouTubeTransport(FakeYouTubeTransport.playable)),
        bridge: FakeYouTubeBridge()))
    let session = LessonSessionState(signal: nil)
    if isTimerRunning { session.timer.start(duration: 300, now: .now) }
    let unlock = Unlock(listenForUpdates: false, isTestFlightBuild: { isUnlocked })
    if isUnlocked { await unlock.refresh() }
    let view = SecondScreenRootView(state: state)
      .environment(session)
      .environment(unlock)
      .frame(width: 960, height: 540)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    return renderer.cgImage
  }
}
