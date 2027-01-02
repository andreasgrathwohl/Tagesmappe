import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

/// Links an der Stunde (FR-26): gemeinsame Reihenfolge mit Dateien, Verschieben, Kopieren, Ändern.
@MainActor @Suite struct DataStoreWebLinkTests {
  private func seeded() throws -> (store: DataStore, di8b: LessonKey, do8b: LessonKey) {
    let store = try makeStore()
    for entry in fixtureB.entries { try store.addEntry(entry) }
    return (
      store, try #require(try store.lessons(on: tue17).first).key, try #require(try store.lessons(on: thu19).first).key
    )
  }

  private func link(_ address: String, _ title: String = "") throws -> WebLink {
    WebLink(url: try #require(WebAddress.url(from: address)), title: title)
  }

  private func names(_ store: DataStore, _ key: LessonKey) throws -> [String] {
    try store.materialLinkItems(for: key).map(\.reference.displayName)
  }

  @Test("FR-26: Dateien und Links teilen sich die Reihenfolge, auch nach dem Umordnen")
  func sharesOrder() throws {
    let (store, di8b, _) = try seeded()
    try store.assign(reference("Blatt"), to: di8b)
    try store.addWebLink(try link("example.com/versuch.mp4", "Versuch"), to: di8b)
    try store.assign(reference("Lösung"), to: di8b)
    #expect(try names(store, di8b) == ["Blatt", "Versuch", "Lösung"])
    try store.moveLinks(in: di8b, fromOffsets: [1], toOffset: 0)
    #expect(try names(store, di8b) == ["Versuch", "Blatt", "Lösung"])
    try store.assign(reference("Vorne"), to: di8b, at: 0)
    #expect(try names(store, di8b) == ["Vorne", "Versuch", "Blatt", "Lösung"])
    #expect(try store.materialLinkItems(from: tue17, through: thu19).map(\.position) == [0, 1, 2, 3])
  }

  @Test("FR-26: Dieselbe Adresse steht nur einmal an der Stunde")
  func sameAddressOnce() throws {
    let (store, di8b, _) = try seeded()
    let first = try store.addWebLink(try link("https://example.com/a"), to: di8b)
    let second = try store.addWebLink(try link("http://example.com/a", "Anderer Name"), to: di8b)
    #expect(first.id == second.id)
    #expect(try store.webLinks(for: di8b).count == 1)
  }

  @Test("FR-26: Art und Name kommen aus der Adresse; Videodatei und YouTube gelten als Video")
  func itemsDescribeTheLink() throws {
    let (store, di8b, _) = try seeded()
    let video = try store.addWebLinkItem(try link("example.com/versuch.mp4"), to: di8b)
    let youTube = try store.addWebLinkItem(try link("youtu.be/abcdefghijk"), to: di8b)
    let site = try store.addWebLinkItem(try link("www.example.com/seite"), to: di8b)
    #expect(video.reference.fileKind == .video && video.reference.displayName == "versuch.mp4")
    #expect(youTube.reference.fileKind == .video && youTube.reference.displayName == "YouTube")
    #expect(youTube.webLink?.kind == .youTube)
    #expect(site.reference.fileKind == .other && site.reference.displayName == "example.com")
    #expect(site.webLink?.kind == .website)
  }

  @Test("FR-3.3, FR-8: Links wandern mit in die nächste Stunde, Ausschnitte bleiben")
  func movesToNextLesson() throws {
    let (store, di8b, do8b) = try seeded()
    try store.assign(reference("Blatt"), to: di8b)
    let video = try store.addWebLink(try link("example.com/versuch.mp4", "Versuch"), to: di8b)
    try store.setVideoClips([VideoClip(title: "Aufbau", start: 1, end: 2)], forLinkID: video.id)
    #expect(try store.moveAllLinksToNextLesson(from: di8b) == do8b)
    #expect(try names(store, di8b).isEmpty)
    #expect(try names(store, do8b) == ["Blatt", "Versuch"])
    #expect(try store.materialLinkItem(id: video.id)?.videoClips.first?.title == "Aufbau")
    try store.moveLink(id: video.id, to: di8b)
    #expect(try names(store, di8b) == ["Versuch"])
    #expect(try store.moveLinkToNextLesson(id: video.id) == do8b)
  }

  @Test("FR-3.2: Übernehmen kopiert Links mit Ausschnitten, aber keine Adresse doppelt")
  func copies() throws {
    let (store, di8b, do8b) = try seeded()
    let video = try store.addWebLink(try link("example.com/versuch.mp4", "Versuch"), to: di8b)
    try store.setVideoClips([VideoClip(title: "Aufbau", start: 1, end: 2)], forLinkID: video.id)
    #expect(try store.copyMaterialLinks(from: di8b, to: do8b) == 1)
    #expect(try store.copyMaterialLinks(from: di8b, to: do8b) == 0)
    let copy = try #require(try store.materialLinkItems(for: do8b).first)
    #expect(copy.id != video.id && copy.videoClips.first?.title == "Aufbau")
  }

  @Test("FR-26: Ein neuer Name lässt die Ausschnitte stehen, eine neue Adresse nicht; Entfernen löscht den Link")
  func updatesAndRemoves() throws {
    let (store, di8b, _) = try seeded()
    let video = try store.addWebLink(try link("example.com/versuch.mp4"), to: di8b)
    try store.setVideoClips([VideoClip(start: 1, end: 2)], forLinkID: video.id)
    try store.updateWebLink(try link("example.com/versuch.mp4", "Versuch"), id: video.id)
    #expect(try store.materialLinkItem(id: video.id)?.videoClips.count == 1)
    try store.updateWebLink(try link("example.com/anderes.mp4", "Versuch"), id: video.id)
    #expect(try store.materialLinkItem(id: video.id)?.videoClips.isEmpty == true)
    try store.removeLink(id: video.id)
    #expect(try store.materialLinkItem(id: video.id) == nil)
  }

  @Test("FR-7: Ein Link ohne Stunde erscheint bei „Material ohne Stunde“")
  func orphans() throws {
    let (store, _, _) = try seeded()
    let gone = LessonKey(date: tue17, schoolClass: SchoolClass("9c"), subject: Subject("Physik"), ordinal: 1)
    try store.addWebLink(try link("example.com/a", "Seite"), to: gone)
    #expect(try store.orphanedLinkItems(on: tue17).map(\.reference.displayName) == ["Seite"])
  }
}
