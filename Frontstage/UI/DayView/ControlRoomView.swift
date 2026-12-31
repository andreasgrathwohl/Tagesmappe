#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Regieansicht (`ControlRoom`, UI-51, FR-11.8): Am iPad bei verbundenem Zweitbildschirm mit eigenem Bild ersetzt sie
  /// Zeitstrahl, Stundenbühne und Smartboard-Leiste. Groß ist, was die Klasse sieht, samt Tafel, Klassenbildschirm und
  /// „Dunkel“; dazu Timer und Arbeitsform. Klein bleibt, was nur informiert: die laufende Stunde als eine Zeile oben,
  /// das Material als aufklappbare Liste, nicht Freigeschaltetes als Zeile mit Schloss.
  ///
  /// Im Querformat ab 900 pt Breite zwei Spalten, sonst und bei sehr großer Schrift eine; beides scrollt. Tafel und
  /// Material öffnen als Vollbild (`DayView`), weil sich auf der Fläche des Live-Bilds nicht schreiben ließ.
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
    let zoomNamespace: Namespace.ID
    /// „Stunden anzeigen“ öffnet die Liste des Tages.
    let onShowLessons: () -> Void

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(DataStore.self) private var store: DataStore?
    @Environment(Unlock.self) private var unlock
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Blatt „Sitzplan“ (FR-22.5); der Aufrufer hält den Zustand, wie in `DayLessonDetail`.
    @State private var showsSeatingPlan = false
    /// Kaufangebot, geöffnet von „Klassenbildschirm“ ohne Freischaltung.
    @State private var showOffer = false
    /// Materialliste aufgeklappt; je Gerät gemerkt, damit sie bleibt, wie die Lehrkraft sie braucht.
    @AppStorage("controlRoom.showsMaterial") private var showsMaterial = false
    /// Kennung für den Bestätigungsdialog des Sitzplans (`seatingPlanConfirmation`, ADR-0024).
    @State private var seatingConfirmationHost = UUID()

    /// Ab dieser Breite stehen im Querformat zwei Spalten nebeneinander.
    private static let twoColumnWidth: CGFloat = 900
    /// Ab dieser Breite stehen Timer und Arbeitsform in der einspaltigen Form nebeneinander.
    private static let sideBySideWidth: CGFloat = 720
    /// Breite der rechten Spalte.
    private static let columnWidth: CGFloat = 360
    private static let outerPadding: CGFloat = 20
    /// Höhe, die neben dem Live-Bild für Stundenzeile, Tasten und die zugeklappte Materialliste bleibt: So steht im
    /// Querformat alles ohne Scrollen da.
    private static let reservedHeight: CGFloat = 345
    private static let minLiveHeight: CGFloat = 200
    private static let liveRadius: CGFloat = 12
    private static let mirrorPadding: CGFloat = 16
    private static let mirrorRadius: CGFloat = 28
    /// Dunkle Fläche hinter dem Live-Bild: gleich in hellem und dunklem Erscheinungsbild, damit das Bild der Klasse
    /// immer auf demselben Grund steht.
    private static let mirrorBackground = Color(red: 0.08, green: 0.125, blue: 0.12)

    init(
      row: LessonRow, day: CalendarDay, moment: LessonMoment?, openingIDs: Set<UUID>, actions: DayRowActions,
      zoomNamespace: Namespace.ID, onShowLessons: @escaping () -> Void
    ) {
      self.row = row
      self.day = day
      self.moment = moment
      self.openingIDs = openingIDs
      self.actions = actions
      self.zoomNamespace = zoomNamespace
      self.onShowLessons = onShowLessons
    }

    /// Swift-Hinweis: Der `GeometryReader` meldet die Größe der Detailspalte; sie ändert sich mit Drehung, geteilter
    /// Ansicht und eingeblendeter Liste. Blatt und Dialog hängen außen, damit ein Umbruch sie nicht schließt.
    var body: some View {
      GeometryReader { proxy in
        let width = proxy.size.width - 2 * Self.outerPadding
        let isLandscape = proxy.size.width > proxy.size.height
        ScrollView {
          VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
            // Quellfehler und Abgleichstand bleiben sichtbar (UI-13, AK-21).
            SourceStatusBar()
            lessonStrip
            if proxy.size.width >= Self.twoColumnWidth, isLandscape, !typeSize.isAccessibilitySize {
              twoColumns(size: CGSize(width: width, height: proxy.size.height))
            } else {
              oneColumn(width: width)
            }
          }
          .padding(.vertical, DayViewLayout.stageSpacing)
        }
        .padding(.horizontal, Self.outerPadding)
      }
      .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
      .seatingPlanConfirmation(host: seatingConfirmationHost)
    }

    private func twoColumns(size: CGSize) -> some View {
      HStack(alignment: .top, spacing: DayViewLayout.stageSpacing) {
        VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
          mirror(
            width: size.width - Self.columnWidth - DayViewLayout.stageSpacing,
            maxLiveHeight: max(Self.minLiveHeight, size.height - Self.reservedHeight))
          materialList
        }
        VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
          ClassroomPanels(axis: .vertical)
          seatingButton
        }
        .frame(width: Self.columnWidth)
      }
    }

    private func oneColumn(width: CGFloat) -> some View {
      VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
        mirror(width: width, maxLiveHeight: .infinity)
        ClassroomPanels(axis: width >= Self.sideBySideWidth && !typeSize.isAccessibilitySize ? .horizontal : .vertical)
        seatingButton
        materialList
      }
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    // MARK: Das sieht die Klasse

    /// Dunkle Fläche mit dem Live-Bild so groß wie möglich und darunter den Tasten für den Bildschirm.
    private func mirror(width: CGFloat, maxLiveHeight: CGFloat) -> some View {
      let inner = max(0, width - 2 * Self.mirrorPadding)
      let ratio = CGFloat(secondScreen.screenAspectRatio)
      return VStack(alignment: .leading, spacing: 12) {
        classSeesLabel
        liveImage
          .frame(width: min(inner, maxLiveHeight * ratio))
          .frame(maxWidth: .infinity)
        screenButtons
      }
      .padding(Self.mirrorPadding)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .background(RoundedRectangle(cornerRadius: Self.mirrorRadius, style: .continuous).fill(Self.mirrorBackground))
      .sheet(isPresented: $showOffer) { PurchaseOfferView() }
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
        // Ohne Kauf ist die Fläche der Klasse leer; das Schloss sagt, warum.
        .overlay {
          if SecondScreenRendering.resolve(secondScreen.content, isUnlocked: unlock.isUnlocked) == .neutral {
            Label("controls.notUnlocked", systemImage: "lock.fill")
              .scaledFont(.detailMeta)
              .foregroundStyle(Color.primary)
          }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.16)))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("controlRoom.classSees"))
        .accessibilityValue(Text(secondScreen.content.titleKey))
    }

    /// Tafel, Klassenbildschirm und „Dunkel“ nebeneinander, dazu Sitzplan und Schließen, solange ein Sitzplan gezeigt ist
    /// (FR-22.6). „Tafel“ öffnet die Schreibfläche als Vollbild und zeigt sich dabei selbst am Bildschirm.
    private var screenButtons: some View {
      let layout =
        typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(spacing: DayViewLayout.tileSpacing))
        : AnyLayout(HStackLayout(spacing: DayViewLayout.tileSpacing))
      return layout {
        if !isCancelled {
          screenButton(.board) { actions.openBoard(row.lesson.key) }
        }
        screenButton(.classScreen) {
          if unlock.isUnlocked { secondScreen.select(.classScreen) } else { showOffer = true }
        }
        if secondScreen.state.availableModes.contains(.seatingPlan) {
          screenButton(.seatingPlan) {
            secondScreen.select(.seatingPlan, confirmationHost: seatingConfirmationHost)
          }
          Button { secondScreen.closeSeatingPlan() } label: {
            screenLabel("secondScreen.short.close", systemImage: "xmark", isSelected: false, isLocked: false)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text("secondScreen.closeSeatingPlan"))
        }
        screenButton(.dark) { secondScreen.toggleDark() }
      }
    }

    private func screenButton(_ mode: SecondScreenContent, action: @escaping () -> Void) -> some View {
      let isLocked = mode.needsUnlock && !unlock.isUnlocked
      let isSelected = secondScreen.content == mode && !isLocked
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“.
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button(action: action) {
        screenLabel(mode.shortTitleKey, systemImage: mode.symbolName, isSelected: isSelected, isLocked: isLocked)
      }
      .buttonStyle(.plain)
      // VoiceOver liest den langen Titel („Klassenbildschirm“), nicht das kurze Wort.
      .accessibilityLabel(Text(mode.titleKey))
      .accessibilityValue(isLocked ? Text("controls.notUnlocked") : Text(verbatim: ""))
      .accessibilityAddTraits(traits)
    }

    /// Feste Farben auf der festen dunklen Fläche: gewählt weiß mit dunklem Inhalt, sonst umgekehrt. Nicht
    /// Freigeschaltetes trägt ein kleines Schloss in der Ecke.
    private func screenLabel(
      _ title: LocalizedStringKey, systemImage: String, isSelected: Bool, isLocked: Bool
    ) -> some View {
      let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
      return StackedLabel(title, systemImage: systemImage)
        .scaledFont(.action, weight: .semibold)
        .foregroundStyle(isSelected ? Self.mirrorBackground : Color.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(shape.fill(isSelected ? Color.white : Color.white.opacity(0.14)))
        .overlay(alignment: .topTrailing) {
          if isLocked {
            Image(systemName: "lock.fill")
              .font(.footnote)
              .foregroundStyle(.white)
              .padding(10)
              .accessibilityHidden(true)
          }
        }
        .contentShape(shape)
    }

    // MARK: Material

    /// Material als Liste zum Aufklappen (UI-51.4): zugeklappt eine Zeile mit der Anzahl.
    private var materialList: some View {
      ControlPanel {
        Button {
          withAnimation(.smooth(duration: 0.2)) { showsMaterial.toggle() }
        } label: {
          HStack(spacing: 12) {
            Image(systemName: "folder").accessibilityHidden(true)
            Text("controlRoom.material \(row.materials.count)")
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
              .rotationEffect(.degrees(showsMaterial ? 180 : 0))
              .accessibilityHidden(true)
          }
          .scaledFont(.materialName)
          .foregroundStyle(style.text)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsMaterial ? Text("controlRoom.material.shown") : Text("controlRoom.material.hidden"))
        if showsMaterial {
          VStack(spacing: 8) {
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
          .environment(\.isMaterialListRow, true)
          .transition(.opacity)
        }
      }
    }

    // MARK: Stunde

    /// Die laufende Stunde klein in einer Zeile: Restzeit, Klasse · Fach, Thema, Zeit und „…“; darunter die
    /// Fortschrittslinie. Reicht die Breite nicht, fällt erst das Thema weg, dann bricht die Zeile um.
    ///
    /// Swift-Hinweis: `ViewThatFits` zeigt die erste Form, die in ihrer natürlichen Breite passt.
    private var lessonStrip: some View {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 12) {
          ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
              remainingCapsule
              lessonName.fixedSize()
              if let topic { Text(verbatim: topic).lineLimit(1).fixedSize() }
              lessonTime.fixedSize()
            }
            HStack(spacing: 12) {
              remainingCapsule
              lessonName.fixedSize()
              lessonTime.fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
              remainingCapsule
              lessonName
              lessonTime
            }
          }
          .scaledFont(.action)
          .foregroundStyle(style.text)
          Spacer(minLength: 0)
          LessonMoreMenu(row: row, actions: actions, onShowLessons: onShowLessons)
        }
        if case .running(_, let progress) = moment {
          LessonProgressLine(progress: progress)
        }
      }
    }

    private var topic: String? { row.info.topic ?? row.planHint?.plannedTopic }

    @ViewBuilder private var remainingCapsule: some View {
      if case .running(let minutes, _) = moment {
        SignalCapsule(.now(remainingMinutes: minutes))
      }
    }

    private var lessonName: some View {
      Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
        .scaledFont(.action, weight: .semibold)
        .strikethrough(isCancelled)
        .accessibilityAddTraits(.isHeader)
    }

    private var lessonTime: some View {
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        periodTime
        if case .startsIn(let minutes) = moment {
          Text(verbatim: " · ")
          Text("dayView.startsIn \(minutes)")
        }
      }
      // Zeiten mittel mit Tabellenziffern (UI-28.2); die Zahl wechselt ohne Animation.
      .scaledFont(.action, weight: .medium, tabular: true)
      .contentTransition(.identity)
      .accessibilityElement(children: .combine)
    }

    private var periodTime: Text {
      guard let time = row.lesson.time else { return Text("dayView.period \(row.lesson.period)") }
      return Text("dayView.row.periodTime \(row.lesson.period) \(LessonTimeFormat.range(time, on: day))")
    }

    // MARK: Sitzplan

    /// Sitzplan nur mit Klassenliste (FR-22.5); Zeigen am Smartboard fragt im Blatt nach (ADR-0024).
    @ViewBuilder private var seatingButton: some View {
      if SeatingPlanButton.isAvailable(store: store, schoolClass: row.lesson.key.schoolClass, day: day) {
        Button { showsSeatingPlan = true } label: {
          Label("seating.sheet.open", systemImage: "person.3.sequence")
        }
        .buttonStyle(PanelButtonStyle())
      }
    }
  }
#endif
