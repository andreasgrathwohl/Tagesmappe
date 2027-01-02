import Combine
import SwiftUI

#if os(iOS)
  import AVFoundation
  import AVKit
#endif

/// Zeile unter den Tasten: wo der Ton herauskommt, mit Auswahl (FR-25.2). Liegt das Bild am Smartboard und der Ton nicht,
/// steht das hier schon vor dem Abspielen.
struct AudioOutputRow: View {
  /// Ein Smartboard oder Beamer zeigt gerade das Bild.
  let isShownToClass: Bool
  let isMuted: Bool

  @Environment(\.themeStyle) private var style
  #if os(macOS)
    @Environment(\.openURL) private var openURL
  #endif
  @State private var output: AudioOutput?

  init(isShownToClass: Bool, isMuted: Bool) {
    self.isShownToClass = isShownToClass
    self.isMuted = isMuted
  }

  private var missesRoom: Bool { output?.missesRoom(isShownToClass: isShownToClass, isMuted: isMuted) == true }

  var body: some View {
    HStack(spacing: DayViewLayout.tileSpacing) {
      if missesRoom {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(style.unavailableSymbol)
          .accessibilityHidden(true)
      }
      Text(text)
        .scaledFont(.detailMeta, weight: missesRoom ? .medium : nil)
        .foregroundStyle(style.text)
        .accessibilityIdentifier("video.audioOutput")
      picker
    }
    .frame(maxWidth: .infinity)
    .onAppear { refresh() }
    #if os(iOS)
      // Die Meldung kommt auf einem anderen Thread.
      .onReceive(
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
          .receive(on: DispatchQueue.main)
      ) { _ in refresh() }
    #else
      // Der Ausgang ändert sich selten; alle zwei Sekunden nachsehen genügt.
      .task {
        while !Task.isCancelled {
          refresh()
          try? await Task.sleep(for: .seconds(2))
        }
      }
    #endif
  }

  private var text: LocalizedStringKey {
    guard let output else { return "video.audio.unknown" }
    if missesRoom { return Self.missesRoomKey }
    return output.isBuiltIn ? Self.builtInKey : "video.audio.output \(output.name)"
  }

  #if os(iOS)
    private static let missesRoomKey: LocalizedStringKey = "video.audio.missesRoom.iPad"
    private static let builtInKey: LocalizedStringKey = "video.audio.builtIn.iPad"

    private var picker: some View {
      AudioRoutePicker(tint: UIColor(style.accent))
        .frame(width: DayViewLayout.controlHeight, height: DayViewLayout.controlHeight)
    }
  #else
    private static let missesRoomKey: LocalizedStringKey = "video.audio.missesRoom.mac"
    private static let builtInKey: LocalizedStringKey = "video.audio.builtIn.mac"

    private var picker: some View {
      VideoIconButton("video.audio.choose", systemImage: "hifispeaker") {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") { openURL(url) }
      }
    }
  #endif

  private func refresh() {
    let current = AudioOutput.current()
    if current != output { output = current }
  }
}

#if os(iOS)
  /// Auswahl des Systems für die Tonausgabe.
  ///
  /// Swift-Hinweis: `UIViewRepresentable` bettet eine UIKit-Ansicht in SwiftUI ein; für `AVRoutePickerView` gibt es keine
  /// eigene SwiftUI-Fassung. Den Tipp behandelt sie selbst.
  private struct AudioRoutePicker: UIViewRepresentable {
    let tint: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
      let view = AVRoutePickerView()
      view.prioritizesVideoDevices = false
      view.accessibilityLabel = String(localized: "video.audio.choose")
      return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {
      view.tintColor = tint
      view.activeTintColor = tint
    }
  }
#endif
