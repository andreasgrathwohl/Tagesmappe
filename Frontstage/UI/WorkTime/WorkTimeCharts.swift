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
            WorkTimeHistoryChart(
              report: report, period: period, settings: model.settings, yearTarget: model.periodYearTarget)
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
/// Linie für das Tages- bzw. Wochensoll. Ferienwochen sind im Schuljahr hinterlegt. Das Soll kommt aus derselben
/// Kern-Rechnung wie die Kacheln; angeschnittene Wochen am Rand zählen nur ihre Tage im Zeitraum.
private struct WorkTimeHistoryChart: View {
  let report: WorkTimeReport
  let period: WorkTimePeriod
  let settings: WorkTimeSettings
  let yearTarget: WorkTimeYearTarget?

  @Environment(\.themeStyle) private var style
  /// Derselbe Kalender, mit dem das Diagramm die Wochenbalken bündelt (Wochenbeginn der Region).
  @Environment(\.calendar) private var calendar
  /// Höhe wächst mit der Schriftgröße, damit Achsentexte nicht überlappen (HIG-Gutachten I-8).
  @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 240

  /// Ein gestapeltes Stück: Datum der Säule, Tätigkeit, Minuten (ganzzahlig, für Beschriftungen) und Stunden
  /// (für die Achse).
  private struct Piece: Identifiable {
    let id: String
    let date: Date
    let label: String
    let activity: WorkActivity
    let minutes: Int
    var hours: Double { Double(minutes) / 60 }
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
        // Die Ferienwoche steht im Label der Säule statt an der (für VoiceOver ausgeblendeten) Hinterlegung.
        let weekLabel = String(localized: "workTime.chart.weekLabel \(week.monday.isoWeek.week)")
        let label =
          week.isHolidayWeek
          ? String(localized: "workTime.chart.holidayWeekLabel \(weekLabel)") : weekLabel
        append(week.minutesByActivity, date: WorkTimeFormat.date(week.monday), label: label, to: &result)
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
          activity: activity, minutes: value))
    }
  }

  private func dayLabel(_ day: CalendarDay) -> String {
    WorkTimeFormat.date(day).formatted(.dateTime.weekday(.abbreviated).day())
  }

  private func targetMinutes(from: CalendarDay, through: CalendarDay) -> Int {
    WorkTimeBalance.targetMinutes(from: from, through: through, year: yearTarget, settings: settings)
  }

  /// Tagessoll der Wochenansicht: ein Fünftel des Solls dieser Woche.
  private var dayTargetMinutes: Int {
    let week = targetMinutes(from: period.range.lowerBound, through: period.range.upperBound)
    return Int((Double(week) / 5).rounded())
  }

  /// Soll-Stück über einem Wochenbalken.
  private struct WeekTarget {
    let start: Date
    let end: Date
    let minutes: Int
    var hours: Double { Double(minutes) / 60 }
  }

  private var weekTargets: [WeekTarget] {
    guard !byDay else { return [] }
    return report.weeks.compactMap { week in
      let from = max(week.monday, period.range.lowerBound)
      let through = min(week.monday.adding(days: 6), period.range.upperBound)
      guard from <= through,
        let bar = calendar.dateInterval(of: .weekOfYear, for: WorkTimeFormat.date(week.monday))
      else { return nil }
      let minutes = targetMinutes(from: from, through: through)
      guard minutes > 0 else { return nil }
      return WeekTarget(start: bar.start, end: bar.end, minutes: minutes)
    }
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
    let target = byDay ? Double(dayTargetMinutes) / 60 : weekTargets.map(\.hours).max() ?? 0
    return max(totals.max() ?? 0, target) * 1.1
  }

  /// Die ganze gezeigte Woche, Montag bis Sonntag; `nil` bei Monat und Schuljahr.
  private var weekDomain: ClosedRange<Date>? {
    guard byDay else { return nil }
    return WorkTimeFormat.date(period.range.lowerBound)
      ... WorkTimeFormat.date(period.range.upperBound.adding(days: 1))
  }

  /// Tätigkeiten, die im Zeitraum vorkommen, in fester Reihenfolge – Farbe folgt der Tätigkeit, nie dem Rang.
  private var present: [WorkActivity] {
    WorkActivity.allCases.filter { (report.minutesByActivity[$0] ?? 0) > 0 }
  }

  var body: some View {
    let unit: Calendar.Component = byDay ? .day : .weekOfYear
    let xLabel: LocalizedStringKey = byDay ? "workTime.chart.day" : "workTime.chart.week"
    let targetKey: LocalizedStringKey = byDay ? "workTime.chart.dayTarget" : "workTime.chart.weekTarget"
    let holidayWeeks = self.holidayWeeks
    let weekTargets = self.weekTargets
    VStack(alignment: .leading, spacing: 6) {
      Chart {
        ForEach(holidayWeeks, id: \.self) { monday in
          // Hinterlegung: ein Bereichsbalken über die volle Höhe, hinter den Säulen. Für VoiceOver ausgeblendet,
          // damit kein Scheinwert (`maxHours`) im Audio-Graph landet; die Säule nennt die Ferienwoche selbst.
          BarMark(
            x: .value("workTime.chart.week", monday, unit: .weekOfYear),
            yStart: .value("workTime.chart.hours", 0.0),
            yEnd: .value("workTime.chart.hours", maxHours)
          )
          .foregroundStyle(style.selection)
          .accessibilityHidden(true)
        }
        ForEach(pieces) { piece in
          BarMark(
            x: .value(xLabel, piece.date, unit: unit),
            y: .value("workTime.chart.hours", piece.hours)
          )
          .foregroundStyle(by: .value("workTime.chart.activity", piece.activity.titleText))
          .accessibilityLabel(Text(verbatim: "\(piece.label), \(piece.activity.titleText)"))
          .accessibilityValue(Text(verbatim: WorkTimeFormat.duration(minutes: piece.minutes)))
        }
        if byDay {
          RuleMark(y: .value("workTime.chart.target", Double(dayTargetMinutes) / 60))
            .foregroundStyle(style.text)
            .lineStyle(StrokeStyle(lineWidth: 1))
            .annotation(position: .top, alignment: .leading) {
              Text(targetKey)
                .scaledFont(.listMeta)
            }
            .accessibilityLabel(Text(targetKey))
            .accessibilityValue(Text(verbatim: WorkTimeFormat.duration(minutes: dayTargetMinutes)))
        } else {
          ForEach(Array(weekTargets.enumerated()), id: \.offset) { index, target in
            RuleMark(
              xStart: .value("workTime.chart.week", target.start), xEnd: .value("workTime.chart.week", target.end),
              y: .value("workTime.chart.target", target.hours)
            )
            .foregroundStyle(style.text)
            .lineStyle(StrokeStyle(lineWidth: 1))
            .annotation(position: .top, alignment: .leading) {
              if index == 0 {
                Text(targetKey)
                  .scaledFont(.listMeta)
              }
            }
            .accessibilityLabel(Text(targetKey))
            .accessibilityValue(Text(verbatim: WorkTimeFormat.duration(minutes: target.minutes)))
            // VoiceOver nennt das Soll nur, wenn es sich ändert, nicht in jeder Woche.
            .accessibilityHidden(index > 0 && target.minutes == weekTargets[index - 1].minutes)
          }
        }
      }
      .chartForegroundStyleScale(domain: present.map(\.titleText), range: present.map { $0.color(style) })
      .chartLegend(.hidden)
      .chartYAxisLabel("workTime.chart.hoursAxis")
      .modifier(WorkTimeWeekAxis(week: weekDomain))
      .frame(height: chartHeight)
      // Eigene Legende: Die von Swift Charts bricht neben dem zweiten Diagramm nicht um und lief in „Wofür“ hinein.
      // VoiceOver braucht sie nicht, jede Säule nennt ihre Tätigkeit selbst.
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 4) {
        ForEach(present, id: \.self) { activity in
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
              .fill(activity.color(style))
              .frame(width: 8, height: 8)
            Text(verbatim: activity.titleText)
              .scaledFont(.listMeta)
          }
        }
      }
      .accessibilityHidden(true)
      // Die Hinterlegung erklärt sich sichtbar (HIG-Gutachten I-7): eigener Legendeneintrag in derselben Fläche.
      if !holidayWeeks.isEmpty {
        HStack(spacing: 6) {
          RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(style.selection)
            .frame(width: 12, height: 12)
          Text("workTime.chart.holidayWeek")
            .scaledFont(.listMeta)
        }
        .accessibilityHidden(true)
      }
    }
  }
}

