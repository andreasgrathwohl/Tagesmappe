import FrontstageCore
import SwiftUI

/// Oberfläche der nicht bedienbaren Szene des Zweitbildschirms: zeigt nur an, nimmt keine Eingabe an.
struct SecondScreenRootView: View {
  let state: SecondScreenState
  @Environment(DataStore.self) private var store: DataStore?
  /// Optional wie `store`: Die Ansicht steckt auch als Vorschau in Leiste, Regieansicht und Mac-Bühne und wird in
  /// Tests gerendert; fehlt das Objekt in der Umgebung, bricht ein nicht optionales `@Environment` zur Laufzeit ab.
  @Environment(LessonSessionState.self) private var session: LessonSessionState?
  @Environment(\.isSecondScreenOutput) private var isOutput

  var body: some View {
    ZStack {
      content
      if state.content != .dark, !showsYouTube {
        ClassScreenOverlay(isProminent: showsClassScreen)
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .background { lessonReporter }
  }

  /// Meldet die laufende Stunde jede Minute, solange ein Bildschirm verbunden ist – auch bei Sitzplan und „Dunkel“, wo
  /// kein Klassenbildschirm sie meldet. So schließt ein Stundenwechsel den Sitzplan der vorigen Klasse auch dann, wenn
  /// am Tablet keine Smartboard-Leiste offen ist (FR-22.6). In der Vorschau (`SecondScreenPreview`) meldet er auch ohne
  /// verbundenen Bildschirm aus dem Hauptfenster; das schadet nicht: gleiche Quelle (`RunningLesson.key`) wie
  /// `ClassroomControls`, und dieselbe Stunde erneut zu melden ändert nichts.
  ///
  /// Swift-Hinweis: wie in `ClassroomControls` – `TimelineView(.everyMinute)` zeichnet zu jeder vollen Minute neu,
  /// `.onChange(…, initial: true)` läuft außerhalb des Zeichnens und darf daher Zustand ändern.
  private var lessonReporter: some View {
    TimelineView(.everyMinute) { context in
      Color.clear
        .onChange(of: runningKey(at: context.date), initial: true) { _, key in
          session?.lessonDidChange(to: key)
        }
        .onChange(of: CalendarDay(context.date, calendar: .current), initial: true) { _, day in
          session?.dayDidChange(to: day)
        }
    }
    .accessibilityHidden(true)
  }

  private func runningKey(at date: Date) -> LessonKey? {
    store.flatMap { RunningLesson.key(in: $0, at: date) }
  }

  /// Ob der Klassenbildschirm zu sehen ist (auch als Rückfall ohne Material); dann steht die Restzeit groß darauf.
  private var showsClassScreen: Bool {
    switch state.content {
    case .classScreen: true
    case .material: state.video == nil && state.material == nil
    case .board, .seatingPlan, .dark: false
    }
  }

  /// Ein YouTube-Video ist zu sehen. Darüber darf nichts liegen; der Timer steht dann darunter (`YouTubeClassView`).
  private var showsYouTube: Bool { state.content == .material && state.video is YouTubePlaybackModel }

  @ViewBuilder private var content: some View {
    switch state.content {
    case .classScreen:
      ClassScreenView()
    case .material:
      // Ohne Material nie eine leere Fläche: dann der Klassenbildschirm.
      if let youTube = state.video as? YouTubePlaybackModel {
        YouTubeClassView(model: youTube, isOutput: isOutput)
      } else if let video = state.video {
        VideoSurface(model: video, isPrimary: isOutput)
      } else if let material = state.material {
        PDFDisplayView(
          documentData: material.documentData, pageIndex: material.pageIndex,
          drawing: material.drawings[material.pageIndex], visibleRect: material.visibleRect)
      } else {
        ClassScreenView()
      }
    case .board:
      BoardView()
    case .seatingPlan:
      SeatingPlanScreenView(display: state.seatingDisplay)
    case .dark:
      Color.black
    }
  }
}

/// YouTube-Video für die Klasse (FR-26): Läuft ein Timer, wird der Player kleiner, und die Restzeit steht in einem
/// Streifen darunter. Der Timer gehört zum Kauf (FR-13), das Video nicht.
private struct YouTubeClassView: View {
  let model: YouTubePlaybackModel
  let isOutput: Bool

  @Environment(Unlock.self) private var unlock
  @Environment(LessonSessionState.self) private var session

  var body: some View {
    GeometryReader { proxy in
      // Swift-Hinweis: Im `VStack` teilen sich beide den Platz; anders als im `ZStack` können sie sich nicht überdecken.
      VStack(spacing: 0) {
        VideoSurface(model: model, isPrimary: isOutput, isPreview: !isOutput)
        if unlock.isUnlocked, session.timer.state != .idle {
          PhaseTimerStrip(
            unit: CGFloat(ClassScreenMetrics.unit(width: Double(proxy.size.width), height: Double(proxy.size.height))))
        }
      }
    }
  }
}
