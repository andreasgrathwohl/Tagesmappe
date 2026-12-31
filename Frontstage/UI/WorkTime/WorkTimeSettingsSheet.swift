import FrontstageCore
import SwiftUI

/// Schalter je Gerät (`UserDefaults.standard`, nicht abgeglichen): wo die Arbeitszeit außerhalb der App erscheint.
enum WorkTimeDeviceSettings {
  /// Live-Aktivität auf dem Sperrbildschirm (nur iOS); Vorgabe an.
  static let liveActivityEnabledKey = "workTime.liveActivityEnabled"
  /// Uhr in der Menüleiste (nur macOS); Vorgabe an.
  static let menuBarEnabledKey = "workTime.menuBarEnabled"
}

/// Einstellungen der Arbeitszeit (FR-20.4): Wochensoll in halben Stunden, freie Arbeitstage im Jahr, Unterricht
/// aus dem Stundenplan zählen. Gilt für alle Geräte (ein abgeglichener Datensatz). Dazu ein Schalter nur für dieses
/// Gerät: Menüleiste (Mac) bzw. Sperrbildschirm und Mitteilung (iPad, iPhone); er wirkt sofort, unabhängig von „Sichern“.
struct WorkTimeSettingsSheet: View {
  let model: WorkTimeModel
  /// Am iPhone eine Seite mit Zurück statt eines Blatts (UI-37); den Rahmen stellt dann der Aufrufer.
  let isPushed: Bool

  @Environment(\.dismiss) private var dismiss
  // Swift-Hinweis: `@AppStorage` liest und schreibt einen Wert in `UserDefaults.standard` und zeichnet die Ansicht
  // bei Änderung neu; der Anfangswert gilt, solange nichts gespeichert ist.
  #if os(macOS)
    @AppStorage(WorkTimeDeviceSettings.menuBarEnabledKey) private var showsOutsideApp = true
  #else
    @AppStorage(WorkTimeDeviceSettings.liveActivityEnabledKey) private var showsOutsideApp = true
  #endif
  @State private var weeklyTargetMinutes: Int
  @State private var daysOffPerYear: Int
  @State private var countsTeaching: Bool
  /// Zuletzt geladener oder geschriebener Stand.
  @State private var saved: WorkTimeSettings

  init(model: WorkTimeModel, isPushed: Bool = false) {
    self.model = model
    self.isPushed = isPushed
    _saved = State(initialValue: model.settings)
    _weeklyTargetMinutes = State(initialValue: model.settings.weeklyTargetMinutes)
    _daysOffPerYear = State(initialValue: model.settings.daysOffPerYear)
    _countsTeaching = State(initialValue: model.settings.countsTeaching)
  }

  var body: some View {
    Group {
      if isPushed {
        // Als Seite gibt es kein „Sichern“: Jede Änderung gilt, wie in den Einstellungen des Systems. Kurz warten, damit
        // ein gedrückt gehaltener Stepper nicht jeden Schritt speichert.
        // Swift-Hinweis: `.task(id:)` bricht bei jeder Änderung ab und beginnt neu; gespeichert wird so erst nach der letzten.
        form
          .task(id: draft) {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { save() }
          }
          .onDisappear { save() }
      } else {
        NavigationStack { form }
      }
    }
    #if os(macOS)
      .frame(minWidth: 480, minHeight: 440)
    #endif
  }

  private var draft: WorkTimeSettings {
    WorkTimeSettings(
      weeklyTargetMinutes: weeklyTargetMinutes, daysOffPerYear: daysOffPerYear, countsTeaching: countsTeaching)
  }

  /// Schreibt nur eine eigene Änderung: Sonst überschriebe die offene Seite einen neueren Stand vom anderen Gerät.
  private func save() {
    guard draft != saved else { return }
    model.updateSettings(draft)
    saved = draft
  }

  private var form: some View {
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
      Section {
        #if os(macOS)
          Toggle("workTime.settings.menuBar", isOn: $showsOutsideApp)
        #else
          Toggle("workTime.settings.liveActivity", isOn: $showsOutsideApp)
            // Sofort wirksam: aus → Live-Aktivität endet, an → sie erscheint für die laufende Erfassung.
            .onChange(of: showsOutsideApp) { WorkTimeSurfaces.shared.refresh() }
        #endif
      } footer: {
        Text("workTime.settings.thisDevice.footer")
      }
      #if os(iOS)
        RemoteStartNoticeSection()
      #endif
    }
    .formStyle(.grouped)
    .navigationTitle(Text("workTime.settings"))
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if !isPushed {
        ToolbarItem(placement: .cancellationAction) {
          Button("workTime.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.save") {
            save()
            dismiss()
          }
        }
      }
    }
  }
}
