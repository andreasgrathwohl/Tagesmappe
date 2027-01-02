import Accessibility
import FrontstageCore
import OSLog
import PDFKit
import PencilKit
import SwiftUI

#if os(iOS)
  import UIKit
#endif

/// Anzeige eines Materials. Über den Titel wechselt man zum anderen Material derselben Stunde, ohne die Anzeige zu
/// schließen (UI-36).
///
/// Swift-Hinweis: `.id(…)` gibt der Ansicht eine Identität. Ändert sie sich, baut SwiftUI die Anzeige neu auf: Die alte
/// schließt ihr Modell in `onDisappear` (speichert also wie bei „Fertig“), die neue lädt das gewählte Material.
struct ViewerView: View {
  let linkID: UUID
  @Environment(DataStore.self) private var dataStore
  /// Über den Titel gewähltes Material; `nil` = das geöffnete.
  @State private var switchedLinkID: UUID?

  init(linkID: UUID) { self.linkID = linkID }

  var body: some View {
    let shown = switchedLinkID ?? linkID
    if (try? dataStore.materialLinkItem(id: shown))?.reference.fileKind == .video {
      VideoViewer(linkID: shown) { switchedLinkID = $0 }
        .id(shown)
    } else {
      MaterialViewer(linkID: shown) { switchedLinkID = $0 }
        .id(shown)
    }
  }
}

/// Anzeige eines Materials (PDF oder Bild) mit Stiftnotizen neben dem Dokument (FR-6, ADR-0011).
///
/// iPad: `PDFCanvasView` mit Zeichenfläche. Mac: `PDFDisplayView` ohne Zeichenfläche, nur Ansehen und Blättern.
/// `DataStore`, `StorageService` und `AppEnvironment` kommen aus der Umgebung (`DataScopedRoot`); die Anzeige legt
/// keine eigenen Dienste an. Geschrieben wird nur über `PenNoteStore`/`PenNoteFileService`, nie am Original.
private struct MaterialViewer: View {
  let linkID: UUID
  let switchTo: (UUID) -> Void

  @Environment(DataStore.self) private var dataStore
  @Environment(StorageService.self) private var storage
  @Environment(AppEnvironment.self) private var environment
  @Environment(\.dismiss) private var dismiss
  // Swift-Hinweis: `scenePhase` liefert den Lebenszyklus der Szene (aktiv, inaktiv, Hintergrund).
  @Environment(\.scenePhase) private var scenePhase
  /// In der Regieansicht (UI-52) steht das Blatt im Bild der Klasse, ohne eigene Leiste.
  @Environment(\.controlRoomMetrics) private var controlRoomMetrics
  @Environment(ControlRoomStage.self) private var controlRoom: ControlRoomStage?

  @State private var model: ViewerModel?
  @State private var title = ""
  @State private var linkMissing = false
  @State private var isClosing = false
  /// Material derselben Stunde, das die Anzeige öffnen kann (Titelmenü, UI-36); leer ohne Auswahl.
  @State private var siblings: [ViewerSibling] = []
  /// Frage „Striche immer direkt speichern?“ (einmal je Gerät, ADR-0026).
  @State private var asksAutoSave = false
  /// Speichern, solange die App im Hintergrund liegt.
  @State private var backgroundSave: Task<Void, Never>?
  @State private var didClose = false
  @State private var hideOutdatedNotice = false
  @State private var showMissingNotes = false
  /// Lösung neben dem Blatt (FR-6.3, UI-17); `nil` = keine Lösung an der Zuordnung.
  @State private var solution: SolutionPaneModel?
  /// Verweis des Blatts (für „Lösung hinzufügen“).
  @State private var sheetReference: MaterialReference?
  @State private var solutionTarget: SolutionTarget?
  @State private var solutionRemoveFailed = false
  /// Präsentation (FR-6.4): Rückfall auf PowerPoint läuft schon bzw. ist gescheitert.
  @State private var isOpeningInPowerPoint = false
  @State private var powerPointFailed = false
  /// Ort für das „Öffnen in …“-Menü beim Rückfall (am iPad).
  @State private var anchor = HandOffAnchor()
  /// Fenster für die Nachfrage nach der Berechtigung `Files.ReadWrite` beim ersten Übernehmen (FR-6.6).
  @State private var authAnchor: AuthPresentationAnchor?
  /// Spalte mit den Sprechernotizen ist eingeblendet (FR-6.7, UI-20).
  @State private var showsSpeakerNotes = false
  /// Übernehmen wartet auf die Bestätigung (UI-20).
  @State private var pendingCommit: InkCommitScope?
  /// Ergebnis des Übernehmens, das als Meldung erscheint; `.committed` als ruhiges „Übernommen“.
  @State private var commitResult: InkCommitResult?
  /// Blatt und Lösung stehen nebeneinander (sonst übereinander); bestimmt das Symbol des Leistenknopfs.
  @State private var isSideBySide = true
  /// Das System nimmt das Tablet-Bild auf bzw. spiegelt es; `nil` = noch unbekannt. Nur am iPad; am Mac kommt die
  /// Spiegelung aus `SecondScreenState.isMirroring` (siehe `isMirrored`).
  #if os(iOS)
    @State private var isCaptured: Bool?
    /// Smartboard-Leiste unter dem Blatt; bei jedem Öffnen zu, damit die ganze Fläche dem Stift gehört (UI-51.1).
    @State private var showsSmartboardBar = false
  #endif
  init(linkID: UUID, switchTo: @escaping (UUID) -> Void) {
    self.linkID = linkID
    self.switchTo = switchTo
  }

