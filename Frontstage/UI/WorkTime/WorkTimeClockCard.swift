import FrontstageCore
import SwiftUI

/// Uhr-Karte (UI-18, FR-20.2): deckend getönt wie eine Kachel. Ohne laufende Erfassung die Tätigkeiten als
/// Kapselknöpfe, mit laufender Erfassung Tätigkeit, Klasse, Beginn und die Dauer groß in Tabellenziffern.
struct WorkTimeClockCard: View {
  let model: WorkTimeModel

  @Environment(\.themeStyle) private var style
  @State private var schoolClassText: String?
  @State private var subjectText: String?
  @State private var settingEnd = false

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel) {
    self.model = model
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let running = model.running {
        runningContent(running)
      } else {
        idleContent
      }
    }
    .padding(DayViewLayout.detailPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.accentTint))
    .sheet(isPresented: $settingEnd) {
      if let running = model.running {
        WorkTimeSetEndSheet(running: running) { end in model.stop(at: end) }
      }
    }
  }

  // MARK: - Ohne laufende Erfassung

  private var idleContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Menu {
          Button("workTime.clock.noClass") { schoolClassText = nil }
          ForEach(model.classSuggestions, id: \.normalized) { item in
            Button(item.normalized) { schoolClassText = item.normalized }
          }
        } label: {
          if let schoolClassText {
            Text("workTime.clock.forClassChosen \(schoolClassText)")
          } else {
            Text("workTime.clock.forClass")
          }
        }
        .disabled(model.classSuggestions.isEmpty)
        Menu {
          Button("workTime.clock.noSubject") { subjectText = nil }
          ForEach(model.subjectSuggestions, id: \.normalized) { item in
            Button(item.display) { subjectText = item.display }
          }
        } label: {
          if let subjectText {
            Text(verbatim: subjectText)
          } else {
            Text("workTime.clock.subject")
          }
        }
        .disabled(model.subjectSuggestions.isEmpty)
      }
      .scaledFont(.action)
      .tint(style.accent)

      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 220), spacing: 8, alignment: .leading)],
        alignment: .leading, spacing: 8
      ) {
        ForEach(model.startableActivities, id: \.self) { activity in
          Button {
            model.start(activity, schoolClassText: schoolClassText, subjectText: subjectText)
            schoolClassText = nil
            subjectText = nil
          } label: {
            Label {
              Text(activity.title)
            } icon: {
              Image(systemName: "play.fill")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
          }
          .buttonStyle(OnTintCapsuleButtonStyle())
          .accessibilityLabel(Text("workTime.clock.start \(activity.titleText)"))
        }
      }
    }
  }

  // MARK: - Laufende Erfassung

  private func runningContent(_ running: WorkTimeEntry) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 8) {
            Circle()
              .fill(running.activity.color(style))
              .frame(width: 10, height: 10)
              .accessibilityHidden(true)
            Text(running.activity.title)
              .scaledFont(.materialName)
          }
          if let detail = Self.detail(running) {
            Text(verbatim: detail)
              .scaledFont(.detailMeta)
          }
          Text("workTime.clock.since \(WorkTimeFormat.time(running.start))")
            .scaledFont(.detailMeta)
            .monospacedDigit()
          // Swift-Hinweis: `TimelineView(.periodic(from:by:))` zeichnet seinen Inhalt jede Sekunde neu, ohne Timer
          // im Modell; `context.date` ist der Zeitpunkt des jeweiligen Takts.
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: WorkTimeFormat.clock(seconds: running.duration(now: context.date)))
              .scaledFont(.detailTitle)
              .monospacedDigit()
              .accessibilityLabel(Text("workTime.clock.durationLabel"))
              .accessibilityValue(
                Text(verbatim: WorkTimeFormat.duration(minutes: Int(running.duration(now: context.date) / 60))))
          }
        }
        Spacer(minLength: 0)
        Button {
          model.stop()
        } label: {
          Label("workTime.stop", systemImage: "stop.fill")
        }
        .buttonStyle(FilledCapsuleButtonStyle())
      }

      // „Vergessen?“ ab 10 Stunden Laufzeit; nichts wird automatisch beendet.
      TimelineView(.periodic(from: .now, by: 60)) { context in
        if WorkTimeRules.isProbablyForgotten(running, now: context.date) {
          HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
              .foregroundStyle(style.unavailableSymbol)
              .accessibilityHidden(true)
            Text(
              "workTime.clock.forgotten \(WorkTimeFormat.duration(minutes: Int(running.duration(now: context.date) / 60)))"
            )
            .scaledFont(.detailMeta)
            Button("workTime.clock.setEnd") { settingEnd = true }
              .buttonStyle(OnTintCapsuleButtonStyle())
          }
        }
      }

      let others = model.startableActivities.filter { $0 != running.activity }
      Menu {
        ForEach(others, id: \.self) { activity in
          Button(activity.title) {
            model.start(
              activity, schoolClassText: running.schoolClassText, subjectText: running.subjectText)
          }
        }
      } label: {
        Text("workTime.clock.switchTo")
      }
      .scaledFont(.action)
      .tint(style.accent)
    }
  }

  /// „8b · Deutsch“; `nil` ohne Klasse und Fach.
  private static func detail(_ entry: WorkTimeEntry) -> String? {
    let parts = [entry.schoolClassText, entry.subjectText].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }
}

/// Gefüllte Kapsel für „Stoppen“ (UI-18): Akzent als Fläche, Wort im Grundton; mindestens 44 pt hoch.
private struct FilledCapsuleButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    FilledBody(configuration: configuration)
  }

  private struct FilledBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.themeStyle) private var style

    var body: some View {
      configuration.label
        .scaledFont(.action)
        .foregroundStyle(style.background)
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(Capsule().fill(style.accent))
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
  }
}

/// Kapsel auf der getönten Karte: eine getönte Kapsel verschwände auf der gleich getönten Fläche, deshalb im
/// Grundton mit Beschriftung in Akzent (sonst wie `CapsuleActionButtonStyle`).
private struct OnTintCapsuleButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    OnTintBody(configuration: configuration)
  }

  private struct OnTintBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.themeStyle) private var style

    var body: some View {
      configuration.label
        .scaledFont(.action)
        .foregroundStyle(style.accent)
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(Capsule().fill(style.background))
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
  }
}

/// „Ende festlegen …“ für eine vergessene Erfassung: Datum und Uhrzeit zwischen Beginn und jetzt.
private struct WorkTimeSetEndSheet: View {
  let running: WorkTimeEntry
  let onSave: (Date) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var end: Date

  init(running: WorkTimeEntry, onSave: @escaping (Date) -> Void) {
    self.running = running
    self.onSave = onSave
    // Vorschlag: acht Stunden nach dem Beginn, höchstens jetzt.
    _end = State(initialValue: min(running.start.addingTimeInterval(8 * 3600), Date()))
  }

  var body: some View {
    NavigationStack {
      Form {
        DatePicker(
          "workTime.entry.end", selection: $end, in: running.start...max(running.start, Date()),
          displayedComponents: [.date, .hourAndMinute])
      }
      .navigationTitle(Text("workTime.clock.setEnd"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("workTime.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.save") {
            onSave(end)
            dismiss()
          }
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 360, minHeight: 200)
    #endif
  }
}
