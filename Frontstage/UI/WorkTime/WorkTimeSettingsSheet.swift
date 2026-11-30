import FrontstageCore
import SwiftUI

/// Einstellungen der Arbeitszeit (FR-20.4): Wochensoll in halben Stunden, freie Arbeitstage im Jahr, Unterricht
/// aus dem Stundenplan zählen. Gilt für alle Geräte (ein abgeglichener Datensatz).
struct WorkTimeSettingsSheet: View {
  let model: WorkTimeModel

  @Environment(\.dismiss) private var dismiss
  @State private var weeklyTargetMinutes: Int
  @State private var daysOffPerYear: Int
  @State private var countsTeaching: Bool

  init(model: WorkTimeModel) {
    self.model = model
    _weeklyTargetMinutes = State(initialValue: model.settings.weeklyTargetMinutes)
    _daysOffPerYear = State(initialValue: model.settings.daysOffPerYear)
    _countsTeaching = State(initialValue: model.settings.countsTeaching)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Stepper(value: $weeklyTargetMinutes, in: 30...(80 * 60), step: 30) {
            Text("workTime.settings.weeklyTarget \(WorkTimeFormat.duration(minutes: weeklyTargetMinutes))")
              .monospacedDigit()
          }
          Stepper(value: $daysOffPerYear, in: 0...200) {
            Text("workTime.settings.daysOff \(daysOffPerYear)")
              .monospacedDigit()
          }
        } footer: {
          Text("workTime.settings.daysOff.footer")
        }
        Section {
          Toggle("workTime.settings.countsTeaching", isOn: $countsTeaching)
        } footer: {
          Text("workTime.settings.countsTeaching.footer")
        }
      }
      .navigationTitle(Text("workTime.settings"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("workTime.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.save") {
            model.updateSettings(
              WorkTimeSettings(
                weeklyTargetMinutes: weeklyTargetMinutes, daysOffPerYear: daysOffPerYear,
                countsTeaching: countsTeaching))
            dismiss()
          }
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, minHeight: 320)
    #endif
  }
}
