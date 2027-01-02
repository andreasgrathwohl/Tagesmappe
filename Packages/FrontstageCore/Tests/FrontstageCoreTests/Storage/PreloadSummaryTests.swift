import Foundation
import Testing
@testable import FrontstageCore

@Suite("PreloadSummary")
struct PreloadSummaryTests {
  private func file(_ name: String, _ kind: MaterialFileKind, direct: Bool = false) -> MaterialReference {
    MaterialReference(
      folderGrantName: direct ? DirectOneDrive.grantName : "Material", relativePath: name, displayName: name,
      fileKind: kind)
  }

  private func state(
    _ reference: MaterialReference, _ availability: MaterialAvailability, slides: PreloadSlides = .notUsed
  ) -> PreloadState {
    PreloadState.of(reference, availability: availability, slides: slides)
  }

  @Test("Blatt: auf dem Gerät, älterer Stand, lädt, nicht verfügbar")
  func sheetStates() {
    for direct in [true, false] {
      let pdf = file("a.pdf", .pdf, direct: direct)
      #expect(state(pdf, .onDevice(isCurrent: true)) == .ready)
      #expect(state(pdf, .onDevice(isCurrent: false)) == .outdated)
      #expect(state(pdf, .downloading(progress: nil)) == .missing)
      #expect(state(pdf, .unavailable(.notDownloadedOffline)) == .missing)
      #expect(state(pdf, .unavailable(.downloadFailed)) == .missing)
      #expect(state(pdf, .unavailable(.fileMissing)) == .unavailable)
      #expect(state(pdf, .unavailable(.grantMissing)) == .unavailable)
    }
  }

  @Test("Word direkt aus OneDrive braucht Netz, aus einem freigegebenen Ordner nicht")
  func documentNeedsNetworkOnlyWhenDirect() {
    #expect(state(file("a.docx", .document, direct: true), .onDevice(isCurrent: true)) == .needsNetwork)
    #expect(state(file("a.docx", .document, direct: true), .unavailable(.notDownloadedOffline)) == .needsNetwork)
    #expect(state(file("a.docx", .document, direct: true), .unavailable(.grantMissing)) == .unavailable)
    #expect(state(file("a.docx", .document), .onDevice(isCurrent: true)) == .ready)
  }

  @Test("Präsentation: Die Folien-Fassung entscheidet, nicht die Datei")
  func presentationFollowsSlides() {
    let slides = file("a.pptx", .presentation, direct: true)
    #expect(state(slides, .onDevice(isCurrent: true), slides: .missing) == .missing)
    #expect(state(slides, .unavailable(.notDownloadedOffline), slides: .current) == .ready)
    #expect(state(slides, .onDevice(isCurrent: true), slides: .outdated) == .outdated)
    #expect(state(slides, .unavailable(.fileMissing), slides: .current) == .unavailable)
  }

  @Test("Zählung: „nur mit Netz“ steht nicht im Nenner")
  func countsLoadableOnly() {
    let pdf = file("a.pdf", .pdf), old = file("b.pdf", .pdf), word = file("c.docx", .document)
    let gone = file("d.pdf", .pdf)
    let summary = PreloadSummary(items: [
      .init(reference: pdf, state: .ready, checkedAt: nil), .init(reference: old, state: .outdated, checkedAt: nil),
      .init(reference: word, state: .needsNetwork, checkedAt: nil),
      .init(reference: gone, state: .unavailable, checkedAt: nil),
    ])
    #expect(summary.ready == 1)
    #expect(summary.total == 3)
    #expect(summary.needsNetwork == 1)
    #expect(!summary.isComplete)
    #expect(summary.open.map(\.reference.relativePath) == ["b.pdf", "d.pdf"])
  }

  @Test("Geprüft gilt der älteste Zeitpunkt, und nur wenn alles geprüft ist")
  func checkedAtIsOldest() {
    let early = Date(timeIntervalSince1970: 100), late = Date(timeIntervalSince1970: 200)
    func summary(_ second: Date?) -> PreloadSummary {
      PreloadSummary(items: [
        .init(reference: file("a.pdf", .pdf), state: .ready, checkedAt: late),
        .init(reference: file("b.pdf", .pdf), state: .ready, checkedAt: second),
        .init(reference: file("c.docx", .document), state: .needsNetwork, checkedAt: nil),
      ])
    }
    #expect(summary(early).checkedAt == early)
    #expect(summary(nil).checkedAt == nil)
    #expect(summary(early).isComplete)
    #expect(!PreloadSummary(items: []).isComplete)
  }

  @Test("Vorgabe sind 7 Tage; Unbekanntes fällt darauf zurück")
  func horizonDefault() {
    #expect(PreloadHorizon(storedRaw: nil) == .week)
    #expect(PreloadHorizon(storedRaw: "month") == .week)
    #expect(PreloadHorizon(storedRaw: PreloadHorizon.twoWeeks.rawValue) == .twoWeeks)
  }
}
