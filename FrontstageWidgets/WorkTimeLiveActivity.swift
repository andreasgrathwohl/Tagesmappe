#if os(iOS)
  import ActivityKit
  import FrontstageCore
  import SwiftUI
  import WidgetKit

  /// Live-Aktivität der laufenden Erfassung auf dem iPad-Sperrbildschirm (FR-20.7, UI-19): Tätigkeit, Klasse,
  /// „seit 14:05“, laufende Dauer und „Stoppen“. Gestartet, aktualisiert und beendet wird sie von der App
  /// (`WorkTimeLiveActivityController`); die Erweiterung zeichnet nur.
  ///
  /// Swift-Hinweis: `ActivityConfiguration` verlangt immer auch die Dynamic Island, selbst wenn das Gerät keine hat
  /// (iPad). Sie ist hier minimal: Symbol und Dauer.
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
            WorkTimeStopControl(activity: activity)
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
        WorkTimeRunningSummary(running: running, detail: .classAndSince)
          .frame(maxWidth: .infinity, alignment: .leading)
        WorkTimeStopControl(activity: WorkActivity(raw: state.activityRaw))
          .frame(maxWidth: 140)
      }
    }
  }
#endif
