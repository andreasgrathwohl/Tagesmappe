import Foundation
import FrontstageCore
import Observation
import OSLog
import PDFKit
import PencilKit

/// Was die Anzeige für eine Präsentation braucht (FR-6.4): ihre Folien-Fassung samt Struktur desselben Stands und das
/// Übernehmen der Striche (FR-6.6; `nil` = nicht möglich).
///
/// Swift-Hinweis: `var … = nil` statt `let`, damit der erzeugte Initialisierer den Parameter mit Vorgabe anbietet;
/// eine `let`-Eigenschaft mit Wert fehlt im erzeugten Initialisierer ganz.
struct PresentationViewerSource {
  let renditions: any PresentationRenditionProviding
  var inkCommits: (any InkCommitting)? = nil
  /// Merkt sich beschriebene Folien für das direkte Speichern (ADR-0026); `nil` = nur von Hand.
  var inkAutoSaver: InkAutoSaver? = nil
}

/// Was „Übernehmen“ in die Präsentation schreibt (FR-6.6, UI-20).
enum InkCommitScope: Equatable, Sendable {
  /// Die Striche der gezeigten Folie.
  case currentSlide
  /// Die Striche aller gezeigten Folien.
  case allSlides
  /// Die Striche dieser Folien (`sldId`): direktes Speichern, während die App im Hintergrund liegt (ADR-0026).
  case slides(Set<Int>)
}

/// Zustand einer geöffneten Anzeige: lädt das Material, hält Seite und Notizen, führt den Zweitbildschirm nach
/// und schreibt beim Schließen das Notiz-PDF (ADR-0011).
///
/// Swift-Hinweis: `@Observable` + `@MainActor` – SwiftUI liest `phase`, `pageIndex` usw. im `body` und zeichnet bei
/// Änderung neu. Das geschieht nur auf dem Hauptthread; die Dateiarbeit liegt in `PenNoteStore` und
/// `PenNoteFileAccessing` außerhalb davon.
@MainActor @Observable final class ViewerModel {
  enum Phase: Equatable {
    case loading, ready, unavailable
    /// Präsentation ohne Folien-Fassung: die Anzeige öffnet sie wie bisher (FR-6.4).
    case renditionUnavailable(RenditionUnavailableReason)
  }

  private(set) var phase: Phase = .loading
  private(set) var document: PDFDocument?
  /// Rohdaten des Materials (PDF oder Bild) – für die reine Anzeige am Mac.
  private(set) var documentData: Data?
  private(set) var pageIndex = 0
  /// Passung je Seite mit Notiz (andere Seiten fehlen).
  private(set) var fitByPage: [Int: PenNoteFit] = [:]
  /// Präsentation (FR-6.4, FR-6.5): Struktur der Datei und Zuordnung der gezeigten Seiten zu den Folien; `nil` bei
  /// PDF und Bild oder wenn die Struktur zur Fassung fehlt (Notizen mit Folienkennung warten dann, ohne Kennung
  /// hängen sie an der Seitenzahl).
  private(set) var presentation: (structure: PresentationStructure, map: PresentationPageMap)?
  /// Gezeigt wird die zuletzt geholte Fassung, eine neuere ließ sich nicht laden: ihr Zeitpunkt (UI-20); sonst `nil`.
  private(set) var renditionFetchedAt: Date?
  /// Übernehmen läuft (FR-6.6): Zeichnen ist so lange gesperrt, damit kein Strich zwischen Hochladen und Entfernen
  /// aus der Stunde gerät.
  private(set) var isCommittingInk = false
  /// Zählt jede Änderung der Notizen (Zeichnen, Übernehmen); die Leiste liest ihn, um „Übernehmen“ freizugeben.
  private(set) var notesRevision = 0
  /// Zählt, wie oft die Notizen von außen ersetzt wurden (Übernehmen, neue Fassung): Die Zeichenflächen laden dann
  /// ihre Zeichnung neu.
  private(set) var drawingsRevision = 0
  /// Übernommen, aber die neue Fassung ließ sich nicht laden (Final Review I-2): Die übernommenen Striche sind in die
  /// gezeigte Fassung eingezeichnet; die Anzeige sagt das in einer ruhigen Zeile (UI-13).
  private(set) var committedInkAwaitsRendition = false

