import FrontstageCore
import SwiftUI

/// Uhr-Karte (UI-18, FR-20.2): deckend getönt wie eine Kachel. Ohne laufende Erfassung die Tätigkeiten als
/// Kapselknöpfe, mit laufender Erfassung Tätigkeit, Klasse, Beginn und die Dauer groß in Tabellenziffern.
struct WorkTimeClockCard: View {
  let model: WorkTimeModel
  /// iPhone (UI-32): nur die drei meistgenutzten Tätigkeiten als Knöpfe, der Rest unter „Andere“.
  let compact: Bool

  @Environment(\.themeStyle) private var style
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Mindestbreite einer Spalte der Start-Knöpfe; wächst mit der Schrift, damit lange Tätigkeiten umbrechen
  /// statt gekürzt zu werden (HIG-Gutachten I-4).
  @ScaledMetric(relativeTo: .body) private var activityColumnWidth: CGFloat = 220
  @ScaledMetric(relativeTo: .body) private var compactColumnWidth: CGFloat = 130
  @State private var schoolClassText: String?
  @State private var subjectText: String?
  /// Die vergessene Erfassung, für die „Ende festlegen …“ offen ist. Festgehalten beim Öffnen, damit eine
  /// inzwischen per Abgleich gekommene neuere Erfassung nicht an ihre Stelle tritt (Final-Review M-2).
  @State private var forgottenEntry: WorkTimeEntry?

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel, compact: Bool = false) {
    self.model = model
    self.compact = compact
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
    .sheet(item: $forgottenEntry) { entry in
      WorkTimeSetEndSheet(running: entry) { end in model.stop(id: entry.id, at: end) }
    }
  }

  // MARK: - Ohne laufende Erfassung

  private var idleContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      if compact {
        Text("phone.clock.title")
          .scaledFont(.materialName)
          .accessibilityAddTraits(.isHeader)
      }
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

      LazyVGrid(columns: activityColumns, alignment: .leading, spacing: 8) {
        ForEach(shownActivities, id: \.self) { activity in
          Button {
            start(activity)
          } label: {
            if compact {
              // Ohne Symbol: Zwei Spalten am iPhone lassen dem Wort sonst zu wenig Platz.
              Text(activity.shortTitle).frame(maxWidth: .infinity)
            } else {
              Label {
                Text(activity.title)
                  .multilineTextAlignment(.leading)
                  .fixedSize(horizontal: false, vertical: true)
              } icon: {
                Image(systemName: "play.fill")
              }
            }
          }
          .buttonStyle(OnTintCapsuleButtonStyle())
          .accessibilityLabel(Text("workTime.clock.start \(activity.titleText)"))
          // Die Sprachsteuerung hört auf das sichtbare Wort und auf den vollen Namen.
          .accessibilityInputLabels([Text(activity.shortTitle), Text(activity.title)])
        }
      }

      if compact {
        let others = model.startableActivities.filter { !shownActivities.contains($0) }
        Menu {
          ForEach(others, id: \.self) { activity in
            Button(activity.title) { start(activity) }
          }
        } label: {
          WorkTimePopUpLabel(text: Text("phone.otherActivity"))
        }
        .scaledFont(.action)
        .tint(style.accent)
      }
    }
  }

  /// Eine anpassende Spalte wird nie schmaler als ihr Minimum; am iPhone wäre das bei Bedienungshilfe-Größen breiter
  /// als die Karte, deshalb dort eine Spalte in Kartenbreite.
  private var activityColumns: [GridItem] {
    if compact, dynamicTypeSize.isAccessibilitySize {
      return [GridItem(.flexible(), spacing: 8, alignment: .leading)]
    }
    return [
      GridItem(
        .adaptive(minimum: compact ? compactColumnWidth : activityColumnWidth), spacing: 8, alignment: .leading)
    ]
  }

  private var shownActivities: [WorkActivity] {
    compact ? model.quickActivities(limit: 3) : model.startableActivities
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

  // MARK: - Laufende Erfassung

  private func runningContent(_ running: WorkTimeEntry) -> some View {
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
          Text("workTime.clock.since \(WorkTimeFormat.time(running.start))")
            .scaledFont(.detailMeta)
            .monospacedDigit()
          // Swift-Hinweis: `TimelineView(.periodic(from:by:))` zeichnet seinen Inhalt jede Sekunde neu, ohne Timer
          // im Modell; `context.date` ist der Zeitpunkt des jeweiligen Takts.
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: WorkTimeFormat.clock(seconds: running.duration(now: context.date)))
              .scaledFont(.detailTitle)
              .monospacedDigit()
              // Zahlenübergang (UI-28.11): Die Ziffern rollen statt zu springen. Swift-Hinweis:
              // `.contentTransition(.numericText())` wirkt nur in einer Animation; `.animation(_:value:)` liefert sie
              // je neuer Sekunde. Bei „Bewegung reduzieren“ keine Animation, die Zahl wechselt still.
              .contentTransition(.numericText())
              .animation(
                reduceMotion ? nil : .snappy(duration: 0.3), value: Int(running.duration(now: context.date)))
              .lineLimit(1)
              .minimumScaleFactor(0.5)
              .accessibilityLabel(Text("workTime.clock.durationLabel"))
              .accessibilityValue(
                Text(verbatim: WorkTimeFormat.duration(minutes: Int(running.duration(now: context.date) / 60))))
              // Ändert sich jede Sekunde: VoiceOver liest den Wert dann nicht bei jedem Neuzeichnen vor.
              .accessibilityAddTraits(.updatesFrequently)
          }
        }
        if isWide { Spacer(minLength: 0) }
        Button {
          model.stop()
        } label: {
          Label("workTime.stop", systemImage: "stop.fill")
        }
        .buttonStyle(FilledCapsuleButtonStyle())
        .accessibilityLabel(Text("workTime.stop.named \(running.activity.titleText)"))
      }

      // „Vergessen?“ ab 10 Stunden Laufzeit; nichts wird automatisch beendet.
      TimelineView(.periodic(from: .now, by: 60)) { context in
        if WorkTimeRules.isProbablyForgotten(running, now: context.date) {
          forgottenRow(running, minutes: Int(running.duration(now: context.date) / 60))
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
        WorkTimePopUpLabel(text: Text("workTime.clock.switchTo"))
      }
      .scaledFont(.action)
      .tint(style.accent)
    }
    // Die Karte als Behälter mit eigener Beschriftung: „Läuft: Korrektur, seit 14:05“ (HIG-Gutachten I-2).
    .accessibilityElement(children: .contain)
    .accessibilityLabel(
      Text("workTime.clock.runningLabel \(running.activity.titleText) \(WorkTimeFormat.time(running.start))"))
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

/// Beschriftung eines Pop-up-Menüs: Text mit `chevron.up.chevron.down`, mindestens 44 pt hoch.
struct WorkTimePopUpLabel: View {
  let text: Text

  var body: some View {
    HStack(spacing: 4) {
      text
      Image(systemName: "chevron.up.chevron.down")
        .imageScale(.small)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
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
        .padding(.vertical, 8)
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
