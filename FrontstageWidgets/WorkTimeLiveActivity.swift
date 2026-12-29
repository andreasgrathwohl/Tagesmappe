#if os(iOS)
  import ActivityKit
  import AppIntents
  import FrontstageCore
  import SwiftUI
  import WidgetKit

  /// Live-Aktivität der laufenden Erfassung auf dem Sperrbildschirm und in der Dynamic Island (FR-20.7,
  /// UI-19): Tätigkeit, Klasse, „seit 14:05“, laufende Dauer und „Stoppen“; bei einem Korrekturstapel dazu „Heft fertig“. Gestartet, aktualisiert und beendet wird sie von der App
  /// (`WorkTimeLiveActivityController`); die Erweiterung zeichnet nur.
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
            Label(activity.title, systemImage: activity.systemImage)
              .font(.subheadline.weight(.semibold))
              .lineLimit(1)
          }
          DynamicIslandExpandedRegion(.trailing) {
            WorkTimeRunningTimer(start: context.state.start)
              .font(.title3.weight(.semibold))
              .frame(maxWidth: 96, alignment: .trailing)
          }
          DynamicIslandExpandedRegion(.bottom) {
            VStack(alignment: .leading, spacing: 6) {
              WorkTimeStackProgress(state: context.state)
              HStack(spacing: 8) {
                WorkTimeGradedControl(state: context.state)
                WorkTimeStopControl(activity: activity)
              }
            }
          }
        } compactLeading: {
          Image(systemName: activity.systemImage)
            .accessibilityLabel(Text(activity.title))
        } compactTrailing: {
          WorkTimeRunningTimer(start: context.state.start)
            .frame(maxWidth: 56)
        } minimal: {
          Image(systemName: "clock")
            .accessibilityLabel(Text("workTime.widget.title"))
        }
      }
    }
  }

  /// Sperrbildschirm: dieselbe Anordnung wie im Widget (Tätigkeit, Dauer, Klasse und Beginn), rechts „Stoppen“.
  struct WorkTimeLiveActivityView: View {
    let state: WorkTimeActivityAttributes.ContentState

    private var running: WorkTimeSnapshot.Running {
      // Die Kennung braucht die Ansicht nicht; die Zusammenfassung erwartet nur Tätigkeit, Beginn und Klasse.
      WorkTimeSnapshot.Running(
        id: UUID(), activityRaw: state.activityRaw, start: state.start, schoolClassText: state.schoolClassText)
    }

    var body: some View {
      HStack(alignment: .center, spacing: 16) {
        VStack(alignment: .leading, spacing: 2) {
          WorkTimeRunningSummary(running: running, detail: .classAndSince)
          WorkTimeStackProgress(state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(spacing: 8) {
          WorkTimeGradedControl(state: state)
          WorkTimeStopControl(activity: WorkActivity(raw: state.activityRaw))
        }
        .frame(maxWidth: 140)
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

  /// Knopf „Heft fertig“; entfällt ohne Stapel und nach dem letzten Heft.
  struct WorkTimeGradedControl: View {
    let state: WorkTimeActivityAttributes.ContentState

    var body: some View {
      if let done = state.stackDone, let total = state.stackTotal, done < total {
        Button(intent: MarkGradedIntent()) {
          Label("stack.markDone", systemImage: "checkmark")
            .modifier(WorkTimeCapsule(prominent: false))
        }
        .buttonStyle(.plain)
      }
    }
  }
#endif
