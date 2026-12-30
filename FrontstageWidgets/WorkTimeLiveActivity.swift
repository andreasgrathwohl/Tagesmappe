#if os(iOS)
  import ActivityKit
  import AppIntents
  import FrontstageCore
  import SwiftUI
  import WidgetKit

  /// Live-Aktivität der laufenden Erfassung auf dem Sperrbildschirm und in der Dynamic Island (FR-20.7,
  /// UI-19): Tätigkeit, Klasse, „seit 14:05“, laufende Dauer und „Stoppen“; bei einem Korrekturstapel dazu
  /// „Heft fertig“. Gestartet, aktualisiert und beendet wird sie von der App (`WorkTimeLiveActivityController`); die Erweiterung zeichnet nur.
  ///
  /// Swift-Hinweis: `ActivityConfiguration` verlangt immer auch die Dynamic Island, selbst wenn das Gerät keine hat
  /// (iPad). Eingeklappt zeigt sie Symbol und Dauer.
  struct WorkTimeLiveActivity: Widget {
    var body: some WidgetConfiguration {
      ActivityConfiguration(for: WorkTimeActivityAttributes.self) { context in
        WorkTimeLiveActivityView(state: context.state)
          .padding(16)
          .widgetURL(WorkTimeURL.url(for: .show))
      } dynamicIsland: { context in
        let activity = WorkActivity(raw: context.state.activityRaw)
        return DynamicIsland {
          DynamicIslandExpandedRegion(.leading) {
            Label(activity.shortTitle, systemImage: activity.systemImage)
              .font(.subheadline.weight(.semibold))
              .lineLimit(1)
              .accessibilityLabel(Text(activity.title))
          }
          DynamicIslandExpandedRegion(.trailing) {
            WorkTimeSessionClock(session: context.state.session)
              .font(.title3.weight(.semibold))
              .frame(maxWidth: 96, alignment: .trailing)
          }
          DynamicIslandExpandedRegion(.bottom) {
            VStack(alignment: .leading, spacing: 6) {
              WorkTimeStackProgress(state: context.state)
              WorkTimeLiveActivityControls(state: context.state)
            }
          }
        } compactLeading: {
          Image(systemName: activity.systemImage)
            .accessibilityLabel(Text(activity.title))
        } compactTrailing: {
          WorkTimeSessionClock(session: context.state.session)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: 56)
        } minimal: {
          Image(systemName: context.state.pausedAt == nil ? activity.systemImage : "pause.fill")
            .accessibilityLabel(Text(activity.title))
        }
      }
    }
  }

  extension WorkTimeActivityAttributes.ContentState {
    /// Dieselben Werte in der Form, die Widget und Live-Aktivität gemeinsam zeichnen. Die Kennung braucht die Ansicht nicht.
    var session: WorkTimeSnapshot.Running {
      WorkTimeSnapshot.Running(
        id: UUID(), activityRaw: activityRaw, start: start, schoolClassText: schoolClassText,
        sessionStart: sessionStart, earlierSeconds: earlierSeconds, pausedAt: pausedAt)
    }
  }

  /// Sperrbildschirm: dieselbe Anordnung wie im Widget (Tätigkeit, Dauer, Klasse und Beginn), rechts „Stoppen“. Mit
  /// einem Korrekturstapel stehen „Heft fertig“ und „Stoppen“ als eigene Zeile darunter: Übereinander träfe der häufige
  /// Tipp leicht den folgenreichen.
  struct WorkTimeLiveActivityView: View {
    let state: WorkTimeActivityAttributes.ContentState

    var body: some View {
      if state.stackTotal == nil {
        HStack(alignment: .center, spacing: 16) {
          summary
          WorkTimeLiveActivityControls(state: state)
            .frame(maxWidth: 160)
        }
      } else {
        VStack(alignment: .leading, spacing: 8) {
          HStack(alignment: .top, spacing: 16) {
            summary
            WorkTimeStackProgress(state: state)
          }
          WorkTimeLiveActivityControls(state: state)
        }
      }
    }

    private var summary: some View {
      WorkTimeRunningSummary(running: state.session, detail: .classAndSince, usesShortTitle: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// „Heft fertig“ (falls ein Stapel läuft) und „Stoppen“ nebeneinander; gefüllt ist die häufigere Aktion.
  struct WorkTimeLiveActivityControls: View {
    let state: WorkTimeActivityAttributes.ContentState

    private var countsPapers: Bool {
      guard let done = state.stackDone, let total = state.stackTotal else { return false }
      return done < total
    }

    var body: some View {
      HStack(spacing: 12) {
        // In der Pause wird nicht gezählt; „Heft fertig“ fehlt dann.
        if countsPapers, state.pausedAt == nil { WorkTimeGradedControl() }
        WorkTimeSessionControls(session: state.session, prominent: !countsPapers)
      }
    }
  }

  /// „12 von 28 Heften“, wenn die Erfassung zu einem Korrekturstapel gehört (FR-20.11); sonst nichts.
  struct WorkTimeStackProgress: View {
    let state: WorkTimeActivityAttributes.ContentState

    var body: some View {
      if let done = state.stackDone, let total = state.stackTotal {
        Text("stack.progress \(done) \(total)")
          .font(.caption.weight(.semibold))
          .monospacedDigit()
          .lineLimit(1)
      }
    }
  }

  /// Knopf „Heft fertig“.
  struct WorkTimeGradedControl: View {
    var body: some View {
      Button(intent: MarkGradedIntent()) {
        Label("stack.markDone", systemImage: "checkmark")
          .modifier(WorkTimeCapsule(prominent: true))
      }
      .buttonStyle(.plain)
    }
  }
#endif
