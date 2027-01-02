import FrontstageCore
import SwiftUI

/// Anzeige eines Videos (FR-25): Das Smartboard zeigt nur das Bild, gesteuert wird hier. Eigene Ansicht neben
/// `MaterialViewer`, weil Stiftnotizen, Lösung und Blättern für Videos nicht gelten.
///
/// Das Video startet nie von selbst: Die Lehrkraft öffnet es in Ruhe und beginnt, wenn die Klasse bereit ist.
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

  @State private var model: VideoPlaybackModel?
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
    }
    .onDisappear { close() }
  }

  /// Vollbild oder Blatt mit eigener Leiste.
  private var standalone: some View {
    NavigationStack {
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
          .modifier(SiblingTitleMenu(siblings: siblings, current: linkID, isDisabled: false, switchTo: switchTo))
        #endif
        .toolbar { toolbar }
    }
  }

  #if os(iOS)
    /// Video im Bild der Regieansicht, die Bedienung unten darüber; in der Zeile darunter Ausschnitte und Timer.
    private func controlRoomContent(_ metrics: ControlRoomMetrics) -> some View {
      ControlRoomSlots(metrics: metrics) {
        if let model, model.phase == .ready {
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
    case .unavailable:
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
        // Nicht über `@Environment(\.openURL)`, siehe `DayView`.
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

  private func ready(_ model: VideoPlaybackModel) -> some View {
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
  private func surface(_ model: VideoPlaybackModel) -> some View {
    VideoSurface(model: model, isPrimary: !secondScreen.isConnected)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // Ein Tipp ins Bild wie auf den Knopf. Eigene Fläche darüber, weil das Bild selbst keine Tipps annimmt.
      .overlay { Color.clear.contentShape(Rectangle()).onTapGesture { model.togglePlayback() } }
      .accessibilityHidden(true)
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
    siblings = ViewerSibling.load(for: found, dataStore: dataStore, storage: environment.storage)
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
    if secondScreen.closeVideo(model) { secondScreen.setBoardLesson(nil) }
    model.close()
  }
}
