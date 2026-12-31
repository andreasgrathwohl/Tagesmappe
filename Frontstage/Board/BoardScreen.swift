import OSLog
import FrontstageCore
import PencilKit
import SwiftUI

#if os(iOS)
  import UIKit
#endif

/// Hinweis nach einer Aktion der Tafel.
private enum BoardNotice: Identifiable {
  case saveFailed, noPrevious, deleteFailed, noCameraFrame

  var id: Self { self }

  var messageKey: LocalizedStringKey {
    switch self {
    case .saveFailed, .deleteFailed: "board.save.failed"
    case .noPrevious: "board.previous.none"
    case .noCameraFrame: "board.camera.noFrame"
    }
  }
}

/// Die Tafel am Tablet und am Mac (FR-12, FR-12.1–FR-12.3): Seitenleiste mit Blättern, Seiten hinzufügen, Hintergrund,
/// „Letztes Tafelbild“ und Löschen; auf der Fläche zeichnet die Lehrkraft (iPad, `PKToolPicker` mit Stift, Radierer
/// und Farben). Am Mac gibt es keine Zeichenfläche: dort nur Blättern, Löschen und das frühere Tafelbild.
///
/// Die Sitzung (`BoardSession`) kommt aus der Umgebung (`classroomEnvironment()`); diese Ansicht öffnet sie beim Erscheinen
/// und schließt sie beim Verlassen. Ohne Kauf blendet der Aufrufer das Kaufangebot davor (`PaidGate(.board)`).
///
/// In der Regieansicht (UI-52) steht die Tafel im Bild der Klasse: ohne eigene Leiste, mit den Stiften darunter. Sie
/// schließt, sobald `ControlRoomStage` darum bittet.
struct BoardScreen: View {
  let lessonKey: LessonKey
  /// Ob die Tafel auf dem Zweitbildschirm erscheint; „Vorbereiten“ übergibt `false`.
  var mirror: Bool = true

