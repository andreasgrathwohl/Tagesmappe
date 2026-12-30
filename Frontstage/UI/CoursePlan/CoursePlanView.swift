import FrontstageCore
import SwiftUI

/// Darstellung der Jahresplanung; reine Formatierung, keine Logik.
enum CoursePlanFormat {
  /// „2026/27“.
  static func yearTitle(_ startYear: Int) -> String {
    String(format: "%d/%02d", startYear, (startYear + 1) % 100)
  }

  /// „9.–13.11.“ bzw. „30.9.–4.10.“ (Montag bis Freitag der Woche).
  static func dateRange(_ week: TeachingWeek) -> String {
    let start = week.monday
    let end = week.monday.adding(days: 4)
    if start.month == end.month {
      return "\(start.day).–\(end.day).\(end.month)."
    }
    return "\(start.day).\(start.month).–\(end.day).\(end.month)."
  }

  /// Zeilentext „Woche 8 · KW 46 · 9.–13.11.“ für Überschriften und Menüeinträge.
  static func weekTitle(_ week: TeachingWeek) -> LocalizedStringKey {
    "coursePlan.week \(week.number) \(week.isoWeek.week) \(dateRange(week))"
  }

  /// „Woche 8 · 9.–13.11.“ – in der Wochenzeile, deren Kalenderwoche in eigener Spalte steht (UI-28.7).
  static func weekShortTitle(_ week: TeachingWeek) -> LocalizedStringKey {
    "coursePlan.week.short \(week.number) \(dateRange(week))"
  }

  static func kindKey(_ kind: AssessmentKind) -> LocalizedStringKey {
    switch kind {
    case .test: "assessment.kind.test"
    case .classTest: "assessment.kind.classTest"
    }
  }

  /// „Klassenarbeit: KA 1 (Di)“.
  static func assessmentLine(_ assessment: Assessment) -> String {
    let kind =
      switch assessment.kind {
      case .test: String(localized: "assessment.kind.test")
      case .classTest: String(localized: "assessment.kind.classTest")
      }
    var line = assessment.title.isEmpty ? kind : "\(kind): \(assessment.title)"
    if let day = assessment.day {
      let weekday = PreparationFormat.date(day).formatted(.dateTime.weekday(.abbreviated))
      line += " (\(weekday))"
    }
    return line
  }
}

/// Jahresplan (FR-15): links die Pläne je Schuljahr, rechts der gewählte Plan mit seinen Wochen.
/// Systemstandard (`List`, am iPad `NavigationSplitView`); die Zeilen sprechen die Grammatik der Tagesansicht, die Woche
/// trägt eine Spalte „KW“ in Tabellenziffern (UI-28.7); die Planspalte ist Glas (UI-28.3).
struct CoursePlanView: View {
  @Bindable var model: CoursePlanListModel
  let store: any CoursePlanStore
  /// Öffnet die Ansicht „Frühere Jahre“ (Aufgabe 14); ohne Ziel ist der Knopf inaktiv.
  var onShowEarlierYears: ((UUID) -> Void)?

  @Environment(\.showSetup) private var showSetup
  @Environment(AppEnvironment.self) private var environment
  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif
  @State private var showNewPlan = false
  /// Notenschlüssel-Rechner ohne Leistungsnachweis (FR-21): rechnet nur, speichert nichts.
  @State private var showGradingCalculator = false
  @State private var comparison: ComparisonRequest?

  /// Auslöser für das Sheet „Frühere Jahre“ (`UUID` ist nicht `Identifiable`).
  private struct ComparisonRequest: Identifiable {
    let id: UUID
  }

  init(
    model: CoursePlanListModel, store: any CoursePlanStore,
    onShowEarlierYears: ((UUID) -> Void)? = nil
  ) {
    self.model = model
    self.store = store
    self.onShowEarlierYears = onShowEarlierYears
  }

  var body: some View {
    if model.hasSchoolYear {
      split
    } else {
      ContentUnavailableView {
        Label("coursePlan.noSchoolYear", systemImage: "calendar.badge.exclamationmark")
      } actions: {
        Button("coursePlan.setupSchoolYear") { showSetup() }
      }
    }
  }

