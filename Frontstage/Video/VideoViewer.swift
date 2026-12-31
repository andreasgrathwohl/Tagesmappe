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
  @Environment(\.closePresentation) private var closePresentation
  @Environment(\.themeStyle) private var style

  @State private var model: VideoPlaybackModel?
  @State private var title = ""
  @State private var reference: MaterialReference?
  @State private var clips: [VideoClip] = []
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

  var body: some View {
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
    .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
    .videoClipsEditing(target: $clipsTarget) { reloadClips() }
    .task { await start() }
    .onChange(of: model?.phase) { _, phase in
      // Das Format kann nur eine andere App: gleich dort öffnen, ohne dass jemand tippen muss.
      if phase == .notPlayable { openElsewhere() }
    }
    .onDisappear { close() }
  }

  // MARK: Inhalt

  @ViewBuilder private var content: some View {
    switch model?.phase {
    case nil, .loading, .closed:
      ProgressView("video.loading")
    case .unavailable:
      ContentUnavailableView {
        Label("viewer.unavailable", systemImage: "film")
      } description: {
        Text("video.unavailable.message")
      }
    case .notPlayable:
      notPlayable
    case .ready:
      if let model { ready(model) }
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
      // Am Smartboard liegt das flüssige Bild; hier läuft dann dasselbe Video als Einzelbilder mit.
      VideoSurface(model: model, isPrimary: !secondScreen.isConnected)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Ein Tipp ins Bild wie auf den Knopf. Eigene Fläche darüber, weil das Bild selbst keine Tipps annimmt.
        .overlay { Color.clear.contentShape(Rectangle()).onTapGesture { model.togglePlayback() } }
        .accessibilityHidden(true)
      VideoControls(model: model, clips: clips, hasShortcuts: clipsTarget == nil)
        .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
        .padding(.vertical, DayViewLayout.tilePadding)
        .background(style.background)
      #if os(iOS)
        // Wie bei anderem Material: In der Regieansicht stehen diese Knöpfe in der Spalte.
        if closePresentation == nil { SmartboardBar() }
      #endif
    }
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
    ToolbarItem(placement: .sheetAction) { HelpButton(topic: .openingMaterial) }
  }

  // MARK: Ablauf

  private func start() async {
    guard model == nil else { return }
    #if DEBUG
      DebugLaunch.traceVideo("Anzeige erschienen")
    #endif
    guard let link = try? dataStore.link(id: linkID) else { return }
    let source = link.reference
    title = link.content.displayName
    reference = source
    clips = link.videoClips
    siblings = ViewerSibling.load(
      for: link, dataStore: dataStore, storage: environment.storage, isEmbedded: closePresentation != nil)
    let key = LessonKey(storageText: link.content.lessonKeyText)
    let storage = storage
    let created = VideoPlaybackModel(linkID: linkID) { try await storage.openVideoFile(for: source) }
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
    guard let reference else { return }
    // Das Blatt spielt das Video selbst ab; beides zugleich gäbe doppelten Ton.
    model?.pause()
    clipsTarget = VideoClipsTarget(linkID: linkID, reference: reference, clips: clips)
  }

  private func reloadClips() {
    clips = (try? dataStore.link(id: linkID))?.videoClips ?? []
    // Der gewählte Ausschnitt kann geändert oder entfernt sein.
    model?.selectWhole()
  }

  private func openElsewhere() {
    guard let reference, !isHandingOff else { return }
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
    if let closePresentation { closePresentation() } else { dismiss() }
  }

  /// Zuerst den Bildschirm freigeben, dann Ton und Datei. Ein zweiter Aufruf tut nichts.
  private func close() {
    guard let model else { return }
    if secondScreen.closeVideo(model) { secondScreen.setBoardLesson(nil) }
    model.close()
  }
}
