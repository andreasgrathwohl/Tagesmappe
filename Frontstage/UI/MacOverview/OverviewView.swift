import SwiftUI

#if os(macOS)
  import FrontstageCore

  /// Die Übersicht am Mac (UI-41, FR-4.1): „Heute“ startet mit „Jetzt“ über die ganze Breite (laufende Stunde mit
  /// Restzeit-Ring und Material, sonst die nächste Stunde, sonst die Aussage des Tages). Darunter drei Spalten: „Heute“,
  /// „Noch offen“ und übereinander „Arbeitszeit · diese Woche“ und „Bald“. Jede Kachel ist so hoch wie ihr Inhalt.
  ///
  /// Die Ansicht rechnet nichts selbst: alles kommt aus `OverviewModel`. Öffnen einer Stunde, die Aktionen am Material
  /// und die Aussage ohne Unterricht (`statement`, aus `DayView`) reicht `DayView` herein – so bleiben Meldungen und
  /// Blätter an einer Stelle.
  ///
  /// Swift-Hinweis: `Statement` ist ein generischer Typparameter: Die Übersicht nimmt eine beliebige fertige Ansicht
  /// entgegen, ohne ihren genauen Typ zu kennen und ohne den Umweg über `AnyView`.
  struct OverviewView<Statement: View>: View {
    let model: OverviewModel
    let actions: DayRowActions
    /// Zuordnungen, deren Öffnen gerade läuft (Ladezustand der Material-Kachel).
    let openingIDs: Set<UUID>
    /// Öffnet die Stundenbühne der Stunde.
    let onOpen: (LessonKey) -> Void
    /// Aussage des Tages ohne Unterricht (UI-13), wie in der Tagesansicht.
    let statement: Statement

    /// Abstand der Kacheln (UI-29.1).
    static var spacing: CGFloat { 12 }
    /// Größte Breite des Inhalts: In einem sehr breiten Fenster liefen Zeile und Uhrzeit sonst weit auseinander.
    private static var maxWidth: CGFloat { 1240 }
    /// So viele offene Stunden stehen in „Noch offen“; der Rest als „und 3 weitere“.
    private static var openLimit: Int { 5 }
    /// So viele Materialien stehen als große Ziele in „Jetzt“.
    private static var nowMaterialLimit: Int { 4 }

    @Environment(\.themeStyle) private var style
    @Environment(\.showPreparation) private var showPreparation
    /// Was am Klassenbildschirm steht: Markierung „Am Smartboard“ an den Materialien, wie in der Tagesansicht.
    @Environment(SecondScreenState.self) private var secondScreen
    /// Klasse · Fach in „Jetzt“: 34 pt halbfett wie das Thema der Bühne (UI-41), skaliert mit der Schriftgröße des Systems.
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34
    /// Große Zahl in „Arbeitszeit“ und „Bald“.
    @ScaledMetric(relativeTo: .title) private var figureSize: CGFloat = 26

    init(
      model: OverviewModel, actions: DayRowActions, openingIDs: Set<UUID>, onOpen: @escaping (LessonKey) -> Void,
      @ViewBuilder statement: () -> Statement
    ) {
      self.model = model
      self.actions = actions
      self.openingIDs = openingIDs
      self.onOpen = onOpen
      self.statement = statement()
    }

    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: Self.spacing) {
          nowTile
          HStack(alignment: .top, spacing: Self.spacing) {
            // An Tagen ohne Stunden sagt schon „Jetzt“, warum; eine leere Kachel „Heute“ sagte nichts dazu.
            if !model.rows.isEmpty { todayTile }
            openTile
            VStack(spacing: Self.spacing) {
              workWeekTile
              soonTile
            }
          }
          // Swift-Hinweis: `fixedSize(vertical:)` gibt der Reihe die Höhe der höchsten Spalte; die übrigen Kacheln
          // füllen sie dank `maxHeight: .infinity` in `OverviewTile`. So enden alle auf einer Linie.
          .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Self.spacing + 8)
        .frame(maxWidth: Self.maxWidth)
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Jetzt

    private var nowTile: some View {
      VStack(alignment: .leading, spacing: 16) {
        if let focus = model.focus {
          focusHeader(focus)
          nowMaterials(focus.row)
          HStack(spacing: 16) {
            Button("quickAccess.showLesson") { onOpen(focus.row.lesson.key) }
              .buttonStyle(CapsuleActionButtonStyle())
            if let next = model.nextLesson {
              Text("stage.next \(next.nextLine)")
                .scaledFont(.detailMeta, tabular: true)
                .foregroundStyle(style.text)
                .lineLimit(1)
            }
          }
        } else {
          noFocus
            .frame(maxWidth: .infinity, minHeight: 180)
        }
      }
      .modifier(OverviewTile(padding: 20, wash: model.focus.map { subjectColor($0.row.lesson) }))
    }

    private func isRunning(_ focus: OverviewFocus) -> Bool {
      if case .running = focus { return true }
      return false
    }

    /// Klasse · Fach groß, Thema, Stunde und Uhrzeit; rechts der Restzeit-Ring. Ein Klick öffnet die Bühne.
    private func focusHeader(_ focus: OverviewFocus) -> some View {
      let row = focus.row
      let lesson = row.lesson
      return Button {
        onOpen(lesson.key)
      } label: {
        HStack(alignment: .top, spacing: 16) {
          VStack(alignment: .leading, spacing: 6) {
            kicker(isRunning(focus) ? "overview.now" : "overview.next")
            Text(verbatim: "\(lesson.key.schoolClass.normalized) · \(lesson.key.subject.display)")
              .font(.system(size: titleSize, weight: .semibold))
              .lineLimit(1)
              .minimumScaleFactor(0.6)
              .accessibilityAddTraits(.isHeader)
            if let topic = row.info.topic ?? row.planHint?.plannedTopic {
              Text(verbatim: topic)
                .scaledFont(.topic)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
              Self.periodTime(lesson)
              if case .upcoming(_, let minutes?) = focus {
                Text(verbatim: " · ")
                Text("dayView.startsIn \(minutes)")
              }
            }
            .scaledFont(.detailMeta, weight: .medium, tabular: true)
            .contentTransition(.identity)
          }
          .foregroundStyle(style.text)
          .frame(maxWidth: .infinity, alignment: .leading)
          if case .running(_, let minutes, let progress) = focus {
            RemainingRing(minutes: minutes, progress: progress)
          }
        }
        // Swift-Hinweis: `contentShape` macht die ganze Fläche anklickbar, auch die Lücken zwischen den Texten.
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }

    /// Die ersten Materialien als große Ziele, das erste mit Rahmen im Akzent (UI-29.1). Zwei je Reihe im schmalen
    /// Fenster, sonst bis zu vier; weiteres Material steht auf der Bühne.
    @ViewBuilder private func nowMaterials(_ row: LessonRow) -> some View {
      let materials = Array(row.materials.prefix(Self.nowMaterialLimit))
      if !materials.isEmpty {
        LazyVGrid(
          columns: [
            GridItem(.adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
          ],
          alignment: .leading, spacing: DayViewLayout.tileSpacing
        ) {
          ForEach(materials) { material in
            MaterialTile(
              row: material, isOpening: openingIDs.contains(material.id),
              isShown: secondScreen.shownMaterialLinkID == material.id, inLesson: true,
              actions: actions
            )
            .overlay {
              if material.id == materials.first?.id {
                RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
                  .strokeBorder(style.accent, lineWidth: 2)
                  .allowsHitTesting(false)
              }
            }
          }
        }
      }
    }

    /// Ohne Fokus: an Tagen mit Stunden „vorbei“ bzw. „ohne Uhrzeit“, sonst die Aussage des Tages (UI-13).
    @ViewBuilder private var noFocus: some View {
      if case .rows = model.content {
        if allCancelled {
          ContentUnavailableView("overview.now.cancelled", systemImage: "calendar.badge.minus")
        } else if hasTimes {
          ContentUnavailableView("overview.now.done", systemImage: "checkmark.circle")
        } else {
          ContentUnavailableView("overview.now.noTimes", systemImage: "clock")
        }
      } else {
        statement
      }
    }

    /// Ob der Tag Stunden hat und alle ausgefallen sind.
    private var allCancelled: Bool {
      let lessons = model.rows.compactMap { row -> LessonRow? in
        if case .lesson(let lessonRow) = row { return lessonRow }
        return nil
      }
      return !lessons.isEmpty && lessons.allSatisfy { $0.lesson.isCancelled }
    }

    /// Ob wenigstens eine stattfindende Stunde des Tages eine Glockenzeit hat.
    private var hasTimes: Bool {
      model.rows.contains { row in
        if case .lesson(let lessonRow) = row { return !lessonRow.lesson.isCancelled && lessonRow.lesson.time != nil }
        return false
      }
    }

    // MARK: Heute

    private var todayTile: some View {
      VStack(alignment: .leading, spacing: 6) {
        kicker("overview.today")
        VStack(alignment: .leading, spacing: 0) {
          ForEach(model.rows) { row in
            switch row {
            case .lesson(let lessonRow):
              Button {
                onOpen(lessonRow.lesson.key)
              } label: {
                todayLine(lessonRow)
              }
              .buttonStyle(RowButtonStyle())
              // Ausfall und „läuft jetzt“ auch für VoiceOver, nicht nur über Deckkraft und gelben Punkt.
              .accessibilityLabel(todayAccessibilityLabel(lessonRow))
            case .noLesson(let period, let time):
              freeLine(period: period, time: time)
            }
          }
        }
      }
      .modifier(OverviewTile())
    }

    /// Ob `lesson` die gerade laufende Stunde ist.
    private func isRunningLesson(_ lesson: Lesson) -> Bool {
      model.focus.map { isRunning($0) && $0.row.lesson.key == lesson.key } ?? false
    }

    /// „8:00, 8b Mathematik · Brüche, fällt aus“ bzw. „…, läuft jetzt“ – wie `DayTimelineView` die Stunde ansagt.
    private func todayAccessibilityLabel(_ row: LessonRow) -> Text {
      let lesson = row.lesson
      var parts: [String] = []
      if let time = lesson.time {
        parts.append(LessonTimeFormat.time(time.lowerBound, on: lesson.key.date))
      } else {
        parts.append(String(localized: "dayView.period \(lesson.period)"))
      }
      var title = "\(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)"
      if let topic = row.info.topic { title += " · \(topic)" }
      parts.append(title)
      if lesson.isCancelled { parts.append(String(localized: "macOverview.timeline.cancelled.accessibility")) }
      if isRunningLesson(lesson) { parts.append(String(localized: "dayView.now.accessibility")) }
      return Text(verbatim: parts.joined(separator: ", "))
    }

    /// Fachfarbe wie im Wochenraster (UI-43).
    private func subjectColor(_ lesson: Lesson) -> Color {
      SubjectTint.color(for: lesson.key.subject, among: model.subjects)
    }

    /// „8:00 | 8b Mathematik“ mit einem Streifen in der Fachfarbe, darunter das Thema. Die laufende Stunde liegt auf Gelb
    /// und nennt die Restzeit, eine vergangene trägt einen Haken (UI-43), eine ausgefallene ist durchgestrichen mit dem
    /// Symbol der Aussage „fällt aus“ (UI-11).
    private func todayLine(_ row: LessonRow) -> some View {
      let lesson = row.lesson
      let isFocus = isRunningLesson(lesson)
      let isPast = model.isPast(lesson)
      return HStack(spacing: 8) {
        startText(lesson)
          .scaledFont(.detailMeta, weight: .medium, tabular: true)
          .frame(minWidth: 42, alignment: .leading)
        RoundedRectangle(cornerRadius: 2, style: .continuous)
          .fill(subjectColor(lesson))
          .frame(width: 4, height: row.info.topic == nil ? 16 : 28)
          .accessibilityHidden(true)
        if lesson.isCancelled {
          Image(systemName: LessonStatement.cancellation.symbolName)
            .foregroundStyle(style.cancellationSymbol)
            .accessibilityHidden(true)
        }
        VStack(alignment: .leading, spacing: 1) {
          Text(verbatim: "\(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)")
            .scaledFont(.listTitle, weight: isFocus ? .semibold : nil)
            .strikethrough(lesson.isCancelled)
          if let topic = row.info.topic {
            Text(verbatim: topic)
              .scaledFont(.listMeta)
          }
        }
        .lineLimit(1)
        Spacer(minLength: 0)
        if isFocus, case .running(_, let minutes, _)? = model.focus {
          Text("overview.today.remaining \(minutes)")
            .scaledFont(.listMeta, weight: .semibold, tabular: true)
            .lineLimit(1)
        } else if isPast && !lesson.isCancelled {
          Image(systemName: "checkmark")
            .scaledFont(.listMeta)
            .accessibilityHidden(true)
        }
      }
      .foregroundStyle(style.text)
      .opacity(lesson.isCancelled ? 0.6 : isPast ? 0.7 : 1)
      .padding(.vertical, 5)
      .frame(minHeight: DayViewLayout.rowHeight)
      .background {
        if isFocus {
          // Gelb nur für „jetzt“ (UI-28.1); so breit wie die Tönung unter dem Zeiger.
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(style.nowFill.opacity(0.3))
            .padding(.horizontal, -RowButtonStyle.inset)
        }
      }
    }

    private func freeLine(period: Int, time: ClosedRange<TimeOfDay>?) -> some View {
      HStack(spacing: 8) {
        Group {
          if let time {
            Text(verbatim: LessonTimeFormat.time(time.lowerBound, on: model.today))
          } else {
            Text("dayView.period \(period)")
          }
        }
        .scaledFont(.detailMeta, weight: .medium, tabular: true)
        .frame(minWidth: 42, alignment: .leading)
        RoundedRectangle(cornerRadius: 2, style: .continuous)
          .strokeBorder(style.hairline)
          .frame(width: 4, height: 16)
          .accessibilityHidden(true)
        Text("macOverview.timeline.free")
          .scaledFont(.listMeta)
        Spacer(minLength: 0)
      }
      .foregroundStyle(style.text)
      .opacity(0.6)
      .frame(minHeight: DayViewLayout.rowHeight)
    }

    /// Beginn der Stunde, ohne Glockenzeit die Stunde („3. Stunde“).
    private func startText(_ lesson: Lesson) -> Text {
      guard let time = lesson.time else { return Text("dayView.period \(lesson.period)") }
      return Text(verbatim: LessonTimeFormat.time(time.lowerBound, on: lesson.key.date))
    }

    // MARK: Arbeitszeit

    private var workWeekTile: some View {
      let week = model.workWeek
      return VStack(alignment: .leading, spacing: 8) {
        kicker("overview.workWeek")
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(verbatim: WorkTimeFormat.duration(minutes: week.totalMinutes))
            .font(.system(size: figureSize, weight: .semibold).monospacedDigit())
          if week.targetMinutes > 0 {
            Text("overview.workWeek.target \(WorkTimeFormat.duration(minutes: week.targetMinutes))")
              .scaledFont(.detailMeta)
          }
        }
        .foregroundStyle(style.text)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        weekBars(week.days, target: week.targetMinutes)
      }
      .modifier(OverviewTile())
    }

    /// Balken Mo–Fr (Samstag und Sonntag nur mit Unterricht oder erfasster Zeit, `OverviewModel.workWeek`), heute im
    /// Akzent (UI-29.1). Höhe relativ zum längsten Tag, mindestens zum Tagessoll.
    private func weekBars(_ days: [OverviewWorkDay], target: Int) -> some View {
      let maximum = max(days.map(\.minutes).max() ?? 0, target / 5, 1)
      let symbols = Calendar.current.shortStandaloneWeekdaySymbols
      return GeometryReader { proxy in
        let labelHeight: CGFloat = 16
        let barArea = max(proxy.size.height - labelHeight, 0)
        HStack(alignment: .bottom, spacing: 8) {
          ForEach(days, id: \.weekday) { day in
            // `shortStandaloneWeekdaySymbols` beginnt mit Sonntag (Stelle 0); Montag (rawValue 1) steht an Stelle 1,
            // Sonntag (rawValue 7) über den Rest der Division an Stelle 0.
            let symbolIndex = day.weekday.rawValue % 7
            let symbol = symbols.indices.contains(symbolIndex) ? symbols[symbolIndex] : ""
            VStack(spacing: 2) {
              Spacer(minLength: 0)
              RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(day.weekday == model.today.weekday ? style.accent : style.text.opacity(0.25))
                .frame(height: max(barArea * CGFloat(day.minutes) / CGFloat(maximum), 2))
              Text(verbatim: symbol)
                .scaledFont(.listMeta)
                .foregroundStyle(style.text)
                .frame(height: labelHeight)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(symbol), \(WorkTimeFormat.duration(minutes: day.minutes))"))
          }
        }
      }
      .frame(height: 96)
    }

    // MARK: Noch offen

    private var openTile: some View {
      let open = model.openLessons
      return VStack(alignment: .leading, spacing: 6) {
        kicker("overview.open")
        if open.isEmpty {
          Text("overview.open.none")
            .scaledFont(.detailMeta)
        } else {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(open.prefix(Self.openLimit))) { row in
              // Jede offene Stunde öffnet sich wie die Zeilen in „Heute“ als Stundenbühne; dort lässt sich Material
              // zuordnen. Der Knopf darunter wechselt in die Woche.
              Button {
                onOpen(row.lesson.key)
              } label: {
                openLine(row.lesson)
              }
              .buttonStyle(RowButtonStyle())
            }
          }
          if open.count > Self.openLimit {
            Text("overview.open.more \(open.count - Self.openLimit)")
              .scaledFont(.listMeta)
          }
        }
        Spacer(minLength: 0)
        Button("overview.open.action") { showPreparation() }
          .buttonStyle(CapsuleActionButtonStyle())
      }
      .foregroundStyle(style.text)
      .modifier(OverviewTile())
    }

    /// „8b Englisch“, darunter „Mi. 30. Dez. · 5. Stunde“: In einer Zeile schnitte die schmale Spalte das Fach ab.
    private func openLine(_ lesson: Lesson) -> some View {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        // Signalfarbe nur im Symbol (UI-11).
        Image(systemName: "circle.dashed")
          .scaledFont(.detailMeta)
          .foregroundStyle(style.unavailableSymbol)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text(verbatim: "\(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)")
            .scaledFont(.listTitle)
          Text(
            verbatim:
              "\(PreparationFormat.shortDate(lesson.key.date)) · \(String(localized: "dayView.period \(lesson.period)"))"
          )
          .scaledFont(.listMeta, tabular: true)
        }
        .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.vertical, 4)
      .frame(minHeight: DayViewLayout.rowHeight)
      .accessibilityElement(children: .combine)
    }

    // MARK: Bald

    private var soonTile: some View {
      VStack(alignment: .leading, spacing: 6) {
        kicker("overview.soon")
        if let holiday = model.holiday {
          Group {
            switch holiday.days {
            case 0: Text("overview.soon.today")
            case 1: Text("overview.soon.tomorrow")
            default: Text("overview.soon.days \(holiday.days)")
            }
          }
          .font(.system(size: figureSize, weight: .semibold).monospacedDigit())
          if holiday.days >= 2 {
            Text("overview.soon.until \(holiday.title)")
              .scaledFont(.detailMeta)
          } else {
            Text(verbatim: holiday.title)
              .scaledFont(.detailMeta)
          }
        } else {
          Text("overview.soon.none")
            .scaledFont(.detailMeta)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(style.text)
      .accessibilityElement(children: .combine)
      .modifier(OverviewTile())
    }

    // MARK: Hilfen

    /// Überschrift einer Kachel in Kapitälchen-Art: klein, halbfett, in Großbuchstaben.
    private func kicker(_ key: LocalizedStringKey) -> some View {
      Text(key)
        .scaledFont(.listMeta, weight: .semibold)
        .textCase(.uppercase)
        .foregroundStyle(style.text.opacity(0.7))
        .accessibilityAddTraits(.isHeader)
    }

    /// „3. Stunde · 9:55–10:40“, ohne Glockenzeit nur die Stunde.
    private static func periodTime(_ lesson: Lesson) -> Text {
      guard let time = lesson.time else { return Text("dayView.period \(lesson.period)") }
      return Text("dayView.row.periodTime \(lesson.period) \(LessonTimeFormat.range(time, on: lesson.key.date))")
    }
  }

  /// Fläche einer Kachel der Übersicht: Radius 18 (UI-29.1), ruhige Tönung mit Haarlinie, Inhalt oben links.
  private struct OverviewTile: ViewModifier {
    var padding = DayViewLayout.tilePadding
    /// Fachfarbe, die als Hauch über der Fläche liegt; `nil` ohne.
    var wash: Color?

    @Environment(\.themeStyle) private var style

    // Swift-Hinweis: Explizit, weil `private var style` den automatisch erzeugten Initialisierer privat macht.
    init(padding: CGFloat = DayViewLayout.tilePadding, wash: Color? = nil) {
      self.padding = padding
      self.wash = wash
    }

    func body(content: Content) -> some View {
      let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
      content
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
          shape.fill(style.selection.opacity(0.45))
          if let wash { SubjectWash(color: wash).clipShape(shape) }
        }
        .overlay(shape.strokeBorder(style.hairline))
    }
  }

  /// Restzeit der laufenden Stunde als Ring in Gelb (UI-29.1): der Ring zeigt den verbleibenden Anteil, innen die
  /// Minuten. Gelb nur für „jetzt“; die Zahl steht in Textfarbe, nie in Gelb (UI-28.1).
  private struct RemainingRing: View {
    let minutes: Int
    let progress: Double

    @Environment(\.themeStyle) private var style
    @ScaledMetric(relativeTo: .largeTitle) private var diameter: CGFloat = 96
    private static let lineWidth: CGFloat = 8

    var body: some View {
      ZStack {
        Circle()
          .stroke(style.selection, lineWidth: Self.lineWidth)
        // Swift-Hinweis: `trim(from:to:)` zeichnet nur einen Teil des Kreises; `rotationEffect` legt den Anfang
        // von rechts (3 Uhr) nach oben (12 Uhr).
        Circle()
          .trim(from: 0, to: 1 - min(1, max(0, progress)))
          .stroke(SignalCapsule.fill, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
          .rotationEffect(.degrees(-90))
        VStack(spacing: 0) {
          Text(verbatim: "\(minutes)")
            .font(.system(size: diameter * 0.3, weight: .semibold).monospacedDigit())
          Text("overview.now.minutes")
            .scaledFont(.listMeta)
        }
        .foregroundStyle(style.text)
      }
      .frame(width: diameter, height: diameter)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("dayView.now.remaining.accessibility \(minutes)"))
    }
  }
#endif
