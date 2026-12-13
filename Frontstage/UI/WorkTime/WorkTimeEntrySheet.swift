import FrontstageCore
import SwiftUI

/// „Nachtragen“ und Ändern eines Eintrags (FR-20.2): Tätigkeit, Beginn, Ende oder Dauer, Klasse und Fach mit
/// Vorschlägen aus dem Stundenplan, Notiz. Überschneidungen sind erlaubt, das Blatt weist darauf hin; ein Ende
/// vor dem Beginn ist nicht speicherbar. Die laufende Erfassung behält ihr leeres Ende (nur Beginn korrigieren).
struct WorkTimeEntrySheet: View {
  let model: WorkTimeModel
  /// `nil`: neuer Eintrag.
  let entry: WorkTimeEntry?

  @Environment(\.dismiss) private var dismiss
  @State private var activity: WorkActivity
  @State private var start: Date
  @State private var end: Date
  @State private var usesDuration = false
  @State private var durationMinutes: Int
  @State private var schoolClassText: String
  @State private var subjectText: String
  @State private var note: String

  /// Frischer Stand des Eintrags aus dem Modell (nach einem Abgleich), sonst der Schnappschuss beim Öffnen.
  /// Hat das andere Gerät die Erfassung inzwischen gestoppt, schreibt das Blatt kein leeres Ende zurück
  /// (Final-Review I-2); die Regel steht zusätzlich im Speicher (`saveWorkTimeEntry`).
  private var liveEntry: WorkTimeEntry? {
    guard let entry else { return nil }
    return model.entries.first { $0.id == entry.id } ?? entry
  }

  /// Die laufende Erfassung wird ohne Ende bearbeitet.
  private var isRunning: Bool { liveEntry?.isRunning ?? false }

  init(model: WorkTimeModel, entry: WorkTimeEntry?) {
    self.model = model
    self.entry = entry
    let now = Date()
    // Neuer Eintrag: die letzte volle Stunde bis jetzt, Tätigkeit wie die erste der Uhr.
    let defaultStart = entry?.start ?? now.addingTimeInterval(-3600)
    let defaultEnd = entry?.end ?? now
    _activity = State(initialValue: entry?.activity ?? model.startableActivities.first ?? .other)
    _start = State(initialValue: defaultStart)
    _end = State(initialValue: defaultEnd)
    // Im Bereich des Steppers (5 … 1440) beginnen, auch bei Einträgen über 24 Stunden.
    _durationMinutes = State(
      initialValue: min(24 * 60, max(5, Int((defaultEnd.timeIntervalSince(defaultStart) / 60).rounded()))))
    _schoolClassText = State(initialValue: entry?.schoolClassText ?? "")
    _subjectText = State(initialValue: entry?.subjectText ?? "")
    _note = State(initialValue: entry?.note ?? "")
  }

  /// Wählbare Tätigkeiten: wie die Uhr; ein vorhandener Unterrichts-Eintrag behält seine Tätigkeit.
  private var activities: [WorkActivity] {
    var result = model.startableActivities
    if let entry, !result.contains(entry.activity) {
      result.insert(entry.activity, at: 0)
    }
    return result
  }

  /// Ende, wie es gespeichert würde; die laufende Erfassung hat keins.
  private var effectiveEnd: Date? {
    if isRunning { return nil }
    return usesDuration ? start.addingTimeInterval(TimeInterval(durationMinutes * 60)) : end
  }

  /// Ende nach dem Beginn; die laufende Erfassung darf nicht in der Zukunft beginnen.
  private var isValid: Bool {
    if isRunning { return start <= Date() }
    return WorkTimeRules.isValid(start: start, end: effectiveEnd)
  }

  private var candidate: WorkTimeEntry {
    WorkTimeEntry(
      id: entry?.id ?? UUID(), start: start, end: effectiveEnd, activity: activity,
      schoolClassText: Self.cleaned(schoolClassText), subjectText: Self.cleaned(subjectText),
      note: Self.cleaned(note), origin: entry?.origin ?? .manual, createdAt: entry?.createdAt ?? Date())
  }

