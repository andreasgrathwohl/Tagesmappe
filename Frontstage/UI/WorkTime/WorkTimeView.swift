import CoreTransferable
import FrontstageCore
import SwiftUI
import UniformTypeIdentifiers

/// Darstellung der Arbeitszeit; reine Formatierung über Systemformate (UI-15), keine Logik.
enum WorkTimeFormat {
  /// Mitternacht des Kalendertags in der Gerätezeitzone.
  static func date(_ day: CalendarDay) -> Date {
    Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
  }

  /// Stunden als Zahl mit höchstens einer Nachkommastelle („38,5“).
  static func hoursNumber(_ minutes: Int) -> String {
    (Double(minutes) / 60).formatted(.number.precision(.fractionLength(0...1)))
  }

  /// Stunden mit Vorzeichen („+2,5“, „−1“).
  static func signedHoursNumber(_ minutes: Int) -> String {
    (Double(minutes) / 60).formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()))
  }

  /// „7 Std., 30 Min.“ – Systemformat der Dauer.
  static func duration(minutes: Int) -> String {
    Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }

  /// Laufende Dauer sekundengenau („1:05:09“).
  static func clock(seconds: TimeInterval) -> String {
    Duration.seconds(Int(max(0, seconds))).formatted(.time(pattern: .hourMinuteSecond))
  }

  static func time(_ date: Date) -> String {
    date.formatted(.dateTime.hour().minute())
  }

  /// „Montag, 30. November“.
  static func longDate(_ day: CalendarDay) -> String {
    date(day).formatted(.dateTime.weekday(.wide).day().month(.wide))
  }

  /// Zeitraum als Text: „KW 48 · 23.–29. Nov.“, „November 2026“, „Schuljahr 2026/27“.
  static func periodTitle(_ period: WorkTimePeriod) -> String {
    let first = period.range.lowerBound
    switch period.kind {
    case .week:
      // Swift-Hinweis: Ein Bereich von Daten formatiert sich mit dem Intervallstil des Systems.
      let interval = (date(first)..<date(period.range.upperBound))
        .formatted(.interval.day().month(.abbreviated))
      return String(localized: "workTime.period.weekTitle \(first.isoWeek.week) \(interval)")
    case .month:
      return date(first).formatted(.dateTime.month(.wide).year())
    case .schoolYear:
      let text = String(format: "%d/%02d", first.year, (first.year + 1) % 100)
      return String(localized: "workTime.period.schoolYearTitle \(text)")
    }
  }
}

/// Die CSV des Zeitraums für den Teilen-Dialog. Die Datei entsteht erst, wenn ein Ziel gewählt wird (wie
/// `BoardDrawingPDF`).
///
/// Swift-Hinweis: `@MainActor @Sendable () throws -> URL` ist eine Funktion, die auf dem Haupt-Thread laufen muss
/// und zwischen Threads weitergereicht werden darf; der Export ruft sie mit `await` auf.
struct WorkTimeCSVFile: Transferable, Sendable {
  let export: @MainActor @Sendable () throws -> URL

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .commaSeparatedText) { value in
      SentTransferredFile(try await value.export())
    }
  }
}

/// Bereich „Arbeitszeit“ (UI-18): eine scrollende Seite, oben die Uhr, darunter Zeitraum, Kennzahlen und
/// Abschnitte der Auswertung.
struct WorkTimeView: View {
  @Bindable var model: WorkTimeModel

  @Environment(\.themeStyle) private var style
  @State private var sheet: WorkTimeSheet?

  /// Welches Blatt offen ist.
  private enum WorkTimeSheet: Identifiable {
    case add, entries, settings
    var id: Self { self }
  }

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel) {
    self.model = model
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
          WorkTimeClockCard(model: model)
          WorkTimePeriodBar(model: model)
          if let report = model.report, let period = model.period {
            WorkTimeKeyFigures(model: model, report: report)
            WorkTimeReportSections(model: model, report: report, period: period)
          } else {
            WorkTimeNoSchoolYear()
          }
        }
        .padding(DayViewLayout.detailPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .themedBackground()
      .navigationTitle(Text("app.section.workTime"))
      .toolbar { toolbar }
    }
    .sheet(item: $sheet) { item in
      switch item {
      case .add: WorkTimeEntrySheet(model: model, entry: nil)
      case .entries: WorkTimeEntriesView(model: model)
      case .settings: WorkTimeSettingsSheet(model: model)
      }
    }
    .alert(
      Text("workTime.error.title"), isPresented: errorShown,
      actions: { Button("workTime.ok") { model.clearError() } },
      message: { Text(LocalizedStringKey(model.errorMessageKey ?? "workTime.error.save")) })
  }

  private var errorShown: Binding<Bool> {
    Binding(get: { model.errorMessageKey != nil }, set: { if !$0 { model.clearError() } })
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem {
      Button("workTime.add", systemImage: "plus") { sheet = .add }
    }
    ToolbarItem {
      Button("workTime.entries", systemImage: "list.bullet") { sheet = .entries }
    }
    ToolbarItem {
      ShareLink(
        item: WorkTimeCSVFile(export: { [model] in try model.exportCSV() }),
        preview: SharePreview(Text("workTime.share"))
      ) {
        Label("workTime.share", systemImage: "square.and.arrow.up")
      }
      .disabled(model.period == nil)
    }
    ToolbarItem {
      Button("workTime.settings", systemImage: "gearshape") { sheet = .settings }
    }
    ToolbarItem { HelpButton(topic: .workTime) }
  }
}

