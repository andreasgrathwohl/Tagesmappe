import FrontstageCore
import SwiftUI

/// Ziel des Blatts „Ausschnitte“ (FR-25.1).
struct VideoClipsTarget: Identifiable, Equatable {
  let linkID: UUID
  let reference: MaterialReference
  let clips: [VideoClip]
  /// Adresse statt Datei (FR-26).
  let webURL: URL?
  var id: UUID { linkID }
  /// Adresse, wenn es ein YouTube-Video ist.
  var youTubeURL: URL? { webURL.flatMap { WebAddress.kind(of: $0) == .youTube ? $0 : nil } }

  init(_ item: MaterialLinkItem) {
    linkID = item.id
    reference = item.reference
    clips = item.videoClips
    webURL = item.webLink?.url
  }
}

/// Blatt „Ausschnitte“ (FR-25.1, UI-46): Stelle im Video suchen, Anfang und Ende setzen, benennen. Es spielt das Video
/// mit eigenem Player nur am Gerät; das Smartboard bleibt, wie es ist. Gespeichert wird erst mit „Fertig“.
private struct VideoClipsEditor: View {
  let target: VideoClipsTarget
  let onChange: () -> Void

  @Environment(AppEnvironment.self) private var environment
  /// Optional: Nur die echte Ablage liefert Dateien.
  @Environment(StorageService.self) private var storage: StorageService?
  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style

  @State private var model: (any VideoPlayback)?
  @State private var drafts: [VideoClip]
  /// Ausschnitt, für den „Anfang setzen“ und „Ende setzen“ gelten.
  @State private var selectedID: UUID?
  @State private var asksDiscard = false
  @State private var saveFailed = false

  init(target: VideoClipsTarget, onChange: @escaping () -> Void) {
    self.target = target
    self.onChange = onChange
    _drafts = State(initialValue: target.clips)
    _selectedID = State(initialValue: target.clips.first?.id)
  }

  private var isDirty: Bool { VideoClips.normalized(drafts) != VideoClips.normalized(target.clips) }