  private var invalidKey: LocalizedStringKey {
    isRunning ? "workTime.entry.startInFuture" : "workTime.error.endBeforeStart"
  }

  /// Derselbe Hinweis als Text für die VoiceOver-Ansage.
  private var invalidMessage: String {
    isRunning
      ? String(localized: "workTime.entry.startInFuture") : String(localized: "workTime.error.endBeforeStart")
  }

  private var titleKey: LocalizedStringKey { entry == nil ? "workTime.add" : "workTime.entry.editTitle" }

  private var overlaps: Bool {
    isValid && !WorkTimeRules.overlapping(candidate, in: model.entries, now: Date()).isEmpty
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker("workTime.entry.activity", selection: $activity) {
            ForEach(activities, id: \.self) { item in
              Text(item.title).tag(item)
            }
          }
          DatePicker(
            "workTime.entry.start", selection: $start, displayedComponents: [.date, .hourAndMinute])
          if isRunning {
            Text("workTime.entry.runningNote")
              .scaledFont(.detailMeta)
          } else {
            Picker("workTime.entry.mode", selection: $usesDuration) {
              Text("workTime.entry.mode.end").tag(false)
              Text("workTime.entry.mode.duration").tag(true)
            }
            .pickerStyle(.segmented)
            if usesDuration {
              Stepper(value: $durationMinutes, in: 5...(24 * 60), step: 5) {
                Text("workTime.entry.durationValue \(WorkTimeFormat.duration(minutes: durationMinutes))")
              }
            } else {
              DatePicker(
                "workTime.entry.end", selection: $end, displayedComponents: [.date, .hourAndMinute])
            }
          }
        } footer: {
          if !isValid {
            Label {
              Text(invalidKey)
            } icon: {
              Image(systemName: "exclamationmark.circle")
            }
          } else if overlaps {
            Label("workTime.entry.overlap", systemImage: "square.on.square")
          }
        }

        Section {
          suggestionField(
            "workTime.entry.class", text: $schoolClassText,
            suggestions: model.classSuggestions.map(\.normalized))
          suggestionField(
            "workTime.entry.subject", text: $subjectText, suggestions: model.subjectSuggestions.map(\.display))
          TextField("workTime.entry.note", text: $note, axis: .vertical)
        }
      }
      // Swift-Hinweis: Am Mac zeigt ein `Form` ohne Stil ein zweispaltiges Raster; `.grouped` entspricht dem iPad.
      .formStyle(.grouped)
      .navigationTitle(Text(titleKey))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("workTime.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.save") {
            model.save(candidate)
            dismiss()
          }
          .disabled(!isValid)
        }
      }
      // Wird die Eingabe ungültig, sagt VoiceOver den Grund an; sonst bliebe nur ein grauer „Sichern“-Knopf
      // und ein Hinweis weiter unten im Formular (HIG-Gutachten M-12).
      .onChange(of: isValid) { _, valid in
        if !valid { AccessibilityNotification.Announcement(invalidMessage).post() }
      }
      // Am anderen Gerät gestoppt, während das Blatt offen ist: das gespeicherte Ende übernehmen.
      .onChange(of: liveEntry?.end) { _, storedEnd in
        if let storedEnd { end = storedEnd }
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, minHeight: 420)
    #endif
  }

  /// Textfeld mit einem Menü der Vorschläge aus dem Stundenplan.
  private func suggestionField(_ title: LocalizedStringKey, text: Binding<String>, suggestions: [String])
    -> some View
  {
    HStack {
      TextField(title, text: text)
      if !suggestions.isEmpty {
        Menu {
          ForEach(suggestions, id: \.self) { suggestion in
            Button(suggestion) { text.wrappedValue = suggestion }
          }
        } label: {
          Label("workTime.entry.suggestions", systemImage: "list.bullet")
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
        }
        .help("workTime.entry.suggestions")
      }
    }
  }

  private static func cleaned(_ text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}
