#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Was in der Regieansicht an der Stelle des Live-Bilds steht (Q-69): die Anzeige einer Zuordnung oder eine Tafel.
  enum ControlRoomEmbedded {
    case viewer(UUID)
    case board(BoardTarget)
  }

  /// Regieansicht (`ControlRoom`, UI-30.3, FR-11.8): Am iPad bei verbundenem Zweitbildschirm mit eigenem Bild ersetzt
  /// sie Zeitstrahl, Stundenbühne und Smartboard-Leiste. Links auf dunkler Fläche groß das Live-Bild dessen, was die
  /// Klasse sieht, darunter das Material der Stunde und die Knöpfe für den Zweitbildschirm; rechts eine Spalte ruhiger
  /// Kästen: Restzeit, Timer und Arbeitsform, Sitzplan, Danach. Welche Form gilt, entscheidet `LessonDetailMode`.
  ///
  /// Geschrieben wird an der Stelle des Live-Bilds (Q-69, Teilplan 27): Ein Tipp darauf öffnet die Anzeige (Material,
  /// mit Stift) bzw. die Tafel dort, eingebettet statt als Vollbild (`embedded`); beide schreiben live auf den
  /// Zweitbildschirm. „Fertig“ zeigt wieder das Live-Bild. Statt der Seiten- oder Folienleiste steht hier das Material
  /// der Stunde (Teilplan 25, delegiert).
  ///
  /// Swift-Hinweis: `SecondScreenState` ist `@Observable` und kommt über `@Environment` – liest der `body`
  /// `isConnected` oder `content`, zeichnet SwiftUI die Ansicht bei jeder Änderung neu, auch wenn die Änderung aus der
  /// Szene des Zweitbildschirms kommt.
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
    /// Anzeige oder Tafel an der Stelle des Live-Bilds; `nil` = das Live-Bild.
    let embedded: ControlRoomEmbedded?
    /// Öffnet die Anzeige des gerade gezeigten Materials (mit Stift).
    let onOpenShownMaterial: (UUID) -> Void
    /// „Fertig“ in der eingebetteten Anzeige oder Tafel.
    let onCloseEmbedded: () -> Void

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(\.themeStyle) private var style
    /// Erscheinungsbild außerhalb der dunklen Fläche: Das Live-Bild folgt ihm, weil auch der Beamer dem System folgt
    /// (FR-11.5); nur die übrigen Teile der Fläche sind fest dunkel.
    @Environment(\.colorScheme) private var outerScheme
    /// Blatt „Sitzplan“ (FR-22.5); der Aufrufer hält den Zustand, wie in `DayLessonDetail`.
    @State private var showsSeatingPlan = false
    /// Kennung für den Bestätigungsdialog des Sitzplans (`seatingPlanConfirmation`, ADR-0024).
    @State private var seatingConfirmationHost = UUID()

    /// Eckenradius der dunklen Fläche links (UI-30.3).
    private static let mirrorRadius: CGFloat = 28
    /// Eckenradius des Live-Bilds in der dunklen Fläche.
    private static let liveRadius: CGFloat = 14
    /// Breite der rechten Spalte (UI-30.3).
    private static let columnWidth: CGFloat = 360
    /// Eckenradius der ruhigen Kästen rechts (UI-30.3).
    private static let boxRadius: CGFloat = 24
    /// Breite einer Material-Kachel in der Leiste unter dem Live-Bild.
    private static let stripTileWidth: CGFloat = 220
    /// Kantenlänge eines Knopfs für den Zweitbildschirm (≥ 44 pt, HIG).
    private static let buttonSize: CGFloat = 58
    /// Dunkle Fläche hinter dem Live-Bild: gleich in hellem und dunklem Erscheinungsbild, damit das Bild der Klasse
    /// immer auf demselben Grund steht (Mockup C).
    private static let mirrorBackground = Color(red: 0.08, green: 0.125, blue: 0.12)

    init(
      row: LessonRow, day: CalendarDay, next: LessonRow?, moment: LessonMoment?, openingIDs: Set<UUID>,
      actions: DayRowActions, zoomNamespace: Namespace.ID, embedded: ControlRoomEmbedded?,
      onOpenShownMaterial: @escaping (UUID) -> Void, onCloseEmbedded: @escaping () -> Void
    ) {
      self.row = row
      self.day = day
      self.next = next
      self.moment = moment
      self.openingIDs = openingIDs
      self.actions = actions
      self.zoomNamespace = zoomNamespace
      self.embedded = embedded
      self.onOpenShownMaterial = onOpenShownMaterial
      self.onCloseEmbedded = onCloseEmbedded
    }

    var body: some View {
      HStack(alignment: .top, spacing: DayViewLayout.stageSpacing) {
        mirror
        column
          .frame(width: Self.columnWidth)
      }
      .padding(.horizontal, DayViewLayout.stageSpacing + 8)
      .padding(.vertical, DayViewLayout.stageSpacing)
      .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
      .seatingPlanConfirmation(host: seatingConfirmationHost)
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    // MARK: Links: Das sieht die Klasse

    /// Dunkle Fläche mit Live-Bild, Material der Stunde und Knöpfen für den Zweitbildschirm.
    private var mirror: some View {
      VStack(alignment: .leading, spacing: 16) {
        classSeesLabel
          .environment(\.colorScheme, .dark)
        liveArea
          // Das Live-Bild nimmt allen Platz, der nach Leiste und Knöpfen bleibt.
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .layoutPriority(1)
        materialStrip
          .environment(\.colorScheme, .dark)
        modeButtons
          .environment(\.colorScheme, .dark)
      }
      .padding(20)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(
        RoundedRectangle(cornerRadius: Self.mirrorRadius, style: .continuous).fill(Self.mirrorBackground))
      // Swift-Hinweis: `.environment(\.colorScheme, .dark)` (oben an Überschrift, Streifen und Knöpfen) lässt alles
      // darunter so zeichnen wie im dunklen Erscheinungsbild – `Color.primary`, Symbole und Kacheln werden hell auf
      // der dunklen Fläche, ohne dass jede Ansicht eigene Farben bekommt. Das Live-Bild setzt das äußere Schema
      // wieder ein, damit es wie der Beamer aussieht.
    }

    /// „Das sieht die Klasse“ mit grünem Punkt für die bestehende Verbindung (nicht allein über die Farbe: der Text
    /// steht nur in der Regieansicht, und die gibt es nur bei Verbindung).
    private var classSeesLabel: some View {
      HStack(spacing: 8) {
        Circle()
          .fill(Color.green)
          .frame(width: 8, height: 8)
          .accessibilityHidden(true)
        Text("controlRoom.classSees")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .fixedSize()
      }
      .accessibilityAddTraits(.isHeader)
    }

    /// Live-Bild oder, solange offen, Anzeige bzw. Tafel an seiner Stelle.
    @ViewBuilder private var liveArea: some View {
      if let embedded {
        embeddedView(embedded)
      } else {
        liveImage
      }
    }

    /// Anzeige bzw. Tafel im Rahmen des Live-Bilds: gleiches Bildformat, gleicher Radius, gleiche Linie. Sie behält das
    /// äußere Erscheinungsbild wie das Live-Bild; die dunkle Fläche gilt nur für Überschrift, Streifen und Knöpfe.
    ///
    /// Swift-Hinweis: `.environment(\.closePresentation, …)` gibt Anzeige und Tafel den Weg zum Schließen vor; ohne ihn
    /// riefen sie `dismiss()`, das eingebettet nichts schließt.
    private func embeddedView(_ embedded: ControlRoomEmbedded) -> some View {
      let ratio = CGFloat(secondScreen.screenAspectRatio)
      let shape = RoundedRectangle(cornerRadius: Self.liveRadius, style: .continuous)
      return Color.clear
        .aspectRatio(ratio, contentMode: .fit)
        .overlay {
          embeddedContent(embedded)
            .environment(\.closePresentation, closeEmbedded)
            .environment(\.colorScheme, outerScheme)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.12)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Swift-Hinweis: `.id(…)` baut die Ansicht neu, wenn ein anderes Material oder eine andere Tafel kommt – sonst
    /// behielte `ViewerView` das Modell des vorigen Materials, denn ihr `.task` läuft nur beim ersten Erscheinen.
    @ViewBuilder private func embeddedContent(_ embedded: ControlRoomEmbedded) -> some View {
      switch embedded {
      case .viewer(let linkID):
        ViewerView(linkID: linkID)
          .id(linkID)
      case .board(let target):
        PaidBoardCover(lessonKey: target.key, mirror: target.mirror)
          .id(target.id)
      }
    }

    /// Schließen über den Aufrufer, als Wert für `closePresentation`.
    private var closeEmbedded: @MainActor () -> Void {
      let close = onCloseEmbedded
      return { close() }
    }

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto), so groß wie möglich im Bildformat des
    /// Bildschirms.
    @ViewBuilder private var liveImage: some View {
      if let action = liveImageAction {
        Button(action: action) { liveImageContent }
          .buttonStyle(.plain)
          .accessibilityLabel(Text("controlRoom.classSees"))
          .accessibilityValue(Text(secondScreen.content.titleKey))
          .accessibilityHint(Text("controlRoom.tapToWrite"))
      } else {
        liveImageContent
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text("controlRoom.classSees"))
          .accessibilityValue(Text(secondScreen.content.titleKey))
      }
    }

    /// Swift-Hinweis: `aspectRatio(_:contentMode: .fit)` an einer leeren Fläche ergibt den größten Rahmen im Bildformat,
    /// der in den angebotenen Platz passt. Darin liegt die Vorschau (`SecondScreenPreview`); weil der Rahmen genau das
    /// Bildformat hat, füllt sie ihn ohne Rand.
    private var liveImageContent: some View {
      let ratio = CGFloat(secondScreen.screenAspectRatio)
      let shape = RoundedRectangle(cornerRadius: Self.liveRadius, style: .continuous)
      return Color.black
        .aspectRatio(ratio, contentMode: .fit)
        .overlay {
          SecondScreenPreview(state: secondScreen)
            .environment(\.colorScheme, outerScheme)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.12)))
        .contentShape(shape)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Ein Tipp auf das Live-Bild öffnet, was gerade gezeigt wird, zum Schreiben: das Material in der Anzeige, die
    /// Tafel der Stunde. Sonst (Klassenbildschirm, Sitzplan, Dunkel) gibt es nichts zu schreiben – kein Tipp. Ohne
    /// offenes Material (z. B. kurz nach dem Schließen) ebenfalls keiner.
    private var liveImageAction: (() -> Void)? {
      // Eingebettet wird nie ausgetauscht (erst „Fertig“); das Live-Bild steht dann ohnehin nicht da.
      guard embedded == nil else { return nil }
      switch secondScreen.content {
      case .material:
        guard let linkID = secondScreen.openMaterialLinkID else { return nil }
        return { onOpenShownMaterial(linkID) }
      case .board:
        guard let key = secondScreen.boardLessonKey else { return nil }
        return { actions.openBoard(key) }
      case .classScreen, .seatingPlan, .dark:
        return nil
      }
    }

    /// Das Material der Stunde als kleine Kacheln; ein Tipp öffnet es wie bisher und zeigt es damit an.
    @ViewBuilder private var materialStrip: some View {
      if !row.materials.isEmpty {
        ScrollView(.horizontal) {
          HStack(alignment: .top, spacing: DayViewLayout.tileSpacing) {
            ForEach(row.materials) { material in
              MaterialTile(
                row: material, isOpening: openingIDs.contains(material.id),
                isShown: secondScreen.shownMaterialLinkID == material.id, inLesson: true, actions: actions,
                zoomNamespace: zoomNamespace
              )
              .frame(width: Self.stripTileWidth)
            }
          }
        }
        .scrollIndicators(.hidden)
        // Solange Anzeige oder Tafel eingebettet offen sind, öffnet eine Kachel nichts (erst „Fertig“).
        .disabled(embedded != nil)
        // Swift-Hinweis: Eine waagerechte `ScrollView` würde sonst in der Höhe so viel Platz nehmen, wie der
        // `VStack` anbietet; `fixedSize(vertical:)` hält sie auf der Höhe der Kacheln.
        .fixedSize(horizontal: false, vertical: true)
      }
    }

    /// Klasse, Tafel, Sitzplan (nur solange er gezeigt ist, FR-22.6) und Dunkel. „Tafel“ öffnet die Tafel der Stunde;
    /// die zeigt sich dabei selbst am Bildschirm (Teilplan 07). Material erscheint über die Kacheln darüber.
    /// Solange Anzeige oder Tafel eingebettet offen sind, sind alle Knöpfe gesperrt (Q-70): Sonst zeigte der
    /// Bildschirm etwas anderes als das, worauf die Lehrkraft gerade schreibt.
    private var modeButtons: some View {
      let isFree = embedded == nil
      return HStack(spacing: 6) {
        modeButton(.classScreen, isEnabled: isFree) { secondScreen.select(.classScreen) }
        modeButton(
          .board, isEnabled: !isCancelled && isFree,
          isSelected: secondScreen.content == .board && secondScreen.boardLessonKey == row.lesson.key
        ) { actions.openBoard(row.lesson.key) }
        if secondScreen.state.availableModes.contains(.seatingPlan) {
          modeButton(.seatingPlan, isEnabled: isFree) {
            secondScreen.select(.seatingPlan, confirmationHost: seatingConfirmationHost)
          }
        }
        modeButton(.dark, isEnabled: isFree) { secondScreen.toggleDark() }
      }
    }

    /// Knopf aus Symbol und kurzem Wort wie in der runden Leiste (UI-30.2); gewählt deckend mit dunklem Inhalt.
    private func modeButton(
      _ mode: SecondScreenContent, isEnabled: Bool, isSelected: Bool? = nil, action: @escaping () -> Void
    ) -> some View {
      let isSelected = isSelected ?? (secondScreen.content == mode)
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“.
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button(action: action) {
        VStack(spacing: 2) {
          Image(systemName: mode.symbolName)
            .font(.body.weight(.semibold))
          Text(mode.shortTitleKey)
            .font(.caption2.weight(.semibold))
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(minWidth: Self.buttonSize, minHeight: Self.buttonSize)
        .foregroundStyle(isSelected ? Self.mirrorBackground : isEnabled ? Color.primary : Color.secondary)
        .background {
          if isSelected { Capsule().fill(Color.primary) }
        }
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .disabled(!isEnabled)
      .accessibilityLabel(Text(mode.titleKey))
      .accessibilityAddTraits(traits)
    }

    // MARK: Rechts: ruhige Kästen

    private var column: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
          // Quellfehler und Abgleichstand bleiben sichtbar (UI-13, AK-21).
          SourceStatusBar()
          lessonBox
          box {
            ClassroomControls(compact: false, axis: .vertical)
          }
          seatingBox
          nextBox
        }
      }
      .scrollIndicators(.hidden)
    }

    /// Restzeit (Kapsel und Fortschritt, nur bei laufender Stunde), Klasse · Fach groß, darunter Thema und Zeit.
    private var lessonBox: some View {
      box {
        VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
          if case .running(let minutes, _) = moment {
            boxHeading("controlRoom.remaining")
            SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
          }
          Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
            .scaledFont(.detailTitle)
            .foregroundStyle(style.text)
            .strikethrough(isCancelled)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          if let topic = row.info.topic ?? row.planHint?.plannedTopic {
            Text(verbatim: topic)
              .scaledFont(.detailMeta)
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
          .scaledFont(.detailMeta, weight: .medium, tabular: true)
          .foregroundStyle(style.text)
          .contentTransition(.identity)
          .accessibilityElement(children: .combine)
          if case .running(_, let progress) = moment {
            LessonProgressLine(progress: progress)
              .padding(.top, 4)
          }
        }
      }
    }

    private var periodTime: Text {
      guard let time = row.lesson.time else { return Text("dayView.period \(row.lesson.period)") }
      return Text("dayView.row.periodTime \(row.lesson.period) \(LessonTimeFormat.range(time, on: day))")
    }

    /// Sitzplan nur mit Klassenliste (FR-22.5). Swift-Hinweis: Zeigt `SeatingPlanButton` nichts (keine Klassenliste),
    /// ist sein `body` leer; die Modifier daran zeichnen dann ebenfalls nichts – der Kasten entfällt, statt leer zu
    /// stehen.
    private var seatingBox: some View {
      SeatingPlanButton(schoolClass: row.lesson.key.schoolClass, day: day, isPresented: $showsSeatingPlan)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DayViewLayout.tilePadding)
        .background(boxBackground)
    }

    /// „Danach“ als ruhige Fläche in der Auswahlfarbe (UI-5), wie auf der Bühne.
    @ViewBuilder private var nextBox: some View {
      if let next {
        VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
          boxHeading("controlRoom.next")
          Text(verbatim: next.nextLine)
            .scaledFont(.detailMeta, weight: .medium)
            .foregroundStyle(style.text)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DayViewLayout.tilePadding)
        .background(
          RoundedRectangle(cornerRadius: Self.boxRadius, style: .continuous).fill(style.selection))
        .accessibilityElement(children: .combine)
      }
    }

    /// Ruhiger Kasten: deckend wie die Bühne, Radius 24, feine Linie, ohne Schatten.
    private func box<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
      content()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DayViewLayout.tilePadding)
        .background(boxBackground)
    }

    private var boxBackground: some View {
      let shape = RoundedRectangle(cornerRadius: Self.boxRadius, style: .continuous)
      return shape.fill(style.background).overlay(shape.strokeBorder(style.hairline))
    }

    private func boxHeading(_ key: LocalizedStringKey) -> some View {
      // Kein Grau als Rangmittel (UI-6, UI-28.2): Textfarbe des Kastens, Rang über Gewicht und Skala.
      Text(key)
        .scaledFont(.detailMeta, weight: .semibold)
        .foregroundStyle(style.text)
        .accessibilityAddTraits(.isHeader)
    }
  }
#endif
