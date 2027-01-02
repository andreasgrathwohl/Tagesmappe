import Foundation
import Testing

@testable import Frontstage

/// Erlaubnis für YouTube auf diesem Gerät (FR-26): gilt für eine Fassung des Textes, davor entsteht kein Player.
@MainActor @Suite struct YouTubeConsentTests {
  private let defaults: UserDefaults
  private let url = URL(string: "https://youtu.be/abcdefghijk")!
  private let configuration = YouTubeConfiguration(apiKey: "test-key", bundleID: "com.example.frontstage")

  init() throws {
    defaults = try #require(UserDefaults(suiteName: "youtube-consent-\(UUID().uuidString)"))
  }

  @Test("FR-26: Ohne Antwort und für eine andere Fassung gilt die Erlaubnis nicht")
  func needsCurrentVersion() {
    let consent = YouTubeConsent(defaults: defaults)
    #expect(!consent.isGiven)
    for version in [0, YouTubeConsent.currentVersion + 1] {
      defaults.set(version, forKey: YouTubeConsent.key)
      #expect(!consent.isGiven)
    }
  }

  @Test("FR-26: Erlauben gilt auch nach dem nächsten Start, Zurücknehmen ebenso")
  func givesAndWithdraws() {
    let consent = YouTubeConsent(defaults: defaults)
    consent.give()
    #expect(consent.isGiven && YouTubeConsent(defaults: defaults).isGiven)
    #expect(defaults.integer(forKey: "youTube.consentVersion") == 1)
    consent.withdraw()
    #expect(!consent.isGiven && !YouTubeConsent(defaults: defaults).isGiven)
  }

  @Test("FR-26: Ein Player entsteht erst nach „Erlauben“ und nach dem Zurücknehmen keiner mehr")
  func noPlayerBeforeConsent() throws {
    let access = YouTubeAccess(configuration: configuration, consent: YouTubeConsent(defaults: defaults))
    #expect(access.isAvailable && !access.isAllowed)
    #expect(access.makeModel(linkID: UUID(), url: url) == nil)

    access.allow()
    #expect(access.isAllowed)
    let linkID = UUID()
    let model = try #require(access.makeModel(linkID: linkID, url: url))
    #expect(model.linkID == linkID && model.phase == .loading)
    // Den `WKWebView` gibt es erst nach der Abfrage des Status.
    #expect(model.webPlayer != nil && model.webPlayer?.webView == nil)
    model.close()

    access.withdraw()
    #expect(!access.isAllowed)
    #expect(access.makeModel(linkID: UUID(), url: url) == nil)
  }

  @Test("FR-26: Ohne Schlüssel gibt es auch mit Erlaubnis keinen Player")
  func noPlayerWithoutKey() {
    YouTubeConsent(defaults: defaults).give()
    let access = YouTubeAccess(configuration: nil, consent: YouTubeConsent(defaults: defaults))
    #expect(!access.isAvailable)
    #expect(access.makeModel(linkID: UUID(), url: url) == nil)
  }
}