  private var split: some View {
    columns
      .onAppear { preselect(updatingAutomatic: true) }
      #if os(iOS)
        .onChange(of: horizontalSizeClass) { preselect() }
      #endif
      // Der erste Plan kommt erst mit dem Abgleich.
      .onChange(of: model.groups.isEmpty) { preselect() }
      .sheet(item: $comparison) { request in
        CoursePlanComparisonView(planID: request.id, store: store)
      }
      .sheet(isPresented: $showGradingCalculator) {
        GradingKeySheet(key: nil)
      }
      .sheet(isPresented: $showNewPlan) {
        NewCoursePlanSheet(options: model.newPlanOptions()) { subject, grade, startYear in
          model.create(subject: subject, grade: grade, startYear: startYear)
        }
      }
  }

  /// Am iPad geteilte Ansicht des Systems. Am Mac steht die Liste als Glasfläche neben dem Plan wie das Materialregal in
  /// Vorbereiten (UI-42): Eine geteilte Ansicht in der Seitenleiste des Fensters rechnete deren Breite doppelt und ließ links
  /// vom Plan eine leere Fläche.
  @ViewBuilder private var columns: some View {
    #if os(macOS)
      NavigationStack {
        HStack(spacing: 0) {
          let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
          sidebar
            .listStyle(.sidebar)
            .frame(width: 240)
            .clipShape(shape)
            .glassEffect(.regular, in: shape)
            .padding([.vertical, .leading], 20)
          detail
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .themedBackground()
        // Ohne eigenen Titel trägt das Fenster den Namen der App (HIG „Toolbars“: nicht als Titel).
        .navigationTitle(Text("app.section.coursePlan"))
        .toolbar { listToolbar }
      }
    #else
      NavigationSplitView {
        sidebar
          .navigationTitle(Text("app.section.coursePlan"))
          .toolbar { listToolbar }
      } detail: {
        detail
      }
    #endif
  }

  @ToolbarContentBuilder private var listToolbar: some ToolbarContent {
    ToolbarItem {
      Button("coursePlan.new", systemImage: "plus") { showNewPlan = true }
        .help(Text("coursePlan.new"))
    }
    ToolbarItem {
      Button("grading.calculator", systemImage: "list.number") { showGradingCalculator = true }
        .help(Text("grading.calculator"))
    }
    ToolbarItem { HelpButton(topic: .coursePlan) }
  }

  @ViewBuilder private var detail: some View {
    if let planID = model.selection {
      // Neue Identität je Plan: Notiz- und Sheet-Zustand beginnen frisch.
      CoursePlanDetailHost(
        planID: planID, store: store,
        onShowEarlierYears: { id in
          comparison = ComparisonRequest(id: id)
          onShowEarlierYears?(id)
        }
      )
      .id(planID)
    } else {
      // Leerer Zustand mit dem nächsten Schritt (UI-28.10).
      ContentUnavailableView {
        Label("coursePlan.select", systemImage: "calendar")
      } description: {
        Text("coursePlan.select.description")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .coursePlanDetailBackground()
    }
  }

  /// Vorauswahl am Mac und am iPad bei regulärer Breite (UI-35, UI-42): Schmal schöbe sie den Plan ungefragt über die
  /// Liste.
  private func preselect(updatingAutomatic: Bool = false) {
    #if os(iOS)
      guard horizontalSizeClass == .regular else { return }
    #endif
    model.preselect(for: environment.currentOrNextLesson(), updatingAutomatic: updatingAutomatic)
  }

  private var sidebar: some View {
    List(selection: $model.selection) {
      ForEach(model.groups, id: \.title) { group in
        Section {
          ForEach(group.plans) { plan in
            Text("coursePlan.row \(plan.key.subject.display) \(plan.key.gradeLevel.value)")
              .scaledFont(.listTitle)
              .frame(minHeight: DayViewLayout.rowHeight, alignment: .leading)
              .tag(plan.id)
          }
        } header: {
          Text(verbatim: group.title)
        }
      }
    }
    // Kein eigener deckender Grund: die Spalte ist Glas des Systems (UI-28.3).
    .glassColumnBackground()
    .overlay {
      if model.groups.isEmpty {
        ContentUnavailableView {
          Label("coursePlan.empty", systemImage: "calendar")
        } actions: {
          Button("coursePlan.new") { showNewPlan = true }
        }
      }
    }
  }
}

extension View {
  /// Grund des Plans: Am iPad läuft er unter die Glasspalte (UI-28.3), am Mac liegt er neben der Liste.
  fileprivate func coursePlanDetailBackground() -> some View {
    #if os(macOS)
      themedBackground()
    #else
      themedBackground(extendsUnderSidebar: true)
    #endif
  }
}

/// Legt das Modell des gewählten Plans an: genau einmal je Plan (`ModelHost`, `.id(planID)` am Aufrufer), nicht bei
/// jeder Auswertung der Liste.
private struct CoursePlanDetailHost: View {
  let planID: UUID
  let store: any CoursePlanStore
  let onShowEarlierYears: ((UUID) -> Void)?

  var body: some View {
    ModelHost { CoursePlanEditorModel(planID: planID, store: store) } content: { model in
      CoursePlanDetailView(model: model, planID: planID, onShowEarlierYears: onShowEarlierYears)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: store.revision) { model.reload() }
    }
  }
}

/// Der geöffnete Plan: Kopf, Jahresnotiz, Wochen je Halbjahr, nicht Zugeordnetes.
private struct CoursePlanDetailView: View {
  @Bindable var model: CoursePlanEditorModel
  let planID: UUID
  let onShowEarlierYears: ((UUID) -> Void)?

