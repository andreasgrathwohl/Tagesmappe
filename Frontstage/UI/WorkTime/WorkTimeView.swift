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

  /// „7 Std., 30 Min.“ – Systemformat der Dauer. Die einzige Schreibweise für Dauern auf der ganzen Seite
  /// (Kennzahlen, Diagramm-Beschriftungen, Listen, Einstellungen), damit nicht „38,5 h“ neben „7 Std., 30 Min.“
  /// steht (HIG-Gutachten M-8, UI-15 Systemformate). Nur die Achsen der Diagramme zählen Stunden als Zahl.
  static func duration(minutes: Int) -> String {
    Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }

  /// Dauer mit Vorzeichen („+2 Std., 30 Min.“, „−1 Std.“); null ohne Vorzeichen. Das Systemformat der Dauer
  /// kennt kein „+“, deshalb wird das Zeichen vorangestellt.
  static func signedDuration(minutes: Int) -> String {
    let sign = minutes > 0 ? "+" : (minutes < 0 ? "\u{2212}" : "")
    return sign + duration(minutes: abs(minutes))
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
  let layout: Layout

  /// `.report` (iPhone, UI-32): ohne Uhr und „Nachtragen“ – beides steht dort unter „Heute“.
  enum Layout {
    case full, report
  }

  @Environment(\.themeStyle) private var style
  @State private var sheet: WorkTimeSheet?
  /// Geöffnete Seiten am iPhone (UI-37); an iPad und Mac immer leer, dort öffnen Blätter.
  @State private var path: [WorkTimePage] = []
  /// Seite, von der der nächste Zeitraum hereinschiebt.
  @State private var pagingEdge = Edge.trailing

  /// Welches Blatt offen ist.
  private enum WorkTimeSheet: Identifiable {
    case add, entries, settings
    var id: Self { self }
  }

  /// Orte, zu denen man am iPhone geht und zurückwischt. Eingaben mit „Abbrechen“ und „Sichern“ bleiben Blätter.
  private enum WorkTimePage: Hashable {
    case entries, settings
  }

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel, layout: Layout = .full) {
    self.model = model
    self.layout = layout
  }

  var body: some View {
    stack {
      ScrollView {
        VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
          if layout == .full { WorkTimeClockCard(model: model) }
          WorkTimePeriodBar(model: model, layout: layout, shift: shift)
          if layout == .report {
            PagingContainer(page: model.period, edge: pagingEdge, alignment: .top) { report }
              #if os(iOS)
                // Seitliches Wischen blättert durch die Zeiträume (UI-37). Nicht über dem Umschalter „Woche · Monat ·
                // Schuljahr“: Dessen Feld lässt sich selbst ziehen.
                .contentShape(Rectangle())
                .pageSwipe(isEnabled: true, onSwipe: shift)
              #endif
          } else {
            report
          }
        }
        .padding(DayViewLayout.detailPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      #if DEBUG
        // Nur für die Bildschirmfotos im CI-Lauf: das Ende der Auswertung statt des Anfangs.
        .defaultScrollAnchor(DebugLaunch.showsReportEnd ? .bottom : nil)
      #endif
      .themedBackground()
      .navigationTitle(Text(layout == .full ? "app.section.workTime" : "phone.tab.report"))
      .toolbar { toolbar }
      .navigationDestination(for: WorkTimePage.self) { page in
        switch page {
        case .entries: WorkTimeEntriesView(model: model, isPushed: true)
        case .settings: WorkTimeSettingsSheet(model: model, isPushed: true)
        }
      }
    }
    #if os(iOS)
      .sensoryFeedback(.selection, trigger: model.period) { _, _ in layout == .report }
    #endif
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
    // Menü „Arbeitszeit“ (⌥⌘N, ⌥⌘E): Blatt öffnen. Den Wechsel in diesen Bereich übernimmt `RootView`. `initial:
    // true`, weil der Bereich beim ersten Aufruf erst durch den Wechsel entsteht.
    // Auf `requestID` statt `pendingAction`: derselbe Wunsch zweimal löst zweimal aus.
    .onChange(of: WorkTimeCommandCenter.shared.requestID, initial: true) { _, _ in
      handle(WorkTimeCommandCenter.shared.pendingAction)
    }
  }

  /// Navigationsstapel des Bereichs. Am Mac ohne Pfad: Dort öffnen Blätter, der Pfad bliebe immer leer. Vermutlich
  /// vergleicht SwiftUI dort beim Wechsel des Bereichs in der Seitenleiste die Pfade zweier Stapel und bricht bei
  /// verschiedenen Typen ab (Absturz in v0.1.10, siehe `WeekGridView`).
  ///
  /// Swift-Hinweis: Mit `path` führt die App selbst auf eine Seite (auch per Link von außen). Wischen vom Rand zurück und
  /// der Zurück-Knopf kürzen den Pfad von allein. `@ViewBuilder` am Parameter erlaubt den Aufruf wie bei einem Container
  /// (`stack { … }`).
  @ViewBuilder private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    #if os(macOS)
      NavigationStack { content() }
    #else
      NavigationStack(path: $path) { content() }
    #endif
  }

  @ViewBuilder private var report: some View {
    // Eigener Stapel: `PagingContainer` legte die Teile sonst übereinander.
    VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
      if let report = model.report, let period = model.period {
        WorkTimeKeyFigures(model: model, report: report, layout: layout)
        WorkTimeReportSections(model: model, report: report, period: period)
      } else {
        WorkTimeNoSchoolYear()
      }
    }
  }

  /// Einen Zeitraum vor oder zurück; am iPhone schiebt er sich aus der Richtung herein, in der er liegt.
  private func shift(by steps: Int) {
    guard model.canShift(by: steps) else { return }
    guard layout == .report else {
      model.shift(by: steps)
      return
    }
    pagingEdge = steps < 0 ? .leading : .trailing
    withAnimation(PagingMotion.animation) { model.shift(by: steps) }
  }

  private func open(_ page: WorkTimePage) {
    if layout == .report {
      path = [page]
    } else {
      sheet = page == .entries ? .entries : .settings
    }
  }

  /// Erledigt einen Wunsch aus dem Menü, der ein Blatt dieses Bereichs braucht.
  private func handle(_ action: WorkTimeCommandCenter.PendingAction?) {
    switch action {
    case .addEntry:
      sheet = .add
    case .showEntries:
      // Am iPhone läge ein offenes Blatt sonst über der Seite.
      if layout == .report { sheet = nil }
      open(.entries)
    case .showSection, nil:
      return
    }
    WorkTimeCommandCenter.shared.pendingAction = nil
  }

  private var errorShown: Binding<Bool> {
    Binding(get: { model.errorMessageKey != nil }, set: { if !$0 { model.clearError() } })
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    // Swift-Hinweis: `.help` zeigt am Mac beim Verweilen einen Hilfetext (Tooltip); die Symbolknöpfe der Leiste
    // tragen dort sonst kein Wort.
    if layout == .full {
      ToolbarItem {
        Button("workTime.add", systemImage: "plus") { sheet = .add }
          .help("workTime.add.help")
      }
    }
    ToolbarItem {
      Button("workTime.entries", systemImage: "list.bullet") { open(.entries) }
        .help("workTime.entries.help")
    }
    ToolbarItem {
      // Am iPad erst vorbereiten (mit Rückmeldung), dann teilen; mit `ShareLink` wirkte die App bis zum Dialog
      // eingefroren. Am Mac bleibt `ShareLink`.
      #if os(iOS)
        PreparedShareButton(titleKey: "workTime.share") { [model] in try await model.exportCSVInBackground() }
          .disabled(model.period == nil)
          .help("workTime.share")
      #else
        ShareLink(
          item: WorkTimeCSVFile(export: { [model] in try model.exportCSV() }),
          preview: SharePreview(Text("workTime.share"))
        ) {
          Label("workTime.share", systemImage: "square.and.arrow.up")
        }
        .disabled(model.period == nil)
        .help("workTime.share")
      #endif
    }
    ToolbarItem {
      Button("workTime.settings", systemImage: "gearshape") { open(.settings) }
        .help("workTime.settings.help")
    }
    ToolbarItem { HelpButton(topic: .workTime) }
  }
}

