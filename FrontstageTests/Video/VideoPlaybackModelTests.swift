import AVFoundation
import CoreImage
import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Legt je Test ein kurzes Video an und löscht es am Ende.
@MainActor final class TestVideo {
  let folder: URL
  let url: URL
  private(set) var opened: [ScopedFile] = []

  init(seconds: Int = 6, transform: CGAffineTransform = .identity) async throws {
    folder = FileManager.default.temporaryDirectory.appending(path: "video-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    url = folder.appending(path: "Versuch.mp4")
    try await DebugVideo.write(
      to: url, seconds: seconds, size: CGSize(width: 320, height: 180), transform: transform)
  }

  /// Datei, die kein Video ist.
  init(content: Data) throws {
    folder = FileManager.default.temporaryDirectory.appending(path: "video-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    url = folder.appending(path: "Versuch.mp4")
    try content.write(to: url)
  }

  deinit { try? FileManager.default.removeItem(at: folder) }

  var openCount: Int { ScopedFile.openCount(scopePathContaining: folder.lastPathComponent) }

  func file() -> ScopedFile {
    let reference = MaterialReference(
      folderGrantName: "Test", relativePath: "Versuch.mp4", displayName: "Versuch.mp4", fileKind: .video)
    return ScopedFile(url: url, reference: reference, grantURL: folder)
  }

  func model() -> VideoPlaybackModel { VideoPlaybackModel(linkID: UUID()) { self.file() } }

  func readyModel() async -> VideoPlaybackModel {
    let model = model()
    await model.load()
    model.toggleMute()
    return model
  }
}

/// Nacheinander: Mehrere Player zugleich bremsen den Simulator, und die Zeiten würden unzuverlässig.
@Suite(.serialized) @MainActor struct VideoPlaybackModelTests {
  private func waitUntil(_ limit: Duration = .seconds(20), _ condition: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let end = clock.now + limit
    while !condition() {
      if clock.now > end { return false }
      try? await Task.sleep(for: .milliseconds(50))
    }
    return true
  }

  @Test("Laden kennt Länge und Format und startet nicht von selbst")
  func loads() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    #expect(model.phase == .ready)
    #expect(abs(model.duration - 6) < 0.2)
    #expect(abs(model.aspectRatio - 16.0 / 9.0) < 0.05)
    #expect(!model.isPlaying && model.activeClipID == nil && model.currentTime == 0)
    model.close()
  }

  @Test("FR-25.1: Der Ausschnitt endet am gesetzten Ende; erneut abgespielt beginnt er vorn")
  func clipStopsAtItsEnd() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    let clip = VideoClip(title: "Aufbau", start: 2, end: 3)
    model.play(clip)
    #expect(model.activeClipID == clip.id && model.isPlaying)
    #expect(model.currentTime >= 2)
    #expect(await waitUntil { !model.isPlaying })
    #expect(abs(model.currentTime - 3) < 0.15)
    model.play()
    #expect(model.currentTime < 2.5)
    #expect(await waitUntil { !model.isPlaying })
    #expect(abs(model.currentTime - 3) < 0.15)
    model.close()
  }

  @Test("Springen bleibt im Ausschnitt; das ganze Video ist danach wieder erreichbar")
  func seekStaysInRange() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    model.cue(VideoClip(start: 2, end: 4))
    #expect(!model.isPlaying && model.currentTime == 2)
    model.skip(by: 10)
    #expect(model.currentTime == 4)
    model.skip(by: -10)
    #expect(model.currentTime == 2)
    model.selectWhole()
    #expect(model.activeClipID == nil && model.currentTime == 2)
    model.seek(to: 5)
    #expect(model.currentTime == 5)
    model.close()
  }

  @Test("Ein Ausschnitt hinter dem Ende des Videos spielt nicht")
  func clipBeyondEnd() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    model.play(VideoClip(start: 60, end: 90))
    #expect(!model.isPlaying && model.activeClipID == nil)
    model.close()
  }

  @Test("Schließen gibt die Datei frei, auch während des Ladens")
  func closeReleasesFile() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    #expect(video.openCount == 1)
    model.close()
    #expect(video.openCount == 0 && model.phase == .closed && model.frames == nil)

    var resume: CheckedContinuation<Void, Never>?
    let slow = VideoPlaybackModel(linkID: UUID()) {
      await withCheckedContinuation { resume = $0 }
      return video.file()
    }
    let loading = Task { await slow.load() }
    #expect(await waitUntil { resume != nil })
    slow.close()
    resume?.resume()
    await loading.value
    #expect(slow.phase == .closed && video.openCount == 0)
  }

  @Test("Was sich nicht abspielen oder öffnen lässt, bekommt den passenden Zustand")
  func failures() async throws {
    let broken = try TestVideo(content: Data("kein Video".utf8))
    let notPlayable = broken.model()
    await notPlayable.load()
    #expect(notPlayable.phase == .notPlayable && broken.openCount == 0)

    let missing = VideoPlaybackModel(linkID: UUID()) { throw StorageReadError.unresolvable }
    await missing.load()
    #expect(missing.phase == .unavailable)
  }

  @Test("Smartboard: Was die Klasse nicht mehr sieht, hält an")
  func hiddenVideoPauses() async throws {
    let video = try await TestVideo()
    let model = await video.readyModel()
    let screen = SecondScreenState()
    screen.displayConnected(aspectRatio: 16.0 / 9.0)
    screen.openVideo(model)
    #expect(screen.content == .material && screen.shownMaterialLinkID == model.linkID)

    model.playWhole()
    screen.toggleDark()
    #expect(!model.isPlaying)
    screen.toggleDark()
    #expect(screen.content == .material)
    model.play()
    screen.select(.classScreen)
    #expect(!model.isPlaying)
    screen.select(.material)
    model.play()
    screen.displayDisconnected()
    #expect(!model.isPlaying && screen.video === model)
    model.close()
  }

  @Test("Hochkant gefilmt: Format gedreht")
  func portraitRatio() async throws {
    let video = try await TestVideo(
      seconds: 1, transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 180, ty: 0))
    let model = await video.readyModel()
    #expect(abs(model.aspectRatio - 9.0 / 16.0) < 0.05)
    model.close()
  }

  /// Links rot, rechts blau; um 90° im Uhrzeigersinn gedreht (so filmt das iPhone hochkant) steht Rot oben.
  @Test("Einzelbilder stehen aufrecht")
  func uprightFrame() throws {
    let red = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 20, height: 20))
    let blue = CIImage(color: .blue).cropped(to: CGRect(x: 20, y: 0, width: 20, height: 20))
    let turned = VideoFrameSource.upright(
      red.composited(over: blue), transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 20, ty: 0))
    #expect(turned.extent.integral == CGRect(x: 0, y: 0, width: 20, height: 40))
    var pixel = [UInt8](repeating: 0, count: 4)
    // Core Image zählt von unten: y = 30 liegt in der oberen Hälfte.
    CIContext().render(
      turned, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 10, y: 30, width: 1, height: 1), format: .RGBA8,
      colorSpace: CGColorSpaceCreateDeviceRGB())
    #expect(pixel[0] > 200 && pixel[2] < 60)
  }
}