  @State private var sheet: PlanWeekSheetItem?
  @Environment(\.themeStyle) private var style
  @State private var copySource: CoursePlanSummary?
  @FocusState private var notesFocused: Bool

  var body: some View {
    Group {
      if let layout = model.layout, let key = model.key {
        list(layout: layout, key: key)
      } else {
        ContentUnavailableView("coursePlan.missing", systemImage: "questionmark.folder")
      }
    }
    .toolbar { toolbar }
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
    .sheet(item: $sheet) { item in
      PlanWeekSheet(editor: item.editor)
    }
    .confirmationDialog(
      Text("coursePlan.copy"), isPresented: copyDialogShown, titleVisibility: .visible,
      presenting: copySource
    ) { source in
      Button("coursePlan.copy.action") { model.copy(from: source.id) }
      Button("coursePlan.cancel", role: .cancel) {}
    } message: { source in
      Text("coursePlan.copy.confirm \(CoursePlanFormat.yearTitle(source.key.startYear))")
    }
    // Die Jahresnotiz wird beim Verlassen des Felds und des Plans gespeichert, nicht je Tastendruck.
    .onDisappear { model.saveNotes() }
  }

  private var copyDialogShown: Binding<Bool> {
    Binding(get: { copySource != nil }, set: { if !$0 { copySource = nil } })
  }

  private func list(layout: PlanLayout, key: CoursePlanKey) -> some View {
    List {
      Section {
        VStack(alignment: .leading, spacing: 4) {
          // Detailtitel halbfett, Angaben kleiner in Textfarbe statt Grau (UI-28.2, UI-28.7).
          Text(
            "coursePlan.title \(key.subject.display) \(key.gradeLevel.value) \(CoursePlanFormat.yearTitle(key.startYear))"
          )
          .scaledFont(.detailTitle)
          if !model.followingClasses.isEmpty {
            Text(
              "coursePlan.followedBy \(model.followingClasses.map(\.normalized).joined(separator: ", "))"
            )
            .scaledFont(.detailMeta)
          }
        }
        .foregroundStyle(style.text)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
      }
      if let noticeKey = model.noticeKey {
        Section { notice(noticeKey) }
      }
      Section {
        TextField("coursePlan.notes", text: $model.notes, axis: .vertical)
          .lineLimit(2...6)
          .focused($notesFocused)
          .onChange(of: notesFocused) { _, focused in
            if !focused { model.saveNotes() }
          }
      } header: {
        Text("coursePlan.notes")
      }
      weeks(layout.first, title: "coursePlan.term.first")
      weeks(layout.second, title: "coursePlan.term.second")
      if !layout.unassignedWeeks.isEmpty || !layout.unassignedAssessments.isEmpty {
        unassigned(layout)
      }
    }
    .coursePlanDetailBackground()
  }

  @ViewBuilder
  private func notice(_ key: String) -> some View {
    if let argument = model.noticeArgument {
      Text("coursePlan.copy.done \(argument)")
    } else {
      Text(LocalizedStringKey(key))
    }
  }