  /// Die Anzeige zeigt eine Präsentation über ihre Folien-Fassung.
  var isPresentation: Bool { presentationSource != nil }
  /// Folie der aktuellen Seite; `nil` ohne Präsentation oder bei unsicherer Zuordnung.
  var currentSlide: PresentationSlide? { presentation?.map.slide(forPage: pageIndex) }
  /// Sprechernotiz der aktuellen Folie (FR-6.7); `nil`, wenn sie keine hat (Knopf gesperrt, Spalte mit Leerzustand).
  var currentSpeakerNote: String? {
    guard let note = currentSlide?.speakerNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty
    else { return nil }
    return note
  }
  /// Folien und Seiten passen nicht zusammen: Notizen hängen an der Seitenzahl (FR-6.5).
  var slidesMismatchPages: Bool { presentation.map { !$0.map.isReliable } ?? false }
  /// Notizen einer Präsentation ohne Platz in der Fassung, je Grund (FR-6.5); sie bleiben in der Notiz-Datei.
  var unplacedNoteCounts: [UnplacedPenNote.Reason: Int] {
    Dictionary(grouping: notes.unplaced, by: \.reason).mapValues(\.count)
  }

  /// Seiten, deren Größe sich seit dem Zeichnen geändert hat, aufsteigend.
  var outdatedPages: [Int] { pages(with: .sizeChanged) }
  /// Notizen zu Seiten, die das Dokument nicht mehr hat, aufsteigend.
  var missingPages: [Int] { pages(with: .pageMissing) }
  /// Wo die Notizen liegen – für den Hinweis in der Anzeige (auch Seiten, die vorerst nur im Datenort liegen).
  var notesLocation: PenNoteLocation { notes.displayLocation }
  /// Zeichnen ist nur auf dem iPad möglich und nur, wenn die Notiz-Datei beschrieben werden darf.
  var canDraw: Bool {
    #if os(iOS)
      notes.isEditable && !isCommittingInk
    #else
      false
    #endif
  }

