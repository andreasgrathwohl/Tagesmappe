import Foundation
import FrontstageCore
import SwiftUI
import WidgetKit

/// Formate wie in der App (`WorkTimeFormat`, UI-15 Systemformate). Eigene kleine Kopie, weil `WorkTimeFormat` in der
/// App neben App-Typen liegt und die Erweiterung sie nicht übersetzen kann.
enum WorkTimeWidgetFormat {
  /// „3 Std., 20 Min.“
  static func duration(minutes: Int) -> String {
    Duration.seconds(max(0, minutes) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }

  /// „14:05“
  static func time(_ date: Date) -> String {
    date.formatted(.dateTime.hour().minute())
  }
}

/// Ansicht des Widgets „Arbeitszeit“ je Größe (UI-19). Tippen außerhalb der Knöpfe öffnet die App im Bereich
/// Arbeitszeit; am Mac ist das kleine Widget eine einzige Tippfläche (siehe `tapAction`).
struct WorkTimeWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: WorkTimeWidgetEntry

  var body: some View {
    content
      // Swift-Hinweis: Seit iOS 17 / macOS 14 verlangt WidgetKit einen Hintergrund über `containerBackground`; das
      // System nimmt ihn im getönten und klaren Stil sowie auf dem Sperrbildschirm selbst weg.
      .containerBackground(for: .widget) {
        Rectangle().fill(.background)
      }
      // Genau ein `widgetURL` je Ansicht (mehrere: Verhalten laut Apple undefiniert).
      .widgetURL(WorkTimeURL.url(for: tapAction))
  }

  /// Ziel beim Tippen außerhalb der Knöpfe. Am Mac hat das kleine Widget keine Knöpfe (Links statt Intents, ADR-0018):
  /// Läuft eine Erfassung, ist das ganze Widget „Stoppen“ – die eine Hauptaktion –, sonst öffnet es den Bereich.
  private var tapAction: WorkTimeURL.Action {
    #if os(macOS)
      if family == .systemSmall, entry.snapshot?.running != nil { return .stop }
      if family == .systemSmall, entry.snapshot?.paused(at: entry.date) != nil { return .resume }
    #endif
    return .show
  }

  @ViewBuilder
  private var content: some View {
    if let snapshot = entry.snapshot {
      // `accessoryRectangular` gibt es unter macOS nicht; der Fall steht deshalb unter `#if`, außerhalb des `switch`.
      #if os(iOS)
        if family == .accessoryRectangular {
          WorkTimeAccessoryView(snapshot: snapshot, date: entry.date)
        } else {
          systemContent(snapshot)
        }
      #else
        systemContent(snapshot)
      #endif
    } else {
      WorkTimeNoSnapshotView()
    }
  }

  @ViewBuilder
  private func systemContent(_ snapshot: WorkTimeSnapshot) -> some View {
    if family == .systemMedium {
      WorkTimeMediumView(snapshot: snapshot, date: entry.date)
    } else {
      WorkTimeSmallView(snapshot: snapshot, date: entry.date)
    }
  }
}

/// Ohne Schnappschuss (frische Installation, keine App-Gruppe): eine Aussage statt einer leeren Fläche.
struct WorkTimeNoSnapshotView: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Label("workTime.widget.title", systemImage: "clock")
        .font(.headline)
      Text("workTime.widget.openOnce")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// Klein: läuft → Tätigkeit, Dauer, Klasse bzw. Beginn, „Stoppen“; sonst „Heute“ und die meistgenutzte Tätigkeit.