  @ViewBuilder
  private func weeks(_ entries: [PlanLayoutWeek], title: LocalizedStringKey) -> some View {
    if !entries.isEmpty {
      Section {
        ForEach(entries, id: \.week.monday) { entry in
          Button {
            sheet = PlanWeekSheetItem(editor: model.editor(for: entry.week))
          } label: {
            weekRow(entry)
          }
          .buttonStyle(.plain)
        }
      } header: {
        // Spaltenkopf „KW“ über den Kalenderwochen, daneben der Name des Halbjahrs.
        HStack(alignment: .firstTextBaseline, spacing: DayViewLayout.rowColumnSpacing) {
          Text("coursePlan.isoWeek.header")
            .frame(width: isoWeekWidth, alignment: .trailing)
            .accessibilityHidden(true)
          Text(title)
        }
      }
    }
  }

  /// Breite der Spalte „KW“: zwei Ziffern in Tabellenziffern, wächst mit der Schrift.
  @ScaledMetric(relativeTo: .footnote) private var isoWeekWidth: CGFloat = 28

  /// Wochenzeile in der Grammatik der Tagesansicht (UI-28.7): links die Kalenderwoche in Tabellenziffern, daneben
  /// das Thema mittel (ohne Thema „Woche 8 · 9.–13.11.“ als Titel), darunter Woche und Datum klein, dann die
  /// Leistungsnachweise mit Symbol – alles in Textfarbe, ohne Grau.
  private func weekRow(_ entry: PlanLayoutWeek) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: DayViewLayout.rowColumnSpacing) {
      Text(verbatim: String(entry.week.isoWeek.week))
        .scaledFont(.listMeta, weight: .medium, tabular: true)
        .frame(width: isoWeekWidth, alignment: .trailing)
        .accessibilityLabel(Text("coursePlan.isoWeek.accessibility \(entry.week.isoWeek.week)"))
      VStack(alignment: .leading, spacing: 2) {
        if let topic = entry.planWeek?.topic {
          Text(verbatim: topic)
            .scaledFont(.listTitle)
          Text(CoursePlanFormat.weekShortTitle(entry.week))
            .scaledFont(.listMeta, tabular: true)
        } else {
          Text(CoursePlanFormat.weekShortTitle(entry.week))
            .scaledFont(.listTitle, weight: .regular, tabular: true)
        }
        ForEach(entry.assessments, id: \.id) { assessment in
          Label {
            Text(verbatim: CoursePlanFormat.assessmentLine(assessment))
          } icon: {
            Image(systemName: "checkmark.rectangle.stack")
          }
          .scaledFont(.listMeta)
        }
      }
    }
    .foregroundStyle(style.text)
    .frame(maxWidth: .infinity, minHeight: DayViewLayout.rowHeight, alignment: .leading)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private func unassigned(_ layout: PlanLayout) -> some View {
    Section {
      ForEach(layout.unassignedWeeks, id: \.id) { planWeek in
        HStack {
          Button {
            sheet = PlanWeekSheetItem(editor: model.editor(forUnassigned: planWeek))
          } label: {
            Text(verbatim: planWeek.topic ?? planWeek.notes ?? "")
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          Menu("coursePlan.assign") {
            ForEach(model.emptyWeeks(), id: \.monday) { week in
              Button {
                model.assign(planWeekID: planWeek.id, to: week)
              } label: {
                Text(CoursePlanFormat.weekTitle(week))
              }
            }
          }
          .disabled(model.emptyWeeks().isEmpty)
        }
      }
      ForEach(layout.unassignedAssessments, id: \.id) { assessment in
        HStack {
          Text(verbatim: CoursePlanFormat.assessmentLine(assessment))
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          Menu("coursePlan.assign") {
            ForEach(layout.first + layout.second, id: \.week.monday) { entry in
              Button {
                model.assign(assessmentID: assessment.id, to: entry.week)
              } label: {
                Text(CoursePlanFormat.weekTitle(entry.week))
              }
            }
          }
        }
      }
    } header: {
      Text("coursePlan.unassigned")
    }
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem {
      Button("coursePlan.earlierYears", systemImage: "clock.arrow.circlepath") {
        onShowEarlierYears?(planID)
      }
      .help(Text("coursePlan.earlierYears"))
      .disabled(onShowEarlierYears == nil || model.earlierPlans.isEmpty)
    }
    ToolbarItem {
      Menu("coursePlan.copy", systemImage: "doc.on.doc") {
        ForEach(model.earlierPlans) { plan in
          Button(CoursePlanFormat.yearTitle(plan.key.startYear)) { copySource = plan }
        }
      }
      .help(Text("coursePlan.copy"))
      .disabled(model.earlierPlans.isEmpty)
    }
  }
}
