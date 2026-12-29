import Foundation
import FrontstageCore
import OSLog

/// Striche einer Folie, bereit zum Schreiben (FR-6.6): Freihand in Folien-cm und das Ersatzbild.
struct SlideInk: Equatable, Sendable {
  let slideID: Int
  let strokes: [InkStroke]
  let fallbackPNG: Data
}

/// Warum Übernehmen scheiterte. In jedem Fall ist an der Präsentation nichts geändert und die Striche bleiben in der
/// Stundennotiz.
enum InkCommitFailure: Equatable, Sendable {
  /// Kein Netz.
  case offline
  /// Berechtigung `Files.ReadWrite` fehlt oder wurde abgelehnt; oder Graph lehnt ab (401/403).
  case notAuthorized
  /// Die Präsentation wurde zweimal hintereinander während des Übernehmens geändert (412).
  case conflict
  /// Die Datei ist gerade gesperrt (423), z. B. weil sie in PowerPoint offen ist.
  case locked
  /// Die Folie gibt es in der aktuellen Präsentation nicht mehr.
  case slideMissing
  /// Die Präsentation ließ sich nicht lesen oder nicht ergänzen (Aufbau unerwartet).
  case unreadablePresentation
  /// Folien und Seiten passen nicht sicher zusammen oder die Struktur fehlt: nie raten, welche Striche zu welcher
  /// Folie gehören.
  case slidesUnclear
  /// Die Notiz-Datei ist nicht beschreibbar (Ersatz im Datenort oder gesperrt): die Striche könnten danach nicht aus
  /// der Stunde entfernt werden und stünden doppelt da.
  case notesNotWritable
  /// Keine Striche zum Übernehmen.
  case noStrokes
  /// Datei nicht in OneDrive gefunden oder anderer Fehler.
  case failed
}

/// Ergebnis des Übernehmens in der Anzeige.
enum InkCommitResult: Equatable, Sendable {
  /// In der Präsentation; die übernommenen Striche sind aus der Stundennotiz entfernt.
  case committed
  /// In der Präsentation, aber die Striche ließen sich nicht aus der Stundennotiz entfernen (stehen doppelt).
  case committedNotesKept
  case failed(InkCommitFailure)
}

/// Was das Übernehmen von Graph braucht; Tests setzen einen Ersatz ein (`GraphClient` mit `Files.ReadWrite`).
protocol PresentationFileWriting: Sendable {
  /// eTag der Datei; `nil` = nicht gefunden (404).
  func itemETag(driveID: String, itemID: String) async throws -> String?
  /// Die Präsentation selbst, aktueller Stand in OneDrive.
  func presentationFile(driveID: String, itemID: String) async throws -> Data
  /// Inhalt ersetzen, nur wenn der eTag noch `ifMatch` ist; sonst `GraphError.httpStatus(412)`.
  func replaceContent(_ data: Data, driveID: String, itemID: String, ifMatch: String) async throws
}

extension GraphClient: PresentationFileWriting {}

/// Sicht der Anzeige auf das Übernehmen (Naht für Tests des `ViewerModel`).
@MainActor protocol InkCommitting: AnyObject {
  /// Schreibt die Striche als Freihand in die Präsentation in OneDrive. `anchor`: für die Nachfrage nach der
  /// Berechtigung beim ersten Mal.
  func commit(_ inks: [SlideInk], to reference: MaterialReference, anchor: AuthPresentationAnchor?) async
    -> InkCommitResult
  /// Holt die Berechtigung im Voraus (direktes Speichern einschalten, ADR-0026); `nil` = erteilt.
  func ensureAccess(anchor: AuthPresentationAnchor?) async -> InkCommitFailure?
}

