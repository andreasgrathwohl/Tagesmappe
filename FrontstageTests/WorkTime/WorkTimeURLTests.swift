import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Adressen `frontstage://worktime…` aus dem Widget (FR-20.7).
@Suite struct WorkTimeURLTests {
  private func action(_ text: String) -> WorkTimeURL.Action? {
    URL(string: text).flatMap(WorkTimeURL.action(for:))
  }

  @Test("Bereich, Starten, Stoppen; Unbekanntes und Fremdes ergibt nil")
  func urlActions() {
    #expect(action("frontstage://worktime") == .show)
    #expect(action("frontstage://worktime/") == .show)
    #expect(action("frontstage://worktime/start/grading") == .start(.grading))
    #expect(action("frontstage://worktime/stop") == .stop)
    #expect(action("frontstage://worktime/start/unknown") == nil)
    #expect(action("frontstage://worktime/start") == nil)
    #expect(action("frontstage://worktime/pause") == .pause)
    #expect(action("frontstage://worktime/resume") == .resume)
    #expect(action("frontstage://worktime/halt") == nil)
    #expect(action("frontstage://board") == nil)
    #expect(action("msauth.com.example.frontstage://auth") == nil)
  }

  @Test("Erzeugte Adressen führen zur selben Aktion zurück")
  func urlRoundTrip() {
    let actions: [WorkTimeURL.Action] = [.show, .pause, .resume, .stop] + WorkActivity.allCases.map { .start($0) }
    for item in actions {
      #expect(WorkTimeURL.action(for: WorkTimeURL.url(for: item)) == item)
    }
  }
}
