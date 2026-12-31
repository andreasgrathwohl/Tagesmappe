#if os(iOS)
  import AppIntents
  import FrontstageCore
  import SwiftUI
  import WidgetKit

  /// Steuerelement „Arbeitszeit“ für Kontrollzentrum, Sperrbildschirm und Aktionstaste (FR-20.12): An heißt, eine
  /// Erfassung läuft. Einschalten startet die meistgenutzte Tätigkeit, Ausschalten stoppt.
  ///
  /// Swift-Hinweis: Die Aktion ist ein `SetValueIntent`; das System setzt `value` auf den gewünschten Zustand. Weil der
  /// Intent zugleich `LiveActivityIntent` ist, führt ihn das System im Prozess der App aus (ADR-0018).
  struct WorkTimeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
      StaticControlConfiguration(kind: WorkTimeControlKind.value, provider: Provider()) { state in
        ControlWidgetToggle(
          "workTime.widget.title", isOn: state.isRunning, action: SetWorkTimeRunningIntent()
        ) { isOn in
          // An und Aus unterscheiden sich auch im Symbol: Auf dem Sperrbildschirm ist nur das Symbol zu sehen.
          Label(state.activity.shortTitle, systemImage: isOn ? "stop.fill" : state.activity.systemImage)
        }
      }
      .displayName("workTime.widget.title")
      .description("workTime.control.description")
    }

    /// Laufende Tätigkeit bzw. die, die ein Tipp startet.
    struct ControlState {
      var isRunning: Bool
      var activity: WorkActivity
    }

    struct Provider: ControlValueProvider {
      var previewValue: ControlState { ControlState(isRunning: false, activity: .grading) }

      func currentValue() async throws -> ControlState {
        let snapshot = WorkTimeAppGroup().readSnapshot()
        if let running = snapshot?.running {
          return ControlState(isRunning: true, activity: WorkActivity(raw: running.activityRaw))
        }
        if let paused = snapshot?.paused(at: .now) {
          // Einschalten setzt die Pause fort.
          return ControlState(isRunning: false, activity: WorkActivity(raw: paused.activityRaw))
        }
        return ControlState(isRunning: false, activity: snapshot?.quickWorkActivities.first ?? .preparation)
      }
    }
  }
#endif
