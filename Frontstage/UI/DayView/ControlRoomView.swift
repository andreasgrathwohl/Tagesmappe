#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Regieansicht (`ControlRoom`, UI-49, FR-11.8): Am iPad bei verbundenem Zweitbildschirm mit eigenem Bild ersetzt sie
  /// Zeitstrahl, Stundenbühne und Smartboard-Leiste. Alles für den Unterricht liegt als große Fläche offen da: was die
  /// Klasse sieht, Tafel und Material, Timer, Arbeitsform und Sitzplan. Seltenes steht im Menü „…“.
  ///
  /// Ab 900 pt Breite zwei Spalten, sonst und bei sehr großer Schrift eine; beides scrollt. Tafel und Material öffnen
  /// als Vollbild (`DayView`), weil sich auf der Fläche des Live-Bilds nicht schreiben ließ.
  ///
  /// Swift-Hinweis: `SecondScreenState` ist `@Observable` und kommt über `@Environment` – liest der `body` `content`,
  /// zeichnet SwiftUI bei jeder Änderung neu, auch wenn sie aus der Szene des Zweitbildschirms kommt.
  struct ControlRoomView: View {
    let row: LessonRow
    let day: CalendarDay
    /// Die nächste Stunde des Tages für „Danach“; `nil`, wenn keine mehr folgt.
    let next: LessonRow?
    /// Jetzt-Moment dieser Stunde (UI-28.1); `nil`, wenn sie weder läuft noch als nächste beginnt.
    let moment: LessonMoment?
    let openingIDs: Set<UUID>
    let actions: DayRowActions
    let zoomNamespace: Namespace.ID
    /// „Danach“ wählt die nächste Stunde.
    let onSelectLesson: (LessonKey) -> Void
    /// „Stunden anzeigen“ öffnet die Liste des Tages.
    let onShowLessons: () -> Void

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(DataStore.self) private var store: DataStore?
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Blatt „Sitzplan“ (FR-22.5); der Aufrufer hält den Zustand, wie in `DayLessonDetail`.
    @State private var showsSeatingPlan = false
    /// Kennung für den Bestätigungsdialog des Sitzplans (`seatingPlanConfirmation`, ADR-0024).
    @State private var seatingConfirmationHost = UUID()

    /// Ab dieser Breite stehen zwei Spalten nebeneinander.
    private static let twoColumnWidth: CGFloat = 900
    /// Ab dieser Breite stehen Timer und Arbeitsform in der einspaltigen Form nebeneinander.
    private static let sideBySideWidth: CGFloat = 720
    /// Breite der rechten Spalte.
    private static let columnWidth: CGFloat = 380
    private static let outerPadding: CGFloat = 20
    /// Größte Breite des Live-Bilds; daneben stehen die Tasten für den Bildschirm.
    private static let liveMaxWidth: CGFloat = 440
    private static let liveRadius: CGFloat = 12
    private static let mirrorPadding: CGFloat = 16
    private static let mirrorRadius: CGFloat = 28
    private static let tileMinWidth: CGFloat = 220
    /// Dunkle Fläche hinter dem Live-Bild: gleich in hellem und dunklem Erscheinungsbild, damit das Bild der Klasse
    /// immer auf demselben Grund steht.
    private static let mirrorBackground = Color(red: 0.08, green: 0.125, blue: 0.12)

    init(
      row: LessonRow, day: CalendarDay, next: LessonRow?, moment: LessonMoment?, openingIDs: Set<UUID>,
      actions: DayRowActions, zoomNamespace: Namespace.ID, onSelectLesson: @escaping (LessonKey) -> Void,
      onShowLessons: @escaping () -> Void
    ) {
      self.row = row
      self.day = day
      self.next = next
      self.moment = moment
      self.openingIDs = openingIDs
      self.actions = actions
      self.zoomNamespace = zoomNamespace
      self.onSelectLesson = onSelectLesson
      self.onShowLessons = onShowLessons
    }

    /// Swift-Hinweis: Der `GeometryReader` meldet die Breite der Detailspalte; sie ändert sich mit Drehung, geteilter
    /// Ansicht und eingeblendeter Liste. Blatt und Dialog hängen außen, damit ein Umbruch sie nicht schließt.
    var body: some View {
      GeometryReader { proxy in
        let width = proxy.size.width - 2 * Self.outerPadding
        if proxy.size.width >= Self.twoColumnWidth, !typeSize.isAccessibilitySize {
          twoColumns(width: width)
        } else {
          oneColumn(width: width)
        }
      }
      .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
      .seatingPlanConfirmation(host: seatingConfirmationHost)
    }

    private func twoColumns(width: CGFloat) -> some View {
      HStack(alignment: .top, spacing: DayViewLayout.stageSpacing) {
        ScrollView {
          VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
            mirror(width: width - Self.columnWidth - DayViewLayout.stageSpacing)
            tiles
          }
          .padding(.vertical, DayViewLayout.stageSpacing)
        }
        ScrollView {
          VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
            // Quellfehler und Abgleichstand bleiben sichtbar (UI-13, AK-21).
            SourceStatusBar()
            lessonPanel
            ClassroomPanels(axis: .vertical)
            seatingButton
            nextButton
          }
          .padding(.vertical, DayViewLayout.stageSpacing)
        }
        .frame(width: Self.columnWidth)
      }
      .scrollIndicators(.hidden)
      .padding(.horizontal, Self.outerPadding)
    }

    private func oneColumn(width: CGFloat) -> some View {
      ScrollView {
        VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
          SourceStatusBar()
          lessonPanel
          mirror(width: width)
          ClassroomPanels(
            axis: width >= Self.sideBySideWidth && !typeSize.isAccessibilitySize ? .horizontal : .vertical)
          tiles
          seatingButton
          nextButton
        }
        .padding(.vertical, DayViewLayout.stageSpacing)
      }
      .padding(.horizontal, Self.outerPadding)
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    // MARK: Das sieht die Klasse

    /// Dunkle Fläche mit dem Live-Bild und daneben (bei sehr großer Schrift darunter) den Tasten für den Bildschirm.
    private func mirror(width: CGFloat) -> some View {
      let inner = max(0, width - 2 * Self.mirrorPadding)
      let isStacked = typeSize.isAccessibilitySize
      let layout =
        isStacked
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
        : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
      return VStack(alignment: .leading, spacing: 12) {
        classSeesLabel
        layout {
          liveImage
            .frame(width: isStacked ? inner : min(Self.liveMaxWidth, inner * 0.58))
          screenButtons
        }
      }
      .padding(Self.mirrorPadding)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .background(RoundedRectangle(cornerRadius: Self.mirrorRadius, style: .continuous).fill(Self.mirrorBackground))
    }

    /// Mit grünem Punkt für die bestehende Verbindung (nicht allein über die Farbe: der Text steht nur in der
    /// Regieansicht, und die gibt es nur bei Verbindung).
    private var classSeesLabel: some View {
      HStack(spacing: 8) {
        Circle()
          .fill(Color.green)
          .frame(width: 10, height: 10)
          .accessibilityHidden(true)
        Text("controlRoom.classSees")
          .scaledFont(.action, weight: .semibold)
          .foregroundStyle(.white)
      }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
    }

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto), im Bildformat des Bildschirms. Sie folgt dem
    /// Erscheinungsbild des Systems wie der Beamer (FR-11.5).
    private var liveImage: some View {
      let shape = RoundedRectangle(cornerRadius: Self.liveRadius, style: .continuous)
      return Color.black
        .aspectRatio(CGFloat(secondScreen.screenAspectRatio), contentMode: .fit)
        .overlay { SecondScreenPreview(state: secondScreen, letterbox: .black) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.16)))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("controlRoom.classSees"))
        .accessibilityValue(Text(secondScreen.content.titleKey))
    }

    /// Klassenbildschirm und Dunkel, dazu Sitzplan und Schließen, solange ein Sitzplan gezeigt ist (FR-22.6). Tafel und
    /// Material öffnen über ihre Kacheln und zeigen sich dabei selbst.
    private var screenButtons: some View {
      VStack(spacing: DayViewLayout.tileSpacing) {
        screenButton(.classScreen) { secondScreen.select(.classScreen) }
        if secondScreen.state.availableModes.contains(.seatingPlan) {
          screenButton(.seatingPlan) {
            secondScreen.select(.seatingPlan, confirmationHost: seatingConfirmationHost)
          }
          Button { secondScreen.closeSeatingPlan() } label: {
            screenLabel("secondScreen.closeSeatingPlan", systemImage: "xmark", isSelected: false)
          }
          .buttonStyle(.plain)
        }
        screenButton(.dark) { secondScreen.toggleDark() }
      }
      .frame(maxWidth: .infinity)
    }

    private func screenButton(_ mode: SecondScreenContent, action: @escaping () -> Void) -> some View {
      let isSelected = secondScreen.content == mode
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“.
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button(action: action) {
        screenLabel(mode.titleKey, systemImage: mode.symbolName, isSelected: isSelected)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(traits)
    }

    /// Feste Farben auf der festen dunklen Fläche: gewählt weiß mit dunklem Inhalt, sonst umgekehrt.
    private func screenLabel(_ title: LocalizedStringKey, systemImage: String, isSelected: Bool) -> some View {
      let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
      return HStack(spacing: 10) {
        Image(systemName: systemImage)
          .font(.title3.weight(.semibold))
          .frame(minWidth: 32)
        Text(title)
          .scaledFont(.action, weight: .semibold)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
      .foregroundStyle(isSelected ? Self.mirrorBackground : Color.white)
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, minHeight: 64)
      .background(shape.fill(isSelected ? Color.white : Color.white.opacity(0.14)))
      .contentShape(shape)
    }

    // MARK: Tafel und Material

    /// Tafel zuerst (der häufigste Griff im Unterricht), dann das Material in Reihenfolge, dann „Material hinzufügen“.
    private var tiles: some View {
      LazyVGrid(
        columns: [
          GridItem(.adaptive(minimum: Self.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        if !isCancelled {
          BoardTile(
            key: row.lesson.key,
            isShown: secondScreen.isBoardShown && secondScreen.boardLessonKey == row.lesson.key, actions: actions)
        }
        ForEach(row.materials) { material in
          MaterialTile(
            row: material, isOpening: openingIDs.contains(material.id),
            isShown: secondScreen.shownMaterialLinkID == material.id, inLesson: true, actions: actions,
            zoomNamespace: zoomNamespace)
        }
        if !isCancelled {
          AddMaterialTile { source in actions.addMaterial(row.lesson.key, source) }
        }
      }
    }

    // MARK: Stunde

    /// Restzeit (nur bei laufender Stunde), Klasse · Fach groß, darunter Thema und Zeit; rechts oben „…“.
    private var lessonPanel: some View {
      ControlPanel {
        HStack(alignment: .top, spacing: 12) {
          VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
            if case .running(let minutes, _) = moment {
              SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
            }
            Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
              .scaledFont(.detailTitle)
              .foregroundStyle(style.text)
              .strikethrough(isCancelled)
              .minimumScaleFactor(0.7)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityAddTraits(.isHeader)
          }
          Spacer(minLength: 0)
          LessonMoreMenu(row: row, actions: actions, onShowLessons: onShowLessons)
        }
        if let topic = row.info.topic ?? row.planHint?.plannedTopic {
          Text(verbatim: topic)
            .scaledFont(.action)
            .foregroundStyle(style.text)
            .fixedSize(horizontal: false, vertical: true)
        }
        HStack(alignment: .firstTextBaseline, spacing: 0) {
          periodTime
          if case .startsIn(let minutes) = moment {
            Text(verbatim: " · ")
            Text("dayView.startsIn \(minutes)")
          }
        }
        // Zeiten mittel mit Tabellenziffern (UI-28.2); die Zahl wechselt ohne Animation.
        .scaledFont(.action, weight: .medium, tabular: true)
        .foregroundStyle(style.text)
        .contentTransition(.identity)
        .accessibilityElement(children: .combine)
        if case .running(_, let progress) = moment {
          LessonProgressLine(progress: progress)
        }
      }
    }

    private var periodTime: Text {
      guard let time = row.lesson.time else { return Text("dayView.period \(row.lesson.period)") }
      return Text("dayView.row.periodTime \(row.lesson.period) \(LessonTimeFormat.range(time, on: day))")
    }

    // MARK: Sitzplan und Danach

    /// Sitzplan nur mit Klassenliste (FR-22.5); Zeigen am Smartboard fragt im Blatt nach (ADR-0024).
    @ViewBuilder private var seatingButton: some View {
      if SeatingPlanButton.isAvailable(store: store, schoolClass: row.lesson.key.schoolClass, day: day) {
        Button { showsSeatingPlan = true } label: {
          Label("seating.sheet.open", systemImage: "person.3.sequence")
        }
        .buttonStyle(PanelButtonStyle())
      }
    }

    /// „Danach“ wechselt zur nächsten Stunde, damit zum Stundenwechsel ein Tipp genügt.
    @ViewBuilder private var nextButton: some View {
      if let next {
        Button { onSelectLesson(next.lesson.key) } label: {
          HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
              Text("controlRoom.next").scaledFont(.detailMeta, weight: .semibold)
              Text(verbatim: next.nextLine).scaledFont(.action, weight: .medium)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").accessibilityHidden(true)
          }
          .foregroundStyle(style.text)
          .padding(DayViewLayout.tilePadding)
          .frame(maxWidth: .infinity, minHeight: 64)
          .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(style.selection))
          .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
      }
    }
  }
#endif