  private var visibility: SolutionVisibility { .shared }
  private var secondScreen: SecondScreenState { .shared }

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "ViewerView")

  var body: some View {
    Group {
      #if os(iOS)
        if let controlRoomMetrics {
          controlRoomContent(controlRoomMetrics)
        } else {
          standalone
        }
      #else
        standalone
      #endif
    }
    .onChange(of: controlRoom?.leaveRequest) { _, _ in leaveControlRoom() }
    .task { await start() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background {
        saveInBackground()
      } else if phase == .active {
        backgroundSave?.cancel()
        backgroundSave = nil
      }
    }
    // Schließen ohne den „Fertig“-Knopf (z. B. Esc am Mac): trotzdem speichern und freigeben.
    .onDisappear {
      if let model, !didClose { close(model) }
    }
    .sheet(isPresented: $showMissingNotes) {
      if let model { MissingNotesSheet(model: model) }
    }
    .environment(visibility)
    // Gekoppeltes Blättern: Seitenwechsel im Blatt (Pfeile oder Wischen) zieht die Lösung nach.
    .onChange(of: model?.pageIndex) { _, page in
      if let page { solution?.sheetPageChanged(to: page) }
    }
    .onDisappear { visibility.viewerClosed() }
    .solutionPicking(target: $solutionTarget) { reloadSolution() }
    .alert("solution.saveFailed", isPresented: $solutionRemoveFailed) {
      Button("dayView.ok", role: .cancel) {}
    }
    #if os(iOS)
      .background { ScreenCaptureReader(isCaptured: $isCaptured) }
    #endif
    .background(
      HandOffAnchorReader { resolved, auth in
        anchor = resolved
        authAnchor = auth
      }
    )
    // Übernehmen ist dauerhaft und für jede Klasse sichtbar: einmal bestätigen (UI-20). Die Meldung sagt jedes Mal, die
    // Präsentation in PowerPoint zuerst zu schließen – eine offene Sitzung am Mac ist nicht erkennbar (FR-6.6, RISK-14).
    .alert(
      Text(Self.confirmTitleKey(pendingCommit)),
      isPresented: Self.isPresent($pendingCommit), presenting: pendingCommit
    ) { scope in
      Button("viewer.inkCommit.confirm") { commit(scope) }
      Button("viewer.inkCommit.cancel", role: .cancel) {}
    } message: { _ in
      Text("viewer.inkCommit.confirm.message")
    }
    .alert(
      Text(Self.resultTitleKey(commitResult)),
      isPresented: Binding(
        get: { commitResult != nil && commitResult != .committed },
        set: { if !$0 { commitResult = nil } }),
      presenting: commitResult
    ) { _ in
      Button("dayView.ok", role: .cancel) {}
    } message: { result in
      Text(Self.commitMessageKey(result))
    }
    // Einmal je Gerät, beim ersten „Fertig“ nach neuen Strichen (ADR-0026): Danach speichert die App ohne Nachfrage.
    // Eigener Knoten, weil sich mehrere Meldungen am selben Knoten stören.
    .background {
      Color.clear.alert("viewer.autoSave.question.title", isPresented: $asksAutoSave) {
        Button("viewer.autoSave.question.on") { decide(.on) }
        Button("viewer.autoSave.question.off", role: .cancel) { decide(.off) }
      } message: {
        Text("viewer.autoSave.question.message")
      }
    }
    .overlay(alignment: .top) { commitStatus }
    // Ohne Folien-Fassung öffnet die Präsentation wie bisher (FR-6.4), ohne dass jemand tippen muss.
    .onChange(of: model?.phase) { _, phase in
      if case .renditionUnavailable? = phase { openInPowerPoint(dismissing: false) }
    }
  }

  /// Vollbild oder Blatt mit eigener Leiste.
  private var standalone: some View {
    NavigationStack {
      content
        .navigationTitle(title)
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
          .modifier(SiblingTitleMenu(siblings: siblings, current: linkID, isDisabled: isBusy, switchTo: switchTo))
        #endif
        .toolbar { toolbar }
        #if os(macOS)
          .background { spaceKey }
        #endif
    }
  }

  #if os(iOS)
    /// Blatt im Bild der Regieansicht, darunter Blättern, Lösung, Notizen und die Stifte.
    private func controlRoomContent(_ metrics: ControlRoomMetrics) -> some View {
      ControlRoomSlots(metrics: metrics) {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
      } tools: {
        let ready = model.flatMap { $0.phase == .ready ? $0 : nil }
        WritingTools(metrics: metrics, showsPens: ready?.canDraw == true) {
          if let model = ready {
            if let count = model.document?.pageCount {
              PageButtons(
                index: model.pageIndex, count: count, previousTitle: "viewer.previousPage", nextTitle: "viewer.nextPage"
              ) { go(to: $0, model) }
            }
            Group {
              solutionButton
                .buttonStyle(
                  ToolRowButtonStyle(isSelected: solution != nil && visibility.isShownByUser, isCompact: true))
              if model.isPresentation {
                notesMenu(model).buttonStyle(ToolRowButtonStyle(isSelected: showsSpeakerNotes, isCompact: true))
              }
            }
            // Swift-Hinweis: `menuStyle(.button)` lässt ein Menü den gesetzten `buttonStyle` übernehmen.
            .menuStyle(.button)
            .labelStyle(.iconOnly)
          }
        }
      }
    }
  #endif

  /// Die Regieansicht wechselt zu etwas anderem. Läuft gerade ein Übernehmen, erst dessen Ergebnis abwarten; ging es
  /// schief, bleibt das Blatt mit der Meldung stehen.
  private func leaveControlRoom() {
    guard let model, model.isCommittingInk else {
      closeAndDismiss()
      return
    }
    Task {
      while model.isCommittingInk { try? await Task.sleep(for: .milliseconds(100)) }
      try? await Task.sleep(for: .milliseconds(50))
      if commitResult == nil || commitResult == .committed { closeAndDismiss() }
    }
  }

  // MARK: Inhalt

  @ViewBuilder private var content: some View {
    if linkMissing {
      unavailable
    } else if let model {
      switch model.phase {
      case .loading:
        if model.isPresentation { presentationLoading } else { ProgressView() }
      case .unavailable:
        unavailable
      case .renditionUnavailable(let reason):
        renditionUnavailable(reason)
      case .ready:
        ready(model)
      }
    } else {
      ProgressView()
    }
  }

  private var unavailable: some View {
    ContentUnavailableView("viewer.unavailable", systemImage: "doc.questionmark")
  }

  /// Lädt die Folien-Fassung: Fortschritt mit „In PowerPoint öffnen“ als Ausweg (UI-20).
  private var presentationLoading: some View {
    VStack(spacing: 16) {
      ProgressView("viewer.presentation.loading")
      Button("viewer.presentation.openInPowerPoint", systemImage: "arrow.up.forward.app") {
        openInPowerPoint(dismissing: true)
      }
      .disabled(isOpeningInPowerPoint)
    }
  }

  /// Keine Folien-Fassung: ein Satz, warum, und der Weg zu PowerPoint (der Rückfall läuft schon von selbst).
  private func renditionUnavailable(_ reason: RenditionUnavailableReason) -> some View {
    ContentUnavailableView {
      Label("viewer.presentation.unavailable", systemImage: "rectangle.on.rectangle.slash")
    } description: {
      Text(powerPointFailed ? "dayView.openFailed" : Self.reasonKey(reason))
    } actions: {
      Button("viewer.presentation.openInPowerPoint") { openInPowerPoint(dismissing: false) }
        .disabled(isOpeningInPowerPoint)
    }
  }

  private static func reasonKey(_ reason: RenditionUnavailableReason) -> LocalizedStringKey {
    switch reason {
    case .notSupported: "viewer.presentation.reason.notSupported"
    case .notSignedIn: "viewer.presentation.reason.notSignedIn"
    case .notInOneDrive: "viewer.presentation.reason.notInOneDrive"
    case .offline: "viewer.presentation.reason.offline"
    case .failed: "viewer.presentation.reason.failed"
    }
  }

  private func ready(_ model: ViewerModel) -> some View {
    VStack(spacing: 0) {
      banners(for: model)
      sheetAndSolution(model)
      #if os(iOS)
        if showsSmartboardBar {
          SmartboardBar().transition(.move(edge: .bottom).combined(with: .opacity))
        }
      #endif
    }
  }

  /// Gespiegelt heißt: das System nimmt das Tablet-Bild auf, ohne dass eine eigene Szene am Bildschirm hängt.
  /// Am Mac meldet `MacExternalDisplayController` die Spiegelung (`CGDisplayIsInMirrorSet`) über
  /// `SecondScreenState.isMirroring`; dann greift der Schutz aus FR-6.3 wie am iPad.
  private var isMirrored: Bool? {
    #if os(iOS)
      return isCaptured.map { $0 && !secondScreen.isConnected }
    #else
      return secondScreen.isMirroring && !secondScreen.isConnected
    #endif
  }

  /// Blatt allein oder Blatt und Lösung (UI-17): breit nebeneinander je halbe Breite, schmal übereinander.
  ///
  /// Immer dieselbe Struktur (GeometryReader → Layout → Blatt): Nur die Spalte kommt und geht. So behält die
  /// Zeichenfläche des Blatts beim Ein- und Ausblenden ihre Identität, samt Zoom – auch am Zweitbildschirm.
  private func sheetAndSolution(_ model: ViewerModel) -> some View {
    GeometryReader { proxy in
      let sideBySide = proxy.size.width >= Self.sideBySideMinWidth
      let layout = sideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
      // Lösung und Sprechernotizen zugleich (HIG-Review I-2): Sie teilen sich die zweite Hälfte, quer zur Hauptrichtung
      // gestapelt – nie drei schmale Spalten. So bleibt die Folie so groß wie mit einer Spalte daneben.
      let sideLayout = sideBySide ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
      let showsSolution = solution != nil && visibility.isShownByUser
      layout {
        document(model)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        if showsSolution || showsSpeakerNotes {
          Divider()
          sideLayout {
            if let solution, visibility.isShownByUser {
              SolutionPane(
                model: solution, sheetPage: model.pageIndex, isMirrored: isMirrored,
                pickOther: { beginSolutionPick() }
              )
              .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if showsSolution && showsSpeakerNotes { Divider() }
            // Sprechernotizen wie die Lösungsspalte neben der Folie (UI-20). Die Spalte bleibt beim Blättern stehen;
            // eine Folie ohne Notiz zeigt dort einen ruhigen Leerzustand (HIG-Review I-1).
            if showsSpeakerNotes {
              SpeakerNotesPane(note: model.currentSpeakerNote, isMirrored: isMirrored) { showsSpeakerNotes = false }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      // Swift-Hinweis: `initial: true` ruft die Closure auch beim ersten Aufbau auf, nicht nur bei Änderungen.
      .onChange(of: sideBySide, initial: true) { _, new in isSideBySide = new }
    }
  }

  /// Ab dieser Breite stehen Blatt und Lösung nebeneinander (iPad quer); darunter übereinander.
  private static let sideBySideMinWidth: CGFloat = 700

  @ViewBuilder private func document(_ model: ViewerModel) -> some View {
    #if os(iOS)
      PDFCanvasView(model: model)
    #else
      // Beobachten: nach dem Übernehmen (FR-6.6) die Zeichnung der Seite neu lesen.
      let _ = model.drawingsRevision
      if let data = model.documentData {
        PDFDisplayView(
          documentData: data, pageIndex: model.pageIndex, drawing: model.drawing(forPage: model.pageIndex),
          visibleRect: nil)
      }
    #endif
  }

  // MARK: Hinweise

  @ViewBuilder private func banners(for model: ViewerModel) -> some View {
    let outdated = model.outdatedPages
    let missing = model.missingPages
    // Ruhige Zeile ohne Warnfarbe (UI-20, UI-13): gezeigt wird die zuletzt geholte Fassung.
    if let fetchedAt = model.renditionFetchedAt {
      Text("viewer.presentation.stale \(Self.standText(fetchedAt))")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }
    // Übernommen, aber die neue Fassung kam nicht (Final Review I-2): ebenso ruhig, die Striche sind eingezeichnet.
    if model.committedInkAwaitsRendition {
      Text("viewer.inkCommit.renditionPending")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.top, 6)
    }
    VStack(spacing: 0) {
      presentationNotices(for: model)
      if !outdated.isEmpty, !hideOutdatedNotice {
        Banner {
          VStack(alignment: .leading, spacing: 4) {
            Text("viewer.outdatedNotes.title").font(.headline)
            Text("viewer.outdatedNotes.body")
            Text("viewer.pages \(Self.pageList(outdated))").foregroundStyle(.secondary)
          }
          Button("viewer.outdatedNotes.hide") { hideOutdatedNotice = true }
        }
      }
      if !missing.isEmpty {
        Banner {
          VStack(alignment: .leading, spacing: 4) {
            Text("viewer.missingPages")
            Text("viewer.pages \(Self.pageList(missing))").foregroundStyle(.secondary)
          }
          Button("viewer.missingPages.show") { showMissingNotes = true }
        }
      }
      if let key = locationNoticeKey(for: model.notesLocation) {
        Banner { Text(key) }
      }
    }
    .padding(.horizontal)
  }

  /// Hinweise einer Präsentation (FR-6.5): Notizen ohne Platz in der Fassung, je Grund gezählt; Folien und Seiten,
  /// die nicht zusammenpassen.
  @ViewBuilder private func presentationNotices(for model: ViewerModel) -> some View {
    let counts = model.unplacedNoteCounts
    if let removed = counts[.slideRemoved] {
      Banner { Text("viewer.presentation.unplaced.slideRemoved \(removed)") }
    }
    if let hidden = counts[.slideHidden] {
      Banner { Text("viewer.presentation.unplaced.slideHidden \(hidden)") }
    }
    if let taken = counts[.pageTaken] {
      Banner { Text("viewer.presentation.unplaced.pageTaken \(taken)") }
    }
    if let waiting = counts[.structureUnavailable] {
      Banner { Text("viewer.presentation.unplaced.structureUnavailable \(waiting)") }
    }
    if let mismatched = counts[.slidesMismatch] {
      Banner { Text("viewer.presentation.unplaced.slidesMismatch \(mismatched)") }
    }
    if model.slidesMismatchPages {
      Banner { Text("viewer.presentation.slidesMismatch") }
    }
  }

  /// „14:05“ für heute, sonst mit Datum; Systemformate (UI-15).
  private static func standText(_ date: Date) -> String {
    Calendar.current.isDateInToday(date)
      ? date.formatted(date: .omitted, time: .shortened)
      : date.formatted(date: .abbreviated, time: .shortened)
  }

  /// Hinweis zum Ort der Notizen (ADR-0011); `nil`, wenn alles neben dem Dokument liegt.
  private func locationNoticeKey(for location: PenNoteLocation) -> LocalizedStringKey? {
    switch location {
    case .besideDocument: nil
    case .appDataFallback: "viewer.notesInAppData"
    case .blocked(.notDownloaded): "viewer.notesNotDownloaded"
    case .blocked(.unreadable): "viewer.notesUnreadable"
    case .blocked(.newerFormat): "viewer.notesNewerFormat"
    case .blocked(.keyMissing): "viewer.notesKeyMissing"
    }
  }

  /// Seitenzahlen für Menschen (ab 1), z. B. „2, 5“.
  private static func pageList(_ indices: [Int]) -> String {
    indices.map { String($0 + 1) }.joined(separator: ", ")
  }

  // MARK: Leiste

  #if os(macOS)
    /// Leertaste blättert vor (UI-26). Ein Knopf trägt nur ein Kürzel, und der Knopf der Leiste hat den Rechtspfeil;
    /// deshalb ein unsichtbarer zweiter Knopf. Swift-Hinweis: `.hidden()` würde das Kürzel mit abschalten, darum
    /// `opacity(0)` und Größe null – für VoiceOver ausgeblendet, weil „Nächste Seite“ in der Leiste schon steht.
    @ViewBuilder private var spaceKey: some View {
      if let model, model.phase == .ready, let count = model.document?.pageCount {
        Button("viewer.nextPage") { go(to: model.pageIndex + 1, model) }
          .keyboardShortcut(.space, modifiers: [])
          .disabled(model.pageIndex >= count - 1)
          .opacity(0)
          .frame(width: 0, height: 0)
          .accessibilityHidden(true)
      }
    }
  #endif

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .confirmationAction) {
      // Während des Übernehmens gesperrt (HIG-Review M-5): erst das Ergebnis, dann schließen.
      Button("viewer.done") { closeAndDismiss() }
        .disabled(isClosing || model?.isCommittingInk == true)
        #if os(macOS)
          // Esc läuft damit über denselben Weg wie „Fertig“ (UI-26). Swift-Hinweis: `.cancelAction` ist die Taste
          // Esc; ist der Knopf gesperrt (Striche werden übernommen), bleibt auch Esc ohne Wirkung.
          .keyboardShortcut(.cancelAction)
        #endif
    }
    if let model, model.phase == .ready, let count = model.document?.pageCount {
      ToolbarItemGroup(placement: .sheetAction) {
        Button("viewer.previousPage", systemImage: "chevron.left") { go(to: model.pageIndex - 1, model) }
          .disabled(model.pageIndex <= 0)
          #if os(macOS)
            // Blättern mit den Pfeiltasten ohne Modifikator (UI-26).
            .keyboardShortcut(.leftArrow, modifiers: [])
            .help("viewer.previousPage")
          #endif
        Text("viewer.pageOfPages \(model.pageIndex + 1) \(count)")
          .monospacedDigit()
        Button("viewer.nextPage", systemImage: "chevron.right") { go(to: model.pageIndex + 1, model) }
          .disabled(model.pageIndex >= count - 1)
          #if os(macOS)
            .keyboardShortcut(.rightArrow, modifiers: [])
            .help("viewer.nextPage")
          #endif
      }
    }
    if let model, model.phase == .ready {
      ToolbarItem(placement: .sheetAction) { solutionButton }
    }
    if let model, model.phase == .ready, model.isPresentation {
      ToolbarItem(placement: .sheetAction) { notesMenu(model) }
      // Immer da, damit die Leiste beim Blättern nicht springt (HIG-Review I-1); ohne Notiz gesperrt, außer die Spalte
      // ist offen – dann schließt der Knopf sie.
      ToolbarItem(placement: .sheetAction) {
        Toggle(isOn: $showsSpeakerNotes) {
          Label("viewer.speakerNotes", systemImage: "note.text")
        }
        .toggleStyle(.button)
        .help("viewer.speakerNotes")
        .disabled(model.currentSpeakerNote == nil && !showsSpeakerNotes)
      }
    }
    #if os(iOS)
      if model?.phase == .ready {
        ToolbarItem(placement: .sheetAction) { SmartboardBarToggle(isShown: $showsSmartboardBar) }
      }
    #endif
    ToolbarItem(placement: .sheetAction) { HelpButton(topic: .penNotes) }
  }

  /// „Lösung“ blendet die Spalte ein und aus (Hauptaktion); das Menü daneben ersetzt oder entfernt sie (Q-48).
  /// Ohne Lösung „Lösung hinzufügen“ (nur PDF und Bild).
  @ViewBuilder private var solutionButton: some View {
    if solution != nil {
      // Swift-Hinweis: `Menu(content:label:primaryAction:)` – Tippen löst die Hauptaktion aus, Gedrückthalten
      // (iPad) bzw. der Pfeil (Mac) öffnet das Menü.
      Menu {
        Button("solution.replace", systemImage: "arrow.triangle.2.circlepath") { beginSolutionPick() }
        Button("solution.remove", systemImage: "trash", role: .destructive) { removeSolution() }
      } label: {
        // Übereinander steht die Lösung unter dem Blatt, daher ein anderes Symbol als die Seitenleiste.
        Label("viewer.solution", systemImage: isSideBySide ? "sidebar.right" : "rectangle.split.1x2")
      } primaryAction: {
        visibility.isShownByUser.toggle()
      }
      .accessibilityAddTraits(visibility.isShownByUser ? .isSelected : [])
      .help("viewer.solution")
    } else if let sheetReference, sheetReference.fileKind.opensInViewer {
      Button("viewer.addSolution", systemImage: "doc.badge.plus") { beginSolutionPick() }
        .help("viewer.addSolution")
    }
  }

  /// Menü „Notizen“ einer Präsentation (UI-20): Striche dieser Folie oder aller Folien in die Präsentation übernehmen
  /// (FR-6.6), Sprechernotizen zeigen (FR-6.7). Geht etwas nicht, ist der Eintrag gesperrt, und die Überschrift seines
  /// Abschnitts sagt kurz, warum (HIG-Review I-3: eine Überschrift liest sich nicht als weiterer Eintrag).
  private func notesMenu(_ model: ViewerModel) -> some View {
    let slideBlocker = model.inkCommitBlocker(.currentSlide)
    let allBlocker = model.inkCommitBlocker(.allSlides)
    let hasSpeakerNote = model.currentSpeakerNote != nil
    return Menu {
      Section {
        Button("viewer.inkCommit.slide", systemImage: "square.and.arrow.down") { requestCommit(.currentSlide) }
          .disabled(slideBlocker != nil || model.isCommittingInk)
        Button("viewer.inkCommit.all", systemImage: "square.stack.3d.down.right") { requestCommit(.allSlides) }
          .disabled(allBlocker != nil || model.isCommittingInk)
      } header: {
        if model.isCommittingInk {
          Text("viewer.inkCommit.running")
        } else if let reason = allBlocker ?? slideBlocker {
          Text(Self.blockerReasonKey(reason, onlySlide: allBlocker == nil))
        }
      }
      // Direktes Speichern (ADR-0026) dort, wo man es sucht: bei „Übernehmen“.
      if let saver = environment.inkAutoSaver {
        Section {
          Toggle(isOn: autoSaveBinding(saver)) {
            Label("viewer.autoSave.toggle", systemImage: "arrow.down.doc")
          }
        }
      }
      Section {
        Toggle(isOn: $showsSpeakerNotes) {
          Label("viewer.speakerNotes.show", systemImage: "note.text")
        }
        .disabled(!hasSpeakerNote && !showsSpeakerNotes)
      } header: {
        if !hasSpeakerNote { Text("viewer.speakerNotes.none") }
      }
    } label: {
      Label("viewer.notesMenu", systemImage: "pencil.and.scribble")
    }
    // Das Symbol allein sagt nicht, was das Menü enthält (HIG-Review M-6).
    .accessibilityHint(Text("viewer.notesMenu.hint"))
    .help(Text("viewer.notesMenu.hint"))
  }

  /// Ruhige Zeile oben während des Übernehmens und kurz danach („Übernommen“, UI-20, UI-13); ohne Warnfarbe.
  @ViewBuilder private var commitStatus: some View {
    if model?.isCommittingInk == true {
      Label {
        Text("viewer.inkCommit.running")
      } icon: {
        ProgressView()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(.thinMaterial, in: Capsule())
      .padding(.top, 8)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
    } else if commitResult == .committed {
      Label("viewer.inkCommit.done", systemImage: "checkmark")
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.thinMaterial, in: Capsule())
        .padding(.top, 8)
        // Antippen schließt die Meldung sofort (HIG-Review I-4); für VoiceOver dieselbe Aktion.
        .contentShape(Capsule())
        .onTapGesture { commitResult = nil }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("viewer.inkCommit.done.dismissHint"))
        .accessibilityAction { commitResult = nil }
        .task {
          // Nach fünf Sekunden verschwindet die Meldung von selbst; `.task` bricht beim Verschwinden ab.
          try? await Task.sleep(for: .seconds(5))
          if commitResult == .committed { commitResult = nil }
        }
    }
  }

  /// Von Hand übernehmen. Mit direktem Speichern ist die Rückfrage schon beantwortet.
  private func requestCommit(_ scope: InkCommitScope) {
    if environment.inkAutoSaver?.preference == .on { commit(scope) } else { pendingCommit = scope }
  }

  private func autoSaveBinding(_ saver: InkAutoSaver) -> Binding<Bool> {
    let target = authAnchor
    return Binding(
      get: { saver.preference == .on },
      set: { isOn in
        saver.setPreference(isOn ? .on : .off)
        // Die Berechtigung gleich holen, solange ein Fenster für die Anmeldung da ist.
        if isOn { Task { _ = await saver.ensureAccess(anchor: target) } }
      })
  }

  /// Antwort auf die Frage, dann schließen wie „Fertig“.
  private func decide(_ preference: InkAutoSaver.Preference) {
    guard let saver = environment.inkAutoSaver else { return }
    saver.setPreference(preference)
    let target = authAnchor
    isClosing = true
    Task {
      // Fehlt die Zustimmung danach, meldet „Heute“ das mit einem Knopf „Erlauben“.
      if preference == .on { _ = await saver.ensureAccess(anchor: target) }
      closeAndFinish()
    }
  }

  /// Übernehmen nach der Bestätigung; das Ergebnis erscheint als Meldung. Beginn und Erfolg werden für VoiceOver
  /// angesagt (HIG-Review I-4); Fehler erscheinen als Meldung, die VoiceOver ohnehin vorliest.
  private func commit(_ scope: InkCommitScope) {
    guard let model else { return }
    let target = authAnchor
    Task {
      Self.announce(String(localized: "viewer.inkCommit.running"))
      let result = await model.commitInk(scope, anchor: target)
      if result == .committed { Self.announce(String(localized: "viewer.inkCommit.done")) }
      commitResult = result
    }
  }

  /// Ansage für VoiceOver.
  ///
  /// Swift-Hinweis: `AccessibilityNotification.Announcement` (Framework Accessibility, iOS 17 / macOS 14) ersetzt
  /// `UIAccessibility.post(notification:argument:)` und läuft auf beiden Plattformen.
  private static func announce(_ text: String) {
    AccessibilityNotification.Announcement(text).post()
  }

  private static func confirmTitleKey(_ scope: InkCommitScope?) -> LocalizedStringKey {
    scope == .allSlides ? "viewer.inkCommit.confirm.allTitle" : "viewer.inkCommit.confirm.slideTitle"
  }

  private static func resultTitleKey(_ result: InkCommitResult?) -> LocalizedStringKey {
    result == .committedNotesKept ? "viewer.inkCommit.done" : "viewer.inkCommit.failed"
  }

  /// Kurzer Grund der Sperre als Abschnittsüberschrift im Menü „Notizen“ (HIG-Review I-3); die längeren Sätze
  /// (`viewer.inkCommit.blocked.*`) bleiben den Meldungen nach dem Tippen.
  private static func blockerReasonKey(_ reason: InkCommitFailure, onlySlide: Bool) -> LocalizedStringKey {
    switch reason {
    case .noStrokes where onlySlide: "viewer.inkCommit.reason.noStrokesOnSlide"
    case .noStrokes: "viewer.inkCommit.reason.noStrokes"
    case .slidesUnclear: "viewer.inkCommit.reason.slidesUnclear"
    case .notesNotWritable: "viewer.inkCommit.reason.notesNotWritable"
    default: "viewer.inkCommit.reason.unavailable"
    }
  }

  /// Meldung nach dem Übernehmen, wenn es nicht glatt ging (UI-15: Ursache, Folge, nächster Schritt).
  private static func commitMessageKey(_ result: InkCommitResult) -> LocalizedStringKey {
    switch result {
    case .committed: "viewer.inkCommit.done"
    case .committedNotesKept: "viewer.inkCommit.notesKept"
    case .failed(.offline): "viewer.inkCommit.failed.offline"
    case .failed(.notAuthorized): "viewer.inkCommit.failed.notAuthorized"
    case .failed(.conflict): "viewer.inkCommit.failed.conflict"
    case .failed(.locked): "viewer.inkCommit.failed.locked"
    case .failed(.slideMissing): "viewer.inkCommit.failed.slideMissing"
    case .failed(.unreadablePresentation): "viewer.inkCommit.failed.unreadable"
    case .failed(.slidesUnclear): "viewer.inkCommit.blocked.slidesUnclear"
    case .failed(.notesNotWritable): "viewer.inkCommit.blocked.notesNotWritable"
    case .failed(.noStrokes): "viewer.inkCommit.blocked.noStrokes"
    case .failed(.failed): "viewer.inkCommit.failed.other"
    }
  }

  private static func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding(
      get: { value.wrappedValue != nil },
      set: { if !$0 { value.wrappedValue = nil } })
  }

  /// Wie im Kontextmenü der Kachel: Lösung von der Zuordnung lösen (`setSolution(nil, …)`).
  private func removeSolution() {
    do {
      try environment.store.setSolution(nil, forLinkID: linkID)
      loadSolution(nil)
    } catch {
      solutionRemoveFailed = true
    }
  }

  private func beginSolutionPick() {
    guard let sheetReference else { return }
    solutionTarget = SolutionTarget(linkID: linkID, sheet: sheetReference)
  }

  /// Nach „Lösung hinzufügen“: Lösung neu lesen und die Spalte zeigen.
  private func reloadSolution() {
    guard let link = try? dataStore.link(id: linkID) else { return }
    loadSolution(link.solution)
    visibility.isShownByUser = true
  }

  private func loadSolution(_ reference: MaterialReference?) {
    guard let reference else {
      solution = nil
      return
    }
    let pane = SolutionPaneModel(reference: reference, fileReader: ScopedFileReader(storage: storage))
    solution = pane
    pane.sheetPageChanged(to: model?.pageIndex ?? 0)
    // Seitenwechsel während des Ladens merkt sich das Modell selbst (`lastSheetPage`).
    Task { await pane.load() }
  }

  private func go(to index: Int, _ model: ViewerModel) {
    guard let count = model.document?.pageCount, index >= 0, index < count else { return }
    Task { await model.pageChanged(to: index, visibleRect: nil) }
  }

  // MARK: Ablauf

  /// Holt die Zuordnung und baut das Modell; läuft einmal je Anzeige.
  private func start() async {
    guard model == nil, !linkMissing else { return }
    guard let link = try? dataStore.link(id: linkID) else {
      linkMissing = true
      return
    }
    title = link.content.displayName
    sheetReference = link.reference
    loadSolution(link.solution)
    siblings = ViewerSibling.load(
      for: MaterialLinkItem(link), dataStore: dataStore, environment: environment)
    let files = environment.penNoteFiles ?? StoragePenNoteFiles(storage: storage)
    let notes = PenNoteStore(link: link, files: files, fallback: dataStore)
    let environment = environment
    // Präsentation (FR-6.4): Dokument und Struktur aus der Folien-Fassung (derselbe Stand in OneDrive).
    var presentation: PresentationViewerSource?
    if link.reference.fileKind == .presentation, let renditions = storage.presentationRenditions {
      presentation = PresentationViewerSource(
        renditions: renditions, inkCommits: storage.inkCommits, inkAutoSaver: environment.inkAutoSaver)
    }
    let linkID = linkID
    // Vor dem Warten: Ab jetzt gehören Notizen und Datei dieser Anzeige, kein neues Speichern beginnt.
    environment.inkAutoSaver?.beginEditing(linkID)
    let created = ViewerModel(
      link: link, notes: notes, fileReader: ScopedFileReader(storage: storage), files: files,
      secondScreen: .shared,
      beforeLoad: {
        await environment.viewerClosings.wait(for: linkID)
        await environment.inkAutoSaver?.waitBeforeOpening(linkID)
        await environment.penNotes.retryPending()
      }, presentation: presentation)
    model = created
    await created.load()
  }

  private func finish() {
    if controlRoomMetrics != nil, let controlRoom { controlRoom.didClose(.viewer(linkID)) } else { dismiss() }
  }

  /// „Fertig“: schließt sofort; Notizen und direktes Speichern laufen im Hintergrund weiter. Beim ersten Mal mit neuen
  /// Strichen fragt die App vorher, ob sie immer direkt speichern soll.
  private func closeAndDismiss() {
    guard !isClosing else { return }
    if model?.isPresentation == true, environment.inkAutoSaver?.needsDecision == true {
      asksAutoSave = true
      return
    }
    closeAndFinish()
  }

  private func closeAndFinish() {
    isClosing = true
    if let model, !didClose { close(model) }
    finish()
  }

  /// Schließt das Modell im Hintergrund und speichert danach neue Striche direkt in die Präsentation (ADR-0026).
  /// - Parameter savesInk: `false`, wenn PowerPoint die Datei gleich öffnet – gespeichert wird dann später.
  private func close(_ model: ViewerModel, savesInk: Bool = true) {
    didClose = true
    backgroundSave?.cancel()
    model.stopPresenting()
    let linkID = linkID
    let environment = environment
    let closing = environment.viewerClosings.run(linkID) {
      await model.close()
      environment.inkAutoSaver?.endEditing(linkID)
    }
    BackgroundWork.run("close-viewer") {
      await closing.value
      if savesInk { await environment.inkAutoSaver?.processPending() }
    }
  }

  /// Während des Übernehmens und Schließens kein Wechsel des Materials.
  private var isBusy: Bool { isClosing || model?.isCommittingInk == true }

  /// Präsentation wie bisher öffnen (FR-6.4): Cloud-Dokument oder Übergabe, nie wieder die Anzeige.
  /// - Parameter dismissing: Anzeige danach schließen (Ausweg beim Laden); beim Rückfall bleibt der Satz, warum.
  private func openInPowerPoint(dismissing: Bool) {
    guard let sheetReference, !isOpeningInPowerPoint else { return }
    isOpeningInPowerPoint = true
    powerPointFailed = false
    let target = anchor
    Task {
      if dismissing, let model, !didClose {
        // Zuerst schließen: bricht das Laden ab, damit es den Zweitbildschirm nicht mehr öffnet.
        close(model, savesInk: false)
        await environment.viewerClosings.wait(for: linkID)
      }
      let outcome = await storage.openInPowerPoint(sheetReference, anchor: target)
      isOpeningInPowerPoint = false
      switch outcome {
      case .handedOff, .openedAsCloudDocument, .waitingForDownload:
        if dismissing { finish() }
      case .showInViewer(let file):
        // Kommt bei Präsentationen nicht vor; der Zugriff wird trotzdem freigegeben.
        file.close()
      case .showPresentation, .unavailable, .failed:
        powerPointFailed = true
        if dismissing { finish() }
      }
    }
  }

  /// Beim Wechsel in den Hintergrund ausstehende Notizen sofort schreiben. Bleibt die App länger weg (iPad gesperrt oder
  /// zugeklappt, ohne „Fertig“), auch neue Striche direkt in die Präsentation speichern (ADR-0026); ein kurzer Wechsel
  /// zu einer anderen App löst das nicht aus.
  private func saveInBackground() {
    guard let model, !didClose else { return }
    let saver = environment.inkAutoSaver
    let linkID = linkID
    backgroundSave?.cancel()
    backgroundSave = BackgroundWork.run("flush-pen-notes") {
      await model.flushNow()
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled, let saver, saver.preference == .on, let slides = saver.pending[linkID] else { return }
      // Swift-Hinweis: Ein eigener `Task` erbt den Abbruch nicht. Kommt die Lehrkraft zurück, läuft ein begonnenes
      // Speichern zu Ende, statt halb abzubrechen.
      _ = await Task { await model.commitInk(.slides(slides), anchor: nil) }.value
    }
  }
}

