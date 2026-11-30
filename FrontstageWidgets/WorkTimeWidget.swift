import Foundation
import FrontstageCore
import SwiftUI
import WidgetKit

/// Ein Eintrag der Zeitleiste: Zeitpunkt und der Schnappschuss aus der App-Gruppe (`nil` ohne Gruppe oder Daten).
struct WorkTimeWidgetEntry: TimelineEntry, Sendable {
  let date: Date
  let snapshot: WorkTimeSnapshot?
}

/// Liest den Schnappschuss, den die App schreibt (ADR-0018). Die Erweiterung schreibt nie.
///
/// Swift-Hinweis: Eine Zeitleiste mit genau einem Eintrag genügt, weil `Text(timerInterval:)` die laufende Dauer selbst
/// weiterzählt. Neu geladen wird nach jeder Änderung (die App ruft `reloadTimelines(ofKind:)`) und um Mitternacht,
/// damit „Heute“ auf null springt, auch wenn die App nicht läuft.
struct WorkTimeProvider: TimelineProvider {
  func placeholder(in context: Context) -> WorkTimeWidgetEntry {
    WorkTimeWidgetEntry(date: .now, snapshot: .widgetPreview(at: .now))
  }

  func getSnapshot(in context: Context, completion: @escaping (WorkTimeWidgetEntry) -> Void) {
    let now = Date.now
    let snapshot = WorkTimeAppGroup().readSnapshot()
    // In der Widget-Galerie ein Beispiel statt „Öffne Frontstage einmal“.
    completion(WorkTimeWidgetEntry(date: now, snapshot: snapshot ?? (context.isPreview ? .widgetPreview(at: now) : nil)))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<WorkTimeWidgetEntry>) -> Void) {
    let now = Date.now
    let entry = WorkTimeWidgetEntry(date: now, snapshot: WorkTimeAppGroup().readSnapshot())
    completion(Timeline(entries: [entry], policy: .after(Self.nextMidnight(after: now))))
  }

  /// Beginn des folgenden Kalendertags in der Gerätezeitzone.
  static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
    calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(3600)
  }
}

/// Widget „Arbeitszeit“ (FR-20.7, UI-19): laufende Dauer mit Stoppen, sonst „Heute“ mit Schnellstart.
struct WorkTimeWidget: Widget {
  /// Muss `WorkTimeSurfaces.widgetKind` in der App entsprechen, sonst lädt die App das Widget nie neu.
  static let kind = "WorkTimeWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: WorkTimeProvider()) { entry in
      WorkTimeWidgetView(entry: entry)
    }
    .configurationDisplayName("workTime.widget.title")
    .description("workTime.widget.description")
    .supportedFamilies(Self.families)
  }

  /// Sperrbildschirm (`accessoryRectangular`) gibt es nur am iPad.
  private static var families: [WidgetFamily] {
    #if os(iOS)
      [.systemSmall, .systemMedium, .accessoryRectangular]
    #else
      [.systemSmall, .systemMedium]
    #endif
  }
}

extension WorkTimeSnapshot {
  /// Beispiel für Galerie und Platzhalter; erfundene Werte, keine echten Daten.
  static func widgetPreview(at date: Date) -> WorkTimeSnapshot {
    WorkTimeSnapshot(
      running: nil, todayMinutes: 200, weekMinutes: 1440, weekTargetMinutes: 2460,
      quickActivities: ["preparation", "grading", "meetings", "conversations"], updatedAt: date)
  }

  /// Minuten von heute; ein Schnappschuss von gestern zählt nach Mitternacht als null.
  func minutesToday(at date: Date, calendar: Calendar = .current) -> Int {
    calendar.isDate(updatedAt, inSameDayAs: date) ? todayMinutes : 0
  }

  /// Ob die Wochenwerte noch zur Woche von `date` gehören (Mo–So wie im Schnappschuss).
  func coversWeek(of date: Date) -> Bool {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = .current
    return calendar.dateInterval(of: .weekOfYear, for: updatedAt)
      == calendar.dateInterval(of: .weekOfYear, for: date)
  }

  /// Schnellstart-Tätigkeiten; unbekannte Rohwerte (neuere App-Fassung) fallen weg.
  var quickWorkActivities: [WorkActivity] {
    quickActivities.compactMap(WorkActivity.init(rawValue:))
  }
}
