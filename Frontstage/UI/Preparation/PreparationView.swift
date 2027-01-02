import FrontstageCore
import SwiftUI

/// Datumsdarstellung der Vorbereiten-Ansichten (Systemformat, deutsche Ausgabe über das Gebietsschema).
enum PreparationFormat {
  static func date(_ day: CalendarDay) -> Date {
    Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
  }

  static func shortDate(_ day: CalendarDay) -> String {
    date(day).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
  }

  static func longDate(_ day: CalendarDay) -> String {
    date(day).formatted(.dateTime.weekday(.wide).day().month(.wide))
  }

  static func weekRange(from start: CalendarDay) -> String {
    let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
    return "\(date(start).formatted(format)) – \(date(start.adding(days: 6)).formatted(format))"
  }
}

/// Hinweis nach einer Aktion im Vorbereiten-Bereich.
enum PreparationNotice: Equatable {
  case outsideGrantedFolders
  case saveFailed
  case noNextLesson
  case blockedBySource
  case copied(Int)
  /// Verschieben (FR-8.1): an der Stunde ist nichts vorbereitet bzw. die Zielstunde findet nicht statt.
  case nothingToMove
  case moveTargetCancelled

  var message: Text {
    switch self {
    case .outsideGrantedFolders: Text("preparation.outsideGrants")
    case .saveFailed: Text("preparation.saveFailed")
    case .noNextLesson: Text("preparation.noNextLesson")
    case .blockedBySource: Text("preparation.blockedBySource")
    case .copied(let count): Text("preparation.copied \(count)")
    case .nothingToMove: Text("preparation.move.nothing")
    case .moveTargetCancelled: Text("preparation.move.targetCancelled")
    }
  }

  init(_ error: AssignError) {
    switch error {
    case .outsideGrantedFolders: self = .outsideGrantedFolders
    case .saveFailed: self = .saveFailed
    }
  }
}

/// Alert für `PreparationNotice`; bei „außerhalb freigegebener Ordner“ mit Knopf „Ordner freigeben“,
/// der nach Einrichten springt (`showSetup` setzt `RootView`).
private struct PreparationNoticeAlert: ViewModifier {
  @Binding var notice: PreparationNotice?
  @Environment(\.showSetup) private var showSetup

  func body(content: Content) -> some View {
    content.alert(
      notice?.message ?? Text(verbatim: ""),
      isPresented: Binding(
        get: { notice != nil },
        set: { if !$0 { notice = nil } }),
      presenting: notice
    ) { notice in
      if notice == .outsideGrantedFolders {
        Button("preparation.grantFolder") { showSetup() }
      }
      Button("preparation.ok", role: .cancel) {}
    }
  }
}

extension View {
  func preparationNotice(_ notice: Binding<PreparationNotice?>) -> some View {
    modifier(PreparationNoticeAlert(notice: notice))
  }
}

/// Legt das View-Modell des Vorbereitens an; es entsteht je Datenort neu (`DataScopedRoot`).
struct PreparationScreen: View {
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    PreparationHost(environment: environment)
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung von `PreparationScreen`.
private struct PreparationHost: View {
  let environment: AppEnvironment

  /// Am Mac das Wochenraster (UI-29.3, FR-3.6), am iPad unverändert Liste und Detail.
  var body: some View {
    ModelHost { PreparationViewModel(environment: environment) } content: { model in
      #if os(macOS)
        WeekGridView(model: model)
      #else
        PreparationView(model: model)
      #endif
    }
  }
}

/// Vorbereiten (FR-3, FR-7): links die Woche, rechts die Einzelheiten der gewählten Stunde.
/// Systemstandard (`NavigationSplitView`, `List`); die Zeilen sprechen die Grammatik der Tagesansicht (UI-28.7), die
/// Wochenspalte ist Glas wie dort (UI-28.3), Wochenwechsel schieben mit Richtung (UI-28.11).
struct PreparationView: View {
  @Bindable var model: PreparationViewModel