/// Übernimmt Striche als PowerPoint-Freihand in die Präsentation in OneDrive (FR-6.6, Spec „In die Präsentation
/// übernehmen“).
///
/// Ablauf: Berechtigung `Files.ReadWrite` (beim ersten Mal nachgefragt) → eTag holen → **danach** die aktuelle PPTX
/// über Graph laden (nie die lokale Kopie) → Freihand je Folie anfügen (`PresentationInkWriter.add`, mit Ersatzbild)
/// → hochladen mit `If-Match: <eTag>`. Antwortet Graph mit 412 (die Datei wurde inzwischen geändert, z. B. am Mac),
/// wird einmal neu geladen und erneut angefügt; ein zweites 412 meldet `.conflict`. Der eTag wird vor dem Inhalt
/// geholt: Ändert sich die Datei genau dazwischen, passt er nicht mehr zum geladenen Stand und das Hochladen scheitert
/// sicher mit 412, statt eine fremde Änderung zu überschreiben (Anti-Ziel a).
///
/// Steht dieselbe Freihand schon auf der Folie, wird sie nicht noch einmal angefügt (`PresentationInkWriter.contains`):
/// Brach ein früherer Versuch nach dem Hochladen ab, darf die Wiederholung nichts verdoppeln (ADR-0026).
@MainActor final class InkCommitService: InkCommitting {
  typealias Identify = @MainActor (MaterialReference) async -> OneDriveIdentifiers?
  /// Stellt die Berechtigung sicher; darf mit `anchor` nachfragen. Wirft `MicrosoftAccountError`.
  typealias Authorize = @MainActor (AuthPresentationAnchor?) async throws -> Void