  var body: some View {
    NavigationStack {
      pageContent
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("video.clips")
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("common.cancel") {
              guard isDirty else { return dismiss() }
              pauseCoveredPlayer()
              asksDiscard = true
            }
              .confirmationDialog("video.clips.discard.title", isPresented: $asksDiscard, titleVisibility: .visible) {
                Button("video.clips.discard", role: .destructive) { dismiss() }
                Button("video.clips.discard.keep", role: .cancel) {}
              }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("viewer.done") { save() }
          }
        }
    }
    .interactiveDismissDisabled(isDirty)
    .alert("video.clips.saveFailed", isPresented: $saveFailed) {
      Button("dayView.ok", role: .cancel) {}
    }
    .task { await start() }
    .pausesUnseenPlayer(model)
    .onDisappear { model?.close() }
    #if os(macOS)
      // YouTube höher: Der Player braucht mindestens 200 Punkt, sonst bliebe der Liste zu wenig.
      .frame(minWidth: 640, minHeight: target.youTubeURL == nil ? 620 : 720)
    #endif
  }

  @ViewBuilder private var pageContent: some View {
    if let url = target.youTubeURL { youTube(url) } else { content }
  }

  @ViewBuilder private var content: some View {
    switch model?.phase {
    case nil, .loading, .closed:
      ProgressView("video.loading")
    case .unavailable, .embeddingBlocked:
      ContentUnavailableView {
        Label("viewer.unavailable", systemImage: "film")
      } description: {
        Text(target.webURL == nil ? LocalizedStringKey("video.unavailable.message") : LocalizedStringKey("webLink.unavailable.message"))
      }
    case .notPlayable, .live:
      ContentUnavailableView {
        Label("video.notPlayable", systemImage: "film")
      } description: {
        Text("video.clips.notPlayable")
      }
    case .ready:
      if let model {
        VStack(spacing: 0) {
          player(model)
          Divider()
          clipList(model)
          #if os(macOS)
            hint
          #endif
        }
      }
    }
  }

  #if os(macOS)
    /// Unter der Liste statt als Fußzeile: Die kürzt eine `List` am Mac auf eine Zeile.
    private var hint: some View {
      Text("video.clips.hint")
        .scaledFont(.detailMeta)
        .foregroundStyle(style.text)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DayViewLayout.tilePadding)
    }
  #endif

  // MARK: YouTube

  /// Aufbau wie in `VideoViewer`: Frage, dann Player; Laden und Abspielen im selben Zweig, damit die Fläche stehen bleibt.
  @ViewBuilder private func youTube(_ url: URL) -> some View {
    if YouTubeAccess.shared.isAvailable {
      YouTubeConsentGate(url: url) {
        ZStack { youTubeContent(url) }
          .task { await startYouTube(url) }
          .onDisappear {
            model?.close()
            model = nil
          }
      }
    } else {
      YouTubeFailureView(phase: .unavailable, url: url)
    }
  }

  @ViewBuilder private func youTubeContent(_ url: URL) -> some View {
    switch model?.phase {
    case nil, .loading, .ready, .closed:
      GeometryReader { proxy in
        VStack(spacing: 0) {
          Group {
            if let model { VideoSurface(model: model, isPrimary: true) } else { Color.black }
          }
          .frame(maxWidth: .infinity)
          .frame(height: Self.playerHeight(in: proxy.size.height))
          if let model, model.phase == .ready {
            playerControls(model)
              .padding(.vertical, DayViewLayout.tilePadding)
            Divider()
            clipList(model)
            #if os(macOS)
              hint
            #endif
          } else {
            ProgressView("video.loading")
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
      }
    case .some(let failure):
      YouTubeFailureView(phase: failure, url: url)
    }
  }

  /// Mindestens 200 Punkt, sonst zeigt YouTube nichts. Nimmt die Tastatur beim Benennen den Platz, gehört er der Liste;
  /// die Fläche hält das Video dann an und sagt, warum es fehlt.
  private static func playerHeight(in available: CGFloat) -> CGFloat {
    available < 520 ? 72 : min(280, max(200, available - 420))
  }

  private func startYouTube(_ url: URL) async {
    guard model == nil, let created = YouTubeAccess.shared.makeModel(linkID: target.linkID, url: url) else { return }
    model = created
    await created.load()
  }

  /// Vor einer Meldung, die über dem Player erschiene; eigene Videos laufen weiter.
  private func pauseCoveredPlayer() {
    if let model, model.pausesWhenCovered { model.pause() }
  }

  // MARK: Video

  private func player(_ model: any VideoPlayback) -> some View {
    VStack(spacing: DayViewLayout.tileSpacing) {
      VideoSurface(model: model, isPrimary: true)
        .aspectRatio(model.aspectRatio, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: 280)
      playerControls(model)
    }
    .padding(.bottom, DayViewLayout.tilePadding)
  }

  private func playerControls(_ model: any VideoPlayback) -> some View {
    VStack(spacing: DayViewLayout.tileSpacing) {
      VideoScrubber(model: model, bounds: VideoRange(start: 0, end: model.duration)) { time in
        // Zum Suchen gilt das ganze Video, auch wenn eben ein Ausschnitt lief.
        model.selectWhole()
        model.seek(to: time)
      }
      HStack(spacing: DayViewLayout.sectionSpacing) {
        VideoIconButton("video.back1", systemImage: "backward.frame") { step(-1) }
        VideoPlayButton(model: model)
        VideoIconButton("video.forward1", systemImage: "forward.frame") { step(1) }
      }
      HStack(spacing: DayViewLayout.tileSpacing) {
        Button("video.clip.setStart", systemImage: "arrow.right.to.line") {
          changeSelected { $0.settingStart(model.currentTime, duration: model.duration) }
        }
        Button("video.clip.setEnd", systemImage: "arrow.left.to.line") {
          changeSelected { $0.settingEnd(model.currentTime, duration: model.duration) }
        }
      }
      .buttonStyle(CapsuleActionButtonStyle())
      .disabled(selectedID == nil)
      .opacity(selectedID == nil ? 0.4 : 1)
    }
    .padding(.horizontal, DayViewLayout.tilePadding)
  }

  private func step(_ seconds: Double) {
    model?.selectWhole()
    model?.skip(by: seconds)
  }

  // MARK: Liste

  private func clipList(_ model: any VideoPlayback) -> some View {
    List {
      Section {
        ForEach($drafts) { $clip in
          row($clip, model)
        }
        // Swift-Hinweis: Ziehen ordnet am Mac mit der Maus, am iPad nach langem Drücken; die Pfeile im Menü der Zeile
        // tun dasselbe ohne Ziehen.
        .onMove { drafts.move(fromOffsets: $0, toOffset: $1) }
        Button("video.clip.add", systemImage: "plus") { add(model) }
          .frame(minHeight: DayViewLayout.rowHeight)
      } footer: {
        #if os(iOS)
          Text("video.clips.hint")
        #endif
      }
    }
  }

  private func row(_ clip: Binding<VideoClip>, _ model: any VideoPlayback) -> some View {
    let value = clip.wrappedValue
    let isSelected = selectedID == value.id
    let isReachable = value.range(in: model.duration) != nil
    return HStack(spacing: DayViewLayout.tileSpacing) {
      // Auswahl als eigener Knopf: Ein Tipp ins Namensfeld soll schreiben, nicht umschalten.
      Button {
        selectedID = value.id
      } label: {
        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
          .foregroundStyle(style.accent)
          .frame(minWidth: DayViewLayout.controlHeight, minHeight: DayViewLayout.controlHeight)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(Text("video.clip.select \(value.label)"))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      VStack(alignment: .leading, spacing: 2) {
        TextField("video.clip.name", text: clip.title)
          .scaledFont(.listTitle)
        Text(verbatim: value.timeText)
          .scaledFont(.detailMeta, weight: .medium, tabular: true)
          .foregroundStyle(style.text)
        if !isReachable {
          Label("video.clip.beyondEnd", systemImage: "exclamationmark.circle")
            .scaledFont(.detailMeta)
        }
      }
      VideoIconButton("video.clip.play", systemImage: "play.circle") {
        selectedID = value.id
        model.play(value)
      }
      .disabled(!isReachable)
      if drafts.count > 1 { moveMenu(value.id) }
      VideoIconButton("video.clip.remove", systemImage: "trash") { remove(value.id) }
    }
    // Swift-Hinweis: Ohne eigenen Stil löste ein Tipp auf die Zeile einer `List` alle Knöpfe darin zugleich aus.
    .buttonStyle(.plain)
    .frame(minHeight: DayViewLayout.rowHeight)
  }

  private func moveMenu(_ id: UUID) -> some View {
    let index = drafts.firstIndex { $0.id == id } ?? 0
    return Menu {
      Button("video.clip.moveUp", systemImage: "arrow.up") { move(id, by: -1) }
        .disabled(index == 0)
      Button("video.clip.moveDown", systemImage: "arrow.down") { move(id, by: 1) }
        .disabled(index == drafts.count - 1)
    } label: {
      Image(systemName: "arrow.up.arrow.down")
        .font(.title2)
        .foregroundStyle(style.accent)
        .frame(minWidth: DayViewLayout.controlHeight, minHeight: DayViewLayout.controlHeight)
        .contentShape(Rectangle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel(Text("video.clip.move"))
    .help("video.clip.move")
  }

  private func move(_ id: UUID, by step: Int) {
    guard let index = drafts.firstIndex(where: { $0.id == id }), drafts.indices.contains(index + step) else { return }
    withAnimation { drafts.swapAt(index, index + step) }
  }

  private func add(_ model: any VideoPlayback) {
    model.selectWhole()
    let clip = VideoClip.suggestion(at: model.currentTime, duration: model.duration)
    drafts = VideoClips.adding(clip, to: drafts)
    selectedID = clip.id
  }

  private func remove(_ id: UUID) {
    if model?.activeClipID == id { model?.selectWhole() }
    drafts.removeAll { $0.id == id }
    if selectedID == id { selectedID = drafts.last?.id }
  }

  private func changeSelected(_ change: (VideoClip) -> VideoClip) {
    guard let index = drafts.firstIndex(where: { $0.id == selectedID }) else { return }
    model?.selectWhole()
    drafts[index] = change(drafts[index])
  }

  // MARK: Ablauf

  private func start() async {
    // Den Player von YouTube legt erst `startYouTube` an, nach der Erlaubnis.
    guard model == nil, target.youTubeURL == nil else { return }
    let storage = storage
    let reference = target.reference
    let webURL = target.webURL
    let created = VideoPlaybackModel(linkID: target.linkID) {
      if let webURL { return RemoteVideo(url: webURL) }
      guard let storage else { throw StorageReadError.unresolvable }
      return try await storage.openVideoFile(for: reference)
    }
    model = created
    await created.load()
  }

  private func save() {
    guard isDirty else {
      dismiss()
      return
    }
    do {
      try environment.store.setVideoClips(VideoClips.normalized(drafts), forLinkID: target.linkID)
      onChange()
      dismiss()
    } catch {
      pauseCoveredPlayer()
      saveFailed = true
    }
  }
}

/// Swift-Hinweis: eigener Knoten im Hintergrund, weil sich zwei Blätter am selben Knoten stören (wie `solutionPicking`).
private struct VideoClipsEditing: ViewModifier {
  @Binding var target: VideoClipsTarget?
  let onChange: () -> Void

  func body(content: Content) -> some View {
    content.background {
      Color.clear.sheet(item: $target) { item in
        VideoClipsEditor(target: item, onChange: onChange)
      }
    }
  }
}

extension View {
  /// Hängt das Blatt „Ausschnitte“ an (FR-25.1); `target` setzen öffnet es.
  func videoClipsEditing(target: Binding<VideoClipsTarget?>, onChange: @escaping () -> Void = {}) -> some View {
    modifier(VideoClipsEditing(target: target, onChange: onChange))
  }
}
