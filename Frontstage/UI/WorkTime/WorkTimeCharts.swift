import Charts
import FrontstageCore
import SwiftUI

/// Abschnitte der Auswertung (UI-18): Verlauf, Wofür, Wann, Für wen, Auffällig. Leere Abschnitte sagen, warum
/// sie leer sind (UI-13).
///
/// Diagramme nach `dataviz`: Tätigkeiten kategorial in fester Reihenfolge (`WorkActivity.allCases`) mit ihrer
/// festen Farbe und immer mit Legende bzw. Wort; Minuten im Raster sequenziell in einem Farbton (Akzent, hell →
/// kräftig); eine Achse; Linien und Raster zurückhaltend; jede Marke mit Beschreibung für VoiceOver.
struct WorkTimeReportSections: View {
  let model: WorkTimeModel
  let report: WorkTimeReport
  let period: WorkTimePeriod

  var body: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
      // Am Mac und iPad quer stehen Verlauf und Wofür nebeneinander (UI-18), schmal untereinander.
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 380), spacing: DayViewLayout.sectionSpacing, alignment: .top)],
        alignment: .leading, spacing: DayViewLayout.sectionSpacing
      ) {
        WorkTimeSection(title: "workTime.section.history") {
          if report.totalMinutes == 0 {
            WorkTimeEmptyLine(kind: period.kind)
          } else {
            WorkTimeHistoryChart(report: report, period: period, settings: model.settings)
          }
        }
        WorkTimeSection(title: "workTime.section.activities") {
          if report.totalMinutes == 0 {
            WorkTimeEmptyLine(kind: period.kind)
          } else {
            WorkTimeActivityChart(report: report)
          }
        }
      }
      WorkTimeSection(title: "workTime.section.when") {
        if report.heatmap.isEmpty {
          WorkTimeEmptyLine(kind: period.kind)
        } else {
          WorkTimeHeatmapChart(report: report)
        }
      }
      WorkTimeSection(title: "workTime.section.classes") {
        WorkTimeClassList(report: report)
      }
      WorkTimeSection(title: "workTime.section.findings") {
        WorkTimeFindingList(findings: report.findings)
      }
    }
  }
}

/// Abschnitt mit Überschrift (UI-6: Größe, nicht Gewicht).
private struct WorkTimeSection<Content: View>: View {
  let title: LocalizedStringKey
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .scaledFont(.materialName)
        .accessibilityAddTraits(.isHeader)
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// „Diese Woche noch nichts erfasst“ (UI-13, UI-18).
private struct WorkTimeEmptyLine: View {
  let kind: WorkTimePeriodKind

  var body: some View {
    Text(key)
      .scaledFont(.detailMeta)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
  }

  private var key: LocalizedStringKey {
    switch kind {
    case .week: "workTime.empty.week"
    case .month: "workTime.empty.month"
    case .schoolYear: "workTime.empty.schoolYear"
    }
  }
}

// MARK: - Verlauf

/// Verlauf: Woche → Balken je Tag, Monat und Schuljahr → Balken je Kalenderwoche; gestapelt nach Tätigkeit, mit
/// Linie für das Tages- bzw. Wochensoll. Ferienwochen sind im Schuljahr hinterlegt.
private struct WorkTimeHistoryChart: View {
  let report: WorkTimeReport
  let period: WorkTimePeriod
  let settings: WorkTimeSettings

  @Environment(\.themeStyle) private var style

  /// Ein gestapeltes Stück: Datum der Säule, Tätigkeit, Stunden.
  private struct Piece: Identifiable {
    let id: String
    let date: Date
    let label: String
    let activity: WorkActivity
    let hours: Double
  }

  private var byDay: Bool { period.kind == .week }

  private var pieces: [Piece] {
    var result: [Piece] = []
    if byDay {
      for day in report.days {
        append(day.minutesByActivity, date: WorkTimeFormat.date(day.day), label: dayLabel(day.day), to: &result)
      }
    } else {
      for week in report.weeks {
        append(
          week.minutesByActivity, date: WorkTimeFormat.date(week.monday),
          label: String(localized: "workTime.chart.weekLabel \(week.monday.isoWeek.week)"), to: &result)
      }
    }
    return result
  }

