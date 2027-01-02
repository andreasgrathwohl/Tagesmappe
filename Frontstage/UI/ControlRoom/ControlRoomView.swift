#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Regieansicht (`ControlRoom`, UI-52, FR-11.8): Am iPad bei verbundenem Zweitbildschirm mit eigenem Bild ersetzt sie
  /// Zeitstrahl, Stundenbühne, Bereichsleiste und Smartboard-Leiste. Das Bild der Klasse steht so groß wie möglich und
  /// immer an derselben Stelle; Tafel und Material öffnen genau dort, geschrieben wird also im Bild. Darüber steht klein
  /// die laufende Stunde, darunter vier Tasten zum Umschalten und eine Zeile, die beim Unterrichten Timer, Sitzplan und
  /// Arbeitsform trägt und beim Schreiben die Stifte.
  ///
  /// Swift-Hinweis: `SecondScreenState` ist `@Observable` und kommt über `@Environment` – liest der `body` `content`,
  /// zeichnet SwiftUI bei jeder Änderung neu, auch wenn sie aus der Szene des Zweitbildschirms kommt.
  struct ControlRoomView: View {
    let row: LessonRow
    let day: CalendarDay
    /// Jetzt-Moment dieser Stunde (UI-28.1); `nil`, wenn sie weder läuft noch als nächste beginnt.
    let moment: LessonMoment?
    let openingIDs: Set<UUID>
    let actions: DayRowActions
    let stage: ControlRoomStage

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(DataStore.self) private var store: DataStore?
    @Environment(LessonSessionState.self) private var session
    @Environment(Unlock.self) private var unlock
    @Environment(\.themeStyle) private var style
    /// Stifte der offenen Tafel oder Anzeige; Farbe und Werkzeug bleiben beim Wechsel zwischen beiden.
    @State private var pens = PenTools()
    /// Blatt „Sitzplan“ (FR-22.5).
    @State private var showsSeatingPlan = false
    @State private var showsOffer = false
    /// Vergrößerung der Systemschrift; die Bedienung wächst mit.
    @ScaledMetric(relativeTo: .title3) private var textScale: CGFloat = 1

    init(
      row: LessonRow, day: CalendarDay, moment: LessonMoment?, openingIDs: Set<UUID>, actions: DayRowActions,
      stage: ControlRoomStage
    ) {
      self.row = row
      self.day = day
      self.moment = moment
      self.openingIDs = openingIDs
      self.actions = actions
      self.stage = stage
    }

    /// Swift-Hinweis: `GeometryReader` meldet die Fläche ohne den unteren Randstreifen des iPads. Die Aufteilung rechnet
    /// mit der ganzen Höhe; der Inhalt darf unten über die gemeldete Fläche hinausragen.
    var body: some View {
      GeometryReader { proxy in
        let metrics = ControlRoomMetrics(
          width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.bottom, textScale: textScale)
        ZStack(alignment: .topLeading) {
          openContent(metrics)
            .environment(\.controlRoomMetrics, metrics)
            .environment(stage)
            .environment(pens)
          darkCover(metrics)
          ControlRoomHeader(row: row, day: day, moment: moment) { stage.leave { stage.isLeft = true } }
            .placed(in: metrics.header, alignment: .leading)
          modeKeys.placed(in: metrics.modes)
        }
        .frame(
          width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.bottom, alignment: .topLeading)
      }
      .ignoresSafeArea(.keyboard)
      .background { lessonClock }
      .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
      .background { Color.clear.sheet(isPresented: $showsOffer) { PurchaseOfferSheet() } }
    }

    /// Meldet jede Minute die laufende Stunde, weil der Klassenbildschirm das nur tut, solange er gezeigt wird: Arbeitsform
    /// und Sitzplan enden mit der Stunde (FR-11.3, FR-22.6).
    private var lessonClock: some View {
      TimelineView(.everyMinute) { context in
        let key = store.flatMap { RunningLesson.key(in: $0, at: context.date) }
        Color.clear.onChange(of: key, initial: true) { _, key in session.lessonDidChange(to: key) }
      }
      .accessibilityHidden(true)
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    // MARK: Bild und Werkzeuge

    /// Swift-Hinweis: `.id(…)` gibt jeder Tafel und jedem Material eine eigene Identität. So übernimmt eine neue Anzeige
    /// nie den Zustand der vorigen.
    @ViewBuilder private func openContent(_ metrics: ControlRoomMetrics) -> some View {
      switch stage.content {
      case .board(let key):
        BoardScreen(lessonKey: key).id(key.storageText)
      case .viewer(let linkID):
        ViewerView(linkID: linkID).id(linkID)
      case nil:
        ControlRoomSlots(metrics: metrics) {
          livePicture
        } tools: {
          TeachingTools(
            isLocked: !unlock.isUnlocked, isStacked: metrics.stacksTools,
            hasSeatingPlan: SeatingPlanButton.isAvailable(
              store: store, schoolClass: row.lesson.key.schoolClass, day: day),
            isSeatingPlanShown: secondScreen.content == .seatingPlan,
            onSeatingPlan: { showsSeatingPlan = true }, onOffer: { showsOffer = true })
        }
      }
    }

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto). Ohne Kauf ist die Fläche der Klasse leer; das
    /// Schloss sagt, warum.
    private var livePicture: some View {
      SecondScreenPreview(state: secondScreen, letterbox: .black)
        .overlay {
          if SecondScreenRendering.resolve(secondScreen.content, isUnlocked: unlock.isUnlocked) == .neutral {
            Label("controls.notUnlocked", systemImage: "lock.fill")
              .scaledFont(.materialName)
              .foregroundStyle(Color.primary)
          }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("controlRoom.classSees"))
        .accessibilityValue(Text(secondScreen.content.titleKey))
    }

    /// Bei „Dunkel“ ist auch hier das Bild schwarz. Die Fläche fängt Tippen und Stift ab: Niemand schreibt, was die
    /// Klasse gerade nicht sieht. Ein YouTube-Player ist dann schon weg (`VideoViewer`), sie liegt also nie über ihm.
    @ViewBuilder private func darkCover(_ metrics: ControlRoomMetrics) -> some View {
      if stage.content != nil, secondScreen.content == .dark, !stage.isExemptFromDark {
        Color.black
          .contentShape(Rectangle())
          .onTapGesture {}
          .accessibilityLabel(Text("controlRoom.classSees"))
          .accessibilityValue(Text(SecondScreenContent.dark.titleKey))
          .placed(in: metrics.picture)
      }
    }

    // MARK: Tasten zum Umschalten

    private var selectedMode: SecondScreenContent? {
      if secondScreen.content == .dark { return .dark }
      switch stage.content {
      case .board: return .board
      case .viewer: return .material
      case nil: return secondScreen.content == .classScreen && unlock.isUnlocked ? .classScreen : nil
      }
    }

    private var modeKeys: some View {
      HStack(spacing: 12) {
        ModeKey(.classScreen, isSelected: selectedMode == .classScreen, isLocked: !unlock.isUnlocked) { showClassScreen() }
        if !isCancelled {
          ModeKey(.board, isSelected: selectedMode == .board, isLocked: !unlock.isUnlocked) {
            if unlock.isUnlocked {
              actions.openBoard(row.lesson.key)
            } else {
              secondScreen.pauseCoveredPlayer()
              showsOffer = true
            }
          }
        }
        MaterialKey(row: row, openingIDs: openingIDs, isSelected: selectedMode == .material, actions: actions)
        ModeKey(.dark, isSelected: selectedMode == .dark, isLocked: false) { secondScreen.toggleDark() }
      }
    }

    /// Zurück zum Klassenbildschirm: schließt erst Tafel oder Material. Ohne Kauf gibt es ihn nicht; offenes Material
    /// lässt sich mit der Taste trotzdem schließen.
    private func showClassScreen() {
      guard unlock.isUnlocked || stage.content != nil else {
        showsOffer = true
        return
      }
      let secondScreen = secondScreen
      stage.leave {
        if secondScreen.state.isSeatingPlanShown { secondScreen.closeSeatingPlan() }
        secondScreen.select(.classScreen)
      }
    }
  }

  // MARK: Kopf

  /// Die laufende Stunde klein in einer Zeile: zurück zu „Heute“, Restzeit, Klasse · Fach, Thema und Uhrzeit. Reicht die
  /// Breite nicht, fallen zuerst Thema und Zeit weg.
  private struct ControlRoomHeader: View {
    let row: LessonRow
    let day: CalendarDay
    let moment: LessonMoment?
    let onBack: () -> Void

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(\.themeStyle) private var style

    init(row: LessonRow, day: CalendarDay, moment: LessonMoment?, onBack: @escaping () -> Void) {
      self.row = row
      self.day = day
      self.moment = moment
      self.onBack = onBack
    }

    var body: some View {
      HStack(spacing: 18) {
        Button(action: onBack) {
          HStack(spacing: 6) {
            Image(systemName: "chevron.backward").font(.body.weight(.semibold)).accessibilityHidden(true)
            Text("dayView.today")
          }
          .scaledFont(.materialName)
          .foregroundStyle(style.accent)
          .fixedSize()
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("controlRoom.back")
        // Swift-Hinweis: `ViewThatFits` zeigt die erste Form, die in ihrer natürlichen Breite passt.
        ViewThatFits(in: .horizontal) {
          details([topic, time])
          details([time])
          details([])
          name.lineLimit(1)
        }
        Spacer(minLength: 0)
        HelpButton(topic: .secondScreen).foregroundStyle(style.accent)
      }
      .foregroundStyle(style.text)
    }

    private func details(_ parts: [String?]) -> some View {
      HStack(spacing: 18) {
        momentView
        name.fixedSize()
        if !secondScreen.isConnected {
          // Das Kabel ist ab, die Tafel oder das Material bleibt offen.
          Label("secondScreen.disconnected", systemImage: "tv.slash").scaledFont(.materialName).fixedSize()
        } else {
          let text = parts.compactMap { $0 }.joined(separator: " · ")
          if !text.isEmpty {
            Text(verbatim: text).scaledFont(.materialName, tabular: true).lineLimit(1).fixedSize()
          }
        }
      }
    }

    @ViewBuilder private var momentView: some View {
      switch moment {
      case .running(let minutes, _): SignalCapsule(.now(remainingMinutes: minutes), size: .header).fixedSize()
      case .startsIn(let minutes):
        Text("dayView.startsIn \(minutes)")
          .scaledFont(.materialName, tabular: true)
          .contentTransition(.identity)
          .fixedSize()
      case nil: EmptyView()
      }
    }

    private var name: some View {
      Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
        .scaledFont(.materialName, weight: .semibold)
        .strikethrough(row.lesson.isCancelled)
        .accessibilityAddTraits(.isHeader)
    }

    private var topic: String? { row.info.topic ?? row.planHint?.plannedTopic }
    private var time: String? { row.lesson.time.map { LessonTimeFormat.range($0, on: day) } }
  }

  // MARK: Tasten

  /// Fläche einer Taste zum Umschalten: dunkel in beiden Erscheinungsbildern, gewählt in der Akzentfarbe mit hellem
  /// Innenrand. Nicht Freigeschaltetes trägt ein kleines Schloss in der Ecke.
  private struct ModeKeyLabel: View {
    let mode: SecondScreenContent
    let isSelected: Bool
    let isLocked: Bool
    var isLoading = false

    @Environment(\.themeStyle) private var style

    static let dark = Color(red: 0.08, green: 0.125, blue: 0.12)

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
      let content = isSelected ? style.background : Color.white
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          symbol
          Text(mode.shortTitleKey).lineLimit(1).fixedSize()
        }
        Text(mode.shortTitleKey).lineLimit(1).minimumScaleFactor(0.6)
      }
      .scaledFont(.materialName)
      .foregroundStyle(content)
      .padding(.horizontal, 10)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(shape.fill(isSelected ? style.accent : Self.dark))
      .overlay {
        if isSelected {
          shape.inset(by: 3).strokeBorder(content, lineWidth: 3)
        } else {
          // Auf dunklem Grund wäre die dunkle Fläche sonst nicht als Taste zu erkennen.
          shape.strokeBorder(.white.opacity(0.16))
        }
      }
      .overlay(alignment: .topTrailing) {
        if isLocked {
          Image(systemName: "lock.fill")
            .font(.footnote)
            .foregroundStyle(content)
            .padding(10)
            .accessibilityHidden(true)
        }
      }
      .contentShape(shape)
    }

    @ViewBuilder private var symbol: some View {
      if isLoading {
        ProgressView().tint(isSelected ? style.background : .white)
      } else {
        Image(systemName: mode == .material ? "folder" : mode.symbolName).accessibilityHidden(true)
      }
    }
  }

  private struct ModeKey: View {
    let mode: SecondScreenContent
    let isSelected: Bool
    let isLocked: Bool
    let action: () -> Void

    init(_ mode: SecondScreenContent, isSelected: Bool, isLocked: Bool, action: @escaping () -> Void) {
      self.mode = mode
      self.isSelected = isSelected
      self.isLocked = isLocked
      self.action = action
    }

    var body: some View {
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“.
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button(action: action) { ModeKeyLabel(mode: mode, isSelected: isSelected, isLocked: isLocked) }
        .buttonStyle(.plain)
        // VoiceOver liest den langen Titel („Klassenbildschirm“), nicht das kurze Wort.
        .accessibilityLabel(Text(mode.titleKey))
        .accessibilityValue(isLocked ? Text("controls.notUnlocked") : Text(verbatim: ""))
        .accessibilityAddTraits(traits)
    }
  }

  /// „Material“ klappt die Liste der Stunde über dem Bild auf; nach der Auswahl schließt sie sich.
  ///
  /// Swift-Hinweis: Solange ein Popover offen ist, nimmt iPadOS keine zweite Darstellung an. Jede Auswahl wird deshalb
  /// nur gemerkt und läuft in `onDisappear`, wenn das Popover wirklich weg ist.
  private struct MaterialKey: View {
    let row: LessonRow
    let openingIDs: Set<UUID>
    let isSelected: Bool
    let actions: DayRowActions

    @Environment(SecondScreenState.self) private var secondScreen
    @State private var showsList = Self.startsOpen
    @State private var chosen: (() -> Void)?
    /// Ort für „Öffnen in …“: die Taste, denn die Zeile der Liste ist dann schon weg.
    @State private var anchor = HandOffAnchor()

    init(row: LessonRow, openingIDs: Set<UUID>, isSelected: Bool, actions: DayRowActions) {
      self.row = row
      self.openingIDs = openingIDs
      self.isSelected = isSelected
      self.actions = actions
    }

    private static var startsOpen: Bool {
      #if DEBUG
        return DebugLaunch.showsMaterialList
      #else
        return false
      #endif
    }

    var body: some View {
      Button {
        secondScreen.pauseCoveredPlayer()
        showsList = true
      } label: {
        ModeKeyLabel(
          mode: .material, isSelected: isSelected || showsList, isLocked: false,
          isLoading: row.materials.contains { openingIDs.contains($0.id) })
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("controlRoom.material \(row.materials.count)"))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
      .popover(isPresented: $showsList) {
        list.onDisappear {
          let step = chosen
          chosen = nil
          step?()
        }
      }
    }

    private var list: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Text("secondScreen.short.material")
            .scaledFont(.materialName, weight: .semibold)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, DayViewLayout.tilePadding)
            .padding(.bottom, 8)
          ForEach(row.materials) { material in
            MaterialTile(
              row: material, isOpening: openingIDs.contains(material.id),
              isShown: secondScreen.shownMaterialLinkID == material.id, inLesson: true, actions: closingActions)
            Divider()
          }
          if !row.lesson.isCancelled {
            AddMaterialTile { source in choose { actions.addMaterial(row.lesson.key, source) } }
              .padding(.top, 12)
          }
        }
        .padding(18)
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(width: 420)
      .frame(maxHeight: 620)
      .environment(\.isMaterialListRow, true)
    }

    private func choose(_ step: @escaping () -> Void) {
      chosen = step
      showsList = false
    }

    /// Dieselben Aktionen, nur erst nach dem Schließen der Liste.
    private var closingActions: DayRowActions {
      let actions = actions
      let anchor = anchor
      var closing = actions
      closing.open = { row, _ in choose { actions.open(row, anchor) } }
      closing.relink = { row in choose { actions.relink(row) } }
      closing.moveToNext = { row in choose { actions.moveToNext(row) } }
      closing.assign = { item in choose { actions.assign(item) } }
      closing.editSolution = { row in choose { actions.editSolution(row) } }
      closing.removeSolution = { row in choose { actions.removeSolution(row) } }
      closing.openInPowerPoint = { row, _ in choose { actions.openInPowerPoint(row, anchor) } }
      closing.editClips = { row in choose { actions.editClips(row) } }
      return closing
    }
  }
#endif
