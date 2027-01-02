import Foundation
import FrontstageCore
import Observation
import SwiftUI

/// Erlaubnis, YouTube-Videos in der App zu zeigen (FR-26). Gilt je Gerät und wandert nicht über iCloud mit: Die Daten gehen
/// vom einzelnen Gerät aus.
///
/// Der Wortlaut der Frage gehört zu `currentVersion`. Wer ihn inhaltlich ändert, erhöht die Fassung; dann fragt die App neu.
struct YouTubeConsent {
  static let currentVersion = 1
  static let key = "youTube.consentVersion"

  private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  var isGiven: Bool { defaults.integer(forKey: Self.key) == Self.currentVersion }

  func give() { defaults.set(Self.currentVersion, forKey: Self.key) }

  func withdraw() { defaults.removeObject(forKey: Self.key) }
}

/// Der einzige Weg zum YouTube-Player: Ohne Schlüssel und ohne Erlaubnis entsteht keiner, also geht vorher auch keine
/// Anfrage an Google.
///
/// Swift-Hinweis: Eine gemeinsame `@Observable`-Instanz statt `@AppStorage`: Nimmt jemand die Erlaubnis in einem anderen
/// Fenster zurück, zeichnet jede Ansicht neu, die `isAllowed` gelesen hat.
@MainActor @Observable final class YouTubeAccess {
  static let shared = makeShared()

  private(set) var isAllowed: Bool
  @ObservationIgnored private let configuration: YouTubeConfiguration?
  @ObservationIgnored private let consent: YouTubeConsent
  /// Einer für alle Videos: Er merkt sich die Antworten von Google, bis die App endet.
  @ObservationIgnored private let lookup: YouTubeLookup?

  init(configuration: YouTubeConfiguration?, consent: YouTubeConsent) {
    self.configuration = configuration
    self.consent = consent
    lookup = configuration.map { YouTubeLookup(configuration: $0) }
    isAllowed = consent.isGiven
  }

  /// Falsch ohne Schlüssel (CI, eigener Bau): YouTube-Links öffnen dann im Browser.
  var isAvailable: Bool { configuration != nil }

  func allow() {
    consent.give()
    isAllowed = true
  }

  func withdraw() {
    consent.withdraw()
    isAllowed = false
  }

  /// Ein neuer Player für ein geöffnetes Video; er lädt noch nichts.
  func makeModel(linkID: UUID, url: URL) -> YouTubePlaybackModel? {
    guard isAllowed, let configuration, let lookup else { return nil }
    return YouTubePlaybackModel(
      linkID: linkID, url: url, lookup: lookup, bridge: YouTubeWebPlayer(bundleID: configuration.bundleID))
  }

  private static func makeShared() -> YouTubeAccess {
    #if DEBUG
      if DebugLaunch.youTube == .consent { return makeDemo() }
    #endif
    return YouTubeAccess(configuration: YouTubeConfiguration.current, consent: YouTubeConsent(defaults: .standard))
  }

  #if DEBUG
    /// Für den UI-Test (`-FrontstageYouTube consent`): noch nicht gefragt, Platzhalter statt Schlüssel.
    private static func makeDemo() -> YouTubeAccess {
      let suite = "frontstage.youtube-demo"
      let defaults = UserDefaults(suiteName: suite) ?? .standard
      defaults.removePersistentDomain(forName: suite)
      return YouTubeAccess(
        configuration: YouTubeConfiguration(apiKey: "placeholder", bundleID: "com.example.frontstage"),
        consent: YouTubeConsent(defaults: defaults))
    }
  #endif
}

/// Zeigt die Frage, bis YouTube auf diesem Gerät erlaubt ist, und erzeugt `Content` erst danach. Wird die Erlaubnis
/// zurückgenommen, verschwindet `Content` wieder; sein `onDisappear` schließt den Player.
///
/// Nur am Gerät verwenden, nie am Smartboard.
struct YouTubeConsentGate<Content: View>: View {
  private let url: URL
  private let content: () -> Content

  init(url: URL, @ViewBuilder content: @escaping () -> Content) {
    self.url = url
    self.content = content
  }

  var body: some View {
    if YouTubeAccess.shared.isAllowed {
      content()
    } else {
      YouTubeConsentQuestion(url: url)
    }
  }
}

/// Die Frage vor dem ersten Video, aufgebaut wie `UsageConsentSheet`: beide Antworten gleich groß, gleich gestaltet und
/// immer ohne Scrollen zu sehen.
private struct YouTubeConsentQuestion: View {
  let url: URL

  var body: some View {
    // Swift-Hinweis: `ViewThatFits` nimmt die erste Form, die in die Höhe passt; bei wenig Platz oder großer Schrift
    // lässt sich nur der Text schieben, die Antworten bleiben stehen.
    ViewThatFits(in: .vertical) {
      VStack(spacing: 24) {
        text
        answers
      }
      .padding(24)
      ScrollView { text.padding(24) }
        .safeAreaInset(edge: .bottom) {
          answers
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(.bar)
        }
    }
    .frame(maxWidth: 560)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .fontDesign(.rounded)
  }

  private var text: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("youTube.consent.title")
        .font(.title2.bold())
        .accessibilityAddTraits(.isHeader)
      Text("youTube.consent.what")
      Text("youTube.consent.terms")
      VStack(alignment: .leading, spacing: 4) { YouTubeLegalLinks(minHeight: 44) }
        .buttonStyle(.borderless)
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var answers: some View {
    HStack(spacing: 12) {
      // Nicht über `@Environment(\.openURL)`, das SwiftUI nicht vergleichen kann (siehe `ShowSectionAction`).
      answerButton("youTube.openInYouTube") { Task { _ = await SystemDocumentHandOff().openWebAddress(url) } }
      answerButton("youTube.consent.allow") { YouTubeAccess.shared.allow() }
    }
  }

  private func answerButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).frame(maxWidth: .infinity)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
  }
}

/// Die drei Links, die YouTube bei der Frage und in den Einstellungen verlangt.
struct YouTubeLegalLinks: View {
  /// Höhe je Link, wo sie nicht in den Zeilen einer Liste stehen.
  var minHeight: CGFloat?

  private static let terms = URL(string: "https://www.youtube.com/t/terms")
  private static let googlePrivacy = URL(string: "https://www.google.com/policies/privacy")

  var body: some View {
    if let url = FeedbackConfiguration.service()?.privacyURL { link("youTube.link.privacy", url) }
    if let url = Self.terms { link("youTube.link.terms", url) }
    if let url = Self.googlePrivacy { link("youTube.link.googlePrivacy", url) }
  }

  private func link(_ title: LocalizedStringKey, _ url: URL) -> some View {
    Link(title, destination: url)
      .frame(minHeight: minHeight)
  }
}