/// Zeitraum-Umschalter (UI-18): Woche · Monat · Schuljahr, Vor/Zurück und der Zeitraum als Text.
private struct WorkTimePeriodBar: View {
  @Bindable var model: WorkTimeModel
  let layout: WorkTimeView.Layout
  let shift: @MainActor (Int) -> Void

  var body: some View {
    #if os(macOS)
      // Am Mac steht beides in einer Zeile (UI-42); das kleinste Fenster reicht dafür.
      HStack(spacing: 20) {
        kindPicker.fixedSize()
        stepper
        Spacer(minLength: 0)
      }
    #else
      VStack(alignment: .leading, spacing: 8) {
        kindPicker
        stepper
      }
    #endif
  }

  private var kindPicker: some View {
    Picker("workTime.period", selection: $model.periodKind) {
      Text("workTime.period.week").tag(WorkTimePeriodKind.week)
      Text("workTime.period.month").tag(WorkTimePeriodKind.month)
      Text("workTime.period.schoolYear").tag(WorkTimePeriodKind.schoolYear)
    }
    .pickerStyle(.segmented)
    .labelsHidden()
  }

  /// Pfeile und Zeitraum. Am Mac ohne Rahmen: Der Systemknopf zöge sich um die Tippfläche zu einem großen Kasten auf.
  @ViewBuilder private var stepper: some View {
    if let period = model.period {
      HStack(spacing: 8) {
        Button {
          shift(-1)
        } label: {
          Label("workTime.period.previous", systemImage: "chevron.left")
            .labelStyle(.iconOnly)
            .frame(minWidth: DayViewLayout.controlHeight, minHeight: DayViewLayout.controlHeight)
            .contentShape(Rectangle())
        }
        .disabled(!model.canShift(by: -1))
        .help("workTime.period.previous")
        Text(verbatim: WorkTimeFormat.periodTitle(period))
          .scaledFont(.listTitle)
          .monospacedDigit()
          .multilineTextAlignment(layout == .report ? .center : .leading)
          // Am iPhone stehen die Pfeile fest am Rand, statt mit der Textlänge zu wandern.
          .frame(maxWidth: layout == .report ? .infinity : nil)
          .accessibilityIdentifier("workTime.period.title")
          #if os(iOS)
            .contentShape(Rectangle())
            .pageSwipe(isEnabled: layout == .report, onSwipe: shift)
          #endif
        Button {
          shift(1)
        } label: {
          Label("workTime.period.next", systemImage: "chevron.right")
            .labelStyle(.iconOnly)
            .frame(minWidth: DayViewLayout.controlHeight, minHeight: DayViewLayout.controlHeight)
            .contentShape(Rectangle())
        }
        .disabled(!model.canShift(by: 1))
        .help("workTime.period.next")
      }
      #if os(macOS)
        .buttonStyle(.borderless)
      #endif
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
  let layout: WorkTimeView.Layout

  @Environment(\.showSetup) private var showSetup
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Alle Zahlen der Kacheln; ändert sich eine, rollen die Ziffern (UI-28.11).
  private var figures: [Int?] {
    [report.totalMinutes, model.periodTargetMinutes, model.yearBalanceMinutes, report.averagePerWorkedDayMinutes]
  }

  /// Am Mac vier gleiche Spalten über die ganze Breite (UI-42): Es sind immer vier Kacheln, und ein anpassendes Raster
  /// ließe rechts eine leere Spalte.
  private var columns: [GridItem] {
    #if os(macOS)
      Array(repeating: GridItem(.flexible(), spacing: DayViewLayout.tileSpacing, alignment: .top), count: 4)
    #else
      [GridItem(.adaptive(minimum: 150), spacing: DayViewLayout.tileSpacing, alignment: .top)]
    #endif
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(
        columns: columns,
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        WorkTimeFigureTile(
          value: Text(verbatim: WorkTimeFormat.duration(minutes: report.totalMinutes)),
          label: Text("workTime.figure.actual"))
        WorkTimeFigureTile(
          value: Text(verbatim: WorkTimeFormat.duration(minutes: model.periodTargetMinutes)),
          label: Text(
            "workTime.figure.target \(WorkTimeFormat.signedDuration(minutes: report.totalMinutes - model.periodTargetMinutes))"
          ))
        if let balance = model.yearBalanceMinutes {
          WorkTimeFigureTile(
            value: Text(verbatim: WorkTimeFormat.signedDuration(minutes: balance)),
            label: Text("workTime.figure.yearBalance"))
        } else {
          WorkTimeFigureTile(value: Text(verbatim: "–"), label: Text("workTime.figure.yearBalance")) {
            Button("workTime.setupSchoolYear") { showSetup() }
              .scaledFont(.detailMeta)
              .frame(minHeight: 44)
              .contentShape(Rectangle())
          }
        }
        WorkTimeFigureTile(
          value: report.averagePerWorkedDayMinutes.map {
            Text(verbatim: WorkTimeFormat.duration(minutes: $0))
          } ?? Text(verbatim: "–"),
          label: Text("workTime.figure.average"))
      }
      .environment(\.isCompactFigure, layout == .report)
      .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: figures)
      if model.yearBalanceMinutes == nil {
        Text("workTime.yearHint")
          .scaledFont(.detailMeta)
      }
      if let weekTarget = model.teachingWeekTargetMinutes {
        Text("workTime.teachingWeekTarget \(WorkTimeFormat.duration(minutes: weekTarget))")
          .scaledFont(.detailMeta)
      }
      if let projection = model.projectionMinutes {
        Text("workTime.projection \(WorkTimeFormat.duration(minutes: projection))")
          .scaledFont(.detailMeta)
      }
    }
  }
}

