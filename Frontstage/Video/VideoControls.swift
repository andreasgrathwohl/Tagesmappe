import FrontstageCore
import SwiftUI

/// Bedienung unter dem Video (UI-46): oben die Ausschnitte als Knöpfe, darunter Regler, Tasten und die Tonausgabe (FR-25.2).
struct VideoControls: View {
  let model: VideoPlaybackModel
  let clips: [VideoClip]
  /// Leertaste und Pfeile gelten nur, solange kein Blatt mit Textfeldern offen ist.
  let hasShortcuts: Bool

  private var screen: SecondScreenState { .shared }

  var body: some View {
    VStack(spacing: DayViewLayout.tileSpacing) {
      if !clips.isEmpty { clipButtons }
      VideoScrubber(model: model, bounds: model.range) { model.seek(to: $0) }
      HStack(spacing: DayViewLayout.sectionSpacing) {
        // Leerer Platz in der Breite des Tonknopfs: So stehen die Tasten in der Mitte.
        Color.clear.frame(width: DayViewLayout.controlHeight, height: 1)
        Spacer(minLength: 0)
        VideoIconButton("video.back10", systemImage: "gobackward.10") { model.skip(by: -10) }
          .videoShortcut(.leftArrow, isOn: hasShortcuts)
        VideoPlayButton(model: model)
          .videoShortcut(.space, isOn: hasShortcuts)
        VideoIconButton("video.forward10", systemImage: "goforward.10") { model.skip(by: 10) }
          .videoShortcut(.rightArrow, isOn: hasShortcuts)
        Spacer(minLength: 0)
        VideoIconButton(
          model.isMuted ? "video.unmute" : "video.mute",
          systemImage: model.isMuted ? "speaker.slash" : "speaker.wave.2"
        ) { model.toggleMute() }
      }
      AudioOutputRow(isShownToClass: screen.isConnected || screen.isMirroring, isMuted: model.isMuted)
    }
    .frame(maxWidth: 900)
    .frame(maxWidth: .infinity)
  }

  /// „Ganzes Video“ und die Ausschnitte; ein Tipp spielt sofort. Der gewählte ist gefüllt.
  private var clipButtons: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        Button("video.whole") { model.playWhole() }
          .buttonStyle(VideoClipButtonStyle(isSelected: model.activeClipID == nil))
          .accessibilityAddTraits(model.activeClipID == nil ? .isSelected : [])
        ForEach(clips) { clip in
          let isSelected = model.activeClipID == clip.id
          let isReachable = clip.range(in: model.duration) != nil
          Button {
            model.play(clip)
          } label: {
            Text(verbatim: clip.label)
          }
          .buttonStyle(VideoClipButtonStyle(isSelected: isSelected))
          .disabled(!isReachable)
          .accessibilityValue(isReachable ? Text(verbatim: clip.timeText) : Text("video.clip.beyondEnd"))
          .accessibilityAddTraits(isSelected ? .isSelected : [])
          .help(isReachable ? Text(verbatim: clip.timeText) : Text("video.clip.beyondEnd"))
        }
      }
    }
    .scrollIndicators(.hidden)
    // Swift-Hinweis: Eine waagerechte `ScrollView` nähme sonst die ganze angebotene Höhe.
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// Regler mit Stand und Ende; die Zeiten zählen immer im ganzen Video, damit sie zu den Ausschnitten passen.
struct VideoScrubber: View {
  let model: VideoPlaybackModel
  let bounds: VideoRange
  let onSeek: (Double) -> Void

  @Environment(\.themeStyle) private var style

  init(model: VideoPlaybackModel, bounds: VideoRange, onSeek: @escaping (Double) -> Void) {
    self.model = model
    self.bounds = bounds
    self.onSeek = onSeek
  }

  var body: some View {
    // Swift-Hinweis: `Slider` bricht bei einem leeren Bereich ab.
    let upper = max(bounds.end, bounds.start + 0.1)
    HStack(spacing: 12) {
      Text(verbatim: VideoTime.text(model.currentTime))
        .accessibilityIdentifier("video.time")
      Slider(value: Binding(get: { bounds.clamped(model.currentTime) }, set: { onSeek($0) }), in: bounds.start...upper) {
        Text("video.position")
      }
      .labelsHidden()
      .accessibilityValue(Text(verbatim: VideoTime.text(model.currentTime)))
      Text(verbatim: VideoTime.text(bounds.end))
    }
    .scaledFont(.detailMeta, weight: .medium, tabular: true)
    .foregroundStyle(style.text)
    .tint(style.accent)
  }
}

/// „Abspielen“ und „Pause“ mit Wort, gleich breit in beiden Zuständen.
struct VideoPlayButton: View {
  let model: VideoPlaybackModel

  private var titleKey: LocalizedStringKey { model.isPlaying ? "video.pause" : "video.play" }

  var body: some View {
    Button {
      model.togglePlayback()
    } label: {
      Label(titleKey, systemImage: model.isPlaying ? "pause.fill" : "play.fill")
        .frame(minWidth: 116)
    }
    .buttonStyle(FilledCapsuleButtonStyle())
    .accessibilityIdentifier("video.playPause")
  }
}

/// Symbolknopf der Bedienung; das Wort liest VoiceOver, am Mac zeigt es der Zeiger.
struct VideoIconButton: View {
  let titleKey: LocalizedStringKey
  let systemImage: String
  let action: () -> Void

  @Environment(\.themeStyle) private var style

  init(_ titleKey: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) {
    self.titleKey = titleKey
    self.systemImage = systemImage
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.title2)
        .foregroundStyle(style.accent)
        .frame(minWidth: DayViewLayout.controlHeight, minHeight: DayViewLayout.controlHeight)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(titleKey))
    .help(Text(titleKey))
  }
}

/// Knopf eines Ausschnitts: Kapsel wie `CapsuleActionButtonStyle`, gewählt gefüllt.
private struct VideoClipButtonStyle: ButtonStyle {
  let isSelected: Bool

  func makeBody(configuration: Configuration) -> some View {
    ClipBody(configuration: configuration, isSelected: isSelected)
  }

  private struct ClipBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.themeStyle) private var style
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
      configuration.label
        .scaledFont(.action)
        .lineLimit(1)
        .foregroundStyle(isSelected ? style.background : style.accent)
        .padding(.horizontal, 16)
        .frame(minHeight: DayViewLayout.controlHeight)
        .background(Capsule().fill(isSelected ? style.accent : style.accentTint))
        .contentShape(Capsule())
        .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
  }
}

extension View {
  /// Taste ohne Zusatztaste, nur solange `isOn`: In einem Textfeld schluckte sie sonst das Leerzeichen.
  fileprivate func videoShortcut(_ key: KeyEquivalent, isOn: Bool) -> some View {
    // Swift-Hinweis: Die Fassung mit `KeyboardShortcut?` nimmt `nil` für „kein Kürzel“.
    keyboardShortcut(isOn ? KeyboardShortcut(key, modifiers: []) : nil)
  }
}