  private func append(
    _ minutes: [WorkActivity: Int], date: Date, label: String, to result: inout [Piece]
  ) {
    // Feste Reihenfolge im Stapel: Unterricht unten, Sonstiges oben.
    for activity in WorkActivity.allCases {
      guard let value = minutes[activity], value > 0 else { continue }
      result.append(
        Piece(
          id: "\(date.timeIntervalSince1970)-\(activity.rawValue)", date: date, label: label,
          activity: activity, hours: Double(value) / 60))
    }
  }

  private func dayLabel(_ day: CalendarDay) -> String {
    WorkTimeFormat.date(day).formatted(.dateTime.weekday(.abbreviated).day())
  }

  /// Tages- bzw. Wochensoll in Stunden.
  private var targetHours: Double {
    let minutes = byDay ? Double(settings.weeklyTargetMinutes) / 5 : Double(settings.weeklyTargetMinutes)
    return minutes / 60
  }

  /// Ferienwochen im Schuljahr (Montag als Datum).
  private var holidayWeeks: [Date] {
    guard period.kind == .schoolYear else { return [] }
    return report.weeks.filter(\.isHolidayWeek).map { WorkTimeFormat.date($0.monday) }
  }

  private var maxHours: Double {
    let totals =
      byDay
      ? report.days.map { Double($0.totalMinutes) / 60 }
      : report.weeks.map { Double($0.totalMinutes) / 60 }
    return max(totals.max() ?? 0, targetHours) * 1.1
  }

  /// Tätigkeiten, die im Zeitraum vorkommen, in fester Reihenfolge – Farbe folgt der Tätigkeit, nie dem Rang.
  private var present: [WorkActivity] {
    WorkActivity.allCases.filter { (report.minutesByActivity[$0] ?? 0) > 0 }
  }

  var body: some View {
    let unit: Calendar.Component = byDay ? .day : .weekOfYear
    let xLabel: LocalizedStringKey = byDay ? "workTime.chart.day" : "workTime.chart.week"
    let targetKey: LocalizedStringKey = byDay ? "workTime.chart.dayTarget" : "workTime.chart.weekTarget"
    Chart {
      ForEach(holidayWeeks, id: \.self) { monday in
        // Hinterlegung: ein Bereichsbalken über die volle Höhe, hinter den Säulen, ohne Legende.
        BarMark(
          x: .value("workTime.chart.week", monday, unit: .weekOfYear),
          yStart: .value("workTime.chart.hours", 0.0),
          yEnd: .value("workTime.chart.hours", maxHours)
        )
        .foregroundStyle(style.selection)
        .accessibilityLabel(Text("workTime.chart.holidayWeek"))
        .accessibilityValue(Text(verbatim: WorkTimeFormat.date(monday).formatted(.dateTime.day().month())))
      }
      ForEach(pieces) { piece in
        BarMark(
          x: .value(xLabel, piece.date, unit: unit),
          y: .value("workTime.chart.hours", piece.hours)
        )
        .foregroundStyle(by: .value("workTime.chart.activity", piece.activity.titleText))
        .accessibilityLabel(Text(verbatim: "\(piece.label), \(piece.activity.titleText)"))
        .accessibilityValue(Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber(Int(piece.hours * 60)))"))
      }
      RuleMark(y: .value("workTime.chart.target", targetHours))
        .foregroundStyle(style.text)
        .lineStyle(StrokeStyle(lineWidth: 1))
        .annotation(position: .top, alignment: .leading) {
          Text(targetKey)
            .scaledFont(.listMeta)
        }
        .accessibilityLabel(Text(targetKey))
        .accessibilityValue(Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber(Int(targetHours * 60)))"))
    }
    .chartForegroundStyleScale(domain: present.map(\.titleText), range: present.map { $0.color(style) })
    .chartLegend(position: .bottom, alignment: .leading)
    .chartYAxisLabel("workTime.chart.hoursAxis")
    .frame(height: 240)
  }
}

// MARK: - Wofür

/// Wofür: Tätigkeiten als waagerechte Balken mit Stunden und Anteil; die Beschriftung an der Achse ist das Wort,
/// eine Legende braucht es nicht.
private struct WorkTimeActivityChart: View {
  let report: WorkTimeReport

