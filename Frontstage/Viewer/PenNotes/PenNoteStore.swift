import Foundation
import FrontstageCore
import Observation
import OSLog
import PencilKit

/// Wo die Notizen einer Anzeige gerade liegen (ADR-0011).
enum PenNoteLocation: Equatable, Sendable {
  /// In der Notiz-Datei neben dem Dokument.
  case besideDocument
  /// Ordner nicht beschreibbar oder Stunde ohne gültigen Schlüssel: Ersatz in `PenNoteRecord` (Datenort).
  case appDataFallback
  /// Die Notiz-Datei ist vorhanden, aber nicht lesbar oder zu neu: nur ansehen, nie überschreiben.
  case blocked(PenNoteBlockReason)
}

/// Eine geladene Notiz einer Seite.
struct StoredPenNote {
  var drawing: PKDrawing
  /// Seitengröße beim ersten Zeichnen; `nil` = unbekannt (Breite oder Höhe 0).
  var savedSize: PageSize?
  var updatedAt: Date
}

/// Notizen **einer** Anzeige (Zuordnung Stunde + Dokument): lädt sie, hält sie im Speicher und schreibt
/// Änderungen verzögert zurück – in die Notiz-Datei neben dem Dokument, ersatzweise in den Datenort.
///
/// Swift-Hinweis: `@Observable` ersetzt `ObservableObject`; SwiftUI liest `location` und `isEditable`
/// und zeichnet bei Änderung neu. Ein `Task {}` in einer `@MainActor`-Klasse erbt den Hauptakteur, die
/// Dateiarbeit selbst läuft über `PenNoteFileAccessing` außerhalb des Hauptthreads.
@MainActor @Observable final class PenNoteStore {
  private(set) var location: PenNoteLocation = .besideDocument
  /// Mindestens eine Änderung seit dem Öffnen (für das Notiz-PDF beim Schließen).
  private(set) var hasChangesThisSession = false
  /// Gibt es Änderungen, die noch nicht geschrieben sind?
  var hasPendingChanges: Bool { !pending.isEmpty }
  var isEditable: Bool {
    if case .blocked = location { return false }
    return true
  }
  /// Seiten, die gerade nur im Datenort liegen, obwohl die Notiz-Datei gilt (Übernahme vorübergehend gescheitert).
  private(set) var fallbackOnlyPages: Set<Int> = []
  /// Notizseiten einer Präsentation, die keine Seite der Fassung finden (FR-6.5); sie bleiben in der Datei.
  private(set) var unplaced: [UnplacedPenNote] = []
  /// Ort für den Hinweis in der Anzeige: Solange Seiten nur im Datenort liegen, gilt der Ersatz-Hinweis.
  var displayLocation: PenNoteLocation {
    if location == .besideDocument, !fallbackOnlyPages.isEmpty { return .appDataFallback }
    return location
  }