extension EnvironmentValues {
  /// Kennzahlen in der Größe fürs iPhone; setzt `WorkTimeKeyFigures` für alle Kacheln zugleich.
  @Entry var isCompactFigure = false
}

/// Eine Kennzahl: Zahl groß, Bezeichnung klein; Fläche in der Auswahlfarbe, nicht getönt – Kennzahlen sind keine
/// Ziele zum Antippen (UI-9).
private struct WorkTimeFigureTile<Accessory: View>: View {
  let value: Text
  let label: Text
  /// Mit Zubehör (Knopf) bleibt die Kachel für VoiceOver ein Behälter, damit der Knopf einzeln erreichbar ist;
  /// ohne Zubehör wird sie zu einem Element zusammengefasst.
  let hasAccessory: Bool
  @ViewBuilder var accessory: () -> Accessory

  @Environment(\.themeStyle) private var style
  @Environment(\.isCompactFigure) private var isCompact
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  /// Eine Zahl in einer Zeile: am Mac immer (UI-42), am iPhone außer bei Bedienungshilfe-Größen.
  private var isSingleLine: Bool {
    #if os(macOS)
      true
    #else
      isCompact && !dynamicTypeSize.isAccessibilitySize
    #endif
  }

  /// Einzeilige Zahlen brauchen weniger Höhe.
  private var minHeight: CGFloat {
    #if os(macOS)
      76
    #else
      isCompact ? 72 : 96
    #endif
  }

