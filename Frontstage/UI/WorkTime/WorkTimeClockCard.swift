import FrontstageCore
import SwiftUI

/// Uhr-Karte (UI-18, FR-20.2): deckend getönt wie eine Kachel. Ohne laufende Erfassung die Tätigkeiten als
/// Kapselknöpfe, mit laufender Erfassung Tätigkeit, Klasse, Beginn und die Dauer groß in Tabellenziffern.
struct WorkTimeClockCard: View {
  let model: WorkTimeModel
  /// Alle Tätigkeiten als gleich breite Kacheln mit Symbol statt als Kapseln: am iPhone (UI-33) und am Mac (UI-42).
  let compact: Bool

  /// Vorgabe je Plattform: Am Mac waren die Kapseln verschieden breit und standen als Flattersatz im Raster.
  static var usesTiles: Bool {
    #if os(macOS)
      true
    #else
      false
    #endif
  }

  @Environment(\.themeStyle) private var style
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Mindestbreite einer Spalte der Start-Knöpfe; wächst mit der Schrift, damit lange Tätigkeiten umbrechen
  /// statt gekürzt zu werden (HIG-Gutachten I-4).
  @ScaledMetric(relativeTo: .body) private var activityColumnWidth: CGFloat = 220
  @State private var schoolClassText: String?
  @State private var subjectText: String?
  /// Die vergessene Erfassung, für die „Ende festlegen …“ offen ist. Festgehalten beim Öffnen, damit eine
  /// inzwischen per Abgleich gekommene neuere Erfassung nicht an ihre Stelle tritt (Final-Review M-2).
  @State private var forgottenEntry: WorkTimeEntry?
  /// Die laufende Erfassung, deren Beginn, Tätigkeit, Klasse oder Fach gerade geändert wird.
  @State private var editedEntry: WorkTimeEntry?

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel, compact: Bool = WorkTimeClockCard.usesTiles) {
    self.model = model
    self.compact = compact
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let session = model.session {
        sessionContent(session)
      } else {
        idleContent
      }
    }
    .padding(DayViewLayout.detailPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.accentTint))
    .sheet(item: $forgottenEntry) { entry in
      WorkTimeSetEndSheet(running: entry) { end in model.stop(id: entry.id, at: end) }
    }
    .sheet(item: $editedEntry) { entry in
      WorkTimeEntrySheet(model: model, entry: entry)
    }
  }

  // MARK: - Ohne laufende Erfassung

  private var idleContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Ohne Vorschläge aus dem Stundenplan entfällt das Menü, statt deaktiviert und unerklärt dazustehen.
      if !model.classSuggestions.isEmpty || !model.subjectSuggestions.isEmpty {
        // Swift-Hinweis: `ViewThatFits` nimmt die erste Variante, die in die Breite passt – bei großer Schrift
        // stehen die Menüs untereinander.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 16) { choiceMenus }
          VStack(alignment: .leading, spacing: 0) { choiceMenus }
        }
        .scaledFont(.action)
        .tint(style.accent)
      }

      if compact {
        ActivityTileGrid(
          activities: model.startableActivities, fill: style.background,
          accessibilityLabel: { Text("workTime.clock.start \($0.titleText)") },
          action: { start($0) })
      } else {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: activityColumnWidth), spacing: 8, alignment: .leading)],
          alignment: .leading, spacing: 8
        ) {
          ForEach(model.startableActivities, id: \.self) { activity in
            Button {
              start(activity)
            } label: {
              Label {
                Text(activity.title)
                  .multilineTextAlignment(.leading)
                  .fixedSize(horizontal: false, vertical: true)
              } icon: {
                Image(systemName: "play.fill")
              }
            }
            .buttonStyle(OnTintCapsuleButtonStyle())
            .accessibilityLabel(Text("workTime.clock.start \(activity.titleText)"))
            // Die Sprachsteuerung hört auf das sichtbare Wort und auf den vollen Namen.
            .accessibilityInputLabels([Text(activity.shortTitle), Text(activity.title)])
          }
        }
      }
    }
  }

  private func start(_ activity: WorkActivity) {
    model.start(activity, schoolClassText: schoolClassText, subjectText: subjectText)
    schoolClassText = nil
    subjectText = nil
  }

  /// „Für Klasse …“ und „Fach …“ als Pop-up-Knöpfe: aktuelle Wahl, Chevron, 44 pt Trefferfläche (HIG-Gutachten I-3).
  @ViewBuilder private var choiceMenus: some View {
    if !model.classSuggestions.isEmpty {
      Menu {
        Button("workTime.clock.noClass") { schoolClassText = nil }
        ForEach(model.classSuggestions, id: \.normalized) { item in
          Button(item.normalized) { schoolClassText = item.normalized }
        }
      } label: {
        if let schoolClassText {
          WorkTimePopUpLabel(text: Text("workTime.clock.forClassChosen \(schoolClassText)"))
        } else {
          WorkTimePopUpLabel(text: Text("workTime.clock.forClass"))
        }
      }
    }
    if !model.subjectSuggestions.isEmpty {
      Menu {
        Button("workTime.clock.noSubject") { subjectText = nil }
        ForEach(model.subjectSuggestions, id: \.normalized) { item in
          Button(item.display) { subjectText = item.display }
        }
      } label: {
        if let subjectText {
          WorkTimePopUpLabel(text: Text(verbatim: subjectText))
        } else {
          WorkTimePopUpLabel(text: Text("workTime.clock.subject"))
        }
      }
    }
  }

  // MARK: - Laufende oder pausierte Erfassung

  private func sessionContent(_ session: WorkTimeSession) -> some View {
    let running = session.current
    let isPaused = !running.isRunning
    // Bei Bedienungshilfe-Größen steht „Stoppen“ unter der Dauer statt daneben (HIG-Gutachten I-1).
    // Swift-Hinweis: `AnyLayout` wechselt zwischen zwei Layouts, ohne die Kinder neu anzulegen.
    let isWide = !dynamicTypeSize.isAccessibilitySize
    let layout =
      isWide
      ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
    return VStack(alignment: .leading, spacing: 12) {
      layout {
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
          sinceText(session)
            .scaledFont(.detailMeta)
            .monospacedDigit()
          if isPaused { pausedLine(running) }
          // Swift-Hinweis: `TimelineView(.periodic(from:by:))` zeichnet seinen Inhalt jede Sekunde neu, ohne Timer
          // im Modell; `context.date` ist der Zeitpunkt des jeweiligen Takts.
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: WorkTimeFormat.clock(seconds: session.workedSeconds(now: context.date)))
              .scaledFont(.detailTitle)
              .monospacedDigit()
              // Zahlenübergang (UI-28.11): Die Ziffern rollen statt zu springen. Swift-Hinweis:
              // `.contentTransition(.numericText())` wirkt nur in einer Animation; `.animation(_:value:)` liefert sie
              // je neuer Sekunde. Bei „Bewegung reduzieren“ keine Animation, die Zahl wechselt still.
              .contentTransition(.numericText())
              .animation(
                reduceMotion ? nil : .snappy(duration: 0.3), value: Int(session.workedSeconds(now: context.date)))
              .lineLimit(1)
              .minimumScaleFactor(0.5)
              .accessibilityLabel(Text("workTime.clock.durationLabel"))
              .accessibilityValue(
                Text(verbatim: WorkTimeFormat.duration(minutes: Int(session.workedSeconds(now: context.date) / 60))))
              // Ändert sich jede Sekunde: VoiceOver liest den Wert dann nicht bei jedem Neuzeichnen vor.
              .accessibilityAddTraits(.updatesFrequently)
          }
        }
        if isWide { Spacer(minLength: 0) }
        sessionButtons(running)
      }

      // „Vergessen?“ ab 10 Stunden Laufzeit; nichts wird automatisch beendet.
      TimelineView(.periodic(from: .now, by: 60)) { context in
        if WorkTimeRules.isProbablyForgotten(running, now: context.date) {
          forgottenRow(running, minutes: Int(running.duration(now: context.date) / 60))
        }
      }

      ViewThatFits(in: .horizontal) {
        HStack(spacing: 24) { runningActions(running) }
        VStack(alignment: .leading, spacing: 0) { runningActions(running) }
      }
      .scaledFont(.action)
      .tint(style.accent)
    }
    // Die Karte als Behälter mit eigener Beschriftung: „Läuft: Korrektur, seit 14:05“ (HIG-Gutachten I-2).
    .accessibilityElement(children: .contain)
    .accessibilityLabel(
      isPaused
        ? Text("workTime.clock.pausedLabel \(running.activity.titleText) \(WorkTimeFormat.time(running.end ?? running.start))")
        : Text("workTime.clock.runningLabel \(running.activity.titleText) \(WorkTimeFormat.time(session.start))"))
  }

  /// „seit 14:05“, nach einer Pause „seit 14:05, davon 15 Min. Pause“.
  private func sinceText(_ session: WorkTimeSession) -> Text {
    let start = WorkTimeFormat.time(session.start)
    let pause = Int((session.pauseSeconds / 60).rounded())
    guard pause > 0 else { return Text("workTime.clock.since \(start)") }
    return Text("workTime.clock.sinceWithPause \(start) \(WorkTimeFormat.duration(minutes: pause))")
  }

  /// „Pausiert seit 14:50 · 12 Min.“
  private func pausedLine(_ paused: WorkTimeEntry) -> some View {
    let start = paused.end ?? paused.start
    return TimelineView(.periodic(from: .now, by: 60)) { context in
      let minutes = max(0, Int(context.date.timeIntervalSince(start) / 60))
      Label {
        Text("workTime.clock.pausedSince \(WorkTimeFormat.time(start)) \(WorkTimeFormat.duration(minutes: minutes))")
          .fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: "pause.fill")
      }
      .scaledFont(.action)
      .monospacedDigit()
    }
  }

  /// Läuft: „Stoppen“ und darunter „Pausieren“; pausiert: „Fortsetzen“ und darunter „Stoppen“. Beide gleich breit.
  ///
  /// Swift-Hinweis: `fixedSize(horizontal:)` macht den Stapel so breit wie den breiteren Knopf, `maxWidth: .infinity`
  /// füllt den schmaleren bis dorthin auf.
  private func sessionButtons(_ entry: WorkTimeEntry) -> some View {
    let name = entry.activity.titleText
    let stop = Button {
      model.stop()
    } label: {
      Label("workTime.stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
    }
    .accessibilityLabel(Text("workTime.stop.named \(name)"))
    return VStack(spacing: 8) {
      if entry.isRunning {
        stop.buttonStyle(FilledCapsuleButtonStyle())
        Button {
          model.pause()
        } label: {
          Label("workTime.pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(OnTintCapsuleButtonStyle())
        .accessibilityLabel(Text("workTime.pause.named \(name)"))
      } else {
        Button {
          model.resume()
        } label: {
          Label("workTime.resume", systemImage: "play.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(FilledCapsuleButtonStyle())
        .accessibilityLabel(Text("workTime.resume.named \(name)"))
        stop.buttonStyle(OnTintCapsuleButtonStyle())
      }
    }
    .fixedSize(horizontal: true, vertical: false)
  }

  /// „Wechseln zu“ beginnt eine neue Erfassung, „Ändern …“ berichtigt die laufende (FR-20.1).
  @ViewBuilder private func runningActions(_ running: WorkTimeEntry) -> some View {
    Menu {
      ForEach(model.startableActivities.filter { $0 != running.activity }, id: \.self) { activity in
        Button(activity.title) {
          model.start(activity, schoolClassText: running.schoolClassText, subjectText: running.subjectText)
        }
      }
    } label: {
      WorkTimePopUpLabel(text: Text("workTime.clock.switchTo"))
    }
    Button {
      editedEntry = running
    } label: {
      Text("workTime.clock.edit")
        .frame(minHeight: DayViewLayout.controlHeight)
        .contentShape(Rectangle())
    }
    #if os(macOS)
      .buttonStyle(.borderless)
    #endif
    .accessibilityLabel(Text("workTime.clock.edit.named \(running.activity.titleText)"))
  }

  /// „Läuft seit … – vergessen?“ mit „Ende festlegen …“; bei großer Schrift untereinander (HIG-Gutachten M-11).
  private func forgottenRow(_ running: WorkTimeEntry, minutes: Int) -> some View {
    let message = HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(style.unavailableSymbol)
        .accessibilityHidden(true)
      Text("workTime.clock.forgotten \(WorkTimeFormat.duration(minutes: minutes))")
        .scaledFont(.detailMeta)
        .fixedSize(horizontal: false, vertical: true)
    }
    let button = Button("workTime.clock.setEnd") { forgottenEntry = running }
      .buttonStyle(OnTintCapsuleButtonStyle())
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) {
        message
        button
      }
      VStack(alignment: .leading, spacing: 8) {
        message
        button
      }
    }
  }

  /// „8b · Deutsch“; `nil` ohne Klasse und Fach.
  private static func detail(_ entry: WorkTimeEntry) -> String? {
    let parts = [entry.schoolClassText, entry.subjectText].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }
}

/// Beschriftung eines Pop-up-Menüs: Text mit `chevron.up.chevron.down`, mindestens 44 pt hoch. Am Mac nur der Text: Dort
/// zeichnet das System den Pop-up-Knopf samt Pfeil selbst.
struct WorkTimePopUpLabel: View {
  let text: Text

  var body: some View {
    HStack(spacing: 4) {
      text
      #if os(iOS)
        Image(systemName: "chevron.up.chevron.down")
          .imageScale(.small)
          .accessibilityHidden(true)
      #endif
    }
    .frame(minHeight: DayViewLayout.controlHeight)
    .contentShape(Rectangle())
  }
}

/// Gefüllte Kapsel für „Stoppen“ (UI-18): Akzent als Fläche, Wort im Grundton; mindestens 44 pt hoch.
struct FilledCapsuleButtonStyle: ButtonStyle {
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
        .frame(minHeight: DayViewLayout.controlHeight)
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
        .padding(.vertical, 8)
        .frame(minHeight: DayViewLayout.controlHeight)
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
      .formStyle(.grouped)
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
      .frame(minWidth: 420, minHeight: 220)
    #endif
  }
}
