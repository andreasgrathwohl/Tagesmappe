import Testing

@testable import FrontstageCore

@Suite("FR-26: YouTube-Player – Zeiten")
struct YouTubeTimelineTests {
  private let clip = VideoRange(start: 10, end: 20)

  @Test("Am Anfang gilt das ganze Video")
  func initial() {
    let timeline = YouTubeTimeline(duration: 300)
    #expect(timeline.range == VideoRange(start: 0, end: 300))
    #expect(timeline.currentTime == 0)
  }

  @Test("Nach einem Sprung zählt die alte Stelle nicht, am Ende des Ausschnitts ist Schluss")
  func clipAfterJump() {
    var timeline = YouTubeTimeline(duration: 300)
    timeline.select(clip)
    timeline.jump(to: 10)
    let old = timeline.report(250)
    #expect(!old)
    #expect(timeline.currentTime == 10)
    let keyframe = timeline.report(8.5)
    #expect(!keyframe)
    #expect(timeline.currentTime == 10)
    let almost = timeline.report(19.9)
    #expect(!almost)
    #expect(timeline.currentTime == 19.9)
    let past = timeline.report(20.05)
    #expect(past)
    #expect(timeline.currentTime == 20)
  }

  @Test("Das Ende des ganzen Videos meldet der Player selbst")
  func wholeVideo() {
    var timeline = YouTubeTimeline(duration: 300)
    let almost = timeline.report(299.9)
    let past = timeline.report(300.5)
    #expect(!almost)
    #expect(!past)
    #expect(timeline.currentTime == 300)
  }

  @Test("Ein Sprung bleibt im Bereich; eine neue Wahl nimmt die Stelle mit hinein")
  func clamping() {
    var timeline = YouTubeTimeline(duration: 300)
    timeline.jump(to: 250)
    timeline.select(clip)
    #expect(timeline.currentTime == 20)
    timeline.jump(to: 2)
    #expect(timeline.currentTime == 10)
  }

  @Test("Eine unbrauchbare Zeit ändert nichts")
  func notFinite() {
    var timeline = YouTubeTimeline(duration: 300)
    timeline.jump(to: 50)
    let result = timeline.report(.nan)
    #expect(!result)
    #expect(timeline.currentTime == 50)
  }
}