  init(value: Text, label: Text, @ViewBuilder accessory: @escaping () -> Accessory) {
    self.init(value: value, label: label, hasAccessory: true, accessory: accessory)
  }

  init(value: Text, label: Text, hasAccessory: Bool, @ViewBuilder accessory: @escaping () -> Accessory) {
    self.value = value
    self.label = label
    self.hasAccessory = hasAccessory
    self.accessory = accessory
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      value
        // Am iPhone eine Stufe kleiner: „10 Std., 10 Min.“ bleibt in der halben Breite eine Zeile.
        .scaledFont(isCompact ? .materialName : .detailTitle, weight: .semibold)
        .monospacedDigit()
        // Zahlenübergang (UI-28.11); die Animation liefert `WorkTimeKeyFigures`.
        .contentTransition(.numericText())
        .lineLimit(isSingleLine ? 1 : 2)
        .minimumScaleFactor(isSingleLine ? 0.6 : 0.8)
      label
        .scaledFont(.detailMeta)
      accessory()
    }
    .foregroundStyle(style.text)
    .padding(12)
    // `maxHeight` füllt die Rasterzeile: Kacheln nebeneinander sind gleich hoch, auch bei längerer Bezeichnung.
    .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
    .background(
      RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.selection))
    .accessibilityElement(children: hasAccessory ? .contain : .combine)
  }
}

extension WorkTimeFigureTile where Accessory == EmptyView {
  init(value: Text, label: Text) {
    self.init(value: value, label: label, hasAccessory: false) { EmptyView() }
  }
}