  @Environment(BoardSession.self) private var session: BoardSession?
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  // Swift-Hinweis: `scenePhase` liefert den Lebenszyklus der Szene (aktiv, inaktiv, Hintergrund).
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.themeStyle) private var theme
  @Environment(\.controlRoomMetrics) private var controlRoomMetrics
  @Environment(ControlRoomStage.self) private var controlRoom: ControlRoomStage?

  @State private var notice: BoardNotice?
  @State private var confirmDelete = false
  @State private var didClose = false
  @State private var isPickingTemplate = false
  #if os(iOS)
    /// Seitenleiste zeigen; anfangs zu, damit die ganze Breite der Zeichenfläche gehört (UI-51.1). Je Gerät gemerkt.
    @AppStorage("board.showsSidebar") private var showsSidebar = false
    /// Smartboard-Leiste unter der Tafel; bei jedem Öffnen zu, der Knopf oben holt sie.
    @State private var showsSmartboardBar = false
    /// Popover „Tafelwerkzeuge“ in der Regieansicht.
    @State private var showsTools = false
  #endif
  /// Folgt, sobald das Popover „Tafelwerkzeuge“ zu ist: Solange es offen ist, erscheint kein Blatt und keine Meldung.
  @State private var afterTools: (() -> Void)?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "Board")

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
    .onChange(of: controlRoom?.leaveRequest) { _, _ in finish() }
    .task { open() }
    // Wegwischen nur, solange gespeichert ist: sonst ginge die Zeichnung verloren (Review 2026-12-03).
    .interactiveDismissDisabled(session?.saveFailed == true)
    .onChange(of: scenePhase) { _, phase in
      if phase == .background {
        try? session?.flush()
        // Im Hintergrund darf die App die Kamera ohnehin nicht halten.
        stopCamera()
      }
    }
    #if os(iOS)
      // Fällt die Kamera weg (geteilte Ansicht), endet das Livebild; die Tafel bleibt nutzbar.
      .onChange(of: CameraFeed.shared.availability) { _, availability in
        if availability != .available { stopCamera() }
      }
    #endif
    // Schließen ohne den „Fertig“-Knopf (z. B. Esc am Mac): trotzdem speichern.
    .onDisappear {
      stopCamera()
      if !didClose {
        didClose = true
        // Die Ansicht ist schon weg; scheitert das Speichern, bleibt nur das Protokoll (Review 2026-12-03).
        do {
          try session?.close()
        } catch {
          Self.logger.fault("Tafel beim Schließen nicht gespeichert: \(LogSafeError.describe(error), privacy: .public)")
        }
      }
    }
    // Vorlage aus Material oder Ablage (FR-12.6): legt eine neue Seite mit dem gerenderten Bild als Hintergrund an.
    .sheet(isPresented: $isPickingTemplate) {
      if let session { TemplatePicker(lessonKey: lessonKey, session: session) }
    }
    .alert(
      Text(notice?.messageKey ?? ""), isPresented: isPresent($notice), presenting: notice
    ) { _ in
      Button("dayView.ok", role: .cancel) {}
    }
    .confirmationDialog(
      Text("board.delete.confirm"), isPresented: $confirmDelete, titleVisibility: .visible
    ) {
      Button("board.delete", role: .destructive) { deleteBoard() }
      Button("board.cancel", role: .cancel) {}
    }
  }

  /// Vollbild oder Blatt mit eigener Leiste.
  private var standalone: some View {
    NavigationStack {
      Group {
        if let session {
          content(session)
        } else {
          ContentUnavailableView("board.unavailable", systemImage: "pencil.slash")
        }
      }
      .navigationTitle(Text("board.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("board.done") { finish() }
        }
        ToolbarItem(placement: .sheetAction) { HelpButton(topic: .board) }
        #if os(iOS)
          if let session { sidebarToolbar(session) }
          if mirror {
            ToolbarItem(placement: .sheetAction) { SmartboardBarToggle(isShown: $showsSmartboardBar) }
          }
        #endif
      }
    }
  }

  // MARK: Inhalt

  private func content(_ session: BoardSession) -> some View {
    HStack(spacing: 0) {
      if isSidebarVisible {
        sidebar(session)
          .frame(width: 220)
        Divider()
      }
      VStack(spacing: 0) {
        if !isSidebarVisible, session.saveFailed {
          // Ohne Seitenleiste darf ein gescheitertes Speichern nicht unbemerkt bleiben.
          saveFailedHint.padding()
        }
        if case .previous = session.mode { previousBanner(session) }
        stage(session)
        #if os(iOS)
          if mirror, showsSmartboardBar {
            SmartboardBar().transition(.move(edge: .bottom).combined(with: .opacity))
          }
        #endif
      }
    }
  }

  private var isSidebarVisible: Bool {
    #if os(iOS)
      showsSidebar && controlRoomMetrics == nil
    #else
      true
    #endif
  }

  #if os(iOS)
    /// Tafel im Bild der Regieansicht, darunter Blättern, Seite hinzufügen, Tafelwerkzeuge und die Stifte.
    private func controlRoomContent(_ metrics: ControlRoomMetrics) -> some View {
      ControlRoomSlots(metrics: metrics) {
        if let session {
          stage(session)
            .overlay(alignment: .top) {
              VStack(spacing: 0) {
                if case .previous = session.mode { previousBanner(session) }
                if session.saveFailed {
                  saveFailedHint.padding().frame(maxWidth: .infinity).background(.bar)
                }
              }
            }
        } else {
          ContentUnavailableView("board.unavailable", systemImage: "pencil.slash")
        }
      } tools: {
        if let session {
          WritingTools(metrics: metrics, showsPens: canDraw(in: session) && !session.isCameraLive) {
            PageButtons(
              index: session.pageIndex, count: session.pages.count, previousTitle: "board.previousPage",
              nextTitle: "board.nextPage"
            ) { session.goToPage($0) }
            if case .own = session.mode {
              addPageMenu(session)
                .labelStyle(.iconOnly)
                .menuStyle(.button)
                .buttonStyle(ToolRowButtonStyle(isCompact: true))
            }
            toolsButton(session)
          }
        }
      }
    }

    private func toolsButton(_ session: BoardSession) -> some View {
      Button { showsTools = true } label: { Image(systemName: "slider.horizontal.3") }
        .buttonStyle(ToolRowButtonStyle(isCompact: true))
        .accessibilityLabel(Text("board.tools"))
        .popover(isPresented: $showsTools) {
          sidebar(session)
            .frame(width: 300)
            .frame(maxHeight: 640)
            .onDisappear {
              let step = afterTools
              afterTools = nil
              step?()
            }
        }
    }
  #endif

  /// Führt `step` aus; steht das Popover „Tafelwerkzeuge“ offen, schließt es zuerst.
  private func closingTools(_ step: @escaping () -> Void) {
    #if os(iOS)
      if showsTools {
        afterTools = step
        showsTools = false
        return
      }
    #endif
    step()
  }

  private func report(_ new: BoardNotice) { closingTools { notice = new } }

  /// Aussage in Textfarbe, Signalfarbe nur im Symbol (UI-11), Muster wie `SeatingRulesView.hint`.
  private var saveFailedHint: some View {
    Label {
      Text("board.save.failed").foregroundStyle(theme.text)
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.unavailableSymbol)
    }
  }

  #if os(iOS)
    /// Seitenleiste ein- und ausblenden; ausgeblendet stehen Blättern und „Seite hinzufügen“ hier oben.
    ///
    /// Swift-Hinweis: `@ToolbarContentBuilder` ist das Gegenstück zu `@ViewBuilder` für Einträge der Werkzeugleiste.
    @ToolbarContentBuilder private func sidebarToolbar(_ session: BoardSession) -> some ToolbarContent {
      ToolbarItem(placement: .topBarLeading) {
        Button("board.sidebar.toggle", systemImage: "sidebar.left") { showsSidebar.toggle() }
          .accessibilityValue(showsSidebar ? Text("board.sidebar.shown") : Text("board.sidebar.hidden"))
      }
      if !showsSidebar {
        ToolbarItemGroup(placement: .topBarLeading) {
          Button("board.previousPage", systemImage: "chevron.left") { session.goToPage(session.pageIndex - 1) }
            .disabled(session.pageIndex <= 0)
          Text(verbatim: "\(session.pageIndex + 1) / \(session.pages.count)")
            .monospacedDigit()
            .accessibilityLabel(Text("board.page \(session.pageIndex + 1) \(session.pages.count)"))
          Button("board.nextPage", systemImage: "chevron.right") { session.goToPage(session.pageIndex + 1) }
            .disabled(session.pageIndex >= session.pages.count - 1)
          if case .own = session.mode { addPageMenu(session) }
        }
      }
    }
  #endif

  @ViewBuilder private func stage(_ session: BoardSession) -> some View {
    #if os(iOS)
      if canDraw(in: session), session.isCameraLive {
        cameraStage(session)
      } else {
        pageStage(session)
      }
    #else
      pageStage(session)
    #endif
  }

  @ViewBuilder private func pageStage(_ session: BoardSession) -> some View {
    if let page = session.currentPage {
      BoardPageSurface(
        page: page,
        drawing: Binding(get: { session.liveDrawing }, set: { session.drawingChanged($0) }),
        isEditable: canDraw(in: session), cover: session.cover, audience: .tablet
      )
      #if os(iOS)
        // Ziehgriff der Abdeckung, nur am Tablet und nur auf der eigenen Tafel.
        .overlay {
          if canDraw(in: session) {
            BoardCoverHandle(cover: Bindable(session).cover)
          }
        }
      #endif
      .overlay(Rectangle().strokeBorder(.separator))
      // Ohne Seitenleiste reicht die Tafel bis an den Rand.
      .padding(isSidebarVisible ? 16 : 0)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  /// Gezeichnet wird nur am iPad und nur auf der eigenen Tafel (ein früheres Tafelbild ist nur zum Ansehen).
  private func canDraw(in session: BoardSession) -> Bool {
    #if os(iOS)
      if case .own = session.mode { return true }
    #endif
    return false
  }

  private func previousBanner(_ session: BoardSession) -> some View {
    HStack(spacing: 12) {
      Label("board.previous", systemImage: "clock.arrow.circlepath")
        .font(.headline)
      Spacer(minLength: 0)
      Button("board.backToOwn") {
        do { try session.returnToOwnBoard() } catch { report(.saveFailed) }
      }
      .frame(minHeight: 44)
    }
    .padding(.horizontal)
    .padding(.vertical, 8)
    .background(.bar)
  }

  // MARK: Seitenleiste

  private func sidebar(_ session: BoardSession) -> some View {
    let count = session.pages.count
    return ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("board.page \(session.pageIndex + 1) \(count)")
          .font(.headline)

        HStack(spacing: 8) {
          Button("board.previousPage", systemImage: "chevron.left") {
            session.goToPage(session.pageIndex - 1)
          }
          .disabled(session.pageIndex <= 0)
          .help("board.previousPage")
          Button("board.nextPage", systemImage: "chevron.right") {
            session.goToPage(session.pageIndex + 1)
          }
          .disabled(session.pageIndex >= count - 1)
          .help("board.nextPage")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .controlSize(.large)

        pageList(session)

        Divider()

        #if os(iOS)
          if case .own = session.mode {
            addPageMenu(session)
            backgroundMenu(session)
            Button("board.template", systemImage: "doc.on.doc") { closingTools { isPickingTemplate = true } }
              .frame(minHeight: 44)
            cameraControl(session)
          }
        #endif
        #if os(iOS)
          // Am iPad erst das PDF erzeugen (Knopf zeigt „Wird vorbereitet …“), dann der Teilen-Dialog (FR-12.4). Die
          // Seiten samt ungespeicherter Zeichnung werden im Moment des Tippens gelesen.
          PreparedShareButton(titleKey: "board.sharePDF") { [session] in
            let file = BoardDrawingPDF(pages: { [session] in session.exportPages }, fileName: pdfFileName(for: session))
            return try await file.writeTemporaryFileInBackground()
          }
          .frame(minHeight: 44)
        #else
          // Teilen-Dialog: liest die Seiten und erzeugt das PDF erst, wenn ein Ziel gewählt wird (FR-12.4).
          ShareLink(
            item: BoardDrawingPDF(pages: { [session] in session.exportPages }, fileName: pdfFileName(for: session)),
            preview: SharePreview(Text("board.sharePDF"))
          ) {
            Label("board.sharePDF", systemImage: "square.and.arrow.up")
              .frame(minHeight: 44)
          }
        #endif
        // Abdecken: setzt eine ganz deckende Abdeckung, erneutes Tippen hebt sie auf (FR-12.7). Angeboten nur, wo sich
        // die Abdeckung auch schrittweise aufziehen lässt (eigene Tafel am iPad, `BoardCoverHandle`); eine bestehende
        // Abdeckung lässt sich immer entfernen.
        if canDraw(in: session) || session.cover != nil {
          Button(
            session.cover == nil ? LocalizedStringKey("board.cover") : LocalizedStringKey("board.uncover"),
            systemImage: session.cover == nil ? "rectangle.fill.on.rectangle.fill" : "rectangle.dashed"
          ) {
            session.cover = session.cover == nil ? BoardCover() : nil
          }
          .frame(minHeight: 44)
        }
        if case .own = session.mode {
          Button("board.previous", systemImage: "clock.arrow.circlepath") { closingTools { showPrevious(session) } }
            .frame(minHeight: 44)
          Button("board.delete", systemImage: "trash", role: .destructive) { closingTools { confirmDelete = true } }
            .frame(minHeight: 44)
        }

        if session.saveFailed { saveFailedHint }
      }
      .padding()
    }
  }

  /// Eine Taste je Seite; die gezeigte ist hervorgehoben.
  private func pageList(_ session: BoardSession) -> some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
      ForEach(session.pages.indices, id: \.self) { index in
        let isCurrent = index == session.pageIndex
        Button {
          session.goToPage(index)
        } label: {
          Text(verbatim: "\(index + 1)")
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(isCurrent ? Color.accentColor : Color.secondary)
        .accessibilityLabel(Text("board.page \(index + 1) \(session.pages.count)"))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
      }
    }
  }

  #if os(iOS)
    private func addPageMenu(_ session: BoardSession) -> some View {
      Menu {
        ForEach(Self.choosableBackgrounds, id: \.self) { background in
          Button(Self.title(of: background)) { addPage(background, session) }
        }
      } label: {
        Label("board.addPage", systemImage: "plus.rectangle.on.rectangle")
          .frame(minHeight: 44)
      }
    }

    private func backgroundMenu(_ session: BoardSession) -> some View {
      Menu {
        ForEach(Self.choosableBackgrounds, id: \.self) { background in
          Button {
            do { try session.setBackground(background) } catch { report(.saveFailed) }
          } label: {
            if session.currentPage?.background == background {
              Label(Self.title(of: background), systemImage: "checkmark")
            } else {
              Text(Self.title(of: background))
            }
          }
        }
      } label: {
        Label("board.background", systemImage: "square.grid.3x3")
          .frame(minHeight: 44)
      }
    }
  #endif

  // MARK: Kamera (FR-12.5)

  #if os(iOS)
    /// Livebild als Hintergrund der Fläche; darunter „Standbild“ und „Abbrechen“. Gezeichnet wird währenddessen nicht.
    private func cameraStage(_ session: BoardSession) -> some View {
      VStack(spacing: 12) {
        CameraLiveView()
          .aspectRatio(BoardGeometry.aspectRatio, contentMode: .fit)
          .overlay(Rectangle().strokeBorder(.separator))
        HStack(spacing: 16) {
          Button("board.camera.freeze", systemImage: "camera.shutter.button") { freezeCamera(session) }
            .buttonStyle(.borderedProminent)
            .frame(minHeight: 44)
          Button("board.camera.cancel", role: .cancel) { stopCamera() }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
        }
      }
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Knopf „Kamera“; ohne Freigabe oder Kamera steht darunter der Grund, die Tafel bleibt nutzbar.
    private func cameraControl(_ session: BoardSession) -> some View {
      VStack(alignment: .leading, spacing: 8) {
        Button("board.camera", systemImage: "camera") { closingTools { startCamera(session) } }
          .frame(minHeight: 44)
        switch CameraFeed.shared.availability {
        case .denied:
          Label("board.camera.denied", systemImage: "exclamationmark.triangle")
            .font(.footnote)
          Button("board.camera.openSettings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
          }
          .frame(minHeight: 44)
        case .unavailableInMultitasking:
          Label("board.camera.multitasking", systemImage: "rectangle.split.2x1")
            .font(.footnote)
        case .noCamera:
          Label("board.camera.none", systemImage: "camera.slash")
            .font(.footnote)
        case .available, .notDetermined:
          EmptyView()
        }
      }
    }

    private func startCamera(_ session: BoardSession) {
      Task {
        await CameraFeed.shared.start()
        // Während des Starts geschlossen („Fertig“ im Startfenster): `stop()` lief schon vor dem Ende von `start()`.
        // Dann die Kamera wieder anhalten und die geteilte Sitzung nicht auf „Livebild“ setzen.
        guard session.mode != .closed else {
          CameraFeed.shared.stop()
          return
        }
        if CameraFeed.shared.availability == .available {
          session.isCameraLive = true
        } else if controlRoomMetrics != nil {
          // Der Grund steht unter dem Knopf „Kamera“, und das Popover ist beim Tippen zugegangen.
          showsTools = true
        }
      }
    }

    /// „Standbild“: das jüngste Bild wird eine neue Seite mit Bild-Hintergrund; das Livebild selbst wird nie gespeichert.
    private func freezeCamera(_ session: BoardSession) {
      do {
        let jpeg = try CameraFeed.shared.stillJPEG()
        try session.addPage(background: .image, imageData: jpeg)
        stopCamera()
      } catch CameraFeedError.noFrame {
        // Direkt nach dem Start gibt es noch kein Bild: nicht „Speichern fehlgeschlagen“ melden.
        report(.noCameraFrame)
      } catch {
        report(.saveFailed)
      }
    }
  #endif

  /// Beendet das Livebild (Zweitbildschirm zeigt wieder die Seite) und die Kamera.
  private func stopCamera() {
    #if os(iOS)
      session?.isCameraLive = false
      CameraFeed.shared.stop()
    #endif
  }

  /// Wählbar sind Leer, Liniert, Kariert; ein Bild kommt aus der Kamera (Standbild) oder einer Vorlage.
  private static let choosableBackgrounds: [BoardBackground] = [.blank, .lined, .grid]

  private static func title(of background: BoardBackground) -> LocalizedStringKey {
    switch background {
    case .blank, .image: "board.background.blank"
    case .lined: "board.background.lined"
    case .grid: "board.background.grid"
    }
  }

  // MARK: Aktionen

  private func open() {
    guard let session else { return }
    do { try session.open(lessonKey, mirror: mirror) } catch { report(.saveFailed) }
  }

  /// „Tafelbild 8b Englisch 2026-11-17.pdf“ – für die gezeigte Stunde (bei „Letztes Tafelbild“ die frühere).
  private func pdfFileName(for session: BoardSession) -> String {
    let key: LessonKey
    switch session.mode {
    case .own(let own): key = own
    case .previous(_, let shown): key = shown
    case .closed: key = lessonKey
    }
    let name = String(
      localized: "board.pdf.fileName \(key.schoolClass.normalized) \(key.subject.display) \(key.date.storageText)")
    return name + ".pdf"
  }

  private func addPage(_ background: BoardBackground, _ session: BoardSession) {
    do { try session.addPage(background: background) } catch { report(.saveFailed) }
  }

  private func showPrevious(_ session: BoardSession) {
    do {
      try session.showPreviousBoardDrawing()
    } catch BoardSessionError.noPreviousBoardDrawing {
      report(.noPrevious)
    } catch {
      report(.saveFailed)
    }
  }

  private func deleteBoard() {
    do { try session?.deleteBoardDrawing() } catch { report(.deleteFailed) }
  }

  /// Speichert und schließt. Scheitert das Speichern, bleibt die Tafel offen, damit nichts verloren geht.
  private func finish() {
    guard let session else {
      leave()
      return
    }
    stopCamera()
    do {
      try session.close()
      didClose = true
      leave()
    } catch {
      report(.saveFailed)
    }
  }

  private func leave() {
    if controlRoomMetrics != nil, let controlRoom { controlRoom.didClose(.board(lessonKey)) } else { dismiss() }
  }

  /// `Bool`-Bindung für Dialoge, die an einem Optional hängen.
  private func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding(
      get: { value.wrappedValue != nil },
      set: { if !$0 { value.wrappedValue = nil } })
  }
}