/// X-Achse der Wochenansicht: immer sieben Tage mit dem Wochentag unter der Säule. Ohne feste Spanne streckte Swift
/// Charts zwei erfasste Tage über die ganze Breite und beschriftete Uhrzeiten („28. Dez., 12 Uhr“).
private struct WorkTimeWeekAxis: ViewModifier {
  let week: ClosedRange<Date>?

  func body(content: Content) -> some View {
    if let week {
      content
        .chartXScale(domain: week)
        .chartXAxis {
          AxisMarks(values: .stride(by: .day)) { _ in
            AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
          }
        }
    } else {
      content
    }
  }
}

// MARK: - Wofür

/// Wofür: Tätigkeiten als waagerechte Balken mit Dauer und Anteil. Das Wort steht über dem Balken statt an der
/// Y-Achse, damit lange Tätigkeitsnamen nicht die halbe Plotbreite belegen (HIG-Gutachten I-8); eine Legende
/// braucht es nicht.
private struct WorkTimeActivityChart: View {
  let report: WorkTimeReport

  @Environment(\.themeStyle) private var style
  /// Höhe je Zeile (Wort über dem Balken plus Balken); wächst mit der Schriftgröße.
  @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 52

  private var rows: [(activity: WorkActivity, minutes: Int)] {
    WorkActivity.allCases.compactMap { activity in
      guard let minutes = report.minutesByActivity[activity], minutes > 0 else { return nil }
      return (activity: activity, minutes: minutes)
    }
  }

