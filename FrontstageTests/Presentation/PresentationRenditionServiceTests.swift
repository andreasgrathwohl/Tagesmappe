import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Graph-Ersatz für die Folien-Fassung: eTag und PDF fest, Fehler auf Wunsch.
actor FakeRenditionGraph: PresentationRenditionFetching {
  private(set) var eTag: String? = "\"{A1},1\""
  private(set) var pdf = TestDocuments.pdfData(pages: 3, size: PageSize(width: 960, height: 540))
  private(set) var failing = false
  /// Nur das Laden der Präsentation (für die Struktur) scheitert.
  private(set) var fileFailing = false
  private(set) var renditionCalls = 0
  private(set) var fileCalls = 0
  private(set) var eTagCalls = 0
  /// Je Laden der Präsentation der nächste eTag (Speichern am Mac während des Ladens); leer = unverändert.
  private var eTagsAfterFile: [String] = []

  func setETagsAfterFile(_ values: [String]) { eTagsAfterFile = values }
  func setETag(_ value: String?) { eTag = value }
  func setPDF(_ value: Data) { pdf = value }
  func setFailing(_ value: Bool) { failing = value }
  func setFileFailing(_ value: Bool) { fileFailing = value }

  func itemETag(driveID: String, itemID: String) async throws -> String? {
    eTagCalls += 1
    if failing { throw URLError(.notConnectedToInternet) }
    return eTag
  }

  func pdfRendition(driveID: String, itemID: String) async throws -> Data {
    renditionCalls += 1
    if failing { throw GraphError.httpStatus(406) }
    return pdf
  }

  func presentationFile(driveID: String, itemID: String) async throws -> Data {
    fileCalls += 1
    if failing || fileFailing { throw GraphError.httpStatus(503) }
    if !eTagsAfterFile.isEmpty { eTag = eTagsAfterFile.removeFirst() }
    return Data("PK".utf8)
  }
}

/// Netz und Anmeldung für den Dienst, vom Test umschaltbar.
@MainActor final class RenditionConditions {
  var isOnline = true
  var isSignedIn = true
  var identified: OneDriveIdentifiers?
  private(set) var identifyCalls = 0

  func identify(_ reference: MaterialReference) -> OneDriveIdentifiers? {
    identifyCalls += 1
    return identified
  }
}

@MainActor struct PresentationRenditionServiceTests {
  private static let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
  /// Struktur, die der Ersatz-Leser aus jeder „Präsentation“ liest.
  /// Swift-Hinweis: `nonisolated`, weil der Ersatz-Leser eine `@Sendable`-Closure ist, die keinem Akteur gehört; ohne
  /// das Schlüsselwort wäre die Eigenschaft in diesem `@MainActor`-Typ an den Hauptakteur gebunden (Swift-6-Fehler).
  /// Erlaubt, weil `PresentationStructure` `Sendable` und die Konstante unveränderlich ist.
  nonisolated static let structure = PresentationStructure(
    slides: [PresentationSlide(slideID: 256, partName: "ppt/slides/slide1.xml", isHidden: false, speakerNote: nil)],
    slideSize: SlideSize(width: 12_192_000, height: 6_858_000))

  /// Präsentation mit gespeicherten OneDrive-Kennungen (erfundener Name).
  static func presentation(_ name: String = "Unit 2.pptx", withIDs: Bool = true) -> MaterialReference {
    var reference = TestFiles.reference(name)
    if withIDs {
      reference.oneDriveDriveID = "b!drive"
      reference.oneDriveItemID = "01ITEM"
    }
    return reference
  }

  private func make(
    _ graph: FakeRenditionGraph, _ conditions: RenditionConditions
  ) throws -> (PresentationRenditionService, PresentationRenditionStore) {
    let store = PresentationRenditionStore(directory: try TestFolders.make())
    let service = PresentationRenditionService(
      source: graph, store: store, isSignedIn: { conditions.isSignedIn }, isOnline: { conditions.isOnline },
      identify: { conditions.identify($0) }, now: { Self.fetchedAt },
      parseStructure: { _ in Self.structure })
    return (service, store)
  }

  @Test("Unverändert (gleicher eTag): Fassung aus dem Zwischenspeicher, kein zweiter Abruf")
  func unchangedUsesCache() async throws {
    let graph = FakeRenditionGraph()
    let (service, _) = try make(graph, RenditionConditions())
    let first = await service.rendition(for: Self.presentation())
    let second = await service.rendition(for: Self.presentation())
    guard case .fresh(let url, let structure) = first else {
      Issue.record("erwartet .fresh, bekam \(first)")
      return
    }
    #expect(structure == Self.structure)
    #expect(second == .fresh(url, structure: Self.structure))
    #expect(await graph.fileCalls == 1)
    #expect(await graph.renditionCalls == 1)
    let pdf = await graph.pdf
    #expect(try Data(contentsOf: url) == pdf)
    #expect(service.hasCachedRendition(for: Self.presentation()))
  }

