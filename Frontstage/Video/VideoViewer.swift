import FrontstageCore
import SwiftUI

/// Anzeige eines Videos (FR-25): Das Smartboard zeigt nur das Bild, gesteuert wird hier. Eigene Ansicht neben
/// `MaterialViewer`, weil Stiftnotizen, Lösung und Blättern für Videos nicht gelten.
///
/// Das Video startet nie von selbst: Die Lehrkraft öffnet es in Ruhe und beginnt, wenn die Klasse bereit ist.
///
/// YouTube (FR-26) hat einen eigenen Aufbau (`youTube(_:)`): zuerst die Frage nach der Erlaubnis, und über dem Player liegt
/// nie etwas, auch keine Tasten.
struct VideoViewer: View {
  let linkID: UUID
  let switchTo: (UUID) -> Void

  @Environment(DataStore.self) private var dataStore
  @Environment(StorageService.self) private var storage
  @Environment(AppEnvironment.self) private var environment
  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style
  /// In der Regieansicht (UI-52) läuft das Video im Bild der Klasse, ohne eigene Leiste.
  @Environment(\.controlRoomMetrics) private var controlRoomMetrics
  @Environment(ControlRoomStage.self) private var controlRoom: ControlRoomStage?
  #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
  #endif

  @State private var model: (any VideoPlayback)?
  @State private var title = ""
  @State private var item: MaterialLinkItem?
  @State private var siblings: [ViewerSibling] = []
  @State private var clipsTarget: VideoClipsTarget?
  /// Übergabe an eine andere App, wenn das System das Format nicht abspielt.
  @State private var isHandingOff = false
  @State private var handOffFailed = false
  @State private var anchor = HandOffAnchor()

  init(linkID: UUID, switchTo: @escaping (UUID) -> Void) {
    self.linkID = linkID
    self.switchTo = switchTo
  }

