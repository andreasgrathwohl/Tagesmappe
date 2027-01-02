import Foundation
import FrontstageCore
import OSLog

/// Warum es keine Folien-Fassung gibt; die Anzeige öffnet die Präsentation dann wie bisher (FR-5, FR-5.1).
enum RenditionUnavailableReason: Equatable, Sendable {
  /// Keine `.pptx`/`.ppsx`.
  case notSupported
  /// Kein Microsoft-Konto angemeldet.
  case notSignedIn
  /// Die Datei liegt nicht in OneDrive (oder ist dort nicht zu finden).
  case notInOneDrive
  /// Offline und keine Fassung im Zwischenspeicher.
  case offline
  /// Abfrage oder Umwandlung gescheitert (zu groß, Zeitüberschreitung, Fehler) und keine Fassung im Zwischenspeicher.
  case failed
}

/// Ergebnis der Abfrage einer Folien-Fassung (FR-6.4). `structure` ist die Folienstruktur aus **demselben** Stand der
/// Präsentation wie das PDF (FR-6.5); `nil`, wenn sie sich nicht laden ließ – dann hängen Notizen mit Folienkennung
/// nicht an der Seitenzahl, sondern warten (`UnplacedPenNote.Reason.structureUnavailable`).
enum RenditionResult: Equatable, Sendable {
  /// Fassung passt zum aktuellen Stand der Datei (eTag gleich oder eben geholt).
  case fresh(URL, structure: PresentationStructure?)
  /// Die zuletzt geholte Fassung; eine neuere ließ sich nicht prüfen oder holen („Stand von …“, UI-20).
  case stale(URL, fetchedAt: Date, structure: PresentationStructure?)
  case unavailable(RenditionUnavailableReason)
}

/// Was der Dienst von Graph braucht; Tests setzen einen Ersatz ein.
protocol PresentationRenditionFetching: Sendable {
  /// eTag der Datei; `nil` = nicht gefunden (404).
  func itemETag(driveID: String, itemID: String) async throws -> String?
  /// Die Fassung als PDF.
  func pdfRendition(driveID: String, itemID: String) async throws -> Data
  /// Die Präsentation selbst (für ihre Folienstruktur).
  func presentationFile(driveID: String, itemID: String) async throws -> Data
}

extension GraphClient: PresentationRenditionFetching {}

/// Sicht der Anzeige auf die Fassungen (Naht für Tests des `ViewerModel`).
@MainActor protocol PresentationRenditionProviding: AnyObject {
  func rendition(for reference: MaterialReference) async -> RenditionResult
}

/// Holt Folien-Fassungen über Graph, hält sie im Zwischenspeicher und prüft per eTag, ob sie noch aktuell sind
/// (FR-6.4). Scheitert etwas, liefert er die gespeicherte Fassung als „Stand von …“ oder `.unavailable` – die Anzeige
/// fällt dann auf das bisherige Öffnen zurück; nichts davon hält das Öffnen auf.
@MainActor final class PresentationRenditionService: PresentationRenditionProviding {
  /// Findet die Kennungen eines Verweises ohne gespeicherte Kennungen (z. B. über den OneDrive-Pfad der Freigabe).
  typealias Identify = @MainActor (MaterialReference) async -> OneDriveIdentifiers?