  @Environment(\.themeStyle) private var style

  private var rows: [(activity: WorkActivity, minutes: Int)] {
    WorkActivity.allCases.compactMap { activity in
      guard let minutes = report.minutesByActivity[activity], minutes > 0 else { return nil }
      return (activity: activity, minutes: minutes)
    }
  }

  private func share(_ minutes: Int) -> String {
    guard report.totalMinutes > 0 else { return "" }
    return (Double(minutes) / Double(report.totalMinutes)).formatted(.percent.precision(.fractionLength(0)))
  }

  var body: some View {
    let rows = self.rows
    Chart {
      ForEach(rows, id: \.activity) { row in
        BarMark(
          x: .value("workTime.chart.hours", Double(row.minutes) / 60),
          y: .value("workTime.chart.activity", row.activity.titleText)
        )
        .foregroundStyle(row.activity.color(style))
        .annotation(position: .trailing, alignment: .leading) {
          Text("workTime.chart.hoursShare \(WorkTimeFormat.hoursNumber(row.minutes)) \(share(row.minutes))")
            .scaledFont(.listMeta)
            .monospacedDigit()
        }
        .accessibilityLabel(Text(verbatim: row.activity.titleText))
        .accessibilityValue(
          Text("workTime.chart.hoursShare \(WorkTimeFormat.hoursNumber(row.minutes)) \(share(row.minutes))"))
      }
    }
    .chartYScale(domain: rows.map(\.activity.titleText))
    .chartLegend(.hidden)
    .chartXAxisLabel("workTime.chart.hoursAxis")
    .frame(height: CGFloat(rows.count) * 34 + 40)
  }
}

// MARK: - Wann

/// Wann: Raster Wochentag × Stunde (6–23 Uhr), Farbstärke = Minuten (ein Farbton, sequenziell); darunter Anteil
/// abends (ab 18 Uhr, Mo–Fr) und am Wochenende.
private struct WorkTimeHeatmapChart: View {
  let report: WorkTimeReport

  @Environment(\.themeStyle) private var style

  private struct Cell: Identifiable {
    var id: String { "\(weekday.rawValue)-\(hour)" }
    let weekday: Weekday
    let hour: Int
    let minutes: Int
  }

  private static let hours = Array(6...23)

  private var cells: [Cell] {
    var minutes: [String: Int] = [:]
    for cell in report.heatmap { minutes["\(cell.weekday.rawValue)-\(cell.hour)"] = cell.minutes }
    return Weekday.allCases.flatMap { weekday in
      Self.hours.map { hour in
        Cell(weekday: weekday, hour: hour, minutes: minutes["\(weekday.rawValue)-\(hour)"] ?? 0)
      }
    }
  }

  /// Kurzer Wochentag („Mo“) aus einem Tag der Woche, die den 30.11.2026 (Montag) enthält.
  private static func weekdayText(_ weekday: Weekday) -> String {
    let monday = CalendarDay(year: 2026, month: 11, day: 30)
    return WorkTimeFormat.date(monday.adding(days: weekday.rawValue - 1))
      .formatted(.dateTime.weekday(.abbreviated))
  }

  private static func hourText(_ hour: Int) -> String { String(hour) }

  private func share(_ minutes: Int) -> String {
    guard report.totalMinutes > 0 else { return "0 %" }
    return (Double(minutes) / Double(report.totalMinutes)).formatted(.percent.precision(.fractionLength(0)))
  }

