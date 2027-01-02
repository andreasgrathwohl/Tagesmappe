import Foundation
import Testing

@testable import FrontstageCore

@Suite struct VideoClipTests {
  @Test("Zeiten lesen sich wie an jedem Player")
  func timeText() {
    #expect(VideoTime.text(0) == "0:00")
    #expect(VideoTime.text(65.9) == "1:05")
    #expect(VideoTime.text(3723) == "1:02:03")
    #expect(VideoTime.text(.nan) == "0:00")
    #expect(VideoTime.text(-3) == "0:00")
  }

  @Test("Ohne Namen stehen die Zeiten")
  func label() {
    #expect(VideoClip(start: 30, end: 105).label == "0:30 – 1:45")
    #expect(VideoClip(title: "  ", start: 30, end: 105).label == "0:30 – 1:45")
    #expect(VideoClip(title: "Zellteilung", start: 30, end: 105).label == "Zellteilung")
  }

  @Test("Bereich bleibt im Video; dahinter gibt es keinen")
  func rangeInDuration() {
    let clip = VideoClip(start: 30, end: 105)
    #expect(clip.range(in: 200) == VideoRange(start: 30, end: 105))
    #expect(clip.range(in: 60) == VideoRange(start: 30, end: 60))
    #expect(clip.range(in: 30) == nil)
    #expect(clip.range(in: 10) == nil)
  }

  @Test("±10 Sekunden verlassen den Ausschnitt nicht")
  func skipping() {
    let range = VideoRange(start: 30, end: 105)
    #expect(range.skipping(from: 35, by: -10) == 30)
    #expect(range.skipping(from: 50, by: 10) == 60)
    #expect(range.skipping(from: 100, by: 10) == 105)
    #expect(range.isAtEnd(104.95))
    #expect(!range.isAtEnd(104))
  }

  @Test("Neuer Ausschnitt: 30 Sekunden, am Ende des Videos kürzer")
  func suggestion() {
    let middle = VideoClip.suggestion(at: 20, duration: 200)
    #expect(middle.start == 20 && middle.end == 50)
    let late = VideoClip.suggestion(at: 200, duration: 200)
    #expect(late.start == 199 && late.end == 200)
    let tiny = VideoClip.suggestion(at: 0, duration: 0.5)
    #expect(tiny.start == 0 && tiny.end == 0.5)
    #expect(tiny.range(in: 0.5) != nil)
  }

  @Test("Anfang hinter dem Ende zieht das Ende mit, und umgekehrt")
  func movingEdges() {
    let clip = VideoClip(start: 30, end: 40)
    let later = clip.settingStart(100, duration: 200)
    #expect(later.start == 100 && later.end == 130)
    let earlier = clip.settingEnd(10, duration: 200)
    #expect(earlier.start == 0 && earlier.end == 10)
    let inside = clip.settingStart(35, duration: 200)
    #expect(inside.start == 35 && inside.end == 40)
    #expect(clip.settingEnd(500, duration: 200).end == 200)
  }

  @Test("FR-25.1: Speichern behält die Reihenfolge der Lehrkraft und wirft Unbrauchbares weg")
  func storing() {
    let first = VideoClip(title: " A ", start: 5, end: 10)
    let second = VideoClip(title: "B", start: 50, end: 60)
    let broken = VideoClip(start: 20, end: 20)
    let restored = VideoClips.decode(VideoClips.encode([second, broken, first, second]))
    #expect(restored.map(\.title) == ["B", "A"])
    #expect(VideoClips.encode([broken]) == nil)
    #expect(VideoClips.decode(Data("kaputt".utf8)).isEmpty)
    #expect(VideoClips.decode(nil).isEmpty)
  }

  @Test("FR-25.1: Ein neuer Ausschnitt reiht sich nach der Zeit ein; nach eigenem Umsortieren kommt er ans Ende")
  func adding() {
    let early = VideoClip(title: "A", start: 5, end: 10)
    let late = VideoClip(title: "C", start: 50, end: 60)
    let new = VideoClip(title: "B", start: 20, end: 30)
    #expect(VideoClips.adding(new, to: []).map(\.title) == ["B"])
    #expect(VideoClips.adding(new, to: [early, late]).map(\.title) == ["A", "B", "C"])
    #expect(VideoClips.adding(new, to: [late, early]).map(\.title) == ["C", "A", "B"])
  }

  @Test("ADR-0020: Zuordnung ohne Ausschnitte liest sich wie bisher")
  func payload() throws {
    var payload = MaterialLinkPayload(
      createdAt: Date(timeIntervalSince1970: 0), lessonKeyText: "", dayText: "2026-11-17", position: 0,
      folderGrantName: "Unterricht", relativePath: "Film.mp4", displayName: "Film", fileKindRaw: "other",
      oneDriveItemID: nil, oneDriveDriveID: nil)
    let old = try JSONEncoder().encode(payload)
    #expect(try #require(String(data: old, encoding: .utf8)).contains("videoClips") == false)
    #expect(try JSONDecoder().decode(MaterialLinkPayload.self, from: old).videoClips == nil)
    payload.videoClips = [VideoClip(title: "A", start: 1, end: 4)]
    let new = try JSONEncoder().encode(payload)
    #expect(try JSONDecoder().decode(MaterialLinkPayload.self, from: new) == payload)
  }
}
