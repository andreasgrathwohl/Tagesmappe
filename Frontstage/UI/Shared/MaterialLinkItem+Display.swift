import Foundation
import FrontstageCore

/// Wie ein Material in Kacheln und Listen heißt – Datei oder Link (FR-26).
extension MaterialLinkItem {
  /// Dateien, deren Zustand die Ablage kennt; Links haben keinen.
  static func files(_ items: [MaterialLinkItem]) -> [MaterialReference] {
    items.filter { $0.webLink == nil }.map(\.reference)
  }

  var symbolName: String {
    switch webLink?.kind {
    case nil: reference.fileKind.symbolName
    case .video: MaterialFileKind.video.symbolName
    case .youTube: "play.rectangle"
    case .website: "globe"
    }
  }

  /// Dateityp („PDF“), bei Links deren Art.
  var typeLabel: String {
    switch webLink?.kind {
    case nil: MaterialTile.fileTypeLabel(reference)
    case .video: String(localized: "webLink.kind.video")
    case .youTube: String(localized: "webLink.kind.youTube")
    case .website: String(localized: "webLink.kind.website")
    }
  }
}