  private func share(_ minutes: Int) -> String {
    let ratio = report.totalMinutes > 0 ? Double(minutes) / Double(report.totalMinutes) : 0
    return ratio.formatted(.percent.precision(.fractionLength(0)))
  }

  var body: some View {
    let rows = self.rows
    Chart {
      ForEach(rows, id: \.activity) { row in
        BarMark(
          x: .value("workTime.chart.hours", Double(row.minutes) / 60),
          y: .value("workTime.chart.activity", row.activity.titleText),
          height: .ratio(0.45)
        )
        .foregroundStyle(row.activity.color(style))
        .annotation(position: .top, alignment: .leading, spacing: 2) {
          Text(
            "workTime.chart.activityShare \(row.activity.titleText) \(WorkTimeFormat.duration(minutes: row.minutes)) \(share(row.minutes))"
          )
          .scaledFont(.listMeta)
          .monospacedDigit()
        }
        .accessibilityLabel(Text(verbatim: row.activity.titleText))
        .accessibilityValue(
          Text("workTime.chart.hoursShare \(WorkTimeFormat.duration(minutes: row.minutes)) \(share(row.minutes))"))
      }
    }
    .chartYScale(domain: rows.map(\.activity.titleText))
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartXAxisLabel("workTime.chart.hoursAxis")
    .frame(height: CGFloat(rows.count) * rowHeight + 40)
  }
}

// MARK: - Wann

/// Wann: Raster Wochentag × Stunde (6–23 Uhr, bei früherer Arbeit ab ihrer ersten Stunde), Farbstärke = Minuten (ein Farbton,
/// sequenziell); darunter Anteil
/// abends (ab 18 Uhr, Mo–Fr) und am Wochenende.
private struct WorkTimeHeatmapChart: View {
  let report: WorkTimeReport

  @Environment(\.themeStyle) private var style
  @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 380

  private struct Cell: Identifiable {
    var id: String { "\(weekday.rawValue)-\(hour)" }
    let weekday: Weekday
    let hour: Int
    let minutes: Int
  }

  /// Ab 6 Uhr; liegt Arbeit davor, beginnt das Raster bei ihrer ersten Stunde.
  private var hours: [Int] { Array(min(6, report.heatmap.map(\.hour).min() ?? 6)...23) }