/// Zeitraum-Umschalter (UI-18): Woche · Monat · Schuljahr, Vor/Zurück und der Zeitraum als Text.
private struct WorkTimePeriodBar: View {
  @Bindable var model: WorkTimeModel

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Picker("workTime.period", selection: $model.periodKind) {
        Text("workTime.period.week").tag(WorkTimePeriodKind.week)
        Text("workTime.period.month").tag(WorkTimePeriodKind.month)
        Text("workTime.period.schoolYear").tag(WorkTimePeriodKind.schoolYear)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      if let period = model.period {
        HStack(spacing: 8) {
          Button {
            model.shift(by: -1)
          } label: {
            Label("workTime.period.previous", systemImage: "chevron.left")
              .labelStyle(.iconOnly)
              .frame(minWidth: 44, minHeight: 44)
          }
          .disabled(!model.canShift(by: -1))
          Text(verbatim: WorkTimeFormat.periodTitle(period))
            .scaledFont(.listTitle)
            .monospacedDigit()
          Button {
            model.shift(by: 1)
          } label: {
            Label("workTime.period.next", systemImage: "chevron.right")
              .labelStyle(.iconOnly)
              .frame(minWidth: 44, minHeight: 44)
          }
          .disabled(!model.canShift(by: 1))
        }
      }
    }
  }
}

/// Schuljahr gewählt, aber keines angelegt (UI-13): ruhige Aussage mit Sprung nach Einrichten.
private struct WorkTimeNoSchoolYear: View {
  @Environment(\.showSetup) private var showSetup

  var body: some View {
    ContentUnavailableView {
      Label("workTime.noSchoolYear", systemImage: "calendar.badge.exclamationmark")
    } actions: {
      Button("workTime.setupSchoolYear") { showSetup() }
    }
  }
}

/// Kennzahlen (UI-18): vier gleich breite Kacheln, Zahl groß, Bezeichnung klein (UI-6). Am iPad quer in einer
/// Reihe, schmal 2 × 2 (adaptives Raster).
private struct WorkTimeKeyFigures: View {
  let model: WorkTimeModel
  let report: WorkTimeReport

  @Environment(\.showSetup) private var showSetup

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 150), spacing: DayViewLayout.tileSpacing, alignment: .top)],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        WorkTimeFigureTile(
          value: Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber(report.totalMinutes))"),
          label: Text("workTime.figure.actual"))
        WorkTimeFigureTile(
          value: Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber(model.periodTargetMinutes))"),
          label: Text(
            "workTime.figure.target \(WorkTimeFormat.signedHoursNumber(report.totalMinutes - model.periodTargetMinutes))"
          ))
        if let balance = model.yearBalanceMinutes {
          WorkTimeFigureTile(
            value: Text("workTime.hoursValue \(WorkTimeFormat.signedHoursNumber(balance))"),
            label: Text("workTime.figure.yearBalance"))
        } else {
          WorkTimeFigureTile(value: Text(verbatim: "–"), label: Text("workTime.figure.yearBalance")) {
            Button("workTime.setupSchoolYear") { showSetup() }
              .scaledFont(.detailMeta)
          }
        }
        WorkTimeFigureTile(
          value: report.averagePerWorkedDayMinutes.map {
            Text("workTime.hoursValue \(WorkTimeFormat.hoursNumber($0))")
          } ?? Text(verbatim: "–"),
          label: Text("workTime.figure.average"))
      }
      if model.yearBalanceMinutes == nil {
        Text("workTime.yearHint")
          .scaledFont(.detailMeta)
      }
      if let weekTarget = model.teachingWeekTargetMinutes {
        Text("workTime.teachingWeekTarget \(WorkTimeFormat.hoursNumber(weekTarget))")
          .scaledFont(.detailMeta)
      }
      if let projection = model.projectionMinutes {
        Text("workTime.projection \(WorkTimeFormat.hoursNumber(projection))")
          .scaledFont(.detailMeta)
      }
    }
  }
}

/// Eine Kennzahl: Zahl groß, Bezeichnung klein; Fläche in der Auswahlfarbe, nicht getönt – Kennzahlen sind keine
/// Ziele zum Antippen (UI-9).
private struct WorkTimeFigureTile<Accessory: View>: View {
  let value: Text
  let label: Text
  @ViewBuilder var accessory: () -> Accessory

  @Environment(\.themeStyle) private var style

  init(value: Text, label: Text, @ViewBuilder accessory: @escaping () -> Accessory) {
    self.value = value
    self.label = label
    self.accessory = accessory
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      value
        .scaledFont(.detailTitle)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
      label
        .scaledFont(.detailMeta)
      accessory()
    }
    .foregroundStyle(style.text)
    .padding(12)
    .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
    .background(
      RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.selection))
    .accessibilityElement(children: .combine)
  }
}

extension WorkTimeFigureTile where Accessory == EmptyView {
  init(value: Text, label: Text) {
    self.init(value: value, label: label) { EmptyView() }
  }
}
