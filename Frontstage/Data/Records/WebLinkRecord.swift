import Foundation
import FrontstageCore
import SwiftData

/// Link an einer Unterrichtsstunde (FR-26, ADR-0030 E3): eine Adresse statt einer Datei aus der Ablage. Eigene Datensatzart, weil
/// ältere App-Versionen eine Zuordnung ohne Datei als kaputt zeigten.
@Model
final class WebLinkRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  /// `LessonKey.storageText`.
  var lessonKeyText: String = ""
  /// Tag als Text (`yyyy-MM-dd`), wie bei `MaterialLinkRecord`.
  var dayText: String = ""
  /// Gemeinsame Reihenfolge mit den Zuordnungen der Stunde.
  var position: Int = 0
  var urlText: String = ""
  var title: String = ""
  /// Ausschnitte eines Videos (FR-25.1) als JSON, `nil` = keine.
  var videoClipsData: Data?
  var updatedAt: Date = Date.now
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension WebLinkRecord {
  var lessonKey: LessonKey? { LessonKey(storageText: content.lessonKeyText) }

  func setLessonKey(_ key: LessonKey) {
    content.lessonKeyText = key.storageText
    content.dayText = key.date.storageText
    updatedAt = .now
  }

  /// `nil` bei einer Adresse, die diese Version nicht annimmt (etwa aus einer neueren).
  var link: WebLink? { WebAddress.url(from: content.urlText).map { WebLink(url: $0, title: content.title) } }

  func setLink(_ link: WebLink) {
    content.urlText = link.url.absoluteString
    content.title = link.title.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var videoClips: [VideoClip] { content.videoClips ?? [] }

  func setVideoClips(_ clips: [VideoClip]) {
    let tidy = VideoClips.normalized(clips)
    content.videoClips = tidy.isEmpty ? nil : tidy
  }
}