  private let link: MaterialLinkRecord
  private let files: any PenNoteFileAccessing
  private let fallback: DataStore
  private let saveDelay: Duration
  /// Vorgabe für die Verzögerung des Schreibens: 0,5 s nach der letzten Änderung (AK-13).
  static let defaultSaveDelay: Duration = .milliseconds(500)
  private let reference: MaterialReference
  private let key: LessonKey?
  private let documentName: String
  private let device = DeviceIdentity.current()
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "PenNoteStore")

  /// Zuletzt gelesener oder geschriebener Stand der Notiz-Datei.
  @ObservationIgnored private var lastFile: PenNoteFile?
  /// Zeichnungen im Speicher, je Seite (auch die noch nicht geschriebenen).
  @ObservationIgnored private var current: [Int: StoredPenNote] = [:]
  /// Ausstehende Seiten mit Versionszähler: eine während des Schreibens erneut geänderte Seite bleibt ausstehend.
  @ObservationIgnored private var pending: [Int: Int] = [:]
  @ObservationIgnored private var version = 0
  @ObservationIgnored private var saveTask: Task<Void, Never>?
  @ObservationIgnored private var flushTask: Task<Void, Never>?
  /// Präsentation (FR-6.5): Seiten der Anzeige und Notizseiten der Datei hängen über die Folienkennung zusammen,
  /// nicht über die Seitenzahl. Bei PDFs und Bildern `false`: Seite = Index in der Datei.
  @ObservationIgnored private var anchorsToSlides = false
  @ObservationIgnored private var pageMap: PresentationPageMap?
  /// Seite der Anzeige → Index der Notizseite in der Datei (nur bei Präsentationen).
  @ObservationIgnored private var fileIndexByPage: [Int: Int] = [:]

  init(
    link: MaterialLinkRecord, files: any PenNoteFileAccessing, fallback: DataStore,
    saveDelay: Duration = PenNoteStore.defaultSaveDelay
  ) {
    self.link = link
    self.files = files
    self.fallback = fallback
    self.saveDelay = saveDelay
    self.reference = link.reference
    self.key = LessonKey(storageText: link.content.lessonKeyText)
    self.documentName =
      link.reference.relativePath.split(separator: "/").last.map(String.init) ?? link.reference.relativePath
    // Altdaten ohne gültigen Schlüssel: nur der Ersatz im Datenort ist möglich.
    if key == nil { location = .appDataFallback }
  }

  // MARK: - Laden

  /// Vor `loadAll`: Die Notizen gehören zu einer Präsentation und hängen an der Folie (FR-6.5). `map`: Zuordnung der
  /// gezeigten Seiten zu den Folien. Ohne sichere Karte – `nil` (Struktur zur Fassung fehlt) oder unsicher – hängen
  /// nur Notizen ohne Folienkennung an der Seitenzahl; Notizen mit Kennung werden zurückgehalten
  /// (`.structureUnavailable` bzw. `.slidesMismatch`) und nie beschrieben. Ein neuer Strich auf ihrer Seite bekommt eine
  /// eigene Notizseite ohne Kennung unter der Seitenzahl; die Notiz mit Kennung zieht beim Schreiben gegen den
  /// Plattenstand um (`PenNoteFile.merged(…moves:)`).
  func anchorToSlides(_ map: PresentationPageMap?) {
    anchorsToSlides = true
    pageMap = map
  }

  /// Lädt alle Notizen der Anzeige (Seitenindex → Notiz). Führt Ersatz-Notizen in die Datei über, sobald sie
  /// beschreibbar ist.
  func loadAll() async -> [Int: StoredPenNote] {
    var fromFile: [Int: StoredPenNote] = [:]
    if let key {
      switch await files.read(reference, key: key) {
      case .notes(let file, _):
        location = .besideDocument
        lastFile = file
        fromFile = displayed(file.pages)
      case .none:
        location = .besideDocument
        lastFile = emptyFile(for: key)
      case .blocked(let reason):
        // Aus dem unlesbaren Teil gibt es keine Seiten; die Datei wird nie angefasst.
        location = .blocked(reason)
        lastFile = nil
      }
    }

    var result = fromFile
    var retryPages: Set<Int> = []
    if location != .besideDocument || key == nil {
      // Blockiert oder ohne Schlüssel: Ersatz-Seiten nur anzeigen (bei blockiert zusätzlich, wenn vorhanden).
      for (index, note) in newestFallbackNotes() where result[index] == nil { result[index] = note }
    } else {
      let fallbackNotes = newestFallbackNotes()
      if !fallbackNotes.isEmpty {
        (result, retryPages) = await reconcileFallback(fallbackNotes, fromFile: fromFile)
      }
    }
    // Im Speicher gehaltene, noch nicht geschriebene Zeichnungen gehen nicht verloren.
    for (index, note) in current where pending[index] != nil { result[index] = note }
    current = result
    // Ersatz-Seiten, deren Übernahme nur vorübergehend scheiterte: der nächste `flush` schreibt sie in die Datei.
    for index in retryPages where pending[index] == nil {
      version += 1
      pending[index] = version
    }
    return result
  }

  /// Gleicht Ersatz-Seiten mit der gelesenen Notiz-Datei ab (Nachtrag 06): je Seite gewinnt der neuere Stand,
  /// neuere Ersatz-Seiten werden in die Datei geschrieben, überholte Ersatz-Datensätze gelöscht.
  /// - Returns: die anzuzeigenden Seiten und die Seiten, deren Schreiben später erneut versucht wird.
  private func reconcileFallback(
    _ fallbackNotes: [Int: StoredPenNote], fromFile: [Int: StoredPenNote]
  ) async -> ([Int: StoredPenNote], Set<Int>) {
    var shown = fromFile
    guard let key else { return (shown, []) }
    let plan = PenNoteFallbackReconciliation.plan(
      fileUpdatedAt: fromFile.mapValues(\.updatedAt), fallbackUpdatedAt: fallbackNotes.mapValues(\.updatedAt))
    // Die Datei ist gelesen und hat diese Seiten gleich alt oder neuer: die Ersatz-Datensätze sind überholt.
    removeFallbackPages(plan.obsoleteFallbackPages)
    guard !plan.pagesToWrite.isEmpty else { return (shown, []) }

    var file = lastFile ?? emptyFile(for: key)
    var batch = WriteBatch()
    let indexSnapshot = fileIndexByPage
    for index in plan.pagesToWrite.sorted() {
      guard let note = fallbackNotes[index] else { continue }
      shown[index] = note
      update(&file, page: index, note: note, now: note.updatedAt, batch: &batch)
    }
    do {
      let written = try await files.write(
        file, changedPages: batch.changed, moves: batch.moves, reference: reference, key: key)
      lastFile = written
      shown = displayed(written.pages)
      removeFallbackPages(plan.pagesToWrite)
      // Die Datei hat sich geändert: das Notiz-PDF beim Schließen nachziehen.
      hasChangesThisSession = true
      return (shown, [])
    } catch PenNoteWriteError.notWritable {
      fileIndexByPage = indexSnapshot
      location = .appDataFallback
    } catch PenNoteWriteError.blocked(let reason) {
      fileIndexByPage = indexSnapshot
      location = .blocked(reason)
    } catch {
      fileIndexByPage = indexSnapshot
      // Vorübergehend gescheitert: Ersatz-Seiten bleiben sichtbar und im Datenort, bis ein `flush` sie schreibt.
      Self.logger.error("Ersatz-Notizen konnten nicht in die Notiz-Datei übernommen werden")
      fallbackOnlyPages = plan.pagesToWrite
      return (shown, plan.pagesToWrite)
    }
    return (shown, [])
  }

  // MARK: - Speichern

  /// Merkt die Zeichnung der Seite vor und schreibt sie nach `saveDelay` (jede weitere Änderung startet neu).
  func scheduleSave(_ drawing: PKDrawing, pageIndex: Int, pageSize: PageSize) {
    guard isEditable else { return }
    let known = current[pageIndex]?.savedSize
    current[pageIndex] = StoredPenNote(drawing: drawing, savedSize: known ?? pageSize, updatedAt: .now)
    version += 1
    pending[pageIndex] = version
    hasChangesThisSession = true
    saveTask?.cancel()
    let delay = saveDelay
    saveTask = Task {
      do { try await Task.sleep(for: delay) } catch { return }
      self.saveTask = nil
      await self.flush()
    }
  }

  /// Stand der Notizen im Speicher, auch noch nicht geschriebene (für das Notiz-PDF beim Schließen).
  func currentNotes() -> [Int: StoredPenNote] { current }

  /// Schreibt alle ausstehenden Seiten sofort (Schließen, Szenenwechsel, Hintergrund).
  func flush() async {
    saveTask?.cancel()
    saveTask = nil
    while let running = flushTask { await running.value }
    guard !pending.isEmpty, isEditable else { return }
    let task = Task { await self.performFlush() }
    flushTask = task
    await task.value
  }

  private func performFlush() async {
    defer { flushTask = nil }
    let snapshot = pending
    var pages: [Int: StoredPenNote] = [:]
    for index in snapshot.keys { if let note = current[index] { pages[index] = note } }

    if location == .besideDocument, let key {
      var file = lastFile ?? emptyFile(for: key)
      var batch = WriteBatch()
      // Nichts geschrieben → Zuordnung wie vorher, sonst zeigte sie auf Umzüge, die es auf der Platte nicht gibt.
      let indexSnapshot = fileIndexByPage
      for (index, note) in pages.sorted(by: { $0.key < $1.key }) {
        update(&file, page: index, note: note, now: .now, batch: &batch)
      }
      do {
        let written = try await files.write(
          file, changedPages: batch.changed, moves: batch.moves, reference: reference, key: key)
        // Umgezogene Notizen, die eine Seite zeigt: ihren Index erst jetzt, aus dem geschriebenen Stand.
        for (shownPage, move) in batch.movingNoteOfPage {
          fileIndexByPage[shownPage] = batch.moves[move].destination(in: written)
        }
        lastFile = written
        clearPending(snapshot)
        // Seiten, die bisher nur im Datenort lagen, stehen jetzt neuer in der Datei: Ersatz löschen (Nachtrag 06).
        let movedFromFallback = fallbackOnlyPages.intersection(pages.keys)
        if !movedFromFallback.isEmpty {
          removeFallbackPages(movedFromFallback)
          fallbackOnlyPages.subtract(movedFromFallback)
        }
        return
      } catch PenNoteWriteError.notWritable {
        fileIndexByPage = indexSnapshot
        location = .appDataFallback
      } catch PenNoteWriteError.blocked(let reason) {
        fileIndexByPage = indexSnapshot
        // Die Zeichnung bleibt im Speicher und wird nicht verworfen.
        location = .blocked(reason)
        Self.logger.error("Notiz-Datei gesperrt, Änderungen bleiben nur im Speicher")
        return
      } catch {
        fileIndexByPage = indexSnapshot
        // Zeichnung bleibt ausstehend, der nächste `flush` versucht es erneut.
        Self.logger.error("Notiz-Datei konnte nicht geschrieben werden")
        return
      }
    }

    if location == .appDataFallback {
      clearPending(saveToFallback(pages, snapshot: snapshot, keepingTimestamps: false))
    }
  }

  /// Schreibt beim Schließen der Anzeige. Scheitert die Notiz-Datei (`.failed`, `.blocked`), wandern die
  /// ausstehenden Seiten in den Ersatz im Datenort, statt mit dem Schließen verloren zu gehen; beim nächsten
  /// Öffnen gleicht `loadAll` sie mit der Datei ab (Nachtrag 06).
  func flushBeforeClose() async {
    await flush()
    guard !pending.isEmpty else { return }
    let snapshot = pending
    var pages: [Int: StoredPenNote] = [:]
    for index in snapshot.keys { if let note = current[index] { pages[index] = note } }
    Self.logger.error("Notiz-Datei beim Schließen nicht geschrieben, ausstehende Seiten gehen in den Datenort")
    clearPending(saveToFallback(pages, snapshot: snapshot, keepingTimestamps: true))
  }

  /// Speichert Seiten als `PenNoteRecord`. Liefert die gespeicherten Seiten mit ihrem Versionszähler.
  /// - Parameter keepingTimestamps: `updatedAt` der Zeichnung übernehmen statt „jetzt“.
  private func saveToFallback(
    _ pages: [Int: StoredPenNote], snapshot: [Int: Int], keepingTimestamps: Bool
  ) -> [Int: Int] {
    var saved: [Int: Int] = [:]
    for (index, note) in pages.sorted(by: { $0.key < $1.key }) {
      do {
        try fallback.savePenNote(
          for: link, pageIndex: index, drawingData: note.drawing.dataRepresentation(),
          pageWidth: note.savedSize?.width ?? 0, pageHeight: note.savedSize?.height ?? 0,
          updatedAt: keepingTimestamps ? note.updatedAt : .now)
        saved[index] = snapshot[index]
      } catch {
        Self.logger.error("Ersatz-Notiz konnte nicht gespeichert werden")
      }
    }
    return saved
  }

  private func clearPending(_ written: [Int: Int]) {
    for (index, stamp) in written where pending[index] == stamp { pending[index] = nil }
  }

  // MARK: - Übernehmen (FR-6.6)

  /// Notizseiten der Datei an diesen Folien, so wie sie gerade angezeigt werden: nur bei sicherer Karte, nur Seiten mit
  /// Folienkennung, die einer gezeigten Seite zugeordnet sind. Maßgeblich ist der zuletzt geschriebene Stand – vorher
  /// `flush()` aufrufen, sonst fehlen nicht geschriebene Striche.
  func pagesAnchored(to slideIDs: Set<Int>) -> [PenNotePage] {
    guard anchorsToSlides, let pageMap, pageMap.isReliable, location == .besideDocument, let lastFile else {
      return []
    }
    let shownIndices = Set(fileIndexByPage.values)
    return lastFile.pages.filter { page in
      guard let slideID = page.slideID else { return false }
      return slideIDs.contains(slideID) && shownIndices.contains(page.index)
    }
  }

  /// Hat eine dieser angezeigten Seiten Striche, die beim Übernehmen mitgingen (T5-2)? Das sind Notizseiten mit
  /// Folienkennung und noch nicht geschriebene Seiten – die bekommen bei sicherer Karte beim Schreiben die Kennung
  /// ihrer Folie (`PenNoteAnchoring.placement`). Ältere Notizseiten ohne Kennung zählen nicht: Übernehmen ließe sie
  /// liegen.
  func hasCommittableStrokes(onPages shownPages: [Int]) -> Bool {
    guard anchorsToSlides, let pageMap, pageMap.isReliable, location == .besideDocument else { return false }
    return shownPages.contains { page in
      guard current[page]?.drawing.strokes.isEmpty == false else { return false }
      if pending[page] != nil { return true }
      guard let fileIndex = fileIndexByPage[page] else { return false }
      return lastFile?.pages.first { $0.index == fileIndex }?.slideID != nil
    }
  }

  /// Nach dem Übernehmen: entfernt genau diese Seiten aus der Notiz-Datei – gegen den beim Schreiben gelesenen
  /// Plattenstand, andere Seiten und Änderungen anderer Geräte bleiben (`PenNoteFile.removingCommitted`) – und aus
  /// dem Speicher. Wirft `PenNoteWriteError`.
  func removeCommitted(_ pages: [PenNotePage]) async throws {
    guard let key, location == .besideDocument else { throw PenNoteWriteError.failed }
    guard let written = try await files.removeCommitted(pages, reference: reference, key: key) else { return }
    lastFile = written
    var shown = displayed(written.pages)
    // Noch nicht geschriebene Zeichnungen gehen nicht verloren.
    for (index, note) in current where pending[index] != nil { shown[index] = note }
    current = shown
    // Das Notiz-PDF beim Schließen nachziehen.
    hasChangesThisSession = true
  }

  // MARK: - Folienanker (FR-6.5)

  /// Notizseiten der Datei → Seiten der Anzeige. Bei Präsentationen über `PenNoteAnchoring` (Folienkennung, sonst
  /// Seitenzahl); merkt sich die Zuordnung und die Notizen ohne Platz.
  private func displayed(_ pages: [PenNotePage]) -> [Int: StoredPenNote] {
    guard anchorsToSlides else { return Self.decode(pages) }
    let resolved = PenNoteAnchoring.resolve(pages, map: pageMap)
    fileIndexByPage = resolved.byPage.mapValues(\.index)
    unplaced = resolved.unplaced
    return Self.decode(Array(resolved.byPage.values), at: fileIndexByPage)
  }

  /// Was ein Schreibvorgang mitnimmt: geänderte Indizes der Datei, Umzüge von Notizseiten mit Folienkennung und die
  /// angezeigten Seiten, deren Notiz gerade umzieht (Seite → Position in `moves`).
  private struct WriteBatch {
    var changed: Set<Int> = []
    var moves: [PenNotePageMove] = []
    var movingNoteOfPage: [Int: Int] = [:]
  }

  /// Schreibt die Zeichnung der angezeigten Seite in `file` und sammelt, was der Schreibvorgang braucht.
  ///
  /// Bei Präsentationen entscheidet `PenNoteAnchoring.placement`: In eine Notizseite mit Folienkennung wird nur
  /// geschrieben, wenn die Karte sicher ist und die Folie der Seite diese Kennung hat; sonst entsteht eine eigene
  /// Notizseite ohne Kennung unter der Seitenzahl. Eine dort liegende Notiz mit Kennung wird nicht hier verschoben,
  /// sondern als Umzug mitgegeben: `PenNoteFile.merged` nimmt sie aus dem beim Schreiben gelesenen Plattenstand und
  /// bestimmt ihren Zielindex dort – so geht die Änderung eines anderen Geräts nicht verloren.
  private func update(
    _ file: inout PenNoteFile, page: Int, note: StoredPenNote, now: Date, batch: inout WriteBatch
  ) {
    var index = page
    var slideID: Int?
    if anchorsToSlides {
      // Die Notiz dieser Seite zieht in diesem Vorgang um: Ihr neuer Stand zieht mit (im Speicher geändert).
      if let move = batch.movingNoteOfPage[page] {
        batch.moves[move].page.drawing = note.drawing.dataRepresentation()
        batch.moves[move].page.updatedAt = now
        batch.moves[move].isEdited = true
        return
      }
      let placed = PenNoteAnchoring.placement(
        forPage: page, assigned: fileIndexByPage, pages: file.pages, map: pageMap)
      if let from = placed.relocate, let occupant = file.pages.first(where: { $0.index == from }) {
        batch.moves.append(PenNotePageMove(from: from, page: occupant, isEdited: batch.changed.contains(from)))
        file = file.removingPage(at: from)
        for (shownPage, fileIndex) in fileIndexByPage where fileIndex == from && shownPage != page {
          fileIndexByPage[shownPage] = nil
          batch.movingNoteOfPage[shownPage] = batch.moves.count - 1
        }
      }
      index = placed.index
      slideID = placed.slideID
      fileIndexByPage[page] = index
    }
    batch.changed.insert(index)
    // `slideID: nil` behält eine vorhandene Kennung – deshalb darf `index` hier nie eine fremde
    // Notizseite mit Kennung sein; das stellt `placement` sicher.
    file = file.updating(
      pageIndex: index, drawing: note.drawing.dataRepresentation(),
      currentSize: note.savedSize ?? PageSize(width: 0, height: 0), now: now, device: device, slideID: slideID)
  }

  // MARK: - Hilfen

  private func emptyFile(for key: LessonKey) -> PenNoteFile {
    PenNoteFile(lessonKey: key, document: documentName, device: device, updatedAt: .now, pages: [])
  }

  /// Löscht die Ersatz-Datensätze dieser Seiten; ein Fehler wird nur protokolliert (nächstes Öffnen räumt nach).
  private func removeFallbackPages(_ pageIndices: Set<Int>) {
    guard !pageIndices.isEmpty else { return }
    do { try fallback.removePenNotes(for: link, pageIndices: pageIndices) } catch {
      Self.logger.error("Ersatz-Notizen konnten nach dem Abgleich nicht gelöscht werden")
    }
  }

  /// Jüngster Ersatz-Datensatz je Seite (nach dem Abgleich kann es Doppelte geben).
  private func newestFallbackNotes() -> [Int: StoredPenNote] {
    guard let records = try? fallback.penNotes(for: link) else { return [:] }
    var newest: [Int: PenNoteRecord] = [:]
    for record in records {
      if let old = newest[record.content.pageIndex], (old.updatedAt, old.createdAt) >= (record.updatedAt, record.createdAt) {
        continue
      }
      newest[record.content.pageIndex] = record
    }
    var result: [Int: StoredPenNote] = [:]
    for (index, record) in newest {
      guard let data = record.drawing, let drawing = try? PKDrawing(data: data) else { continue }
      result[index] = StoredPenNote(
        drawing: drawing, savedSize: Self.size(width: record.content.pageWidth, height: record.content.pageHeight),
        updatedAt: record.updatedAt)
    }
    return result
  }

  /// Unlesbare Zeichnungsdaten einer Seite lassen die Seite aus; die Datei bleibt unverändert.
  private static func decode(_ pages: [PenNotePage]) -> [Int: StoredPenNote] {
    var result: [Int: StoredPenNote] = [:]
    for page in pages {
      do {
        let drawing = try PKDrawing(data: page.drawing)
        result[page.index] = StoredPenNote(
          drawing: drawing, savedSize: size(width: page.width, height: page.height), updatedAt: page.updatedAt)
      } catch {
        logger.error("Zeichnungsdaten einer Seite unlesbar, Seite übersprungen")
      }
    }
    return result
  }

  /// Wie `decode(_:)`, aber unter der angezeigten Seite statt dem Index der Datei (`displayIndex`: Seite → Index).
  private static func decode(_ pages: [PenNotePage], at displayIndex: [Int: Int]) -> [Int: StoredPenNote] {
    var pageByIndex: [Int: Int] = [:]
    for (page, index) in displayIndex { pageByIndex[index] = page }
    var result: [Int: StoredPenNote] = [:]
    for (index, note) in decode(pages) {
      if let page = pageByIndex[index] { result[page] = note }
    }
    return result
  }

  private static func size(width: Double, height: Double) -> PageSize? {
    width > 0 && height > 0 ? PageSize(width: width, height: height) : nil
  }
}
