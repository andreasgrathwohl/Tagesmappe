import Foundation
import Testing

@testable import FrontstageCore

@Suite("FR-26: Link im Datenordner")
struct WebLinkRecordFormatTests {
  private let created = Date(timeIntervalSince1970: 1_798_000_000)

  private func envelope(clips: [VideoClip]?) -> RecordEnvelope {
    RecordEnvelope(
      id: UUID(), model: .webLink, updatedAt: created, deviceID: "dev-A", deleted: false,
      payload: .webLink(
        WebLinkPayload(
          createdAt: created, lessonKeyText: "schluessel", dayText: "2027-01-11", position: 2,
          urlText: "https://example.com/film.mp4", title: "Film", videoClips: clips, updatedAt: created)))
  }

  @Test("Hin und zurück, eigener Ordner, ohne Eltern und Anhänge")
  func roundTrip() throws {
    let env = envelope(clips: [VideoClip(title: "Aufbau", start: 5, end: 12)])
    let decoded = try DataFolderCoding.decode(try DataFolderCoding.encode(env))
    #expect(decoded == env)
    #expect(decoded.extraPayloadFields == nil)
    #expect(RemoteLayout.recordPath(model: .webLink, id: env.id).hasPrefix("WebLink/"))
    #expect(env.payload?.parentID == nil)
    #expect(env.payload?.attachments.isEmpty == true)
  }

  @Test("Ohne Ausschnitte fehlt das Feld")
  func omitsClips() throws {
    let text = String(decoding: try DataFolderCoding.encode(envelope(clips: nil)), as: UTF8.self)
    #expect(!text.contains("videoClips"))
  }

  @Test("Hängt hinten an; das iPhone gleicht Links nicht ab")
  func scope() {
    #expect(SyncModel.applyOrder.last == .webLink)
    #expect(!SyncScope.workTime.contains(.webLink))
  }
}