  @Test("Vorladen: fehlend, aktuell, nach neuem eTag ohne Erfolg veraltet (FR-3.8)")
  func slidesState() async throws {
    let graph = FakeRenditionGraph()
    let (service, _) = try make(graph, RenditionConditions())
    let reference = Self.presentation()
    #expect(service.slides(of: reference) == .missing)
    #expect(service.checkedAt(reference) == nil)
    await service.prefetch([reference])
    #expect(service.slides(of: reference) == .current)
    #expect(service.checkedAt(reference) == Self.fetchedAt)
    await graph.setETag("\"{A1},2\"")
    // Kein PDF: Die neue Fassung wird verworfen, die alte gilt als veraltet.
    await graph.setPDF(Data("Fehlerseite".utf8))
    await service.prefetch([reference])
    #expect(service.slides(of: reference) == .outdated)
  }

  @Test("Geändert (anderer eTag): Fassung wird neu geholt")
  func changedFetchesAgain() async throws {
    let graph = FakeRenditionGraph()
    let (service, store) = try make(graph, RenditionConditions())
    _ = await service.rendition(for: Self.presentation())
    await graph.setETag("\"{A1},2\"")
    let newer = TestDocuments.pdfData(pages: 4, size: PageSize(width: 960, height: 540))
    await graph.setPDF(newer)

    let result = await service.rendition(for: Self.presentation())

    guard case .fresh(let url, _) = result else {
      Issue.record("erwartet .fresh, bekam \(result)")
      return
    }
    #expect(await graph.renditionCalls == 2)
    #expect(try Data(contentsOf: url) == newer)
    #expect(store.entry(for: OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM"))?.eTag == "\"{A1},2\"")
  }