  var body: some View {
    let cells = self.cells
    let peak = max(cells.map(\.minutes).max() ?? 0, 1)
    VStack(alignment: .leading, spacing: 8) {
      Chart {
        ForEach(cells) { cell in
          RectangleMark(
            x: .value("workTime.chart.weekday", Self.weekdayText(cell.weekday)),
            y: .value("workTime.chart.hour", Self.hourText(cell.hour)),
            width: .ratio(0.9), height: .ratio(0.85)
          )
          .foregroundStyle(
            cell.minutes == 0
              ? style.selection : style.accent.opacity(0.2 + 0.8 * Double(cell.minutes) / Double(peak)))
          .accessibilityLabel(
            Text("workTime.chart.cellLabel \(Self.weekdayText(cell.weekday)) \(cell.hour)"))
          .accessibilityValue(Text(verbatim: WorkTimeFormat.duration(minutes: cell.minutes)))
        }
      }
      .chartXScale(domain: Weekday.allCases.map(Self.weekdayText))
      .chartYScale(domain: Self.hours.map(Self.hourText))
      .chartYAxisLabel("workTime.chart.hourAxis")
      .chartLegend(.hidden)
      .frame(height: 380)
      Text("workTime.chart.heatLegend")
        .scaledFont(.listMeta)
      Text("workTime.evening \(share(report.eveningMinutes))")
        .scaledFont(.detailMeta)
      Text("workTime.weekend \(share(report.weekendMinutes))")
        .scaledFont(.detailMeta)
    }
  }
}

// MARK: - Für wen

/// Für wen: Zeit je Klasse in Rangfolge (Unterricht aus dem Stundenplan plus Einträge mit dieser Klasse) und die
/// Vor- und Nachbereitung je Unterrichtsstunde.
private struct WorkTimeClassList: View {
  let report: WorkTimeReport

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if report.classes.isEmpty {
        Text("workTime.classes.empty")
          .scaledFont(.detailMeta)
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      } else {
        ForEach(report.classes, id: \.schoolClass) { item in
          HStack(alignment: .firstTextBaseline) {
            Text(verbatim: item.displayName.isEmpty ? item.schoolClass.normalized : item.displayName)
              .scaledFont(.listTitle)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
              Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber(item.teachingMinutes + item.otherMinutes))")
                .scaledFont(.listTitle)
                .monospacedDigit()
              Text(
                "workTime.classes.split \(WorkTimeFormat.hoursNumber(item.teachingMinutes)) \(WorkTimeFormat.hoursNumber(item.otherMinutes))"
              )
              .scaledFont(.listMeta)
              .monospacedDigit()
            }
          }
          .accessibilityElement(children: .combine)
        }
      }
      if let perLesson = report.prepMinutesPerLesson {
        Text("workTime.prepPerLesson \(WorkTimeFormat.duration(minutes: perLesson))")
          .scaledFont(.detailMeta)
      }
    }
  }
}

// MARK: - Auffällig

/// Auffällig: bis zu drei Sätze; ohne Auffälligkeit eine ruhige Aussage (UI-13).
private struct WorkTimeFindingList: View {
  let findings: [WorkTimeFinding]

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if findings.isEmpty {
        Text("workTime.findings.none")
          .scaledFont(.detailMeta)
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      } else {
        ForEach(findings, id: \.self) { finding in
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: Self.symbol(finding))
              .accessibilityHidden(true)
            Self.sentence(finding)
              .scaledFont(.detailMeta)
          }
        }
      }
    }
  }

  private static func symbol(_ finding: WorkTimeFinding) -> String {
    switch finding {
    case .longDays: "clock.badge.exclamationmark"
    case .holidayWork: "sun.max"
    case .gradingPeak: "checkmark.circle"
    case .longestDay: "arrow.up.to.line"
    }
  }

  /// Die Auffälligkeit als Satz.
  static func sentence(_ finding: WorkTimeFinding) -> Text {
    switch finding {
    case .longDays(let count):
      Text("workTime.finding.longDays \(count)")
    case .holidayWork(let weeks, let minutes):
      Text("workTime.finding.holidayWork \(weeks) \(WorkTimeFormat.duration(minutes: minutes))")
    case .gradingPeak(let monday, let minutes):
      Text(
        "workTime.finding.gradingPeak \(monday.isoWeek.week) \(WorkTimeFormat.duration(minutes: minutes))")
    case .longestDay(let day, let minutes):
      Text(
        "workTime.finding.longestDay \(WorkTimeFormat.longDate(day)) \(WorkTimeFormat.duration(minutes: minutes))")
    }
  }
}
