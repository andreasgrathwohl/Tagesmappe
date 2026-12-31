import Foundation
import FrontstageCore
import Observation
import OSLog
import PDFKit

/// Direktes Speichern (ADR-0026, FR-6.6): Nach dem Schließen der Anzeige schreibt die App neue Striche von selbst als
/// Freihand in die PowerPoint-Datei – ohne Knopf, im Hintergrund.
///
/// Gemerkt wird je Zuordnung, auf welchen Folien neu geschrieben wurde (`mark`). Nur diese Folien werden gespeichert;
/// ältere Notizen einer Stunde wandern nicht ungefragt in die Datei. Die Aufträge überstehen das Beenden der App
/// (UserDefaults, nur dieses Gerät) und werden beim nächsten Aktivwerden oder mit neuem Netz nachgeholt. Bis zum
/// Erfolg stehen die Striche unverändert in der Notiz-Datei der Stunde (ADR-0011).
///
/// Swift-Hinweis: `@MainActor` macht die Verwaltung der Aufträge ohne Sperren sicher. An jedem `await` kann aber
/// anderer Code des Hauptthreads laufen; deshalb wird der Stand danach neu geprüft statt vorausgesetzt.
@MainActor @Observable final class InkAutoSaver {
  /// Antwort auf „Striche immer direkt speichern?“ (dieses Gerät).
  enum Preference: String {
    case undecided, on, off
  }

  /// Was „Heute“ zeigt.
  enum Status: Equatable {
    case saving(name: String)
    case saved(name: String)
    /// Gespeichert, aber ein anderes Gerät hat die Notiz inzwischen geändert: Sie steht noch in der Stunde.
    case savedNotesKept(name: String)
    /// Noch nicht gespeichert; die Striche warten in der Stunde.
    case waiting(name: String, InkCommitFailure)
  }

  /// Ergebnis eines Auftrags.
  private enum Outcome {
    case saved, savedNotesKept
    /// Gespeichert, aber die Notiz-Datei ließ sich nicht ändern: erneut versuchen (nichts wird doppelt angefügt).
    case notesNotCleared
    /// Auf den gemerkten Folien steht nichts (mehr).
    case nothingToSave
    /// Die Präsentation wird gerade wieder geöffnet.
    case aborted
    case failed(InkCommitFailure)
  }

