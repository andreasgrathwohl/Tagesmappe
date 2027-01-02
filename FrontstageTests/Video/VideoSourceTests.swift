import AVFoundation
import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Videos aus dem Internet (FR-26), ohne Netz geprüft.
@MainActor @Suite struct VideoSourceTests {
  @Test("FR-26: Netzfehler gelten als nicht erreichbar, auch tief verschachtelt; alles andere als Format")
  func classifiesFailures() {
    let network = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
    let wrapped = NSError(domain: AVFoundationErrorDomain, code: -11800, userInfo: [NSUnderlyingErrorKey: network])
    #expect(VideoLoadFailure(network) == .unreachable)
    #expect(VideoLoadFailure(wrapped) == .unreachable)
    #expect(VideoLoadFailure(NSError(domain: AVFoundationErrorDomain, code: -11828)) == .format)
    #expect(VideoLoadFailure(nil) == .format)
  }

  @Test("FR-26: Eine Adresse, unter der niemand antwortet, führt zu „nicht erreichbar“, nicht zu „falsches Format“")
  func unreachableAddress() async throws {
    // Port 9 auf dem eigenen Gerät: Die Verbindung wird sofort abgelehnt.
    let url = try #require(URL(string: "https://127.0.0.1:9/versuch.mp4"))
    let model = VideoPlaybackModel(linkID: UUID()) { RemoteVideo(url: url) }
    await model.load()
    #expect(model.phase == .unavailable)
    model.close()
  }
}