  private let files: any PresentationFileWriting
  private let authorize: Authorize
  private let isOnline: @MainActor () -> Bool
  private let identify: Identify
  /// Fügt die Freihand in die PPTX-Bytes ein (abseits des Hauptthreads; Tests können ersetzen).
  private let apply: @Sendable (Data, [SlideInk]) throws -> Data
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "InkCommit")

  init(
    files: any PresentationFileWriting, authorize: @escaping Authorize, isOnline: @escaping @MainActor () -> Bool,
    identify: @escaping Identify,
    apply: @escaping @Sendable (Data, [SlideInk]) throws -> Data = InkCommitService.applying
  ) {
    self.files = files
    self.authorize = authorize
    self.isOnline = isOnline
    self.identify = identify
    self.apply = apply
  }

  /// Berechtigung über das Microsoft-Konto: still ein Token für `Files.ReadWrite`; fehlt die Zustimmung, mit `anchor`
  /// interaktiv nachfragen (`requestScopes`), ohne Anker `.interactionRequired`.
  static func requestWriteAccess(account: MicrosoftAccount, anchor: AuthPresentationAnchor?) async throws {
    do {
      _ = try await account.accessToken(scopes: MicrosoftAccount.dataLocationScopes)
    } catch MicrosoftAccountError.interactionRequired {
      guard let anchor else { throw MicrosoftAccountError.interactionRequired }
      try await account.requestScopes(MicrosoftAccount.dataLocationScopes, anchor: anchor)
    }
  }

  func commit(_ inks: [SlideInk], to reference: MaterialReference, anchor: AuthPresentationAnchor?) async
    -> InkCommitResult
  {
    let inks = inks.filter { ink in ink.strokes.contains { !$0.points.isEmpty } }
    guard !inks.isEmpty else { return .failed(.noStrokes) }
    guard isOnline() else { return .failed(.offline) }
    let found: OneDriveIdentifiers?
    if let known = OneDriveIdentifiers(reference) { found = known } else { found = await identify(reference) }
    guard let ids = found else { return .failed(.failed) }
    if let failure = await ensureAccess(anchor: anchor) { return .failed(failure) }

    for attempt in 1...2 {
      do {
        guard let eTag = try await files.itemETag(driveID: ids.driveID, itemID: ids.itemID) else {
          return .failed(.failed)
        }
        let original = try await files.presentationFile(driveID: ids.driveID, itemID: ids.itemID)
        let apply = apply
        // Swift-Hinweis: `Task.detached` entpackt, ergänzt und packt die (mehrere MB große) Datei abseits des
        // Hauptthreads; `SlideInk` und `Data` sind `Sendable` und dürfen deshalb hinüber.
        let updated = try await Task.detached { try apply(original, inks) }.value
        // Alles steht schon in der Präsentation: nichts hochladen.
        guard updated != original else { return .committed }
        // Abgebrochen (die Präsentation wird gerade wieder geöffnet): jetzt noch nichts hochladen.
        try Task.checkCancellation()
        try await files.replaceContent(updated, driveID: ids.driveID, itemID: ids.itemID, ifMatch: eTag)
        return .committed
      } catch GraphError.httpStatus(412) where attempt == 1 {
        Self.logger.notice("Präsentation inzwischen geändert, neuer Versuch mit dem aktuellen Stand")
        continue
      } catch {
        Self.logger.error("Übernehmen gescheitert: \(String(describing: Self.failure(for: error)), privacy: .public)")
        return .failed(Self.failure(for: error))
      }
    }
    return .failed(.conflict)
  }

  func ensureAccess(anchor: AuthPresentationAnchor?) async -> InkCommitFailure? {
    guard isOnline() else { return .offline }
    do {
      try await authorize(anchor)
      return nil
    } catch MicrosoftAccountError.offline {
      return .offline
    } catch {
      return .notAuthorized
    }
  }

  /// Fügt die Freihand aller Folien in die Präsentation ein und packt sie neu (`OPCPackage`: unveränderte Einträge
  /// byte-genau). Freihand, die schon auf ihrer Folie steht, wird ausgelassen; bleibt nichts übrig, kommen die Bytes
  /// unverändert zurück. Vor der Rückgabe liest sie das Ergebnis selbst noch einmal (`selfCheck`); scheitert das, wird nichts
  /// hochgeladen.
  nonisolated static func applying(_ data: Data, _ inks: [SlideInk]) throws -> Data {
    var package = try OPCPackage(data: data)
    let originalParts = Set(package.partNames)
    var addsInk = false
    for ink in inks {
      if try PresentationInkWriter.contains(ink.strokes, onSlideID: ink.slideID, in: package) { continue }
      try PresentationInkWriter.add(ink.strokes, toSlideID: ink.slideID, fallbackPNG: ink.fallbackPNG, in: &package)
      addsInk = true
    }
    guard addsInk else { return data }
    let result = try package.serialized()
    try selfCheck(result, originalParts: originalParts, slideIDs: Set(inks.map(\.slideID)))
    return result
  }

  /// Selbstprüfung vor dem Hochladen (Final Review Minor 11): Das Ergebnis muss sich als Paket und als Präsentation
  /// lesen lassen, alle bisherigen Teile behalten, die neuen Teile entpacken lassen und jede beschriebene Folie haben.
  /// Wirft `OPCError` – das ergibt „Die Präsentation ließ sich nicht ergänzen“, die Datei bleibt unverändert.
  nonisolated static func selfCheck(_ data: Data, originalParts: Set<String>, slideIDs: Set<Int>) throws {
    let reread = try OPCPackage(data: data)
    let parts = Set(reread.partNames)
    guard parts.isSuperset(of: originalParts) else { throw OPCError.corrupt("Selbstprüfung: Teil fehlt") }
    for part in parts.subtracting(originalParts) {
      guard try reread.data(of: part) != nil else { throw OPCError.partMissing(part) }
    }
    let structure = try PresentationStructure.read(reread)
    guard slideIDs.isSubset(of: Set(structure.slides.map(\.slideID))) else {
      throw OPCError.corrupt("Selbstprüfung: Folie fehlt")
    }
  }

  /// Fehler → Grund für den Hinweis.
  nonisolated static func failure(for error: Error) -> InkCommitFailure {
    switch error {
    case GraphError.httpStatus(412): return .conflict
    case GraphError.httpStatus(423): return .locked
    case GraphError.httpStatus(401), GraphError.httpStatus(403): return .notAuthorized
    case MicrosoftAccountError.offline: return .offline
    case MicrosoftAccountError.interactionRequired, MicrosoftAccountError.cancelled: return .notAuthorized
    case PresentationInkError.slideNotFound: return .slideMissing
    case is PresentationInkError, is OPCError: return .unreadablePresentation
    case let urlError as URLError where urlError.code.meansOffline: return .offline
    default: return .failed
    }
  }
}