  private let linkID: UUID
  private let reference: MaterialReference
  private let lessonKeyText: String
  private let notes: PenNoteStore
  private let fileReader: any MaterialFileReading
  private let files: any PenNoteFileAccessing
  private let secondScreen: SecondScreenState
  private let beforeLoad: @MainActor () async -> Void
  /// Gesetzt bei Präsentationen (FR-6.4): Dokument aus der Folien-Fassung statt aus der Datei.
  private let presentationSource: PresentationViewerSource?
  /// Dieses Modell hat Material und Tafel auf den Zweitbildschirm gebracht; nur dann gibt `close()` sie frei.
  @ObservationIgnored private var presentsOnSecondScreen = false
  /// Gesetzt von `close()`: Ein noch laufendes Laden schreibt danach keinen Zustand mehr (Nachtrag 06).
  @ObservationIgnored private var isClosed = false
  /// Das laufende Laden; `close()` bricht es kooperativ ab.
  @ObservationIgnored private var loadTask: Task<Void, Never>?
  /// Übernommene Striche je Seite, solange die neue Fassung lädt (Final Review I-2): Sie haben die Stunde schon
  /// verlassen, Zeichenflächen und Zweitbildschirm zeigen sie bis zum Wechsel weiter. Zeichnen ist so lange gesperrt
  /// (`isCommittingInk`), damit sie nicht zurück in die Notiz-Datei geraten.
  @ObservationIgnored private var committedOverlay: [Int: PKDrawing] = [:]
  /// Die gezeigte Fassung ohne eingezeichnete übernommene Striche – Grundlage des Notiz-PDFs; `nil` = `document`.
  @ObservationIgnored private var documentWithoutCommittedInk: PDFDocument?
  /// Bytes der gezeigten Fassung, wie geholt: Nach dem Übernehmen zählt nur eine andere Fassung als neu.
  @ObservationIgnored private var renditionFileData: Data?
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "ViewerModel")

  /// - Parameters:
  ///   - beforeLoad: Wird vor dem Laden erwartet (Warteliste der Umbenennungen nachholen, Task 9).
  ///   - presentation: Bei Präsentationen die Quelle der Folien-Fassung (FR-6.4); `nil` = Datei selbst lesen.
  init(
    link: MaterialLinkRecord, notes: PenNoteStore, fileReader: any MaterialFileReading,
    files: any PenNoteFileAccessing, secondScreen: SecondScreenState,
    beforeLoad: @escaping @MainActor () async -> Void = {},
    presentation: PresentationViewerSource? = nil
  ) {
    self.linkID = link.id
    self.reference = link.reference
    self.lessonKeyText = link.content.lessonKeyText
    self.notes = notes
    self.fileReader = fileReader
    self.files = files
    self.secondScreen = secondScreen
    self.beforeLoad = beforeLoad
    self.presentationSource = presentation
  }

  // MARK: - Laden

  /// Liest das Material, lädt die Notizen und zeigt alles auf dem Zweitbildschirm. Scheitert Lesen oder
  /// Öffnen, ist die Anzeige „nicht verfügbar“; Zweitbildschirm und Notizen bleiben unberührt.
  ///
  /// Wird die Anzeige währenddessen geschlossen (oder der aufrufende Task abgebrochen), endet das Laden am
  /// nächsten `await` ohne weitere Zustandsänderung – sonst öffnete ein spätes Laden das Material erneut auf
  /// dem Zweitbildschirm, nachdem `close()` ihn schon freigegeben hat.
  ///
  /// Swift-Hinweis: Abbrechen ist in Swift kooperativ – `cancel()` setzt nur ein Kennzeichen, das der Code an
  /// seinen Wartepunkten selbst prüfen muss (`Task.isCancelled`). `withTaskCancellationHandler` reicht den
  /// Abbruch des Aufrufers (z. B. `.task` beim Verschwinden der Ansicht) an den inneren Task weiter.
  func load() async {
    guard !isClosed else { return }
    let task = Task { await self.performLoad() }
    loadTask = task
    await withTaskCancellationHandler {
      await task.value
    } onCancel: {
      task.cancel()
    }
    if loadTask == task { loadTask = nil }
  }

  /// Abgebrochen oder geschlossen: kein Zustand mehr schreiben.
  private var loadIsStale: Bool { isClosed || Task.isCancelled }

  private func performLoad() async {
    phase = .loading
    await beforeLoad()
    guard !loadIsStale else { return }
    let data: Data
    let loaded: PDFDocument
    var fetchedAt: Date?
    var slides: (structure: PresentationStructure, map: PresentationPageMap)?
    if let presentationSource {
      guard let shown = await loadPresentation(from: presentationSource) else { return }
      data = shown.data
      loaded = shown.document
      fetchedAt = shown.fetchedAt
      slides = shown.slides
      renditionFileData = shown.fileData
      // Notizen hängen an der Folie (FR-6.5). Ohne Struktur oder bei unsicherer Karte hängen nur Notizen ohne
      // Folienkennung an der Seitenzahl; Notizen mit Kennung warten (structureUnavailable, slidesMismatch).
      notes.anchorToSlides(slides?.map)
    } else {
      do {
        data = try await fileReader.readData(for: reference)
        try Task.checkCancellation()
        loaded = try MaterialDocumentLoader.makeDocument(from: data, kind: reference.fileKind)
      } catch {
        guard !loadIsStale else { return }
        Self.logger.error("Material konnte nicht geladen werden")
        phase = .unavailable
        return
      }
    }
    guard !loadIsStale else { return }
    let stored = await notes.loadAll()
    guard !loadIsStale else { return }

    document = loaded
    documentData = data
    fitByPage = Self.fits(stored, in: loaded)
    pageIndex = 0
    presentation = slides
    renditionFetchedAt = fetchedAt
    // Die Fassung ist ein PDF: Der Zweitbildschirm zeigt sie wie jedes PDF.
    secondScreen.openMaterial(
      MaterialPresentation(
        linkID: linkID, documentData: data, kind: isPresentation ? .pdf : reference.fileKind, pageIndex: 0,
        visibleRect: nil, drawings: stored.mapValues(\.drawing)))
    // AK-29: Die Tafel der Unterrichtsstunde ist wählbar (nil bei „Material ohne Stunde“).
    secondScreen.setBoardLesson(LessonKey(storageText: lessonKeyText))
    presentsOnSecondScreen = true
    phase = .ready
  }

  /// Passung je Seite mit Notiz.
  private static func fits(_ stored: [Int: StoredPenNote], in document: PDFDocument) -> [Int: PenNoteFit] {
    var fits: [Int: PenNoteFit] = [:]
    for (index, note) in stored {
      let current = document.page(at: index).map(DrawingGeometry.pageSize(of:))
      fits[index] = PenNoteFit.evaluate(
        savedSize: note.savedSize, pageIndex: index, pageCount: document.pageCount, currentSize: current)
    }
    return fits
  }

  /// Ergebnis von `loadPresentation`.
  private struct LoadedPresentation {
    let data: Data
    let document: PDFDocument
    let fetchedAt: Date?
    let slides: (structure: PresentationStructure, map: PresentationPageMap)?
    /// Die Fassung, wie sie in der Datei steht (vor dem Entfernen ausgeblendeter Folien).
    let fileData: Data
  }

  /// Holt die Folien-Fassung und die Struktur. Ohne Fassung (oder unlesbar) wird die Phase
  /// `.renditionUnavailable` (nur mit `reportsUnavailable`) und das Ergebnis `nil`; ebenso `nil`, wenn das Laden
  /// inzwischen veraltet ist.
  private func loadPresentation(
    from source: PresentationViewerSource, reportsUnavailable: Bool = true
  ) async -> LoadedPresentation? {
    let url: URL
    var fetchedAt: Date?
    let renditionStructure: PresentationStructure?
    switch await source.renditions.rendition(for: reference) {
    case .fresh(let fresh, let freshStructure):
      url = fresh
      renditionStructure = freshStructure
    case .stale(let stale, let at, let staleStructure):
      url = stale
      fetchedAt = at
      renditionStructure = staleStructure
    case .unavailable(let reason):
      guard !loadIsStale else { return nil }
      if reportsUnavailable { phase = .renditionUnavailable(reason) }
      return nil
    }
    guard !loadIsStale else { return nil }
    let data: Data
    let document: PDFDocument
    do {
      // Swift-Hinweis: `Task.detached` liest die Datei abseits des Hauptthreads.
      data = try await Task.detached { try Data(contentsOf: url) }.value
      try Task.checkCancellation()
      document = try MaterialDocumentLoader.makeDocument(from: data, kind: .pdf)
    } catch {
      guard !loadIsStale else { return nil }
      Self.logger.error("Folien-Fassung konnte nicht gelesen werden")
      if reportsUnavailable { phase = .renditionUnavailable(.failed) }
      return nil
    }
    guard let structure = renditionStructure else {
      return LoadedPresentation(data: data, document: document, fetchedAt: fetchedAt, slides: nil, fileData: data)
    }
    let shown = Self.showingVisibleSlides(document, data: data, structure: structure)
    return LoadedPresentation(
      data: shown.data, document: shown.document, fetchedAt: fetchedAt, slides: (structure, shown.map),
      fileData: data)
  }

  /// Ausgeblendete Folien erscheinen nicht, wie beim Präsentieren in PowerPoint (FR-6.4): Enthält die Fassung alle
  /// Folien, entfallen die Seiten ausgeblendeter Folien; die Zuordnung gilt danach für die gezeigten Seiten.
  /// Gelingt das nicht, bleibt die Fassung unverändert.
  static func showingVisibleSlides(
    _ document: PDFDocument, data: Data, structure: PresentationStructure
  ) -> (document: PDFDocument, data: Data, map: PresentationPageMap) {
    let full = PresentationPageMap(pageCount: document.pageCount, structure: structure)
    let hiddenPages = (0..<document.pageCount).filter { full.slide(forPage: $0)?.isHidden == true }
    guard full.basis == .allSlides, !hiddenPages.isEmpty, hiddenPages.count < document.pageCount,
      let trimmed = PDFDocument(data: data)
    else { return (document, data, full) }
    for page in hiddenPages.reversed() { trimmed.removePage(at: page) }
    // Zweitbildschirm und Notiz-PDF brauchen dieselben Seiten wie die Anzeige.
    guard let trimmedData = trimmed.dataRepresentation(), let shown = PDFDocument(data: trimmedData) else {
      return (document, data, full)
    }
    return (shown, trimmedData, PresentationPageMap(pageCount: shown.pageCount, structure: structure))
  }

  // MARK: - Zeichnen und Blättern

  /// Die Zeichnung einer Seite in Seitenkoordinaten, auch noch nicht geschriebene; `nil` ohne Notiz.
  func drawing(forPage pageIndex: Int) -> PKDrawing? {
    notes.currentNotes()[pageIndex]?.drawing ?? committedOverlay[pageIndex]
  }

  /// Eine Zeichnung (Seitenkoordinaten) hat sich geändert.
  func drawingChanged(_ drawingInPageSpace: PKDrawing, pageIndex: Int) {
    guard canDraw, let page = document?.page(at: pageIndex) else { return }
    notes.scheduleSave(drawingInPageSpace, pageIndex: pageIndex, pageSize: DrawingGeometry.pageSize(of: page))
    secondScreen.updateDrawing(drawingInPageSpace, pageIndex: pageIndex)
    // Nur bei sicherer Zuordnung merken: Sonst wäre geraten, zu welcher Folie die Striche gehören.
    if let map = presentation?.map, map.isReliable, let slide = map.slide(forPage: pageIndex) {
      presentationSource?.inkAutoSaver?.mark(linkID, slideID: slide.slideID)
    }
    notesRevision += 1
  }

  /// Seitenwechsel oder neuer Ausschnitt: sofort an Tablet und Zweitbildschirm, danach die Notizen der verlassenen Seite
  /// schreiben. Bis dahin hält `PenNoteStore` sie im Speicher – neben direkt gewähltem Material läuft das Schreiben über
  /// das Netz, und Blättern darf darauf nicht warten.
  func pageChanged(to pageIndex: Int, visibleRect: CGRect?) async {
    self.pageIndex = pageIndex
    secondScreen.showPage(pageIndex, visibleRect: visibleRect)
    await notes.flush()
  }

  /// Schreibt ausstehende Notizen sofort (App geht in den Hintergrund).
  func flushNow() async {
    await notes.flush()
  }

  // MARK: - In die Präsentation übernehmen (FR-6.6)

  /// Warum „Übernehmen“ gerade nicht geht; `nil` = möglich. Das Menü nennt den Grund an der gesperrten Zeile (UI-20).
  func inkCommitBlocker(_ scope: InkCommitScope) -> InkCommitFailure? {
    _ = notesRevision  // Beobachten: nach jedem Strich neu bewerten.
    guard presentationSource?.inkCommits != nil, let presentation, let document else { return .failed }
    // Nie aus einem unsicheren Stand übernehmen: welche Striche zu welcher Folie gehören, wäre geraten.
    guard presentation.map.isReliable else { return .slidesUnclear }
    guard notes.displayLocation == .besideDocument else { return .notesNotWritable }
    let pages: [Int]
    switch scope {
    case .currentSlide: pages = [pageIndex]
    case .allSlides: pages = Array(0..<document.pageCount)
    case .slides(let slideIDs): pages = slideIDs.compactMap { presentation.map.page(forSlideID: $0) }
    }
    // Nur Striche, die beim Übernehmen mitgingen: Notizseiten mit Folienkennung (T5-2). Ältere Notizen ohne Kennung
    // hängen an der Seitenzahl und bleiben in der Stunde.
    let shown = pages.filter { presentation.map.slide(forPage: $0) != nil }
    return notes.hasCommittableStrokes(onPages: shown) ? nil : .noStrokes
  }

  /// Schreibt die Striche der Stunde als PowerPoint-Freihand in die Präsentation (FR-6.6): zuerst alles Ausstehende
  /// schreiben, dann die Notizseiten der Folien (nur bei sicherer Karte, an der Folienkennung) umrechnen und über
  /// `InkCommitting` hochladen. Danach sind genau diese Seiten aus der Notiz-Datei der Stunde entfernt, und die
  /// Fassung wird neu geholt (eTag geändert). Bei jedem Fehler bleibt alles, wie es war.
  func commitInk(_ scope: InkCommitScope, anchor: AuthPresentationAnchor?) async -> InkCommitResult {
    guard let committer = presentationSource?.inkCommits, !isCommittingInk, !isClosed else { return .failed(.failed) }
    isCommittingInk = true
    defer { isCommittingInk = false }
    await notes.flush()
    guard let presentation, let document else { return .failed(.failed) }
    guard presentation.map.isReliable else { return .failed(.slidesUnclear) }
    guard notes.displayLocation == .besideDocument, !notes.hasPendingChanges else {
      return .failed(.notesNotWritable)
    }
    let slideIDs: [Int]
    switch scope {
    case .currentSlide:
      slideIDs = presentation.map.slide(forPage: pageIndex).map { [$0.slideID] } ?? []
    case .allSlides:
      slideIDs = (0..<document.pageCount).compactMap { presentation.map.slide(forPage: $0)?.slideID }
    case .slides(let wanted):
      slideIDs = wanted.sorted()
    }
    let pages = notes.pagesAnchored(to: Set(slideIDs))
    let inks = Self.slideInks(
      pages, map: presentation.map, slideSize: presentation.structure.slideSize, document: document)
    guard !inks.isEmpty else { return .failed(.noStrokes) }

    let result = await committer.commit(inks, to: reference, anchor: anchor)
    guard result == .committed else { return result }
    let committedIDs = Set(inks.map(\.slideID))
    let committedPages = pages.filter { page in page.slideID.map { committedIDs.contains($0) } == true }
    let before = notes.currentNotes()
    var outcome = InkCommitResult.committed
    do {
      try await notes.removeCommitted(committedPages)
      // Eine Seite blieb, weil ein anderes Gerät sie inzwischen geändert hat: melden statt still doppelt lassen.
      if !notes.pagesAnchored(to: committedIDs).isEmpty { outcome = .committedNotesKept }
      // Schon gespeichert: Beim Schließen bleibt für diese Folien nichts zu tun (ADR-0026).
      presentationSource?.inkAutoSaver?.resolve(linkID, slideIDs: Set(slideIDs))
    } catch {
      // Die Striche stehen jetzt in der Präsentation und weiter in der Stunde: melden statt still doppelt lassen.
      Self.logger.error("Übernommene Striche konnten nicht aus der Notiz-Datei entfernt werden")
      outcome = .committedNotesKept
    }
    guard !isClosed else { return outcome }
    // Bis die neue Fassung (mit der Freihand) da ist, bleiben die übernommenen Striche zu sehen – auf den
    // Zeichenflächen über `drawing(forPage:)`, am Zweitbildschirm unverändert. Gewechselt wird in einem Schritt.
    let after = notes.currentNotes()
    var overlay: [Int: PKDrawing] = [:]
    for page in 0..<document.pageCount where after[page] == nil {
      guard let slide = presentation.map.slide(forPage: page), committedIDs.contains(slide.slideID),
        let drawing = before[page]?.drawing
      else { continue }
      overlay[page] = drawing
    }
    committedOverlay = overlay
    notesRevision += 1
    if await refreshPresentation() { return outcome }
    guard !isClosed else { return outcome }
    showCommittedInkInRendition()
    return outcome
  }

  /// Notizseiten → Freihand je Folie. Die Zeichnung einer Seite liegt in den Punkten der Seitengröße beim ersten
  /// Zeichnen (`PenNotePage.width/height`), ersatzweise der Seite der Fassung; eine Seite zeigt die ganze Folie.
  static func slideInks(
    _ pages: [PenNotePage], map: PresentationPageMap, slideSize: SlideSize, document: PDFDocument
  ) -> [SlideInk] {
    var bySlide: [Int: [PenNotePage]] = [:]
    for page in pages {
      guard let slideID = page.slideID else { continue }
      bySlide[slideID, default: []].append(page)
    }
    var result: [SlideInk] = []
    for (slideID, group) in bySlide.sorted(by: { $0.key < $1.key }) {
      guard let shownPage = map.page(forSlideID: slideID), let pdfPage = document.page(at: shownPage) else {
        continue
      }
      let shownSize = DrawingGeometry.pageSize(of: pdfPage)
      var strokes: [InkStroke] = []
      var pencilStrokes: [PKStroke] = []
      for page in group.sorted(by: { $0.index < $1.index }) {
        guard let drawing = try? PKDrawing(data: page.drawing), !drawing.strokes.isEmpty else { continue }
        let size = page.width > 0 && page.height > 0 ? PageSize(width: page.width, height: page.height) : shownSize
        strokes += InkStrokeConversion.strokes(from: drawing, pageSize: size, slideSize: slideSize)
        pencilStrokes += drawing.strokes
      }
      guard !strokes.isEmpty else { continue }
      result.append(
        SlideInk(
          slideID: slideID, strokes: strokes,
          fallbackPNG: InkStrokeConversion.fallbackPNG(PKDrawing(strokes: pencilStrokes))))
    }
    return result
  }

  /// Nach dem Übernehmen: die neue Fassung holen (sie enthält jetzt die Freihand) und die Notizen dazu neu laden.
  /// Zeichenflächen und Zweitbildschirm wechseln in einem Schritt. `false`, wenn das nicht gelang – dann bleibt die
  /// bisherige Fassung stehen, kein Rückfall auf PowerPoint mitten im Unterricht.
  private func refreshPresentation() async -> Bool {
    guard let presentationSource, !isClosed,
      let shown = await loadPresentation(from: presentationSource, reportsUnavailable: false), !isClosed
    else { return false }
    // Nur eine wirklich neue Fassung enthält die Freihand (Re-Review): `.stale` ist die alte aus dem Zwischenspeicher
    // (nach dem Übernehmen gibt es immer eine), und `.fresh` mit unverändertem eTag liefert die gespeicherte Datei
    // derselben Bytes. Beides gilt als gescheitert – dann werden die Striche in die gezeigte Fassung eingezeichnet.
    // Das Modell kennt keinen eTag; gleiche Bytes der Datei sind hier dasselbe Kriterium: Der Dienst gibt die
    // gespeicherte Datei nur bei gleichem eTag zurück, bei neuem eTag eine neu umgewandelte.
    guard shown.fetchedAt == nil, shown.fileData != renditionFileData else { return false }
    notes.anchorToSlides(shown.slides?.map)
    let stored = await notes.loadAll()
    guard !isClosed else { return false }
    committedOverlay = [:]
    documentWithoutCommittedInk = nil
    committedInkAwaitsRendition = false
    renditionFileData = shown.fileData
    document = shown.document
    documentData = shown.data
    presentation = shown.slides
    renditionFetchedAt = shown.fetchedAt
    pageIndex = min(pageIndex, max(shown.document.pageCount - 1, 0))
    fitByPage = Self.fits(stored, in: shown.document)
    if presentsOnSecondScreen {
      secondScreen.replaceMaterial(
        MaterialPresentation(
          linkID: linkID, documentData: shown.data, kind: .pdf, pageIndex: pageIndex, visibleRect: nil,
          drawings: stored.mapValues(\.drawing)))
    }
    notesRevision += 1
    drawingsRevision += 1
    return true
  }

  /// Die neue Fassung ließ sich nicht laden (Final Review I-2): Die übernommenen Striche werden in die gezeigte Fassung
  /// eingezeichnet (als PDF-Anmerkungen wie im Notiz-PDF), an Tablet und Zweitbildschirm. So bleiben sie sichtbar,
  /// gehören aber nicht mehr zur Zeichenfläche – sonst schriebe der nächste Strich auf der Seite sie zurück in die
  /// Notiz-Datei, und ein zweites Übernehmen verdoppelte sie. Gelingt das Einzeichnen nicht, verschwinden sie aus der
  /// Anzeige; die ruhige Zeile sagt in beiden Fällen, dass sie in der Präsentation stehen.
  private func showCommittedInkInRendition() {
    let overlay = committedOverlay
    committedOverlay = [:]
    committedInkAwaitsRendition = true
    let current = notes.currentNotes()
    let inkNotes = overlay.mapValues { StoredPenNote(drawing: $0, savedSize: nil, updatedAt: .now) }
    if let document, !inkNotes.isEmpty,
      let data = PenNotePDFWriter.makePDF(document: document, notes: inkNotes),
      let withInk = PDFDocument(data: data), withInk.pageCount == document.pageCount
    {
      documentWithoutCommittedInk = documentWithoutCommittedInk ?? document
      self.document = withInk
      documentData = data
      fitByPage = Self.fits(current, in: withInk)
      if presentsOnSecondScreen {
        secondScreen.replaceMaterial(
          MaterialPresentation(
            linkID: linkID, documentData: data, kind: .pdf, pageIndex: pageIndex, visibleRect: nil,
            drawings: current.mapValues(\.drawing)))
      }
    } else {
      for page in overlay.keys {
        secondScreen.updateDrawing(current[page]?.drawing ?? PKDrawing(), pageIndex: page)
      }
      if let document { fitByPage = Self.fits(current, in: document) }
    }
    notesRevision += 1
    drawingsRevision += 1
  }

  // MARK: - Schließen

  /// Gibt den Zweitbildschirm frei, speichert und schreibt bei Bedarf das Notiz-PDF (AK-13, AK-23).
  func close() async {
    stopPresenting()
    // Scheitert die Notiz-Datei, landen ausstehende Seiten im Datenort statt verloren zu gehen.
    await notes.flushBeforeClose()
    await writeNotesPDFIfNeeded()
  }

  /// Bricht das Laden ab und gibt den Bildschirm sofort frei, ohne auf das Speichern zu warten. Die Anzeige ruft das vor
  /// dem Schließen selbst: Öffnet gleich danach die Tafel (UI-52), nähme ein verspätetes Freigeben sie der Klasse wieder
  /// weg.
  func stopPresenting() {
    // Zuerst: ein noch laufendes Laden darf danach nichts mehr öffnen.
    isClosed = true
    loadTask?.cancel()
    releaseSecondScreen()
  }

  private func releaseSecondScreen() {
    // Eine gescheiterte Anzeige hat nichts geöffnet und nimmt deshalb auch nichts weg (z. B. die Tafel).
    guard presentsOnSecondScreen else { return }
    presentsOnSecondScreen = false
    // Zeigt der Bildschirm inzwischen das Material einer anderen Anzeige, gehört er dieser: nichts wegnehmen (Review
    // 2026-12-16, Befund 7).
    guard secondScreen.material?.linkID == linkID else { return }
    secondScreen.closeMaterial()
    secondScreen.setBoardLesson(nil)
  }

  /// Das Notiz-PDF entsteht nur neben dem Dokument und nur, wenn sich etwas geändert hat oder es trotz
  /// vorhandener Striche fehlt (ADR-0011, Entscheidung 5). Ohne Striche wird es entfernt. Fehler werden nur
  /// protokolliert: Maßgeblich ist die Notiz-Datei.
  private func writeNotesPDFIfNeeded() async {
    // Grundlage ist die Fassung ohne eingezeichnete übernommene Striche: Die gehören nicht mehr zur Stunde.
    guard notes.location == .besideDocument, let document = documentWithoutCommittedInk ?? self.document,
      let key = LessonKey(storageText: lessonKeyText)
    else { return }
    let current = notes.currentNotes()
    let hasStrokes = current.values.contains { !$0.drawing.strokes.isEmpty }
    var needed = notes.hasChangesThisSession
    if !needed, hasStrokes, let paths = await files.existingNotesPaths(for: reference) {
      let documentName = reference.relativePath.split(separator: "/").last.map(String.init) ?? reference.relativePath
      let pdfName = PenNoteFileLayout.notesPDFName(documentFileName: documentName, key: key)
      needed = !paths.contains(pdfName)
    }
    guard needed else { return }
    do {
      if let data = PenNotePDFWriter.makePDF(document: document, notes: current) {
        try await files.writePDF(data, reference: reference, key: key)
      } else {
        try await files.removePDF(reference: reference, key: key)
      }
    } catch {
      Self.logger.error("Notiz-PDF konnte nicht geschrieben werden")
    }
  }

  private func pages(with fit: PenNoteFit) -> [Int] {
    fitByPage.filter { $0.value == fit }.keys.sorted()
  }
}