  @State private var notice: PreparationNotice?
  @State private var assignTarget: MaterialLinkItem?
  @State private var showSubstitute = false
  @Environment(AppEnvironment.self) private var environment
  @Environment(\.themeStyle) private var style
  /// Richtung des letzten Wochenwechsels (UI-28.11).
  @State private var pagingEdge: Edge = .trailing
  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  init(model: PreparationViewModel) {
    self.model = model
  }

  var body: some View {
    NavigationSplitView {
      week
        .navigationTitle(Text(verbatim: PreparationFormat.weekRange(from: model.weekStart)))
        .toolbar { toolbar }
        #if os(iOS)
          // Breiter als die Vorgabe des Systems, damit Klasse, Fach und Uhrzeit nebeneinander passen (UI-35).
          // Swift-Hinweis: Der Modifikator gehört an den Inhalt der Spalte, nicht an die geteilte Ansicht; bei schmaler
          // Breite (eine Spalte) wirkt er nicht.
          .navigationSplitViewColumnWidth(min: 340, ideal: 380, max: 440)
        #endif
    } detail: {
      if let key = model.selection {
        // Neue Identität je Stunde: Felder und Dialoge des Details beginnen frisch (`onDisappear` speichert).
        LessonDetailView(key: key, model: model)
          .id(key.storageText)
      } else {
        ContentUnavailableView("preparation.selectLesson", systemImage: "tray.full")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .themedBackground(extendsUnderSidebar: true)
      }
    }
    // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
    .onChange(of: model.actions.store.revision) {
      model.reload()
      preselect()
    }
    #if os(macOS)
      // Menü „Darstellung“: Diese Woche ⌘T, Woche zurück ⌘←, Woche vor ⌘→ (UI-26).
      .focusedSceneValue(
        \.weekNavigation,
        TimeNavigation(
          previousTitle: "preparation.previousWeek", todayTitle: "preparation.thisWeek",
          nextTitle: "preparation.nextWeek",
          previous: { page(.leading) { model.showPreviousWeek() } }, today: { showThisWeek() },
          next: { page(.trailing) { model.showNextWeek() } }))
    #endif
    // Die Auswahl gehört zur angezeigten Woche; danach beginnt die neue Woche mit ihrer Vorauswahl (UI-35).
    .onChange(of: model.weekStart) {
      model.selection = nil
      preselect()
    }
    .onAppear { preselect(updatingAutomatic: true) }
    #if os(iOS)
      .onChange(of: horizontalSizeClass) { preselect() }
    #endif
    .preparationNotice($notice)
    .preparationMoving(model.moves, week: WeekGridModel.assignTargets(in: model.days), notice: $notice)
    .sheet(isPresented: $showSubstitute) {
      SubstituteLessonSheet(model: model)
    }
    .sheet(item: $assignTarget) { item in
      AssignLessonSheet(item: item, lessons: model.upcomingLessons(days: 14)) { lesson in
        model.actions.move(linkID: item.id, to: lesson.key)
        model.reload()
      }
    }
  }

  /// Vorauswahl nur bei regulärer Breite: Schmal schöbe sie das Detail ungefragt über die Woche (UI-35).
  private func preselect(updatingAutomatic: Bool = false) {
    #if os(iOS)
      if horizontalSizeClass == .regular { model.preselect(updatingAutomatic: updatingAutomatic) }
    #endif
  }

  // MARK: Woche

  /// Am Mac steht das Blättern links (`.navigation`) und die ändernde Aktion „Vertretungsstunde“ rechts
  /// (`.primaryAction`, UI-26); am iPad steht das Blättern fest über der Liste (`weekBar`, UI-35) – in der
  /// Werkzeugleiste der Spalte verschwand es im Überlauf.
  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    #if os(macOS)
      ToolbarItemGroup(placement: .navigation) {
        weekButtons
      }
      ToolbarItem(placement: .primaryAction) { substituteButton }
    #else
      ToolbarItem(placement: .primaryAction) { substituteButton }
    #endif
    ToolbarItem { HelpButton(topic: .preparation) }
  }

