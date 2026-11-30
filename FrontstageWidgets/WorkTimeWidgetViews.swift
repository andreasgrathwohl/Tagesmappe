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
/// Arbeitszeit.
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
      .widgetURL(WorkTimeURL.url(for: .show))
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
struct WorkTimeSmallView: View {
  let snapshot: WorkTimeSnapshot
  let date: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let running = snapshot.running {
        WorkTimeRunningSummary(running: running, detail: .classOrSince)
        Spacer(minLength: 4)
        WorkTimeStopControl()
      } else {
        WorkTimeIdleSummary(minutes: snapshot.minutesToday(at: date))
        Spacer(minLength: 4)
        if let first = snapshot.quickWorkActivities.first {
          WorkTimeStartControl(activity: first)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// Mittel: zusätzlich die Woche und bis zu vier Schnellstart-Knöpfe („Wechseln“ bei laufender Erfassung).
struct WorkTimeMediumView: View {
  let snapshot: WorkTimeSnapshot
  let date: Date

  private var quick: [WorkActivity] {
    let running = snapshot.running.map { WorkActivity(raw: $0.activityRaw) }
    return Array(snapshot.quickWorkActivities.filter { $0 != running }.prefix(4))
  }

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        if let running = snapshot.running {
          WorkTimeRunningSummary(running: running, detail: .classAndSince)
        } else {
          WorkTimeIdleSummary(minutes: snapshot.minutesToday(at: date))
        }
        Spacer(minLength: 4)
        if snapshot.coversWeek(of: date) {
          Text(
            "workTime.widget.week \(WorkTimeWidgetFormat.duration(minutes: snapshot.weekMinutes)) \(WorkTimeWidgetFormat.duration(minutes: snapshot.weekTargetMinutes))"
          )
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(2)
        }
        if snapshot.running != nil {
          WorkTimeStopControl()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

      if !quick.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text(snapshot.running == nil ? "workTime.widget.start" : "workTime.widget.switch")
            .font(.caption)
            .foregroundStyle(.secondary)
          ForEach(quick, id: \.self) { activity in
            WorkTimeStartControl(activity: activity)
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
        if let running = snapshot.running {
          let activity = WorkActivity(raw: running.activityRaw)
          Label(activity.title, systemImage: activity.systemImage)
            .font(.headline)
            .lineLimit(1)
          WorkTimeRunningTimer(start: running.start)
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

  private var schoolClass: String? {
    guard let text = running.schoolClassText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
    else { return nil }
    return text
  }

  var body: some View {
    let activity = WorkActivity(raw: running.activityRaw)
    VStack(alignment: .leading, spacing: 2) {
      Label(activity.title, systemImage: activity.systemImage)
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
      WorkTimeRunningTimer(start: running.start)
        .font(.title.weight(.semibold).monospacedDigit())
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
    let since = WorkTimeWidgetFormat.time(running.start)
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

/// Knopf „Stoppen“: gefüllte Kapsel im Akzent (UI-19).
///
/// Swift-Hinweis: Am iPad ein `Button(intent:)`; der Intent übernimmt dort `LiveActivityIntent` und läuft deshalb im
/// Prozess der App (ADR-0018). Am Mac gibt es `LiveActivityIntent` unter macOS 26 nicht – ein Intent liefe im Prozess
/// der Erweiterung, die nicht schreibt. Dort ist der Knopf ein `Link` auf `frontstage://worktime/stop`, den die App
/// ausführt.
struct WorkTimeStopControl: View {
  var body: some View {
    #if os(iOS)
      Button(intent: StopWorkTimeIntent()) { label }
        .buttonStyle(.plain)
    #else
      Link(destination: WorkTimeURL.url(for: .stop)) { label }
    #endif
  }

  private var label: some View {
    Label("workTime.widget.stop", systemImage: "stop.fill")
      .modifier(WorkTimeCapsule(prominent: true))
  }
}

/// Schnellstart-Knopf mit Symbol und kurzem Namen; startet bzw. wechselt zu `activity`.
struct WorkTimeStartControl: View {
  let activity: WorkActivity

  var body: some View {
    #if os(iOS)
      Button(intent: StartWorkTimeIntent(activity: WorkActivityAppEnum(activity))) { label }
        .buttonStyle(.plain)
    #else
      Link(destination: WorkTimeURL.url(for: .start(activity))) { label }
    #endif
  }

  private var label: some View {
    Label(activity.title, systemImage: activity.systemImage)
      .modifier(WorkTimeCapsule(prominent: false))
  }
}

/// Kapsel der Widget-Knöpfe: gefüllt im Akzent (Stoppen) oder getönt (Schnellstart). Gemeinsam für `Button` und
/// `Link`, damit iPad und Mac gleich aussehen.
struct WorkTimeCapsule: ViewModifier {
  let prominent: Bool

  func body(content: Content) -> some View {
    content
      .font(.caption.weight(.semibold))
      .lineLimit(1)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity)
      .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
      .background {
        Capsule().fill(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.15)))
      }
      .widgetAccentable()
      .contentShape(Capsule())
  }
}