/// Eintrag im Titelmenü.
struct ViewerSibling: Identifiable, Hashable {
  let id: UUID
  let name: String
  let kind: MaterialFileKind

  /// Material derselben Stunde für das Titelmenü; nur, was die App selbst zeigt.
  @MainActor static func load(
    for item: MaterialLinkItem, dataStore: DataStore, environment: AppEnvironment
  ) -> [ViewerSibling] {
    guard let key = item.lessonKey, let items = try? dataStore.materialLinkItems(for: key)
    else { return [] }
    let shown = items.filter { other in
      if other.id == item.id { return true }
      if other.reference.fileKind == .video { return environment.playsVideo(other) }
      return other.reference.fileKind.opensInApp || environment.storage.presentationOpensInApp(other.reference)
    }
    guard shown.count > 1 else { return [] }
    return shown.map { ViewerSibling(id: $0.id, name: $0.reference.displayName, kind: $0.reference.fileKind) }
  }
}

#if os(iOS)
  /// Titel als Menü mit dem Material der Stunde (UI-36). Ohne weiteres Material bleibt der Titel ein Titel.
  ///
  /// Swift-Hinweis: `toolbarTitleMenu` macht aus dem Titel der Leiste ein Menü mit kleinem Pfeil, wie in Dateien oder
  /// Pages. Ein `Picker` darin setzt das Häkchen am gezeigten Eintrag von selbst.
  struct SiblingTitleMenu: ViewModifier {
    let siblings: [ViewerSibling]
    let current: UUID
    let isDisabled: Bool
    let switchTo: (UUID) -> Void

    @ViewBuilder func body(content: Content) -> some View {
      if siblings.isEmpty {
        content
      } else {
        content.toolbarTitleMenu {
          Picker("viewer.switchMaterial", selection: Binding(get: { current }, set: { if $0 != current { switchTo($0) } })) {
            ForEach(siblings) { sibling in
              Label {
                Text(verbatim: sibling.name)
              } icon: {
                Image(systemName: sibling.kind.symbolName)
              }
              .tag(sibling.id)
            }
          }
          .pickerStyle(.inline)
          .disabled(isDisabled)
        }
      }
    }
  }