  private var cells: [Cell] {
    var minutes: [String: Int] = [:]
    for cell in report.heatmap { minutes["\(cell.weekday.rawValue)-\(cell.hour)"] = cell.minutes }
    return Weekday.allCases.flatMap { weekday in
      hours.map { hour in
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

  /// Ausgeschriebener Wochentag („Dienstag“) für den Satz über dem Raster.
  private static func weekdayName(_ weekday: Weekday) -> String {
    let monday = CalendarDay(year: 2026, month: 11, day: 30)
    return WorkTimeFormat.date(monday.adding(days: weekday.rawValue - 1))
      .formatted(.dateTime.weekday(.wide))
  }

  /// Lage einer Stunde auf der Y-Achse. Negativ, damit der Morgen oben steht.
  ///
  /// Zahlen statt Text: Mit Text als Achse und `height: .ratio` zeichnete Swift Charts die Zellen als haarfeine Striche
  /// (Bildschirmfoto vom 2026-12-29); mit Anfang und Ende je Zelle steht die Höhe fest.
  private static func position(_ hour: Int) -> Double { -Double(hour) }

  /// Beschriftet wird jede zweite Stunde, an der Oberkante ihrer Zelle.
  private var labelledPositions: [Double] {
    stride(from: hours.first ?? 6, through: 23, by: 2).map { Self.position($0) }
  }

  private func share(_ minutes: Int) -> String {
    let ratio = report.totalMinutes > 0 ? Double(minutes) / Double(report.totalMinutes) : 0
    return ratio.formatted(.percent.precision(.fractionLength(0)))
  }

  var body: some View {
    let cells = self.cells
    let peak = max(cells.map(\.minutes).max() ?? 0, 1)
    // Die Aussage des Rasters als Satz (HIG-Gutachten I-6): VoiceOver muss nicht 126 Zellen durchwischen.
    let strongest = cells.max { $0.minutes < $1.minutes }
    VStack(alignment: .leading, spacing: 8) {
      if let strongest, strongest.minutes > 0 {
        Text(
          "workTime.chart.heatPeak \(Self.weekdayName(strongest.weekday)) \(strongest.hour) \(WorkTimeFormat.duration(minutes: strongest.minutes))"
        )
        .scaledFont(.detailMeta)
      }
      Chart {
        ForEach(cells) { cell in
          RectangleMark(
            x: .value("workTime.chart.weekday", Self.weekdayText(cell.weekday)),
            yStart: .value("workTime.chart.hour", Self.position(cell.hour)),
            yEnd: .value("workTime.chart.hour", Self.position(cell.hour) - 0.85),
            width: .ratio(0.9)
          )
          .foregroundStyle(
            cell.minutes == 0
              ? style.selection : style.accent.opacity(0.2 + 0.8 * Double(cell.minutes) / Double(peak)))
          .accessibilityLabel(
            Text("workTime.chart.cellLabel \(Self.weekdayText(cell.weekday)) \(cell.hour)"))
          .accessibilityValue(Text(verbatim: WorkTimeFormat.duration(minutes: cell.minutes)))
          // Leere Zellen tragen nichts bei; VoiceOver liest nur Stunden mit Arbeit.
          .accessibilityHidden(cell.minutes == 0)
        }
      }
      // Swift-Hinweis: Closures statt `map(Self.weekdayText)`: Ein unangewandter, an den Main Actor gebundener
      // statischer Methodenwert als Argument des nicht isolierten `map` ist ein Grenzfall der Isolationsprüfung.
      .chartXScale(domain: Weekday.allCases.map { Self.weekdayText($0) })
      .chartYScale(domain: Self.position(24)...Self.position(hours.first ?? 6))
      .chartYAxis {
        AxisMarks(position: .leading, values: labelledPositions) { mark in
          AxisValueLabel {
            if let position = mark.as(Double.self) { Text(verbatim: String(Int(-position))) }
          }
        }
      }
      .chartYAxisLabel("workTime.chart.hourAxis")
      .chartLegend(.hidden)
      // Zeilenhöhe bleibt gleich, auch wenn das Raster früher beginnt (18 Zeilen = 6 bis 23 Uhr).
      .frame(height: chartHeight * CGFloat(hours.count) / 18)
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
              Text(verbatim: WorkTimeFormat.duration(minutes: item.teachingMinutes + item.otherMinutes))
                .scaledFont(.listTitle)
                .monospacedDigit()
              Text(
                "workTime.classes.split \(WorkTimeFormat.duration(minutes: item.teachingMinutes)) \(WorkTimeFormat.duration(minutes: item.otherMinutes))"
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
