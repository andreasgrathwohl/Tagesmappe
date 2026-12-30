#if os(macOS)
  import FrontstageCore
  import SwiftUI

  /// Die Stundenbühne am Mac (UI-29.2, FR-4.2): oben der Tag als Zeitstrahl in Glas, darunter die Bühne der gewählten
  /// Stunde – Kapsel „Jetzt · noch 23 Min.“, Thema groß, Klasse · Fach · Stunde, Fortschrittslinie, das Material als
  /// Kacheln in Reihenfolge (das erste mit Rahmen im Akzent), Hinweis, Hausaufgabe und „Danach“ als ruhige Flächen.
  /// Rechts eine Glasspalte: oben die Bedienung des Zweitbildschirms (`SecondScreenPanel`, FR-11.9), darunter die
  /// Aktionen der Stunde, der Sitzplan und die Leistungsnachweise.
  ///
  /// Öffnen, Neu verknüpfen, die Tafel und alle übrigen Aktionen laufen über `DayRowActions` aus `DayView`, sodass
  /// Meldungen, Betrachter und Blätter dieselben bleiben wie in der Tagesansicht.
  struct LessonStageView: View {
    let row: LessonRow
    let rows: [DayRow]
    let now: TimeOfDay?
    let next: LessonRow?
    let actions: DayRowActions
    /// Zuordnungen, deren Öffnen gerade läuft (Ladezustand der Kachel).
    let openingIDs: Set<UUID>
    /// Wahl einer anderen Stunde im Zeitstrahl.
    let onSelect: (LessonKey) -> Void

    /// Eckenradius der Bühne (UI-29.2).
    private static let stageRadius: CGFloat = 20
    /// Breite der Glasspalte rechts (UI-29.2).
    private static let sideWidth: CGFloat = 242
    /// Abstand zwischen Zeitstrahl, Bühne und Glasspalte; wie die Kacheln der Übersicht.
    private static let spacing: CGFloat = 12
    /// Breite des Akzent-Rahmens um das erste Material.
    private static let firstTileBorder: CGFloat = 2

    @Environment(AppEnvironment.self) private var environment
    /// Was am Klassenbildschirm steht: Markierung „Am Smartboard“ an Material und Tafel, wie in `DayLessonDetail`.
    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(\.themeStyle) private var style
    @Environment(\.timetableSubjects) private var subjects
    /// Thema 34 pt halbfett (UI-29.2), skaliert mit der Schriftgröße des Systems.
    @ScaledMetric(relativeTo: .largeTitle) private var topicSize: CGFloat = 34
    /// Blatt „Sitzplan“ (FR-22.5); hier gehalten wie in `DayLessonDetail`.
    @State private var showsSeatingPlan = false

    init(
      row: LessonRow, rows: [DayRow], now: TimeOfDay?, next: LessonRow?, actions: DayRowActions,
      openingIDs: Set<UUID> = [], onSelect: @escaping (LessonKey) -> Void = { _ in }
    ) {
      self.row = row
      self.rows = rows
      self.now = now
      self.next = next
      self.actions = actions
      self.openingIDs = openingIDs
      self.onSelect = onSelect
    }

    var body: some View {
      VStack(alignment: .leading, spacing: Self.spacing) {
        DayTimelineView(rows: rows, selected: row.lesson.key, now: now, onSelect: onSelect)
        HStack(alignment: .top, spacing: Self.spacing) {
          stage
          side
            .frame(width: Self.sideWidth)
        }
      }
      .padding(Self.spacing + 8)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
    }

    // MARK: Bühne

    private var day: CalendarDay { row.lesson.key.date }

    /// Jetzt-Moment dieser Stunde; nur mit Uhrzeit (am heutigen Tag), sonst `nil`.
    private var moment: LessonMoment? {
      guard let now else { return nil }
      return LessonMoment.make(for: row.lesson, now: now)
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    /// Deckende Fläche mit Radius 20; der Inhalt scrollt in ihr.
    private var stage: some View {
      let shape = RoundedRectangle(cornerRadius: Self.stageRadius, style: .continuous)
      return ScrollView {
        VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
          header
          materials
          notes
        }
        .padding(DayViewLayout.detailHorizontalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background {
        shape.fill(style.background)
        // Hauch der Fachfarbe wie „Jetzt“ in der Übersicht (UI-43); nur oben, das Material steht auf ruhigem Grund.
        SubjectWash(color: SubjectTint.color(for: row.lesson.key.subject, among: subjects))
          .frame(maxHeight: 220)
          .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
          .frame(maxHeight: .infinity, alignment: .top)
          .clipShape(shape)
      }
      .overlay(shape.strokeBorder(style.hairline))
      .clipShape(shape)
    }

    /// Kapsel (laufend), Thema groß, darunter Klasse · Fach · Stunde und Uhrzeit, die Aussagen und die
    /// Fortschrittslinie. Ohne Thema steht Klasse · Fach groß.
    private var header: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
        if case .running(let minutes, _) = moment {
          SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
        }
        Text(verbatim: title)
          .font(.system(size: topicSize, weight: .semibold))
          .foregroundStyle(style.text)
          .strikethrough(isCancelled)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
          Text(verbatim: metaPrefix)
          periodTime
          if case .startsIn(let minutes) = moment {
            Text(verbatim: " · ")
            Text("dayView.startsIn \(minutes)")
          }
        }
        // Zeiten mittel mit Tabellenziffern (UI-28.2); die Zahl wechselt ohne Animation.
        .scaledFont(.detailMeta, weight: .medium, tabular: true)
        .foregroundStyle(style.text)
        .contentTransition(.identity)
        .accessibilityElement(children: .combine)
        ForEach(statements, id: \.self) { statement in
          StatementView(statement, scale: .detailMeta)
        }
        if case .running(_, let progress) = moment {
          LessonProgressLine(progress: progress)
            .padding(.top, 4)
        }
      }
    }

    /// Thema der Stunde, sonst das geplante Thema aus dem Jahresplan, sonst Klasse · Fach.
    private var title: String {
      row.info.topic ?? row.planHint?.plannedTopic ?? classSubject
    }

    private var classSubject: String {
      "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)"
    }

    /// „8b · Mathematik · “ vor Stunde und Uhrzeit – nur, wenn der Titel das Thema ist (sonst stünde es doppelt).
    private var metaPrefix: String {
      title == classSubject ? "" : "\(classSubject) · "
    }

    private var periodTime: Text {
      guard let time = row.lesson.time else { return Text("dayView.period \(row.lesson.period)") }
      return Text("dayView.row.periodTime \(row.lesson.period) \(LessonTimeFormat.range(time, on: day))")
    }

    /// Alle zutreffenden Aussagen; der Zustand des Materials kommt live aus der Ablage.
    private var statements: [LessonStatement] {
      row.statements { material in
        environment.storage.availability[material.item.reference.locationKey] ?? material.availability
      }
    }

    // MARK: Material

    /// Material in Reihenfolge, danach die Tafel (nicht bei Ausfall), wie in `DayLessonDetail`.
    @ViewBuilder private var materials: some View {
      if !row.materials.isEmpty || !isCancelled {
        LazyVGrid(
          columns: [
            GridItem(
              .adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
          ],
          alignment: .leading, spacing: DayViewLayout.tileSpacing
        ) {
          ForEach(row.materials) { material in
            MaterialTile(
              row: material, isOpening: openingIDs.contains(material.id),
              isShown: secondScreen.shownMaterialLinkID == material.id, inLesson: true,
              actions: actions
            )
            // Das erste Material ist das, mit dem die Stunde beginnt: Rahmen im Akzent (UI-29.2).
            .overlay {
              if material.id == row.materials.first?.id {
                RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
                  .strokeBorder(style.accent, lineWidth: Self.firstTileBorder)
                  .allowsHitTesting(false)
              }
            }
          }
          if !isCancelled {
            BoardTile(
              key: row.lesson.key,
              isShown: secondScreen.isBoardShown && secondScreen.boardLessonKey == row.lesson.key, actions: actions)
          }
        }
      }
    }

    // MARK: Hinweis, Hausaufgabe, Danach

    @ViewBuilder private var notes: some View {
      if let toPrepare = row.info.toPrepare {
        // „Bereitlegen“ wie am iPad und im Glossar (FR-11.1), nicht „Hinweis“.
        quietSurface(title: Text("lesson.toPrepare"), text: Text(verbatim: toPrepare))
      }
      if let homework = row.info.homework {
        quietSurface(title: Text("stage.homework"), text: Text(verbatim: homework))
      }
      if let next {
        quietSurface(title: nil, text: Text("stage.next \(next.nextLine)"))
      }
    }

    /// Ruhige Fläche in der Auswahlfarbe, ohne Rahmen und Schatten (UI-5).
    private func quietSurface(title: Text?, text: Text) -> some View {
      VStack(alignment: .leading, spacing: 4) {
        if let title {
          title
            .scaledFont(.detailMeta, weight: .semibold)
        }
        text
          .scaledFont(.detailMeta)
          .fixedSize(horizontal: false, vertical: true)
      }
      .foregroundStyle(style.text)
      .padding(DayViewLayout.tileSpacing)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous).fill(style.selection))
      .accessibilityElement(children: .combine)
    }

    // MARK: Glasspalte

    /// Bedienung des Zweitbildschirms, Aktionen der Stunde, Sitzplan (nur mit Klassenliste) und Leistungsnachweise aus
    /// dem Jahresplan. Scrollt, wenn das Fenster zu niedrig ist (wie die Spalte der Regieansicht).
    private var side: some View {
      ScrollView {
        sideContent
          .padding(DayViewLayout.tilePadding)
          .frame(maxWidth: .infinity, alignment: .topLeading)
      }
      .scrollIndicators(.hidden)
      // Gleich breite Knöpfe untereinander (UI-42).
      .environment(\.capsuleFillsWidth, true)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      // Swift-Hinweis: Glas wie der Zeitstrahl (`glassEffect(_:in:)`), in der Form der Bühne.
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.stageRadius, style: .continuous))
    }

    private var sideContent: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        SecondScreenPanel(row: row, actions: actions, showsSeatingPlan: $showsSeatingPlan)
        actionButtons
        SeatingPlanButton(schoolClass: row.lesson.key.schoolClass, day: day, isPresented: $showsSeatingPlan)
        if let markers = row.planHint?.markers, !markers.isEmpty {
          VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
            Text("stage.assessments")
              .scaledFont(.detailMeta, weight: .semibold)
              .accessibilityAddTraits(.isHeader)
            PlanHintLabel(markers: markers)
          }
          .foregroundStyle(style.text)
          .padding(.top, 4)
        }
      }
    }

    /// Ausfall / Ausfall aufheben und Weitergeben, wie die Kapseln in `DayLessonDetail`.
    @ViewBuilder private var actionButtons: some View {
      switch row.status {
      case .cancelled(let origin):
        // Ein Ausfall aus der Stundenplan-Quelle lässt sich nicht von Hand aufheben (FR-8).
        if origin == .manual {
          Button("dayView.uncancel") { actions.setCancelled(row.lesson.key, false) }
            .buttonStyle(CapsuleActionButtonStyle())
        }
      case .regular, .substitute:
        Button("dayView.cancel") { actions.setCancelled(row.lesson.key, true) }
          .buttonStyle(CapsuleActionButtonStyle())
      }
      if !row.materials.isEmpty {
        Button("dayView.passOn") { actions.passOn(row.lesson.key) }
          .buttonStyle(CapsuleActionButtonStyle())
      }
    }
  }
#endif