#endif

/// Hinweiszeile über der Anzeige: Text links, Knopf rechts; Systemmaterial, keine eigene Farbe.
private struct Banner<Content: View>: View {
  @ViewBuilder let content: () -> Content

  init(@ViewBuilder content: @escaping () -> Content) {
    self.content = content
  }

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      content()
      Spacer(minLength: 0)
    }
    .padding(12)
    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    // Der Abstand gehört zum Hinweis: Ohne Hinweis beginnt das Blatt ganz oben, sonst spränge das Bild der Regieansicht.
    .padding(.top, 8)
  }
}

/// Zeigt die Notizen zu Seiten, die es im Dokument nicht mehr gibt, als Bild (nur ansehen).
private struct MissingNotesSheet: View {
  let model: ViewerModel
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          ForEach(model.missingPages, id: \.self) { index in
            if let drawing = model.drawing(forPage: index), !drawing.strokes.isEmpty {
              VStack(alignment: .leading, spacing: 4) {
                Text("viewer.missingPages.page \(index + 1)").font(.headline)
                noteImage(drawing)
                  .resizable()
                  .scaledToFit()
                  .background(.white)
              }
            }
          }
        }
        .padding()
      }
      .navigationTitle(Text("viewer.missingPages"))
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("viewer.done") { dismiss() }
        }
      }
    }
  }

  private func noteImage(_ drawing: PKDrawing) -> Image {
    #if os(iOS)
      Image(uiImage: drawing.image(from: drawing.bounds, scale: 2))
    #else
      Image(nsImage: drawing.image(from: drawing.bounds, scale: 2))
    #endif
  }
}