  #if os(macOS)
    @ViewBuilder private var weekButtons: some View {
      Button("preparation.previousWeek", systemImage: "chevron.left") { page(.leading) { model.showPreviousWeek() } }
        .help("preparation.previousWeek")
      Button("preparation.thisWeek") { showThisWeek() }
      Button("preparation.nextWeek", systemImage: "chevron.right") { page(.trailing) { model.showNextWeek() } }
        .help("preparation.nextWeek")
    }
  #else
    /// ‹ Diese Woche › über der Liste, als Glas wie die Smartboard-Leiste; die Liste läuft darunter durch.
    private var weekBar: some View {
      HStack(spacing: 0) {
        Button { page(.leading) { model.showPreviousWeek() } } label: {
          weekArrow("preparation.previousWeek", systemImage: "chevron.left")
        }
        Button { showThisWeek() } label: {
          Text("preparation.thisWeek")
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        Button { page(.trailing) { model.showNextWeek() } } label: {
          weekArrow("preparation.nextWeek", systemImage: "chevron.right")
        }
      }
      .scaledFont(.action)
      .buttonStyle(.plain)
      .foregroundStyle(style.accent)
      .padding(.horizontal, 4)
      .glassEffect(.regular, in: Capsule())
      .padding(.horizontal, 16)
      .padding(.vertical, 4)
    }

    /// Swift-Hinweis: Bei `.plain` zählt als Trefferfläche nur das Etikett – der Rahmen gehört deshalb hinein.
    private func weekArrow(_ title: LocalizedStringKey, systemImage: String) -> some View {
      Label(title, systemImage: systemImage)
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
  #endif

  /// Wochenwechsel mit Richtung (UI-28.11): Die neue Woche schiebt sich von der Seite des Pfeils herein.
  private func page(_ edge: Edge, _ change: () -> Void) {
    pagingEdge = edge
    withAnimation(PagingMotion.animation) { change() }
  }

  /// „Diese Woche“ schiebt aus der Richtung, in der sie liegt.
  private func showThisWeek() {
    page(model.weekStartForToday < model.weekStart ? .leading : .trailing) { model.showThisWeek() }
  }

  private var substituteButton: some View {
    Button("preparation.substitute", systemImage: "plus") { showSubstitute = true }
      .help("preparation.substitute")
  }

  private var week: some View {
    PagingContainer(page: model.weekStart, edge: pagingEdge) {
      List(selection: $model.selection) {
        weekContent
      }
      // Kein eigener deckender Grund: die Spalte ist Glas des Systems (UI-28.3).
      .glassColumnBackground()
    }
    #if os(iOS)
      .safeAreaInset(edge: .top, spacing: 0) { weekBar }
    #endif
  }

  /// „Woche vorladen“ (FR-3.8, UI-55): als Zeile statt in der Werkzeugleiste der Spalte, wo ein dritter Knopf in den
  /// Überlauf rutschte (UI-35) und der Stand keinen Platz hätte.
  private var preloadRow: some View {
    let storage = environment.storage
    let summary = storage.preloadSummary(for: model.weekMaterial)
    return Button {
      // Kein `.disabled` während des Ladens: Es graute den Stand aus, der gerade dann zu lesen sein soll.
      if !storage.isPreloading { Task { await model.preloadWeek() } }
    } label: {
      HStack(spacing: DayViewLayout.tileSpacing) {
        VStack(alignment: .leading, spacing: 2) {
          Text("preload.week")
            .scaledFont(.listTitle)
            .foregroundStyle(style.accent)
          PreloadStatusView(summary: summary, isRunning: storage.isPreloading, isOnline: storage.isOnline)
            .scaledFont(.listMeta)
            .foregroundStyle(style.text)
        }
        Spacer(minLength: 0)
        PreloadStatusIcon(summary: summary, isRunning: storage.isPreloading)
          .foregroundStyle(style.accent)
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
  }

  @ViewBuilder private var weekContent: some View {
    if !model.weekMaterial.isEmpty {
      Section { preloadRow }
    }
    if !model.weekAssessments.isEmpty {
      Section {
        ForEach(model.weekAssessments, id: \.assessment.id) { planned in
          weekAssessmentRow(planned)
        }
      } header: {
        Text("preparation.weekAssessments")
      }
    }
    ForEach(model.days) { day in
      Section {
        dayContent(day)
        ForEach(day.materialsWithoutLesson) { item in
          HStack {
            Text(verbatim: item.reference.displayName)
              .scaledFont(.listTitle)
              .foregroundStyle(style.text)
              .lineLimit(1)
              .truncationMode(.middle)
            Spacer()
            Button("dayView.assign") { assignTarget = item }
              .frame(minHeight: 44)
          }
        }
      } header: {
        Text(verbatim: PreparationFormat.longDate(day.date))
      }
    }
    if let next = model.nextLessonAfterWeek {
      // Die Woche ist leer: wie es weitergeht, als Knopf in die Woche (UI-28.10).
      Section {
        Button {
          page(.trailing) { model.showWeek(containing: next.key.date) }
        } label: {
          Text("dayView.empty.resumes \(PreparationFormat.longDate(next.key.date))")
            .scaledFont(.listTitle)
            .frame(minHeight: DayViewLayout.rowHeight, alignment: .leading)
        }
      }
    }
  }

  /// Kontextmenü einer Stundenzeile: dieselben Aktionen wie im Detail und in der Leiste (UI-26). Wie in der
  /// Tagesansicht: Ein Ausfall aus der Stundenplan-Quelle lässt sich nicht aufheben (FR-8) – dann bleibt der Eintrag weg.
  @ViewBuilder private func lessonMenu(_ lesson: LessonRow) -> some View {
    let key = lesson.lesson.key
    switch lesson.status {
    case .cancelled(let origin):
      if origin == .manual {
        Button("dayView.uncancel", systemImage: "arrow.uturn.backward") { setCancelled(false, key: key) }
      }
    case .regular, .substitute:
      Button("dayView.cancel", systemImage: "xmark.circle") { setCancelled(true, key: key) }
    }
    if !lesson.materials.isEmpty {
      Button("lesson.passOn", systemImage: "arrow.right.circle") {
        if model.actions.passOnAll(from: key) == nil { notice = .noNextLesson }
        model.reload()
      }
    }
    if model.moves.canMove(lesson) {
      Button("preparation.move", systemImage: "calendar") { model.moves.request = PreparationMoveModel.Request(source: key) }
    }
    Divider()
    Button("preparation.substitute", systemImage: "plus") { showSubstitute = true }
  }

  /// Ausfall setzen oder aufheben; ein Ausfall aus der Stundenplan-Quelle bleibt (Hinweis wie im Detail).
  private func setCancelled(_ cancelled: Bool, key: LessonKey) {
    if model.actions.setCancelled(cancelled, key: key) == .blockedBySource { notice = .blockedBySource }
    model.reload()
  }

  /// Ein Leistungsnachweis der Woche mit Klasse-unabhängiger Angabe: Art, Titel, Fach und Jahrgang, ggf. Tag.
  /// Zeilengrammatik der Tagesansicht (UI-28.7): Titel mittel, Angaben kleiner in Textfarbe, kein Grau.
  private func weekAssessmentRow(_ planned: PlannedAssessment) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(verbatim: "\(PlanHintLabel.kindName(planned.assessment.kind)): \(planned.assessment.title)")
        .scaledFont(.listTitle)
      Group {
        Text("preparation.weekAssessmentPlan \(planned.key.subject.display) \(planned.key.gradeLevel.value)")
        if let day = planned.assessment.day {
          Text(verbatim: PreparationFormat.shortDate(day))
        }
      }
      .scaledFont(.listMeta)
    }
    .foregroundStyle(style.text)
    .frame(minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func dayContent(_ day: PreparationDay) -> some View {
    // Leere Tage als ruhige Aussage in Textfarbe, nicht in Grau (UI-13, UI-28.7).
    switch day.content {
    case .nonTeachingDay(let title):
      Label(title, systemImage: "sun.max")
        .scaledFont(.listMeta)
        .foregroundStyle(style.text)
    case .noLessons:
      Text("preparation.noLessons")
        .scaledFont(.listMeta)
        .foregroundStyle(style.text)
    case .loadFailed:
      Label("dayView.loadFailed", systemImage: "exclamationmark.triangle")
        .scaledFont(.listMeta)
        .foregroundStyle(style.text)
    case .rows(let rows):
      ForEach(rows) { row in
        if case .lesson(let lesson) = row {
          LessonWeekRow(lesson: lesson)
            .tag(lesson.lesson.key)
            .contextMenu { lessonMenu(lesson) }
            .modifier(
              MaterialDropTarget(
                key: lesson.lesson.key, actions: model.actions,
                onError: { notice = PreparationNotice($0) }))
        }
      }
    }
  }
}

/// Eine Unterrichtsstunde in der Woche in der Zeilengrammatik der Tagesansicht (UI-28.7, wie `DayListRow`): oben
/// „8b · Englisch“ mittel (bei Ausfall durchgestrichen) und rechtsbündig „2. Stunde · 08:35 – 09:20“ mittel mit
/// Tabellenziffern – passt beides nicht in eine Zeile, steht die Zeit darunter, gekürzt wird nichts (UI-35);
/// darunter die Aussage oder das Thema und die Zahl des Materials, dann Hinweise aus dem Jahresplan – alles in
/// Textfarbe, Signalfarbe nur im Symbol (UI-11).
private struct LessonWeekRow: View {
  let lesson: LessonRow

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.themeStyle) private var style
  @ScaledMetric(relativeTo: .body) private var minHeight = DayViewLayout.rowHeight

  init(lesson: LessonRow) {
    self.lesson = lesson
  }

  private var isCancelled: Bool {
    if case .cancelled = lesson.status { return true }
    return false
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      // Swift-Hinweis: `ViewThatFits` nimmt die erste Form, die in ihrer natürlichen Breite passt.
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: DayViewLayout.rowColumnSpacing) {
          title
          Spacer(minLength: 0)
          time
        }
        VStack(alignment: .leading, spacing: 2) {
          title
          time
        }
      }
      HStack(spacing: DayViewLayout.tileSpacing) {
        secondLine
        Spacer(minLength: 0)
        if !lesson.materials.isEmpty {
          Label {
            Text(verbatim: String(lesson.materials.count))
          } icon: {
            Image(systemName: "paperclip")
          }
          .scaledFont(.listMeta, tabular: true)
          .accessibilityLabel(Text("preparation.materialCount \(lesson.materials.count)"))
        }
      }
      if let hint = lesson.planHint {
        PlanHintLabel(markers: hint.markers, scale: .listMeta)
      }
    }
    .foregroundStyle(style.text)
    .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private var title: some View {
    Text(verbatim: "\(lesson.lesson.key.schoolClass.normalized) · \(lesson.lesson.key.subject.display)")
      .scaledFont(.listTitle)
      .strikethrough(isCancelled)
  }

  private var time: some View {
    periodTime
      .scaledFont(.listMeta, weight: .medium, tabular: true)
  }

  /// Wie in der Tagesansicht: erste Aussage (Ausfall, Vertretung, nicht verfügbar, ohne Material), sonst das Thema.
  @ViewBuilder private var secondLine: some View {
    switch lesson.listLine(availability: liveAvailability) {
    case .statement(let statement):
      StatementView(statement, scale: .listMeta)
    case .topic(let topic):
      Text(verbatim: topic)
        .scaledFont(.listMeta)
        .fixedSize(horizontal: false, vertical: true)
    case .none:
      EmptyView()
    }
  }

  /// Zustand zur Renderzeit aus der Ablage (wie in der Tagesansicht).
  private func liveAvailability(_ material: MaterialRow) -> MaterialAvailability? {
    environment.storage.availability[material.item.reference.locationKey] ?? material.availability
  }

  private var periodTime: Text {
    guard let time = lesson.lesson.time else { return Text("dayView.period \(lesson.lesson.period)") }
    return Text(
      "dayView.row.periodTime \(lesson.lesson.period) \(LessonTimeFormat.range(time, on: lesson.lesson.key.date))")
  }
}
