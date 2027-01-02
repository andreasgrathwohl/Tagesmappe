import SwiftUI

/// Warum ein YouTube-Video hier nicht läuft (FR-26), immer mit dem Weg zu YouTube. Steht nur am Gerät; die Klasse sieht
/// weder diesen Text noch YouTubes Fehlerbild.
struct YouTubeFailureView: View {
  let phase: VideoPhase
  let url: URL

  var body: some View {
    ContentUnavailableView {
      Label(title, systemImage: phase == .live ? "dot.radiowaves.left.and.right" : "play.rectangle")
    } description: {
      Text(message)
    } actions: {
      Button("youTube.openInYouTube", systemImage: "arrow.up.forward.app") {
        Task { _ = await SystemDocumentHandOff().openWebAddress(url) }
      }
    }
  }

  private var title: LocalizedStringKey {
    switch phase {
    case .embeddingBlocked: "youTube.blocked.title"
    case .live: "webLink.live"
    case .loading, .ready, .unavailable, .notPlayable, .closed: "viewer.unavailable"
    }
  }

  private var message: LocalizedStringKey {
    switch phase {
    case .embeddingBlocked: "youTube.blocked.message"
    case .live: "webLink.live.message"
    case .loading, .ready, .unavailable, .notPlayable, .closed: "youTube.unavailable.message"
    }
  }
}