  private static let preferenceKey = "inkAutoSave.preference"
  private static let pendingKey = "inkAutoSave.pending"
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "InkAutoSave")

  private(set) var preference: Preference
  /// Zuordnung → Folien mit neuen Strichen, die noch nicht in der Präsentation stehen.
  private(set) var pending: [UUID: Set<Int>]
  private(set) var status: Status?

  @ObservationIgnored private let store: DataStore
  @ObservationIgnored private let files: any PenNoteFileAccessing
  @ObservationIgnored private let renditions: any PresentationRenditionProviding
  @ObservationIgnored private let committer: any InkCommitting
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let openLimit: Duration
  /// Geöffnete Anzeigen je Zuordnung; solange eine offen ist, gehören Notizen und Datei ihr.
  @ObservationIgnored private var editing: [UUID: Int] = [:]
  @ObservationIgnored private var runner: Task<Void, Never>?
  @ObservationIgnored private var needsRerun = false
  /// Der laufende Auftrag und sein Hochladen; nur das Hochladen wird abgebrochen.
  @ObservationIgnored private var currentLinkID: UUID?
  @ObservationIgnored private var currentCommit: Task<InkCommitResult, Never>?
  @ObservationIgnored private var abortRequested = false
  /// Zuletzt gemeldeter Grund je Zuordnung: Derselbe Grund erscheint nicht bei jedem Aktivwerden erneut.
  @ObservationIgnored private var reported: [UUID: InkCommitFailure] = [:]

  /// - Parameter openLimit: So lange wartet das Öffnen einer Präsentation höchstens auf ihr laufendes Speichern.
  init(
    store: DataStore, files: any PenNoteFileAccessing, renditions: any PresentationRenditionProviding,
    committer: any InkCommitting, defaults: UserDefaults = .standard, openLimit: Duration = .seconds(8)
  ) {
    self.store = store
    self.files = files
    self.renditions = renditions
    self.committer = committer
    self.defaults = defaults
    self.openLimit = openLimit
    self.preference = defaults.string(forKey: Self.preferenceKey).flatMap(Preference.init(rawValue:)) ?? .undecided
    self.pending = Self.readPending(defaults)
  }

  // MARK: - Einstellung

  /// Einschalten: Die gemerkten Folien werden beim nächsten Schließen gespeichert. Ausschalten verwirft die Aufträge;
  /// die Striche bleiben in ihren Stunden und lassen sich weiter von Hand übernehmen.
  func setPreference(_ value: Preference) {
    preference = value
    defaults.set(value.rawValue, forKey: Self.preferenceKey)
    if value == .off {
      update { $0 = [:] }
      status = nil
    }
  }

  /// Berechtigung zum Schreiben im Voraus holen; `anchor`: Fenster für die Anmeldung.
  func ensureAccess(anchor: AuthPresentationAnchor?) async -> InkCommitFailure? {
    await committer.ensureAccess(anchor: anchor)
  }

  /// Es gibt neue Striche, aber noch keine Antwort auf die Frage.
  var needsDecision: Bool { preference == .undecided && !pending.isEmpty }

  // MARK: - Aufträge

  /// Auf der Folie wurde geschrieben oder radiert.
  func mark(_ linkID: UUID, slideID: Int) {
    guard preference != .off, pending[linkID]?.contains(slideID) != true else { return }
    update { $0[linkID, default: []].insert(slideID) }
  }

  /// Diese Folien sind erledigt.
  func resolve(_ linkID: UUID, slideIDs: Set<Int>) {
    guard pending[linkID] != nil else { return }
    update {
      $0[linkID]?.subtract(slideIDs)
      if $0[linkID]?.isEmpty == true { $0[linkID] = nil }
    }
  }

  /// Wartet die Zuordnung noch auf das Speichern (Hinweis an der Kachel)?
  func isWaiting(_ linkID: UUID) -> Bool {
    preference == .on && pending[linkID] != nil && editing[linkID] == nil
  }

  /// Liest vor dem Ändern neu: Ein zweites Fenster hat seinen eigenen `InkAutoSaver` über denselben Defaults.
  private func update(_ change: (inout [UUID: Set<Int>]) -> Void) {
    var current = Self.readPending(defaults)
    change(&current)
    pending = current
    let stored = Dictionary(uniqueKeysWithValues: current.map { ($0.key.uuidString, $0.value.sorted()) })
    defaults.set(stored, forKey: Self.pendingKey)
  }

  private static func readPending(_ defaults: UserDefaults) -> [UUID: Set<Int>] {
    let stored = defaults.dictionary(forKey: pendingKey) as? [String: [Int]] ?? [:]
    var result: [UUID: Set<Int>] = [:]
    for (key, slides) in stored {
      if let id = UUID(uuidString: key), !slides.isEmpty { result[id] = Set(slides) }
    }
    return result
  }

  // MARK: - Öffnen und Schließen der Anzeige

  func beginEditing(_ linkID: UUID) {
    editing[linkID, default: 0] += 1
  }

  func endEditing(_ linkID: UUID) {
    guard let count = editing[linkID] else { return }
    editing[linkID] = count > 1 ? count - 1 : nil
  }

  /// Vor dem Laden der Anzeige: Wird genau diese Zuordnung gerade gespeichert, kurz warten – danach zeigt die Fassung
  /// die Striche schon. Dauert es länger als `openLimit`, bricht das Speichern ab und der Auftrag bleibt bestehen; der
  /// Unterricht wartet nie auf das Netz. Vorher `beginEditing` aufrufen, damit kein neuer Auftrag dazwischenkommt.
  func waitBeforeOpening(_ linkID: UUID) async {
    guard currentLinkID == linkID else { return }
    let limit = openLimit
    let watchdog = Task {
      try? await Task.sleep(for: limit)
      guard !Task.isCancelled, self.currentLinkID == linkID else { return }
      self.abortRequested = true
      self.currentCommit?.cancel()
    }
    // Nur auf diesen Auftrag warten, nicht auf alle. Bricht der Aufrufer ab (Anzeige schon wieder zu), endet das Warten.
    while currentLinkID == linkID, !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(20))
    }
    watchdog.cancel()
  }

  // MARK: - Speichern

  /// Arbeitet alle Aufträge nacheinander ab, deren Anzeige geschlossen ist. Läuft das schon, folgt danach ein weiterer
  /// Durchgang; der Aufruf kehrt zurück, wenn alles abgearbeitet ist.
  func processPending() async {
    guard preference == .on else { return }
    if let runner {
      needsRerun = true
      await runner.value
      return
    }
    let task = Task { await self.run() }
    runner = task
    await task.value
  }

  private func run() async {
    defer { runner = nil }
    repeat {
      needsRerun = false
      pending = Self.readPending(defaults)
      for linkID in pending.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
        guard preference == .on else { return }
        guard editing[linkID] == nil else { continue }
        await process(linkID)
      }
    } while needsRerun
  }

  private func process(_ linkID: UUID) async {
    guard let slideIDs = pending[linkID], !slideIDs.isEmpty else { return }
    let link: MaterialLinkRecord
    do {
      guard let found = try store.link(id: linkID), found.reference.fileKind == .presentation else {
        // Zuordnung entfernt oder durch anderes Material ersetzt: Es gibt nichts mehr zu speichern.
        resolve(linkID, slideIDs: slideIDs)
        return
      }
      link = found
    } catch {
      return
    }
    let name = link.content.displayName
    currentLinkID = linkID
    abortRequested = false
    status = .saving(name: name)
    let outcome = await save(link, slideIDs: slideIDs)
    currentLinkID = nil
    currentCommit = nil

    switch outcome {
    case .saved, .savedNotesKept, .nothingToSave:
      resolve(linkID, slideIDs: slideIDs)
      reported[linkID] = nil
    case .notesNotCleared, .aborted, .failed:
      break
    }
    switch outcome {
    case .saved, .notesNotCleared: status = .saved(name: name)
    case .savedNotesKept: status = .savedNotesKept(name: name)
    case .nothingToSave, .aborted: status = nil
    case .failed(let reason):
      Self.logger.notice("Direktes Speichern wartet: \(String(describing: reason), privacy: .public)")
      status = reported[linkID] == reason ? nil : .waiting(name: name, reason)
      reported[linkID] = reason
    }
  }

  /// Ein Auftrag: Fassung und Struktur wie in der Anzeige holen, die Notizseiten der Folien umrechnen, hochladen, aus
  /// der Stunde entfernen und das Notiz-PDF nachziehen. Scheitert etwas vor dem Hochladen, ist nichts geändert.
  private func save(_ link: MaterialLinkRecord, slideIDs: Set<Int>) async -> Outcome {
    let reference = link.reference
    guard let key = LessonKey(storageText: link.content.lessonKeyText) else { return .failed(.notesNotWritable) }
    let url: URL
    let found: PresentationStructure?
    switch await renditions.rendition(for: reference) {
    case .fresh(let file, let structure), .stale(let file, _, let structure):
      url = file
      found = structure
    case .unavailable(.offline): return .failed(.offline)
    case .unavailable(.notSignedIn): return .failed(.notAuthorized)
    case .unavailable: return .failed(.failed)
    }
    guard !abortRequested else { return .aborted }
    guard let structure = found else { return .failed(.slidesUnclear) }
    guard let data = try? await Task.detached(operation: { try Data(contentsOf: url) }).value,
      let whole = try? MaterialDocumentLoader.makeDocument(from: data, kind: .pdf)
    else { return .failed(.failed) }
    let shown = ViewerModel.showingVisibleSlides(whole, data: data, structure: structure)
    guard shown.map.isReliable else { return .failed(.slidesUnclear) }

    let notes = PenNoteStore(link: link, files: files, fallback: store)
    notes.anchorToSlides(shown.map)
    _ = await notes.loadAll()
    await notes.flush()
    guard notes.displayLocation == .besideDocument, !notes.hasPendingChanges else {
      return .failed(.notesNotWritable)
    }
    let pages = notes.pagesAnchored(to: slideIDs)
    let inks = ViewerModel.slideInks(
      pages, map: shown.map, slideSize: structure.slideSize, document: shown.document)
    guard !inks.isEmpty else { return .nothingToSave }
    guard !abortRequested else { return .aborted }

    // Swift-Hinweis: Ein eigener `Task`, damit `waitBeforeOpening` nur das Hochladen abbricht. Was danach kommt – die
    // Striche aus der Stunde entfernen – läuft immer zu Ende.
    let committer = committer
    let upload = Task { await committer.commit(inks, to: reference, anchor: nil) }
    currentCommit = upload
    switch await upload.value {
    case .committed, .committedNotesKept: break
    case .failed(let reason): return abortRequested ? .aborted : .failed(reason)
    }

    let committedIDs = Set(inks.map(\.slideID))
    let committedPages = pages.filter { page in page.slideID.map { committedIDs.contains($0) } == true }
    do {
      try await notes.removeCommitted(committedPages)
    } catch {
      Self.logger.error("Gespeicherte Striche konnten nicht aus der Notiz-Datei entfernt werden")
      return .notesNotCleared
    }
    let notesKept = !notes.pagesAnchored(to: committedIDs).isEmpty
    do {
      if let pdf = PenNotePDFWriter.makePDF(document: shown.document, notes: notes.currentNotes()) {
        try await files.writePDF(pdf, reference: reference, key: key)
      } else {
        try await files.removePDF(reference: reference, key: key)
      }
    } catch {
      Self.logger.error("Notiz-PDF konnte nach dem Speichern nicht geschrieben werden")
    }
    return notesKept ? .savedNotesKept : .saved
  }

  /// Meldung gelesen oder abgelaufen.
  func dismissStatus() { status = nil }

  /// Nach erteilter Berechtigung darf derselbe Grund wieder gemeldet werden.
  func retry() async {
    reported = [:]
    status = nil
    await processPending()
  }
}