  private let source: any PresentationRenditionFetching
  private let store: PresentationRenditionStore
  private let isSignedIn: @MainActor () -> Bool
  private let isOnline: @MainActor () -> Bool
  private let identify: Identify
  private let now: @MainActor () -> Date
  /// Liest die Struktur aus den Bytes der Präsentation (Tests setzen einen Ersatz ein).
  private let parseStructure: @Sendable (Data) throws -> PresentationStructure
  /// Laufende Abfragen je Ort: Öffnen und Bereithalten zugleich holen die Fassung nur einmal.
  private var running: [String: Task<RenditionResult, Never>] = [:]
  /// Fassungen, zu denen OneDrive zuletzt einen neueren Stand meldete (Sitzung).
  private var outdated: Set<OneDriveIdentifiers> = []
  /// Wann der eTag zuletzt mit OneDrive verglichen wurde (Sitzung, FR-3.8).
  private var checked: [OneDriveIdentifiers: Date] = [:]
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "PresentationRendition")

  init(
    source: any PresentationRenditionFetching, store: PresentationRenditionStore = PresentationRenditionStore(),
    isSignedIn: @escaping @MainActor () -> Bool, isOnline: @escaping @MainActor () -> Bool,
    identify: @escaping Identify, now: @escaping @MainActor () -> Date = { Date() },
    parseStructure: @escaping @Sendable (Data) throws -> PresentationStructure = {
      try PresentationStructure.read(OPCPackage(data: $0))
    }
  ) {
    self.source = source
    self.store = store
    self.isSignedIn = isSignedIn
    self.isOnline = isOnline
    self.identify = identify
    self.now = now
    self.parseStructure = parseStructure
  }

  /// Liefert die Fassung zum Verweis: unverändert → Zwischenspeicher, geändert oder fehlend → neu geholt,
  /// offline oder bei Fehler → gespeicherte als `.stale`, sonst `.unavailable`.
  func rendition(for reference: MaterialReference) async -> RenditionResult {
    let key = reference.locationKey
    if let task = running[key] { return await task.value }
    // Swift-Hinweis: Ein `Task {}` in einer `@MainActor`-Klasse läuft ebenfalls auf dem Hauptakteur; gewartet
    // wird an den `await`s (Netz, Datei), dort ist der Hauptthread frei.
    let task = Task { await self.load(reference) }
    running[key] = task
    let result = await task.value
    running[key] = nil
    return result
  }

  /// Gibt es eine Fassung im Zwischenspeicher? Nur für Verweise mit gespeicherten Kennungen.
  func hasCachedRendition(for reference: MaterialReference) -> Bool {
    guard PresentationRendition.isSupported(fileExtension: reference.fileExtension),
      let ids = OneDriveIdentifiers(reference)
    else { return false }
    return store.entry(for: ids) != nil
  }

  /// Stand der Folien-Fassung für das Vorladen (FR-3.8); ohne gespeicherte Kennungen `.missing`.
  func slides(of reference: MaterialReference) -> PreloadSlides {
    guard hasCachedRendition(for: reference), let ids = OneDriveIdentifiers(reference) else { return .missing }
    return outdated.contains(ids) ? .outdated : .current
  }

  /// Letzter Vergleich mit OneDrive; `nil` = seit dem Start der App keiner.
  func checkedAt(_ reference: MaterialReference) -> Date? {
    OneDriveIdentifiers(reference).flatMap { checked[$0] }
  }

  /// Bereithalten (FR-5, NFR-1): holt die Fassungen der Präsentationen dieser Verweise, falls nötig. Ergebnisse
  /// werden verworfen; ein Fehler hält die übrigen nicht auf. `onItem` läuft nach jeder Präsentation (Fortschritt).
  func prefetch(_ references: [MaterialReference], onItem: (MaterialReference) -> Void = { _ in }) async {
    guard isSignedIn(), isOnline() else { return }
    for reference in references where PresentationRendition.isSupported(fileExtension: reference.fileExtension) {
      _ = await rendition(for: reference)
      onItem(reference)
    }
  }

  // MARK: Ablauf

  private func load(_ reference: MaterialReference) async -> RenditionResult {
    guard PresentationRendition.isSupported(fileExtension: reference.fileExtension) else {
      return .unavailable(.notSupported)
    }
    guard isSignedIn() else { return .unavailable(.notSignedIn) }

    let ids: OneDriveIdentifiers
    if let known = OneDriveIdentifiers(reference) {
      ids = known
    } else if isOnline() {
      guard let found = await identify(reference) else { return .unavailable(.notInOneDrive) }
      ids = found
    } else {
      return .unavailable(.offline)
    }

    let cached = store.entry(for: ids)
    guard isOnline() else { return Self.fallback(cached, otherwise: .offline) }

    let eTag: String
    do {
      guard let current = try await source.itemETag(driveID: ids.driveID, itemID: ids.itemID) else {
        return Self.fallback(cached, otherwise: .notInOneDrive)
      }
      eTag = current
    } catch {
      Self.logger.error("eTag der Präsentation nicht abrufbar")
      return Self.fallback(cached, otherwise: .failed)
    }
    checked[ids] = now()
    if let cached, cached.eTag != eTag { outdated.insert(ids) } else { outdated.remove(ids) }
    var renditionETag = eTag
    if let cached, cached.eTag == eTag {
      // Fehlte die Struktur beim letzten Holen, jetzt nachholen (derselbe Stand, gleicher eTag).
      guard cached.structure == nil, let structure = await loadStructure(ids) else {
        return .fresh(cached.url, structure: cached.structure)
      }
      // Struktur nur übernehmen, wenn die Datei während des Ladens unverändert blieb (Final Review I-1).
      switch await recheck(ids, against: eTag) {
      case .same:
        let updated = (try? store.saveStructure(structure, to: cached, for: ids)) ?? cached
        return .fresh(cached.url, structure: updated.structure ?? structure)
      case .unknown:
        return .fresh(cached.url, structure: nil)
      case .changed(let newer):
        // Die gespeicherte Fassung ist überholt: Fassung und Struktur des neuen Stands holen.
        outdated.insert(ids)
        renditionETag = newer
      }
    }
    return await fetchRendition(ids, eTag: renditionETag, cached: cached)
  }

  /// Holt PDF und Struktur. Ändert sich die Datei währenddessen (anderer eTag danach), passen beide womöglich nicht
  /// zusammen: dann genau ein zweiter Versuch; ändert sie sich wieder, gilt die Fassung **ohne** Struktur – Notizen
  /// mit Folienkennung warten (`structureUnavailable`), Übernehmen ist gesperrt, nichts hängt an der falschen Folie
  /// (Final Review I-1). Eine Struktur wird nie unter einem eTag gespeichert, der nicht zu ihr passt.
  private func fetchRendition(
    _ ids: OneDriveIdentifiers, eTag initialETag: String, cached: PresentationRenditionStore.Entry?
  ) async -> RenditionResult {
    var eTag = initialETag
    for attempt in 0..<2 {
      let data: Data
      do {
        data = try await source.pdfRendition(driveID: ids.driveID, itemID: ids.itemID)
      } catch {
        Self.logger.error("Fassung der Präsentation nicht abrufbar")
        return Self.fallback(cached, otherwise: .failed)
      }
      // Ein Rumpf ohne PDF-Kopf (z. B. eine Fehlerseite) wird nie als Fassung gespeichert.
      guard data.starts(with: Data("%PDF".utf8)) else {
        Self.logger.error("Fassung ist kein PDF")
        return Self.fallback(cached, otherwise: .failed)
      }
      // Struktur aus demselben Stand; scheitert sie, gilt die Fassung trotzdem (Notizen mit Kennung warten dann).
      var structure = await loadStructure(ids)
      if structure != nil {
        switch await recheck(ids, against: eTag) {
        case .same:
          break
        case .changed(let newer) where attempt == 0:
          Self.logger.notice("Präsentation während des Ladens geändert, zweiter Versuch")
          eTag = newer
          continue
        case .changed, .unknown:
          Self.logger.notice("Präsentation während des Ladens geändert, Fassung ohne Struktur")
          structure = nil
        }
      }
      return await save(data, eTag: eTag, structure: structure, ids: ids, cached: cached)
    }
    // Swift-Hinweis: Die Schleife endet immer über `return` oder `continue` im ersten Durchgang; der Compiler
    // verlangt trotzdem einen Abschluss danach.
    return Self.fallback(cached, otherwise: .failed)
  }

  private func save(
    _ data: Data, eTag: String, structure: PresentationStructure?, ids: OneDriveIdentifiers,
    cached: PresentationRenditionStore.Entry?
  ) async -> RenditionResult {
    let cache = store
    let fetchedAt = now()
    do {
      // Swift-Hinweis: `Task.detached` schreibt die (mehrere MB große) Datei abseits des Hauptthreads.
      let entry = try await Task.detached {
        try cache.save(data, eTag: eTag, fetchedAt: fetchedAt, structure: structure, for: ids)
      }.value
      outdated.remove(ids)
      return .fresh(entry.url, structure: entry.structure)
    } catch {
      Self.logger.error("Fassung der Präsentation nicht speicherbar")
      return Self.fallback(cached, otherwise: .failed)
    }
  }

  /// Ergebnis der zweiten eTag-Abfrage nach dem Laden der Struktur.
  private enum Recheck {
    case same
    case changed(String)
    /// Nicht abfragbar (Fehler, nicht gefunden): ob die Struktur passt, ist offen.
    case unknown
  }

  private func recheck(_ ids: OneDriveIdentifiers, against eTag: String) async -> Recheck {
    guard let current = try? await source.itemETag(driveID: ids.driveID, itemID: ids.itemID) else { return .unknown }
    return current == eTag ? .same : .changed(current)
  }

  /// Lädt die Präsentation über Graph und liest ihre Struktur abseits des Hauptthreads; `nil` bei jedem Fehler.
  /// Nicht die lokale Kopie: Sie kann fehlen oder älter sein als die Fassung (Review Task 4, Important 1/2).
  private func loadStructure(_ ids: OneDriveIdentifiers) async -> PresentationStructure? {
    do {
      let data = try await source.presentationFile(driveID: ids.driveID, itemID: ids.itemID)
      let parse = parseStructure
      return try await Task.detached { try parse(data) }.value
    } catch {
      Self.logger.error("Struktur der Präsentation nicht ladbar")
      return nil
    }
  }

  private static func fallback(
    _ cached: PresentationRenditionStore.Entry?, otherwise reason: RenditionUnavailableReason
  ) -> RenditionResult {
    guard let cached else { return .unavailable(reason) }
    return .stale(cached.url, fetchedAt: cached.fetchedAt, structure: cached.structure)
  }
}