  private var secondScreen: SecondScreenState { .shared }
  private var clips: [VideoClip] { item?.videoClips ?? [] }
  /// Adresse des Videos; `nil` bei einer Datei (FR-26).
  private var webURL: URL? { item?.webLink?.url }
  /// Adresse, wenn es ein YouTube-Video ist.
  private var youTubeURL: URL? { item?.webLink?.kind == .youTube ? webURL : nil }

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
    .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
    .videoClipsEditing(target: $clipsTarget) { reloadClips() }
    .task { await start() }
    .onChange(of: model?.phase) { _, phase in
      // Das Format kann nur eine andere App: gleich dort öffnen, ohne dass jemand tippen muss.
      // Ein Link öffnet den Browser nur auf Wunsch: Was dort zu sehen ist, weiß die App nicht.
      if phase == .notPlayable, webURL == nil { openElsewhere() }
      // Fehler kommen bei YouTube oft erst beim Abspielen: Die Klasse sieht dann sofort wieder ihren Bildschirm.
      if youTubeURL != nil, phase == .unavailable || phase == .embeddingBlocked { releaseSmartboard() }
    }
    .onChange(of: needsPictureWhenDark, initial: true) { _, isNeeded in
      controlRoom?.exemptFromDark = isNeeded ? ControlRoomStage.Content.viewer(linkID) : nil
    }
    #if os(iOS)
      .onChange(of: scenePhase) { _, phase in
        // Im Hintergrund sieht den Player niemand mehr.
        if phase == .background, let model, model.pausesWhenCovered { model.pause() }
      }
    #endif
    .onDisappear { close() }
  }

  /// Vollbild oder Blatt mit eigener Leiste.
  private var standalone: some View {
    NavigationStack {
      pageContent
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
          .modifier(SiblingTitleMenu(siblings: siblings, current: linkID, isDisabled: false, switchTo: switchTo))
        #endif
        .toolbar { toolbar }
    }
  }

  @ViewBuilder private var pageContent: some View {
    if let youTubeURL { youTube(youTubeURL) } else { content }
  }

  #if os(iOS)
    /// Video im Bild der Regieansicht, die Bedienung unten darüber (bei YouTube unter dem Bild); in der Zeile darunter
    /// Ausschnitte und Timer.
    private func controlRoomContent(_ metrics: ControlRoomMetrics) -> some View {
      ControlRoomSlots(metrics: metrics) {
        if let youTubeURL {
          youTube(youTubeURL)
        } else if let model, model.phase == .ready {
          surface(model)
            .overlay(alignment: .bottom) {
              VideoControls(model: model, clips: clips, hasShortcuts: clipsTarget == nil)
                .padding(DayViewLayout.tilePadding)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: 940)
                .padding(DayViewLayout.tilePadding)
            }
        } else {
          content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      } tools: {
        WritingTools(metrics: metrics, showsPens: false) {
          if model?.phase == .ready {
            Button("video.clips") { editClips() }.buttonStyle(ToolRowButtonStyle())
          }
        }
      }
    }
  #endif

  // MARK: Inhalt

  @ViewBuilder private var content: some View {
    switch model?.phase {
    case nil, .loading, .closed:
      ProgressView("video.loading")
    case .unavailable, .embeddingBlocked:
      ContentUnavailableView {
        Label("viewer.unavailable", systemImage: "film")
      } description: {
        Text(webURL == nil ? LocalizedStringKey("video.unavailable.message") : LocalizedStringKey("webLink.unavailable.message"))
      } actions: {
        browserButton
      }
    case .live:
      ContentUnavailableView {
        Label("webLink.live", systemImage: "dot.radiowaves.left.and.right")
      } description: {
        Text("webLink.live.message")
      } actions: {
        browserButton
      }
    case .notPlayable:
      if webURL == nil { notPlayable } else { linkNotPlayable }
    case .ready:
      if let model { ready(model) }
    }
  }

  private var linkNotPlayable: some View {
    ContentUnavailableView {
      Label("video.notPlayable", systemImage: "film")
    } description: {
      Text("webLink.notPlayable.message")
    } actions: {
      browserButton
    }
  }

  @ViewBuilder private var browserButton: some View {
    if let webURL {
      Button("webLink.openInBrowser", systemImage: "safari") {
        // Nicht über `@Environment(\.openURL)`: Die Aktion kann SwiftUI nicht vergleichen, und diese Ansicht liegt über
        // einem `NavigationStack` (siehe `ShowSectionAction`).
        Task { _ = await SystemDocumentHandOff().openWebAddress(webURL) }
      }
    }
  }

  private var notPlayable: some View {
    ContentUnavailableView {
      Label("video.notPlayable", systemImage: "film")
    } description: {
      Text(handOffFailed ? LocalizedStringKey("dayView.openFailed") : LocalizedStringKey("video.notPlayable.message"))
    } actions: {
      Button("video.openElsewhere") { openElsewhere() }
        .disabled(isHandingOff)
    }
  }

  private func ready(_ model: any VideoPlayback) -> some View {
    VStack(spacing: 0) {
      surface(model)
      VideoControls(model: model, clips: clips, hasShortcuts: clipsTarget == nil)
        .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
        .padding(.vertical, DayViewLayout.tilePadding)
        .background(style.background)
      #if os(iOS)
        SmartboardBar()
      #endif
    }
  }

  /// Am Smartboard liegt das flüssige Bild; hier läuft dann dasselbe Video als Einzelbilder mit.
  private func surface(_ model: any VideoPlayback) -> some View {
    VideoSurface(model: model, isPrimary: !secondScreen.isConnected)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // Ein Tipp ins Bild wie auf den Knopf. Eigene Fläche darüber, weil das Bild selbst keine Tipps annimmt.
      .overlay { Color.clear.contentShape(Rectangle()).onTapGesture { model.togglePlayback() } }
      .accessibilityHidden(true)
  }

  // MARK: YouTube

  /// Frage, dann Player. Das Modell entsteht erst in `startYouTube`, also nach „Erlauben“. Wird die Erlaubnis in einem
  /// anderen Fenster zurückgenommen, steht wieder die Frage da, und `onDisappear` schließt den Player.
  @ViewBuilder private func youTube(_ url: URL) -> some View {
    if YouTubeAccess.shared.isAvailable {
      YouTubeConsentGate(url: url) {
        // Swift-Hinweis: Der `ZStack` bleibt beim Wechsel zwischen Player und Meldung derselbe. Hingen `task` und
        // `onDisappear` an den Zweigen darin, liefen sie bei jedem Wechsel.
        ZStack { youTubeContent(url) }
          .task { await startYouTube(url) }
          .onDisappear {
            close()
            model = nil
          }
      }
    } else {
      YouTubeFailureView(phase: .unavailable, url: url)
    }
  }

  /// Laden und Abspielen sind derselbe Zweig: So bleibt die Fläche stehen und der Player in seinem Fenster, sonst meldete
  /// er sich beim Laden womöglich nie.
  @ViewBuilder private func youTubeContent(_ url: URL) -> some View {
    switch model?.phase {
    case nil, .loading, .ready, .closed:
      VStack(spacing: 0) {
        youTubePicture
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        if let model, model.phase == .ready {
          youTubeControls(model)
        } else {
          ProgressView("video.loading")
            .padding(DayViewLayout.tilePadding)
        }
      }
    case .some(let failure):
      YouTubeFailureView(phase: failure, url: url)
    }
  }

  /// Der Player; am Gerät, bis das Video am Smartboard steht. Ist etwas anderes gewählt, steht hier Schwarz statt des
  /// Players, denn verdecken dürfte ihn nichts (auch nicht „Dunkel“ in der Regieansicht).
  @ViewBuilder private var youTubePicture: some View {
    if let model, !secondScreen.hidesPlayer(model) {
      VideoSurface(model: model, isPrimary: !secondScreen.isAtSmartboard(model))
    } else {
      Color.black
    }
  }

  private func youTubeControls(_ model: any VideoPlayback) -> some View {
    let isHidden = secondScreen.hidesPlayer(model)
    return VStack(spacing: 0) {
      VideoControls(model: model, clips: clips, hasShortcuts: clipsTarget == nil && !isHidden)
        .disabled(isHidden)
        .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
        .padding(.vertical, DayViewLayout.tilePadding)
        .background(style.background)
      #if os(iOS)
        if controlRoomMetrics == nil { SmartboardBar(showsTip: false) }
      #endif
    }
  }

  /// Frage, Laden und Fehler stehen nur am Gerät und müssen dort auch bei „Dunkel“ zu sehen sein.
  private var needsPictureWhenDark: Bool {
    guard youTubeURL != nil else { return false }
    guard let model else { return true }
    return secondScreen.video !== model
  }

  private var place: VideoPlace {
    #if os(iOS)
      return controlRoomMetrics == nil ? .viewerWithBar : .controlRoom
    #else
      return .sheet
    #endif
  }

  private func startYouTube(_ url: URL) async {
    guard model == nil, let created = YouTubeAccess.shared.makeModel(linkID: linkID, url: url) else { return }
    model = created
    await created.load()
    guard created.phase == .ready else { return }
    secondScreen.openVideo(created, at: place)
    secondScreen.setBoardLesson(item?.lessonKey)
  }

  // MARK: Leiste

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .confirmationAction) {
      Button("viewer.done") { finish() }
        #if os(macOS)
          .keyboardShortcut(.cancelAction)
        #endif
    }
    if model?.phase == .ready {
      ToolbarItem(placement: .sheetAction) {
        Button("video.clips", systemImage: "scissors") { editClips() }
          .help("video.clips.help")
      }
    }
    ToolbarItem(placement: .sheetAction) { HelpButton(topic: .videos) }
  }

  // MARK: Ablauf

  private func start() async {
    guard model == nil else { return }
    #if DEBUG
      DebugLaunch.traceVideo("Anzeige erschienen")
    #endif
    guard let found = try? dataStore.materialLinkItem(id: linkID) else { return }
    title = found.reference.displayName
    item = found
    siblings = ViewerSibling.load(for: found, dataStore: dataStore, environment: environment)
    // Den Player legt erst `startYouTube` an, nach der Erlaubnis.
    if found.webLink?.kind == .youTube { return }
    let key = found.lessonKey
    let storage = storage
    let created = VideoPlaybackModel(linkID: linkID) {
      if let link = found.webLink { return RemoteVideo(url: link.url) }
      return try await storage.openVideoFile(for: found.reference)
    }
    model = created
    await created.load()
    #if DEBUG
      DebugLaunch.traceVideo("geladen: \(created.phase)")
    #endif
    guard created.phase == .ready else { return }
    secondScreen.openVideo(created)
    secondScreen.setBoardLesson(key)
    #if DEBUG
      if DebugLaunch.video == .editor { editClips() }
    #endif
  }

  private func editClips() {
    guard let item else { return }
    // Das Blatt spielt das Video selbst ab; beides zugleich gäbe doppelten Ton.
    model?.pause()
    clipsTarget = VideoClipsTarget(item)
  }

  private func reloadClips() {
    if let found = try? dataStore.materialLinkItem(id: linkID) { item = found }
    // Der gewählte Ausschnitt kann geändert oder entfernt sein.
    model?.selectWhole()
  }

  private func openElsewhere() {
    guard let reference = item?.reference, webURL == nil, !isHandingOff else { return }
    isHandingOff = true
    handOffFailed = false
    let target = anchor
    Task {
      let outcome = await storage.openWithoutAutoSave(reference, anchor: target)
      isHandingOff = false
      switch outcome {
      case .handedOff, .openedAsCloudDocument, .waitingForDownload: break
      case .showInViewer(let file):
        file.close()
        handOffFailed = true
      case .showPresentation, .unavailable, .failed: handOffFailed = true
      }
    }
  }

  private func finish() {
    close()
    if controlRoomMetrics != nil, let controlRoom { controlRoom.didClose(.viewer(linkID)) } else { dismiss() }
  }

  /// Zuerst den Bildschirm freigeben, dann Ton und Datei. Ein zweiter Aufruf tut nichts.
  private func close() {
    guard let model else { return }
    releaseSmartboard()
    model.close()
  }

  private func releaseSmartboard() {
    guard let model else { return }
    if secondScreen.closeVideo(model) { secondScreen.setBoardLesson(nil) }
  }
}
