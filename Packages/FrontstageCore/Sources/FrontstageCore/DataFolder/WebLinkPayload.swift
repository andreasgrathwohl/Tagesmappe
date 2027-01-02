import Foundation

/// Inhalt eines Links an einer Unterrichtsstunde (FR-26, ADR-0030 E3). Ältere App-Versionen kennen den Ordner nicht und lassen
/// seine Dateien liegen.
public struct WebLinkPayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  public var lessonKeyText: String
  public var dayText: String
  /// Gemeinsame Reihenfolge mit den Zuordnungen derselben Stunde.
  public var position: Int
  public var urlText: String
  public var title: String
  /// Ausschnitte eines Videos (FR-25.1); `nil` ohne Ausschnitte.
  public var videoClips: [VideoClip]?
  public var updatedAt: Date

  public init(
    createdAt: Date, lessonKeyText: String, dayText: String, position: Int, urlText: String, title: String,
    videoClips: [VideoClip]?, updatedAt: Date
  ) {
    self.createdAt = createdAt
    self.lessonKeyText = lessonKeyText
    self.dayText = dayText
    self.position = position
    self.urlText = urlText
    self.title = title
    self.videoClips = videoClips
    self.updatedAt = updatedAt
  }
}
