import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

@MainActor final class FakeRemoteStartNotifications: RemoteStartNotifying {
  private(set) var posts = 0
  private(set) var isVisible = false

  func post() {
    posts += 1
    isVisible = true
  }

  func remove() { isVisible = false }
}

/// Mitteilung, wenn ein anderes Gerät die Arbeitszeit startet (FR-20.14).
@MainActor @Suite struct RemoteStartNoticeTests {
  private let center = FakeRemoteStartNotifications()
  private let defaults = UserDefaults(suiteName: "test.remotestart.\(UUID().uuidString)")!

  private func makeNotice(enabled: Bool = true) -> RemoteStartNotice {
    defaults.set(enabled, forKey: RemoteStartNotice.enabledKey)
    return RemoteStartNotice(center: center, defaults: defaults)
  }

  private func running(_ id: UUID = UUID(), session: UUID? = nil, paused: Bool = false) -> WorkTimeSnapshot.Running {
    let start = WorkTimeSurfaceFixtures.t0
    return WorkTimeSnapshot.Running(
      id: id, activityRaw: "grading", start: start, schoolClassText: "8b", sessionID: session,
      pausedAt: paused ? start.addingTimeInterval(600) : nil)
  }

  @Test("Vorgabe aus: keine Mitteilung")
  func offByDefault() {
    let notice = RemoteStartNotice(center: center, defaults: defaults)
    notice.update(running: running(), isShownHere: false, isAppActive: false, origin: .signal)
    #expect(center.posts == 0)
  }

  @Test("Ein anderes Gerät startet: genau eine Mitteilung je Erfassung, nach dem Stopp verschwindet sie")
  func postsOncePerEntry() {
    let notice = makeNotice()
    let entry = running()
    // Der Speicher meldet die Änderung oft vor dem Signal; das darf die Mitteilung nicht verschlucken.
    notice.update(running: entry, isShownHere: false, isAppActive: false, origin: .unknown)
    #expect(center.posts == 0)
    notice.update(running: entry, isShownHere: false, isAppActive: false, origin: .signal)
    notice.update(running: entry, isShownHere: false, isAppActive: false, origin: .signal)
    #expect(center.posts == 1 && center.isVisible)
    notice.update(running: nil, isShownHere: false, isAppActive: false, origin: .signal)
    #expect(!center.isVisible)
    notice.update(running: running(), isShownHere: false, isAppActive: false, origin: .signal)
    #expect(center.posts == 2)
  }

  @Test("Steht die Live-Aktivität hier, ist die App offen oder kam der Start von hier: keine Mitteilung")
  func silentWhenAlreadyKnown() {
    for (isShown, isActive, origin) in [
      (true, false, RemoteStartNotice.Origin.signal), (false, true, .signal), (false, false, .thisDevice),
    ] {
      let notice = makeNotice()
      let entry = running()
      notice.update(running: entry, isShownHere: isShown, isAppActive: isActive, origin: origin)
      notice.update(running: entry, isShownHere: false, isAppActive: false, origin: .signal)
      #expect(center.posts == 0)
    }
  }

  @Test("Öffnen der App nimmt die Mitteilung weg")
  func openingRemoves() {
    let notice = makeNotice()
    let entry = running()
    notice.update(running: entry, isShownHere: false, isAppActive: false, origin: .signal)
    notice.update(running: entry, isShownHere: false, isAppActive: true, origin: .unknown)
    #expect(!center.isVisible)
  }

  @Test("Pause nimmt die Mitteilung weg, Fortsetzen auf dem anderen Gerät meldet wieder")
  func pauseAndResume() {
    let notice = makeNotice()
    let first = UUID()
    notice.update(running: running(first), isShownHere: false, isAppActive: false, origin: .signal)
    notice.update(running: running(first, paused: true), isShownHere: false, isAppActive: false, origin: .signal)
    #expect(!center.isVisible)
    notice.update(running: running(session: first), isShownHere: false, isAppActive: false, origin: .signal)
    #expect(center.posts == 2)
  }
}
