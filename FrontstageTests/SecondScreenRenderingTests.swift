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

  @MainActor @Test("FR-26: Ein laufender Timer steht unter dem YouTube-Video, nie darüber")
  func timerBelowYouTube() async throws {
    let running = try #require(try await renderYouTube(isTimerRunning: true, isUnlocked: true))
    // Streifen: unterste 84 von 540 Punkten. Ohne echten Player ist die Fläche darüber einfarbig schwarz.
    #expect(TestImages.isUniform(running, from: 0, to: 0.84))
    #expect(TestImages.isUniform(running, from: 0.85, to: 1) == false)
    let idle = try #require(try await renderYouTube(isTimerRunning: false, isUnlocked: true))
    #expect(TestImages.isUniform(idle, from: 0, to: 1))
  }

  @MainActor @Test("FR-13, FR-26: Ohne Kauf läuft das Video, der Timer fehlt")
  func youTubeWithoutUnlock() async throws {
    let image = try #require(try await renderYouTube(isTimerRunning: true, isUnlocked: false))
    #expect(TestImages.isUniform(image, from: 0, to: 1))
  }

  /// Zweitbildschirm mit 960 × 540 Pixeln.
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
      .environment(\.isSecondScreenOutput, true)
      .environment(session)
      .environment(unlock)
      .frame(width: 960, height: 540)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    return renderer.cgImage
  }
}