/// Am Mac ohne Knöpfe: läuft → „Stoppen“ als Beschriftung der ganzen Fläche, sonst nur „Heute“.
struct WorkTimeSmallView: View {
  let snapshot: WorkTimeSnapshot
  let date: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let running = snapshot.running {
        // `.title2` statt `.title`: so passen Zusammenfassung und Knopf in die 104 pt Inhaltshöhe am iPad.
        WorkTimeRunningSummary(running: running, detail: .classOrSince, timerFont: .title2.weight(.semibold))
        Spacer(minLength: 0)
        #if os(macOS)
          WorkTimeStopLabel()
        #else
          WorkTimeSessionControls(session: running)
        #endif
      } else if let paused = snapshot.paused(at: date) {
        WorkTimeRunningSummary(running: paused, detail: .classOrSince, timerFont: .title2.weight(.semibold))
        Spacer(minLength: 0)
        #if os(macOS)
          WorkTimeResumeLabel()
        #else
          WorkTimeSessionControls(session: paused)
        #endif
      } else {
        WorkTimeIdleSummary(minutes: snapshot.minutesToday(at: date))
        Spacer(minLength: 0)
        #if os(iOS)
          if let first = snapshot.quickWorkActivities.first {
            WorkTimeStartControl(activity: first)
          }
        #endif
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// Mittel: links laufende Erfassung mit „Stoppen“ bzw. „Heute“ und Woche, rechts bis zu vier Schnellstart-Knöpfe in
/// zwei Reihen („Wechseln“ bei laufender Erfassung). Zwei Reihen à 36 pt passen in die 104 pt Inhaltshöhe am iPad.
struct WorkTimeMediumView: View {
  let snapshot: WorkTimeSnapshot
  let date: Date

  /// Die laufende oder pausierte Erfassung.
  private var current: WorkTimeSnapshot.Running? { snapshot.running ?? snapshot.paused(at: date) }

  private var quick: [WorkActivity] {
    let running = current.map { WorkActivity(raw: $0.activityRaw) }
    return Array(snapshot.quickWorkActivities.filter { $0 != running }.prefix(4))
  }

  /// Schnellstarts paarweise für die Reihen der Anordnung.
  private var quickRows: [[WorkActivity]] {
    stride(from: 0, to: quick.count, by: 2).map { Array(quick[$0..<min($0 + 2, quick.count)]) }
  }

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        if let running = current {
          WorkTimeRunningSummary(running: running, detail: .classAndSince, timerFont: .title2.weight(.semibold))
          Spacer(minLength: 0)
          // Die Woche entfällt, solange etwas läuft: weniger Zeilen übereinander.
          WorkTimeSessionControls(session: running)
        } else {
          WorkTimeIdleSummary(minutes: snapshot.minutesToday(at: date))
          Spacer(minLength: 0)
          if snapshot.coversWeek(of: date) {
            Text(
              "workTime.widget.week \(WorkTimeWidgetFormat.duration(minutes: snapshot.weekMinutes)) \(WorkTimeWidgetFormat.duration(minutes: snapshot.weekTargetMinutes))"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            // 12 pt × 0,92 bleibt über 11 pt (HIG).
            .minimumScaleFactor(0.92)
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

      if !quick.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text(current == nil ? "workTime.widget.start" : "workTime.widget.switch")
            .font(.caption)
            .foregroundStyle(.secondary)
          // Swift-Hinweis: `Grid` (iOS 16, macOS 13) richtet Zellen in Reihen und Spalten aus; eine Reihe mit nur
          // einem Knopf lässt die zweite Zelle leer.
          Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(quickRows, id: \.self) { row in
              GridRow {
                ForEach(row, id: \.self) { activity in
                  WorkTimeStartControl(activity: activity)
                }
              }
            }
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }
  }
}

#if os(iOS)
  /// iPad-Sperrbildschirm: Tätigkeit und laufende Dauer bzw. „Heute …“; ohne Knöpfe (gesperrt ohnehin inaktiv).
  struct WorkTimeAccessoryView: View {
    let snapshot: WorkTimeSnapshot
    let date: Date

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        if let running = snapshot.running ?? snapshot.paused(at: date) {
          let activity = WorkActivity(raw: running.activityRaw)
          Label(activity.title, systemImage: activity.systemImage)
            .font(.headline)
            .lineLimit(1)
          WorkTimeSessionClock(session: running)
            .font(.title3.monospacedDigit())
        } else {
          Label("workTime.widget.title", systemImage: "clock")
            .font(.headline)
            .lineLimit(1)
          Text("workTime.widget.today \(WorkTimeWidgetFormat.duration(minutes: snapshot.minutesToday(at: date)))")
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
#endif

/// Laufende Erfassung: Tätigkeit mit Symbol, darunter groß die Dauer, darunter Klasse und/oder Beginn (UI-19).
struct WorkTimeRunningSummary: View {
  enum Detail {
    /// Klasse, wenn vorhanden, sonst „seit 14:05“ (kleines Widget).
    case classOrSince
    /// Klasse und „seit 14:05“ (mittleres Widget, Live-Aktivität).
    case classAndSince
  }

  let running: WorkTimeSnapshot.Running
  let detail: Detail
  /// Kurzname der Tätigkeit („Gespräche“), wo die Spalte für den vollen Namen zu schmal ist.
  var usesShortTitle = false
  /// Schrift der Dauer; Widgets nehmen eine Stufe kleiner als die Live-Aktivität, damit alles in die Fläche passt.
  var timerFont: Font = .title.weight(.semibold)

  private var schoolClass: String? {
    guard let text = running.schoolClassText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
    else { return nil }
    return text
  }

  var body: some View {
    let activity = WorkActivity(raw: running.activityRaw)
    VStack(alignment: .leading, spacing: 2) {
      Label(usesShortTitle ? activity.shortTitle : activity.title, systemImage: activity.systemImage)
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .accessibilityLabel(Text(activity.title))
      WorkTimeSessionClock(session: running)
        .font(timerFont.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      detailText
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
  }

  @ViewBuilder
  private var detailText: some View {
    if let pausedAt = running.pausedAt {
      Text("workTime.widget.pausedSince \(WorkTimeWidgetFormat.time(pausedAt))")
    } else {
      runningDetail
    }
  }

  @ViewBuilder
  private var runningDetail: some View {
    let since = WorkTimeWidgetFormat.time(running.since)
    switch (detail, schoolClass) {
    case (.classOrSince, let schoolClass?):
      Text(verbatim: schoolClass)
    case (.classAndSince, let schoolClass?):
      Text("workTime.widget.classSince \(schoolClass) \(since)")
    default:
      Text("workTime.widget.since \(since)")
    }
  }
}

/// Laufende Dauer, die ohne Neuladen weiterzählt.
///
/// Swift-Hinweis: `Text(timerInterval:countsDown: false)` zählt vom Beginn aufwärts und wird vom System fortgeschrieben;
/// die Obergrenze `distantFuture` heißt „ohne Ende“. Im Widget füllt der Text die verfügbare Breite (Apple-Doku).
struct WorkTimeRunningTimer: View {
  let start: Date

  var body: some View {
    Text(timerInterval: min(start, .now)...Date.distantFuture, countsDown: false)
      .monospacedDigit()
  }
}

/// Dauer einer Erfassung ohne ihre Pausen: läuft sie, zählt die Uhr weiter; pausiert steht „❚❚ 45 Min.“ (FR-20.13).
struct WorkTimeSessionClock: View {
  let session: WorkTimeSnapshot.Running

  var body: some View {
    if session.pausedAt == nil {
      WorkTimeRunningTimer(start: session.clockStart)
    } else {
      HStack(spacing: 4) {
        Image(systemName: "pause.fill")
          .imageScale(.small)
          .accessibilityLabel(Text("workTime.entries.paused"))
        Text(verbatim: WorkTimeWidgetFormat.duration(minutes: session.pausedMinutes))
          .monospacedDigit()
      }
    }
  }
}

/// Knöpfe einer Erfassung: läuft sie, „Pausieren“ (nur Symbol) und „Stoppen“; pausiert „Stoppen“ (nur Symbol) und
/// „Fortsetzen“. Die breite Kapsel trägt die Hauptaktion.
struct WorkTimeSessionControls: View {
  let session: WorkTimeSnapshot.Running
  /// Nachrangig, wenn daneben „Heft fertig“ die häufigere Aktion ist.
  var prominent = true

  var body: some View {
    let activity = WorkActivity(raw: session.activityRaw)
    HStack(spacing: 6) {
      if session.pausedAt == nil {
        WorkTimePauseControl(activity: activity)
        WorkTimeStopControl(activity: activity, prominent: prominent)
      } else {
        WorkTimeStopControl(activity: activity, prominent: false, iconOnly: true)
        WorkTimeResumeControl(activity: activity)
      }
    }
  }
}

/// Knopf „Pausieren“, nur Symbol; am Mac ein Link wie „Stoppen“.
struct WorkTimePauseControl: View {
  let activity: WorkActivity

  var body: some View {
    Group {
      #if os(iOS)
        Button(intent: PauseWorkTimeIntent()) { label }
          .buttonStyle(.plain)
      #else
        Link(destination: WorkTimeURL.url(for: .pause)) { label }
      #endif
    }
    .accessibilityLabel(Text("workTime.pause.named \(activity.titleText)"))
  }

  private var label: some View {
    Image(systemName: "pause.fill").modifier(WorkTimeCapsule(prominent: false, width: 40))
  }
}

/// Knopf „Fortsetzen“; am Mac ein Link wie „Stoppen“.
struct WorkTimeResumeControl: View {
  let activity: WorkActivity

  var body: some View {
    Group {
      #if os(iOS)
        Button(intent: ResumeWorkTimeIntent()) { WorkTimeResumeLabel() }
          .buttonStyle(.plain)
      #else
        Link(destination: WorkTimeURL.url(for: .resume)) { WorkTimeResumeLabel() }
      #endif
    }
    .accessibilityLabel(Text("workTime.resume.named \(activity.titleText)"))
  }
}

/// Aussehen von „Fortsetzen“ ohne eigene Aktion; am Mac im kleinen Widget, dessen ganze Fläche fortsetzt.
struct WorkTimeResumeLabel: View {
  var body: some View {
    // Im kleinen Widget ist neben „Stoppen“ nicht immer Platz für Symbol und Wort.
    ViewThatFits(in: .horizontal) {
      Label("workTime.resume", systemImage: "play.fill")
      Text("workTime.resume")
      Image(systemName: "play.fill")
    }
    .modifier(WorkTimeCapsule(prominent: true))
  }
}

/// Ohne laufende Erfassung: „Arbeitszeit“, darunter „Heute 3 Std., 20 Min.“.
struct WorkTimeIdleSummary: View {
  let minutes: Int

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Label("workTime.widget.title", systemImage: "clock")
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
      Text("workTime.widget.today \(WorkTimeWidgetFormat.duration(minutes: minutes))")
        .font(.headline.monospacedDigit())
        .lineLimit(2)
        .minimumScaleFactor(0.8)
    }
  }
}

/// Knopf „Stoppen“: gefüllte Kapsel im Akzent (UI-19). Bedienungshilfen hören „Stoppen: Korrektur“.
///
/// Swift-Hinweis: Am iPad ein `Button(intent:)`; der Intent übernimmt dort `LiveActivityIntent` und läuft deshalb im
/// Prozess der App (ADR-0018). Am Mac gibt es `LiveActivityIntent` unter macOS 26 nicht – ein Intent liefe im Prozess
/// der Erweiterung, die nicht schreibt. Dort ist der Knopf ein `Link` auf `frontstage://worktime/stop`, den die App
/// ausführt (nur im mittleren Widget; das kleine hat am Mac keine Knöpfe).
struct WorkTimeStopControl: View {
  /// Laufende Tätigkeit für die Bedienungshilfen; `nil`: nur „Stoppen“.
  var activity: WorkActivity?
  /// Nachrangig, wenn daneben „Heft fertig“ die häufigere Aktion ist.
  var prominent = true
  /// Nur das Symbol, neben „Fortsetzen“.
  var iconOnly = false

  var body: some View {
    #if os(iOS)
      Button(intent: StopWorkTimeIntent()) { WorkTimeStopLabel(prominent: prominent, iconOnly: iconOnly) }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
    #else
      Link(destination: WorkTimeURL.url(for: .stop)) { WorkTimeStopLabel(prominent: prominent, iconOnly: iconOnly) }
        .accessibilityLabel(accessibilityText)
    #endif
  }

  private var accessibilityText: Text {
    if let activity { return Text("workTime.stop.named \(activity.titleText)") }
    return Text("workTime.widget.stop")
  }
}

/// Aussehen von „Stoppen“ ohne eigene Aktion; am Mac im kleinen Widget, dessen ganze Fläche stoppt.
struct WorkTimeStopLabel: View {
  var prominent = true
  var iconOnly = false

  var body: some View {
    if iconOnly {
      Image(systemName: "stop.fill")
        .modifier(WorkTimeCapsule(prominent: prominent, width: 40))
    } else {
      // Neben „Pausieren“ ist im kleinen Widget nicht immer Platz für Symbol und Wort.
      ViewThatFits(in: .horizontal) {
        Label("workTime.widget.stop", systemImage: "stop.fill")
        Text("workTime.widget.stop")
        Image(systemName: "stop.fill")
      }
      .modifier(WorkTimeCapsule(prominent: prominent))
    }
  }
}

/// Schnellstart-Knopf mit Symbol und Kurznamen; startet bzw. wechselt zu `activity`. Bedienungshilfen hören
/// „Korrektur starten“ (Verb, UI-15).
struct WorkTimeStartControl: View {
  let activity: WorkActivity

  var body: some View {
    #if os(iOS)
      Button(intent: StartWorkTimeIntent(activity: WorkActivityAppEnum(activity))) { label }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("workTime.clock.start \(activity.titleText)"))
    #else
      Link(destination: WorkTimeURL.url(for: .start(activity))) { label }
        .accessibilityLabel(Text("workTime.clock.start \(activity.titleText)"))
    #endif
  }

  private var label: some View {
    Label(activity.shortTitle, systemImage: activity.systemImage)
      .modifier(WorkTimeCapsule(prominent: false))
  }
}

/// Kapsel der Widget-Knöpfe: gefüllt im Akzent (Stoppen) oder getönt (Schnellstart). Gemeinsam für `Button` und
/// `Link`, damit iPad und Mac gleich aussehen. Etwa 36 pt hoch (Schrift `.caption` plus 2 × 10 pt).
///
/// Swift-Hinweis: Im getönten und klaren Stil (`widgetRenderingMode` nicht `.fullColor`) färbt das System alles, was
/// `widgetAccentable()` trägt, in einer Volltonfarbe ein – eine gefüllte Kapsel mit weißer Schrift würde zu einer
/// Fläche ohne lesbare Schrift. Dort ist die Fläche deshalb durchscheinend und nur sie im Akzent, die Schrift bleibt
/// in der Primärgruppe.
struct WorkTimeCapsule: ViewModifier {
  let prominent: Bool
  /// Feste Breite für Knöpfe, die nur ein Symbol zeigen; `nil` = verfügbare Breite.
  var width: CGFloat?

  @Environment(\.widgetRenderingMode) private var renderingMode

  func body(content: Content) -> some View {
    let fullColor = renderingMode == .fullColor
    let filled = prominent && fullColor
    let textStyle: AnyShapeStyle =
      filled ? AnyShapeStyle(.white) : fullColor ? AnyShapeStyle(.tint) : AnyShapeStyle(HierarchicalShapeStyle.primary)
    return content
      .font(.caption.weight(.semibold))
      .lineLimit(1)
      // 12 pt × 0,92 bleibt über 11 pt (HIG).
      .minimumScaleFactor(0.92)
      .padding(.horizontal, width == nil ? 8 : 0)
      .padding(.vertical, 10)
      .frame(minWidth: width, maxWidth: width ?? .infinity)
      .foregroundStyle(textStyle)
      .background {
        Capsule()
          .fill(filled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(prominent ? 0.3 : 0.15)))
          .widgetAccentable()
      }
      .contentShape(Capsule())
  }
}