  @Test("Offline mit Fassung: die gespeicherte mit ihrem Stand („Stand von …“)")
  func offlineWithCacheIsStale() async throws {
    let graph = FakeRenditionGraph()
    let conditions = RenditionConditions()
    let (service, _) = try make(graph, conditions)
    guard case .fresh(let url, _) = await service.rendition(for: Self.presentation()) else {
      Issue.record("erste Abfrage ohne Fassung")
      return
    }
    conditions.isOnline = false

    // Offline: Fassung und Struktur desselben Stands aus dem Zwischenspeicher.
    #expect(
      await service.rendition(for: Self.presentation())
        == .stale(url, fetchedAt: Self.fetchedAt, structure: Self.structure))
    #expect(await graph.renditionCalls == 1)
  }

  @Test("Offline ohne Fassung: nicht verfügbar (Rückfall PowerPoint)")
  func offlineWithoutCacheIsUnavailable() async throws {
    let conditions = RenditionConditions()
    conditions.isOnline = false
    let (service, _) = try make(FakeRenditionGraph(), conditions)
    #expect(await service.rendition(for: Self.presentation()) == .unavailable(.offline))
    #expect(!service.hasCachedRendition(for: Self.presentation()))
  }

  @Test("Fehler der Umwandlung: mit Fassung „Stand von …“, ohne Fassung nicht verfügbar")
  func errorFallsBackToCacheOrUnavailable() async throws {
    let graph = FakeRenditionGraph()
    let (service, _) = try make(graph, RenditionConditions())
    await graph.setFailing(true)
    #expect(await service.rendition(for: Self.presentation()) == .unavailable(.failed))

    await graph.setFailing(false)
    guard case .fresh(let url, _) = await service.rendition(for: Self.presentation()) else {
      Issue.record("Abfrage ohne Fassung")
      return
    }
    await graph.setETag("\"{A1},9\"")
    await graph.setFailing(true)
    #expect(
      await service.rendition(for: Self.presentation())
        == .stale(url, fetchedAt: Self.fetchedAt, structure: Self.structure))
  }

  @Test("Struktur nicht ladbar: Fassung ohne Struktur; beim nächsten Abruf (gleicher eTag) nachgeholt")
  func missingStructureIsRetriedForSameETag() async throws {
    let graph = FakeRenditionGraph()
    await graph.setFileFailing(true)
    let (service, store) = try make(graph, RenditionConditions())
    guard case .fresh(let url, nil) = await service.rendition(for: Self.presentation()) else {
      Issue.record("erwartet .fresh ohne Struktur")
      return
    }
    await graph.setFileFailing(false)
    #expect(await service.rendition(for: Self.presentation()) == .fresh(url, structure: Self.structure))
    #expect(await graph.renditionCalls == 1)
    #expect(store.entry(for: OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM"))?.structure == Self.structure)
  }

  @Test("Datei ändert sich während des Ladens: einmal neu geholt, dann mit Struktur des neuen Stands")
  func changeDuringLoadRefetchesOnce() async throws {
    let graph = FakeRenditionGraph()
    await graph.setETagsAfterFile(["\"{A1},2\""])
    let (service, store) = try make(graph, RenditionConditions())

    let result = await service.rendition(for: Self.presentation())

    guard case .fresh(_, let structure) = result else {
      Issue.record("erwartet .fresh, bekam \(result)")
      return
    }
    #expect(structure == Self.structure)
    #expect(await graph.renditionCalls == 2)
    #expect(await graph.fileCalls == 2)
    let entry = store.entry(for: OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM"))
    #expect(entry?.eTag == "\"{A1},2\"")
    #expect(entry?.structure == Self.structure)
  }

  @Test("Datei ändert sich auch beim zweiten Versuch: Fassung ohne Struktur, keine Struktur unter falschem eTag")
  func repeatedChangeKeepsRenditionWithoutStructure() async throws {
    let graph = FakeRenditionGraph()
    await graph.setETagsAfterFile(["\"{A1},2\"", "\"{A1},3\""])
    let (service, store) = try make(graph, RenditionConditions())

    let result = await service.rendition(for: Self.presentation())

    guard case .fresh(_, nil) = result else {
      Issue.record("erwartet .fresh ohne Struktur, bekam \(result)")
      return
    }
    #expect(await graph.renditionCalls == 2)
    let entry = store.entry(for: OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM"))
    #expect(entry?.eTag == "\"{A1},2\"")
    #expect(entry?.structure == nil)
  }

  @Test("Struktur nachholen, Datei ändert sich dabei: alte Fassung verworfen, neuer Stand geholt")
  func backfillWithChangeFetchesNewState() async throws {
    let graph = FakeRenditionGraph()
    await graph.setFileFailing(true)
    let (service, store) = try make(graph, RenditionConditions())
    _ = await service.rendition(for: Self.presentation())
    await graph.setFileFailing(false)
    await graph.setETagsAfterFile(["\"{A1},2\""])

    let result = await service.rendition(for: Self.presentation())

    guard case .fresh(_, let structure) = result else {
      Issue.record("erwartet .fresh, bekam \(result)")
      return
    }
    #expect(structure == Self.structure)
    #expect(await graph.renditionCalls == 2)
    let entry = store.entry(for: OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM"))
    #expect(entry?.eTag == "\"{A1},2\"")
    #expect(entry?.structure == Self.structure)
  }

  @Test("Antwort ohne PDF-Kopf wird nie gespeichert")
  func nonPDFBodyIsRejected() async throws {
    let graph = FakeRenditionGraph()
    await graph.setPDF(Data("<html>Fehler</html>".utf8))
    let (service, _) = try make(graph, RenditionConditions())
    #expect(await service.rendition(for: Self.presentation()) == .unavailable(.failed))
    #expect(!service.hasCachedRendition(for: Self.presentation()))
  }

  @Test("Ohne Konto, ohne OneDrive oder als .ppt: nicht verfügbar mit Grund")
  func unavailableReasons() async throws {
    let conditions = RenditionConditions()
    let (service, _) = try make(FakeRenditionGraph(), conditions)
    #expect(await service.rendition(for: Self.presentation("Alt.ppt")) == .unavailable(.notSupported))

    // Ohne gespeicherte Kennungen sucht der Dienst über `identify`; nichts gefunden → nicht in OneDrive.
    #expect(await service.rendition(for: Self.presentation(withIDs: false)) == .unavailable(.notInOneDrive))
    #expect(conditions.identifyCalls == 1)

    conditions.isSignedIn = false
    #expect(await service.rendition(for: Self.presentation()) == .unavailable(.notSignedIn))
  }

  @Test("Ohne gespeicherte Kennungen: über identify gefunden, dann geholt")
  func identifiesMissingIDs() async throws {
    let conditions = RenditionConditions()
    conditions.identified = OneDriveIdentifiers(driveID: "b!drive", itemID: "01ITEM")
    let graph = FakeRenditionGraph()
    let (service, _) = try make(graph, conditions)
    guard case .fresh = await service.rendition(for: Self.presentation(withIDs: false)) else {
      Issue.record("erwartet .fresh")
      return
    }
    #expect(await graph.renditionCalls == 1)
  }

  @Test("Dateiname aus den Kennungen ohne Pfadzeichen")
  func baseNameIsFileSafe() {
    #expect(
      PresentationRenditionStore.baseName(for: OneDriveIdentifiers(driveID: "b!a/b:c", itemID: "01X")) == "b!a_b_c_01X")
  }
}
