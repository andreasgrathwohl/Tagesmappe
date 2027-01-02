#if os(macOS)
  import FrontstageCore
  import SwiftUI

  /// Vorbereiten am Mac als Wochenraster (UI-29.3, FR-3.6): die Tage als Spalten, die Stunden als Zeilen. Kopf
  /// „KW n“ mit Datumsspanne, darüber die Leistungsnachweise der Woche, unten „17 von 24 Stunden vorbereitet“ mit
  /// Balken. Ein Klick auf eine Karte öffnet die Stunde (`LessonDetailView`) im Navigationsstapel; Dateien aus dem
  /// Finder und aus dem Materialregal rechts lassen sich auf eine Karte ziehen (`MaterialDrop`), ebenso eine Karte auf eine
  /// andere: Dann wandert die Vorbereitung (FR-8.1).
  ///
  /// Die Ansicht rechnet nichts selbst: Zellen, Zählung und Ferienflächen kommen aus `WeekGridModel`, die Woche aus
  /// `PreparationViewModel` (wie am iPad).
  struct WeekGridView: View {
    let model: PreparationViewModel

    @Environment(AppEnvironment.self) private var environment
    /// Objekte des Datenorts, die die geschobene Stunde ausdrücklich mitbekommt (siehe `navigationDestination`).
    @Environment(DataStore.self) private var dataStore
    @Environment(StorageService.self) private var storage
    @Environment(TimetableSourceCoordinator.self) private var coordinator
    @Environment(\.themeStyle) private var style

    /// Geöffnete Stunde. Swift-Hinweis: `navigationDestination(item:)` schiebt die Detailansicht auf, sobald hier ein
    /// Wert steht; `nil` führt zurück, und der Zurück-Knopf setzt selbst `nil`.
    ///
    /// Bewusst kein `NavigationStack(path:)` mit `[LessonKey]`: Vermutlich vergleicht SwiftUI am Mac beim Wechsel des
    /// Bereichs in der Seitenleiste die Pfade zweier Stapel und bricht bei verschiedenen Typen ab (Absturz in v0.1.10,
    /// `NavigationColumnState.boundPathChange`). Deshalb hat am Mac kein Bereich einen getypten Pfad, siehe `WorkTimeView`.
    @State private var openLesson: LessonKey?
    @State private var notice: PreparationNotice?
    @State private var assignTarget: MaterialLinkItem?
    @State private var showSubstitute = false
    /// Richtung des letzten Wochenwechsels (UI-28.11).
    @State private var pagingEdge: Edge = .trailing

    /// Höhe einer Stundenzeile; wächst mit der Schriftgröße des Systems.
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 76
    /// Breite der Spalte mit den Stundennummern.
    @ScaledMetric(relativeTo: .body) private var periodColumnWidth: CGFloat = 56

    /// Abstand zwischen Karten und Spalten.
    private static var spacing: CGFloat { 8 }
    /// Rand um das Raster.
    private static var padding: CGFloat { 20 }

    init(model: PreparationViewModel) {
      self.model = model
    }

    var body: some View {
      NavigationStack {
        // Swift-Hinweis: `TimelineView(.periodic(from:by:))` zeichnet alle 30 Sekunden neu, damit der gelbe Ring
        // der laufenden Stunde ohne eigenen Timer weiterwandert (Takt wie in der Tagesansicht).
        TimelineView(.periodic(from: .now, by: 30)) { _ in
          gridPage(makeGrid())
        }
        .navigationTitle(Text("weekGrid.week \(model.weekStart.isoWeek.week)"))
        .navigationSubtitle(Text(verbatim: PreparationFormat.weekRange(from: model.weekStart)))
        .toolbar { toolbar }
        .navigationDestination(item: $openLesson) { key in
          // Neue Identität je Stunde: Felder und Dialoge des Details beginnen frisch (`onDisappear` speichert).
          LessonDetailView(key: key, model: model)
            .id(key.storageText)
            // Absturz beim Öffnen einer Stunde im Vorbereiten (wie b92c364 an der Bühne der Tagesansicht): Am Mac
            // hängt SwiftUI das geschobene Ziel in der TabView mit Seitenleiste außerhalb von `ScopedAppContent`
            // ein; dort fehlen die Objekte des Datenorts, und das erste `@Environment(AppEnvironment.self)` bricht ab.
            .environment(environment)
            .environment(dataStore)
            .environment(storage)
            .environment(coordinator)
        }
      }
      // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
      .onChange(of: model.actions.store.revision) { model.reload() }
      // Menü „Darstellung“: Diese Woche ⌘T, Woche zurück ⌘←, Woche vor ⌘→ (UI-26) – nur, solange keine Stunde
      // geöffnet ist. Sonst blätterte ⌘← beim Tippen in einem Feld der Stunde die Woche und schlösse die Stunde
      // (der Wechsel der Woche leert `openLesson`); ohne veröffentlichten Wert sind die Menübefehle ausgegraut.
      // Swift-Hinweis: Diese Form von `focusedSceneValue` nimmt einen optionalen Wert; `nil` nimmt ihn zurück.
      .focusedSceneValue(\.weekNavigation, openLesson == nil ? weekNavigation : nil)
      // Eine offene Stunde gehört zur angezeigten Woche.
      .onChange(of: model.weekStart) { openLesson = nil }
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

    /// Blättern der Woche für das Menü „Darstellung“ (UI-26).
    private var weekNavigation: TimeNavigation {
      TimeNavigation(
        previousTitle: "preparation.previousWeek", todayTitle: "preparation.thisWeek",
        nextTitle: "preparation.nextWeek",
        previous: { page(.leading) { model.showPreviousWeek() } }, today: { showThisWeek() },
        next: { page(.trailing) { model.showNextWeek() } })
    }

    /// Raster der angezeigten Woche mit der gerade laufenden Stunde (nur wenn heute in der Woche liegt).
    private func makeGrid() -> WeekGridModel {
      let today = environment.today()
      let now = TimeOfDay(environment.now(), calendar: .current)
      return WeekGridModel(
        days: model.days, today: today,
        runningKey: WeekGridModel.runningKey(in: model.days, today: today, now: now))
    }

    // MARK: Leiste

    /// Blättern links (`.navigation`), die ändernde Aktion „Vertretungsstunde“ rechts (UI-26), wie bisher am Mac.
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
      ToolbarItemGroup(placement: .navigation) {
        Button("preparation.previousWeek", systemImage: "chevron.left") {
          page(.leading) { model.showPreviousWeek() }
        }
        .help("preparation.previousWeek")
        Button("preparation.thisWeek") { showThisWeek() }
        Button("preparation.nextWeek", systemImage: "chevron.right") {
          page(.trailing) { model.showNextWeek() }
        }
        .help("preparation.nextWeek")
      }
      ToolbarItem(placement: .primaryAction) {
        Button("preparation.substitute", systemImage: "plus") { showSubstitute = true }
          .help("preparation.substitute")
      }
      ToolbarItem { HelpButton(topic: .preparation) }
    }

    /// Wochenwechsel mit Richtung (UI-28.11): Die neue Woche schiebt sich von der Seite des Pfeils herein.
    private func page(_ edge: Edge, _ change: () -> Void) {
      pagingEdge = edge
      withAnimation(PagingMotion.animation) { change() }
    }

    /// „Diese Woche“ schiebt aus der Richtung, in der sie liegt.
    private func showThisWeek() {
      page(model.weekStartForToday < model.weekStart ? .leading : .trailing) { model.showThisWeek() }
    }

    // MARK: Seite

    private func gridPage(_ grid: WeekGridModel) -> some View {
      VStack(spacing: 0) {
        // Swift-Hinweis: `GeometryReader` außerhalb der `ScrollView` liefert die verfügbare Breite; innerhalb einer
        // senkrechten `ScrollView` bekäme er keine feste Höhe angeboten.
        HStack(spacing: 0) {
          GeometryReader { proxy in
            PagingContainer(page: model.weekStart, edge: pagingEdge) {
              ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                  weekStrip
                  weekBody(grid, width: max(proxy.size.width - 2 * Self.padding, 0))
                }
                .padding(Self.padding)
              }
              .scrollBounceBehavior(.basedOnSize)
            }
          }
          // Materialregal rechts (UI-29.3); es blättert nicht mit der Woche.
          MaterialShelfView(
            weekStart: model.weekStart, assignTargets: WeekGridModel.assignTargets(in: model.days),
            actions: model.actions, onNotice: { notice = $0 })
            .padding([.vertical, .trailing], Self.padding)
        }
        Divider()
        // Ohne Stunden entfällt der Fuß; der Weg zur nächsten Stunde steht an seiner Stelle, sonst darunter.
        if grid.total > 0 { footer(grid) }
        resumeButton
      }
      .themedBackground()
    }

    /// Leistungsnachweise der Woche (FR-15.6) und Material ohne Stunde (FR-7) als Zeile über dem Raster.
    @ViewBuilder private var weekStrip: some View {
      if !model.weekAssessments.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text("preparation.weekAssessments")
            .scaledFont(.listMeta, weight: .semibold)
            .textCase(.uppercase)
            .foregroundStyle(style.text.opacity(0.7))
            .accessibilityAddTraits(.isHeader)
          ScrollView(.horizontal) {
            HStack(spacing: Self.spacing) {
              ForEach(model.weekAssessments, id: \.assessment.id) { planned in
                assessmentChip(planned)
              }
            }
          }
          .scrollIndicators(.never)
        }
      }
      let orphans = model.days.flatMap(\.materialsWithoutLesson)
      if !orphans.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(orphans) { item in
            HStack(spacing: Self.spacing) {
              Label {
                Text(verbatim: item.reference.displayName)
                  .lineLimit(1)
                  .truncationMode(.middle)
              } icon: {
                Image(systemName: "doc")
              }
              .scaledFont(.listMeta)
              Button("dayView.assign") { assignTarget = item }
              Spacer(minLength: 0)
            }
            .foregroundStyle(style.text)
          }
        }
      }
    }

    /// Ein Leistungsnachweis: Art und Titel, darunter Fach und Jahrgang, ggf. der Tag (wie am iPad).
    private func assessmentChip(_ planned: PlannedAssessment) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: "\(PlanHintLabel.kindName(planned.assessment.kind)): \(planned.assessment.title)")
          .scaledFont(.listMeta, weight: .medium)
          .lineLimit(1)
        HStack(spacing: 6) {
          Text("preparation.weekAssessmentPlan \(planned.key.subject.display) \(planned.key.gradeLevel.value)")
          if let day = planned.assessment.day {
            Text(verbatim: PreparationFormat.shortDate(day))
          }
        }
        .scaledFont(.listMeta)
      }
      .foregroundStyle(style.text)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.selection.opacity(0.6)))
      .accessibilityElement(children: .combine)
    }

    // MARK: Raster

    @ViewBuilder private func weekBody(_ grid: WeekGridModel, width: CGFloat) -> some View {
      let hasArea = grid.segments.contains { segment in
        if case .nonTeaching = segment { return true }
        return false
      }
      // Ein Lesefehler eines Tages ist keine leere Woche: dann bleibt das Raster mit dem Warnsymbol im Spaltenkopf.
      let hasLoadFailure = model.days.contains { $0.content == .loadFailed }
      if grid.periods.isEmpty && !hasArea && !hasLoadFailure {
        emptyWeek
      } else {
        weekGrid(grid, width: width)
      }
    }

    /// Woche ohne Stunden und ohne Ferien: ruhige Aussage (UI-13); der Weg zur nächsten Stunde steht unter dem Raster.
    private var emptyWeek: some View {
      Text("preparation.noLessons")
        .scaledFont(.listTitle)
        .foregroundStyle(style.text)
        .frame(maxWidth: .infinity, minHeight: 160)
    }

    /// Weg zur nächsten Stunde (UI-28.10), auch in (Teil-)Ferienwochen: blättert zur Woche mit der nächsten Stunde.
    @ViewBuilder private var resumeButton: some View {
      if let next = model.nextLessonAfterWeek {
        Button {
          page(.trailing) { model.showWeek(containing: next.key.date) }
        } label: {
          Text("dayView.empty.resumes \(PreparationFormat.longDate(next.key.date))")
            .scaledFont(.listTitle)
        }
        .buttonStyle(CapsuleActionButtonStyle())
        .padding(.horizontal, Self.padding)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
      }
    }

    private func weekGrid(_ grid: WeekGridModel, width: CGFloat) -> some View {
      let count = CGFloat(max(grid.columns.count, 1))
      let columnWidth = max((width - periodColumnWidth - Self.spacing * count) / count, 0)
      return VStack(alignment: .leading, spacing: Self.spacing) {
        HStack(spacing: Self.spacing) {
          Color.clear.frame(width: periodColumnWidth, height: 1)
          ForEach(grid.columns, id: \.self) { day in
            dayHeader(day, isToday: grid.isToday(day))
              .frame(width: columnWidth)
          }
        }
        HStack(alignment: .top, spacing: Self.spacing) {
          periodLabels(grid)
            .frame(width: periodColumnWidth)
          // Swift-Hinweis: `enumerated()` liefert Paare (Position, Wert); die Position dient als stabile Kennung,
          // weil zwei Abschnitte gleich aussehen können.
          ForEach(Array(grid.segments.enumerated()), id: \.offset) { _, segment in
            segmentView(segment, grid: grid, columnWidth: columnWidth)
          }
        }
      }
    }

    /// Spaltenkopf: Wochentag und Datum; heute im Akzent, ein Lesefehler des Tages als Symbol.
    private func dayHeader(_ day: CalendarDay, isToday: Bool) -> some View {
      let failed = model.days.first { $0.date == day }?.content == .loadFailed
      return HStack(spacing: 4) {
        Text(verbatim: PreparationFormat.shortDate(day))
          .scaledFont(.listMeta, weight: .semibold, tabular: true)
          .lineLimit(1)
          // Auf dem Akzent steht die Schrift im Grundton (wie die gewählte Stunde im Zeitstrahl).
          .foregroundStyle(isToday ? style.background : style.text)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Capsule().fill(isToday ? style.accent : Color.clear))
        if failed {
          Image(systemName: "exclamationmark.triangle")
            .foregroundStyle(style.unavailableSymbol)
            .help(Text("dayView.loadFailed"))
            .accessibilityLabel(Text("dayView.loadFailed"))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
    }

    /// Stundennummer und Beginn je Zeile.
    private func periodLabels(_ grid: WeekGridModel) -> some View {
      VStack(spacing: Self.spacing) {
        ForEach(grid.periods, id: \.self) { period in
          VStack(alignment: .trailing, spacing: 2) {
            Text(verbatim: "\(period)")
              .scaledFont(.listTitle, tabular: true)
            if let time = grid.time(period: period), let day = grid.columns.first {
              Text(verbatim: LessonTimeFormat.time(time.lowerBound, on: day))
                .scaledFont(.listMeta, tabular: true)
            }
          }
          .foregroundStyle(style.text)
          .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: rowHeight, alignment: .topTrailing)
          .accessibilityElement(children: .combine)
        }
      }
    }

    /// Höhe aller Zeilen; eine ganze Ferienwoche ohne Zeilen bekommt eine ruhige Mindesthöhe.
    private func gridHeight(_ grid: WeekGridModel) -> CGFloat {
      let rows = CGFloat(grid.periods.count)
      guard rows > 0 else { return rowHeight * 3 }
      return rows * rowHeight + (rows - 1) * Self.spacing
    }

    @ViewBuilder private func segmentView(
      _ segment: WeekGridSegment, grid: WeekGridModel, columnWidth: CGFloat
    ) -> some View {
      switch segment {
      case .days(let days):
        ForEach(days, id: \.self) { day in
          dayColumn(day, grid: grid)
            .frame(width: columnWidth)
        }
      case .nonTeaching(let title, let days):
        let span = CGFloat(days.count)
        NonTeachingArea(title: title)
          .frame(width: columnWidth * span + Self.spacing * (span - 1), height: gridHeight(grid))
      }
    }

    private func dayColumn(_ day: CalendarDay, grid: WeekGridModel) -> some View {
      VStack(spacing: Self.spacing) {
        ForEach(grid.periods, id: \.self) { period in
          periodCell(grid.cells(day: day, period: period), grid: grid)
            .frame(height: rowHeight)
        }
      }
    }

    /// Eine Zelle; bei Ausfall und Vertretung in derselben Stunde teilen sich beide Karten die Höhe.
    private func periodCell(_ cells: [WeekGridCell], grid: WeekGridModel) -> some View {
      VStack(spacing: 2) {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
          switch cell {
          case .lesson(let row, let isOpen, let isRunning):
            card(row, isOpen: isOpen, isRunning: isRunning, compact: cells.count > 1, grid: grid)
          case .free, .nonTeaching:
            Color.clear
          }
        }
      }
    }

    private func card(
      _ row: LessonRow, isOpen: Bool, isRunning: Bool, compact: Bool, grid: WeekGridModel
    ) -> some View {
      let key = row.lesson.key
      return WeekGridCard(
        row: row, isOpen: isOpen, isRunning: isRunning, compact: compact,
        tint: SubjectTint.color(at: SubjectTint.index(for: key.subject.normalized, among: grid.subjects)),
        actions: model.actions, onOpen: { openLesson = key },
        onNotice: { notice = $0 },
        onMoveHere: { source in
          if let problem = model.moves.move(from: source, to: key) { notice = problem }
        },
        onMoveAway: model.moves.canMove(row) ? { model.moves.request = PreparationMoveModel.Request(source: key) } : nil
      )
      .contextMenu { lessonMenu(row) }
    }

    /// Kontextmenü einer Karte: dieselben Aktionen wie im Detail und in der Leiste (UI-26).
    @ViewBuilder private func lessonMenu(_ lesson: LessonRow) -> some View {
      let key = lesson.lesson.key
      switch lesson.status {
      case .cancelled(let origin):
        // Ein Ausfall aus der Stundenplan-Quelle lässt sich nicht von Hand aufheben (FR-8); wie Tagesansicht und Bühne
        // bietet das Menü den Eintrag dann gar nicht erst an.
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

    // MARK: Fuß

    /// Stand des Vorladens und „Woche vorladen“ rechts im Fuß (FR-3.8, UI-55); Einzelheiten stehen in Einrichten › Ablage.
    private var preloadControls: some View {
      let storage = environment.storage
      let summary = storage.preloadSummary(for: model.weekMaterial)
      return HStack(spacing: Self.spacing) {
        PreloadStatusIcon(summary: summary, isRunning: storage.isPreloading)
        PreloadStatusView(
          summary: summary, isRunning: storage.isPreloading, isOnline: storage.isOnline, compact: true)
          .scaledFont(.listMeta, tabular: true)
          .lineLimit(1)
        Button("preload.week") { Task { await model.preloadWeek() } }
          .disabled(storage.isPreloading || !storage.isOnline)
          .help("preload.week.help")
      }
      .foregroundStyle(style.text)
    }

    /// „17 von 24 Stunden vorbereitet“ mit Balken (UI-29.3); ausgefallene Stunden zählen nicht.
    private func footer(_ grid: WeekGridModel) -> some View {
      HStack(spacing: 12) {
        Text("weekGrid.prepared \(grid.prepared) \(grid.total)")
          .scaledFont(.listMeta, weight: .medium, tabular: true)
          .foregroundStyle(style.text)
        ProgressView(value: Double(grid.prepared), total: Double(max(grid.total, 1)))
          .progressViewStyle(.linear)
          .tint(style.accent)
          .frame(maxWidth: 240)
          .accessibilityHidden(true)
        Spacer(minLength: 0)
        if !model.weekMaterial.isEmpty { preloadControls }
      }
      .padding(.horizontal, Self.padding)
      .padding(.vertical, 10)
    }
  }

  /// Karte einer Stunde im Wochenraster (UI-29.3): weiß mit Haarlinie, Radius 12, links ein 4 pt breiter Streifen in
  /// der Fachfarbe. Ohne Material gestrichelter Rand und „Material fehlt“; die laufende Stunde mit gelbem Ring; beim
  /// Ziehen darüber die Auswahlfarbe mit „Hier ablegen“. Eigene Struktur, weil der Zustand „wird gerade beworfen“ je
  /// Karte gilt.
  private struct WeekGridCard: View {
    let row: LessonRow
    let isOpen: Bool
    let isRunning: Bool
    /// Halbe Höhe (Ausfall und Vertretung in einer Stunde): nur die Titelzeile.
    let compact: Bool
    let tint: Color
    let actions: LessonActions
    let onOpen: () -> Void
    /// Hinweis nach einem gescheiterten Ablegen (z. B. Datei außerhalb der Freigaben).
    let onNotice: (PreparationNotice) -> Void
    /// Die Vorbereitung dieser Stunde wurde auf die Karte gezogen.
    let onMoveHere: (LessonKey) -> Void
    /// Zielauswahl ohne Ziehen, für VoiceOver; `nil` = nichts vorbereitet.
    let onMoveAway: (() -> Void)?

    @Environment(\.themeStyle) private var style
    @State private var isTargeted = false
    /// Eine Datei aus dem Finder wird gerade in OneDrive gesucht (FR-3.9).
    @State private var isAssigning = false

    private static var radius: CGFloat { 12 }
    private static var stripeWidth: CGFloat { 4 }

    private var isCancelled: Bool { row.lesson.isCancelled }

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
      Button(action: onOpen) {
        HStack(spacing: 0) {
          Rectangle()
            .fill(tint)
            .frame(width: Self.stripeWidth)
            .accessibilityHidden(true)
          content
            .padding(.horizontal, 8)
            .padding(.vertical, compact ? 2 : 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(style.text)
        .background(isTargeted ? style.selection : Color(nsColor: .textBackgroundColor))
        .clipShape(shape)
        .overlay(border(shape))
        .opacity(isCancelled ? 0.6 : 1)
        .contentShape(shape)
      }
      .buttonStyle(DraggableCardButtonStyle())
      // Klasse · Fach als Tooltip: In schmalen Spalten ist die Titelzeile oft abgeschnitten.
      .help(Text(verbatim: title))
      .accessibilityElement(children: .combine)
      // Ausfall und „läuft jetzt“ auch für VoiceOver, nicht nur über Deckkraft und gelben Ring (wie `DayTimelineView`).
      .accessibilityValue(Text(verbatim: accessibilityState))
      // Der eigene Knopfstil hat keine eingebaute Bedienungshilfe; Merkmal und Auslösen deshalb ausdrücklich.
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { onOpen() }
      .accessibilityActions {
        if let onMoveAway { Button("preparation.move", action: onMoveAway) }
      }
      .draggable(MaterialDrop.lesson(row.lesson.key)) {
        Text(verbatim: title)
          .scaledFont(.listTitle)
          .foregroundStyle(style.text)
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .background(shape.fill(style.selection))
      }
      // Ablageziel für Dateien aus dem Finder und Material aus dem Regal (`MaterialDrop`, UI-29.3).
      // Swift-Hinweis: Die Aktion läuft synchron; das asynchrone Zuordnen startet in einem eigenen `Task`
      // (wie `MaterialDropTarget`). Neu gelesen wird über `store.revision` in `WeekGridView`.
      .dropDestination(for: MaterialDrop.self, isEnabled: true) { drops, _ in
        let key = row.lesson.key
        if let source = drops.compactMap(\.lessonKey).first {
          onMoveHere(source)
          return
        }
        Task {
          isAssigning = true
          defer { isAssigning = false }
          if let notice = await MaterialDrop.assign(drops, to: key, actions: actions) { onNotice(notice) }
        }
      }
      // Swift-Hinweis: `onDropSessionUpdated` meldet jeden Schritt des Ziehens über dem nächstgelegenen Ablageziel
      // darunter; `phase` sagt, ob der Zeiger gerade darüber ist.
      .onDropSessionUpdated { session in
        var over = false
        if case .entering = session.phase { over = true }
        if case .active = session.phase { over = true }
        isTargeted = over
      }
    }

    private var title: String {
      "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)"
    }

    /// „fällt aus“ bzw. „läuft jetzt“ für VoiceOver; leer ohne besonderen Zustand.
    private var accessibilityState: String {
      var parts: [String] = []
      if isCancelled { parts.append(String(localized: "macOverview.timeline.cancelled.accessibility")) }
      if isRunning { parts.append(String(localized: "dayView.now.accessibility")) }
      return parts.joined(separator: ", ")
    }

    @ViewBuilder private var content: some View {
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 4) {
          // Ausfall nicht nur über Deckkraft und Durchstreichen: das Symbol der Aussage „fällt aus“ (UI-11), Signalfarbe
          // nur im Symbol.
          if isCancelled {
            Image(systemName: LessonStatement.cancellation.symbolName)
              .foregroundStyle(style.cancellationSymbol)
              .accessibilityHidden(true)
          }
          Text(verbatim: title)
            .strikethrough(isCancelled)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
          if isAssigning {
            Spacer(minLength: 0)
            ProgressView().controlSize(.small)
          }
        }
        .scaledFont(.listTitle)
        if !compact {
          secondLine
          Spacer(minLength: 0)
          if !row.materials.isEmpty {
            Label {
              Text(verbatim: String(row.materials.count))
            } icon: {
              Image(systemName: "paperclip")
            }
            .scaledFont(.listMeta, tabular: true)
            .accessibilityLabel(Text("preparation.materialCount \(row.materials.count)"))
          }
        }
      }
    }

    /// Thema der Stunde, sonst das geplante Thema aus dem Jahresplan (wie Übersicht und Bühne, FR-3.6).
    private var topic: String? {
      row.info.topic ?? row.planHint?.plannedTopic
    }

    /// Beim Ziehen „Hier ablegen“; ohne Material „Material fehlt“ (Signalfarbe nur im Symbol, UI-11) und darunter
    /// einzeilig das Thema; sonst das Thema auf zwei Zeilen.
    @ViewBuilder private var secondLine: some View {
      if isTargeted {
        Text("weekGrid.dropHere")
          .scaledFont(.listMeta, weight: .semibold)
      } else if isOpen {
        Label {
          Text("weekGrid.missing")
        } icon: {
          Image(systemName: "circle.dashed")
            .foregroundStyle(style.unavailableSymbol)
        }
        .scaledFont(.listMeta)
        if let topic {
          Text(verbatim: topic)
            .scaledFont(.listMeta)
            .lineLimit(1)
        }
      } else if let topic {
        Text(verbatim: topic)
          .scaledFont(.listMeta)
          .lineLimit(2)
      }
    }

    /// Laufend: gelber Ring (Gelb nur für „jetzt“, UI-28.1); offen: gestrichelt; sonst die Haarlinie.
    @ViewBuilder private func border(_ shape: RoundedRectangle) -> some View {
      if isRunning {
        shape.strokeBorder(SignalCapsule.fill, lineWidth: 2.5)
      } else if isOpen {
        shape.strokeBorder(style.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
      } else {
        shape.strokeBorder(style.hairline)
      }
    }
  }

  /// Knopf ohne eigenen Rahmen, der sich auch ziehen lässt.
  ///
  /// Swift-Hinweis: Am Mac nimmt ein `Button` mit gewöhnlichem Stil den Mausdruck für sich; `.draggable` daran startet dann
  /// keinen Ziehvorgang. Ein `PrimitiveButtonStyle` entscheidet selbst, wann der Knopf auslöst: hier beim Tippen sowie mit
  /// Leertaste und Return, wenn die Tastatursteuerung des Systems an ist.
  private struct DraggableCardButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .onTapGesture { configuration.trigger() }
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.space, .return]) { _ in
          configuration.trigger()
          return .handled
        }
    }
  }

  /// Unterrichtsfreier Zeitraum als schraffierte gelbe Fläche mit Namen (UI-29.3, AK-113). Gelb nur als Schraffur,
  /// der Name in Textfarbe (UI-28.1).
  private struct NonTeachingArea: View {
    let title: String

    @Environment(\.themeStyle) private var style

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
      Label(title, systemImage: "sun.max")
        .scaledFont(.listTitle)
        .foregroundStyle(style.text)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(style.background.opacity(0.9)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
          WeekGridHatch()
            .stroke(SignalCapsule.fill.opacity(0.55), lineWidth: 1.5)
            .clipShape(shape)
        )
        .overlay(shape.strokeBorder(style.hairline))
        .accessibilityElement(children: .combine)
    }
  }

  /// Schraffur: parallele Diagonalen im Abstand `spacing` über das ganze Rechteck (wie im Zeitstrahl der Bühne).
  private struct WeekGridHatch: Shape {
    var spacing: CGFloat = 8

    func path(in rect: CGRect) -> Path {
      var path = Path()
      // Linien von links unten nach rechts oben; Start links außerhalb, damit auch die Ecken gefüllt sind.
      var x = rect.minX - rect.height
      while x < rect.maxX {
        path.move(to: CGPoint(x: x, y: rect.maxY))
        path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        x += spacing
      }
      return path
    }
  }
#endif
