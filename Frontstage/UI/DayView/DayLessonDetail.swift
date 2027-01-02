import FrontstageCore
import SwiftUI
import TipKit

/// Was die Ansichten der Tagesansicht auslösen können. Die Ansicht `DayView` besitzt den Zustand
/// (Dialoge, Dateiauswahl) und reicht diese Closures nach unten – Liste und Detail selbst halten keinen.
struct DayRowActions {
  var open: (MaterialRow, HandOffAnchor) -> Void
  var relink: (MaterialRow) -> Void
  var moveToNext: (MaterialRow) -> Void
  var assign: (MaterialLinkItem) -> Void
  var setCancelled: (LessonKey, Bool) -> Void
  var passOn: (LessonKey) -> Void
  /// Öffnet die Tafel der Stunde (Teilplan 07, FR-12).
  var openBoard: (LessonKey) -> Void
  /// Lösung hinzufügen oder ersetzen (FR-6.3).
  var editSolution: (MaterialRow) -> Void
  /// Lösung entfernen (FR-6.3).
  var removeSolution: (MaterialRow) -> Void
  /// Präsentation wie bisher in PowerPoint öffnen statt in der Anzeige (FR-6.4, Kontextmenü).
  var openInPowerPoint: (MaterialRow, HandOffAnchor) -> Void
  /// Ausschnitte eines Videos bearbeiten (FR-25.1).
  var editClips: (MaterialRow) -> Void
  /// Material zur Stunde hinzufügen (UI-49), aus OneDrive oder aus Dateien.
  var addMaterial: (LessonKey, MaterialAddingSource) -> Void = { _, _ in }
  /// Adresse und Name eines Links ändern (FR-26).
  var editLink: (MaterialRow) -> Void = { _ in }
}

extension EnvironmentValues {
  /// Kachel steht auf der Stundenbühne (UI-30.1): `MaterialTile` zeigt dann das größere Vorschaubild.
  @Entry var isStageTile: Bool = false
  /// Material als Zeile einer Liste statt als Kachel (Regieansicht, UI-52).
  @Entry var isMaterialListRow: Bool = false
  /// Über dieser Ansicht ist eine Tafel offen (`boardPresentation`): `BoardTile` lädt ihr Vorschaubild erst danach neu.
  @Entry var isBoardOpen: Bool = false
}

/// Detail der gewählten Unterrichtsstunde (UI-3, UI-4, UI-5): Titel, Stunde und Uhrzeit, alle Aussagen,
/// Thema, Hinweise, das Material in Reihenfolge als Kacheln, die Tafel und die Aktionen der Stunde als Kapseln.
///
/// Swift-Hinweis: `Namespace.ID` verbindet die Kachel (Quelle) mit dem Betrachter (Ziel) für den Zoom-Übergang
/// (UI-14); den Namespace besitzt `DayView`, weil dort auch der Betrachter erscheint.
struct DayLessonDetail: View {
  let row: LessonRow
  let day: CalendarDay
  let openingIDs: Set<UUID>
  let shownLinkID: UUID?
  let isBoardShown: Bool
  let actions: DayRowActions
  let zoomNamespace: Namespace.ID
  /// Jetzt-Moment dieser Stunde (UI-28.1): läuft sie, Kapsel mit Restzeit und Fortschrittslinie; ist sie die
  /// nächste, „beginnt in“. Sonst `nil`.
  let moment: LessonMoment?
  /// Darstellung: `.standard` wie bisher (Mac, schmale Breite am iPad), `.stage` als Stundenbühne am iPad.
  let layout: Layout
  /// Die nächste Stunde des Tages für „Danach“ (nur auf der Bühne); `nil`, wenn keine mehr folgt.
  let next: LessonRow?

  /// Form der Detailansicht. Die Bühne ist eine zweite Darstellung derselben Ansicht, damit alle Aktionen der
  /// Stunde (Ausfall, Weitergeben, Sitzplan, Tafel, Zoom-Übergang, Tipps) erhalten bleiben (Teilplan 25).
  enum Layout {
    case standard
    /// Stundenbühne am iPad bei regulärer Breite (UI-30.1, FR-4.4).
    case stage
  }

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.themeStyle) private var style
  /// Blatt „Sitzplan“ (FR-22.5); hier statt im Knopf, weil `capsules` den Knopf zweimal anlegt.
  @State private var showsSeatingPlan = false
  /// Vorige Stunde mit Material für „Letzte Stunde“ (UI-35), nur auf der Bühne geladen.
  @State private var lastLesson: LastLesson?
  /// Thema auf der Bühne, 40 pt halbfett (UI-30.1), skaliert mit der Schriftgröße des Systems.
  @ScaledMetric(relativeTo: .largeTitle) private var stageTopicSize = DayViewLayout.stageTopicSize

  init(
    row: LessonRow, day: CalendarDay, openingIDs: Set<UUID>, shownLinkID: UUID?, isBoardShown: Bool,
    actions: DayRowActions, zoomNamespace: Namespace.ID, moment: LessonMoment? = nil, layout: Layout = .standard,
    next: LessonRow? = nil
  ) {
    self.row = row
    self.day = day
    self.openingIDs = openingIDs
    self.shownLinkID = shownLinkID
    self.isBoardShown = isBoardShown
    self.actions = actions
    self.zoomNamespace = zoomNamespace
    self.moment = moment
    self.layout = layout
    self.next = next
  }

  var body: some View {
    switch layout {
    case .standard: standardBody
    case .stage: stageBody
    }
  }

  private var standardBody: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        header
        notes
        tiles
        capsules
      }
      .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
      .padding(.vertical, DayViewLayout.detailVerticalPadding)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  // MARK: Kopf

  private var isCancelled: Bool {
    if case .cancelled = row.status { return true }
    return false
  }

  /// Titel; bei der laufenden Stunde darunter die große Kapsel „Jetzt · noch 23 Min.“ und die Fortschrittslinie
  /// (UI-28.1); dann Stunde und Uhrzeit, in der Pause mit „beginnt in 8 Min.“; dann die Aussagen.
  private var header: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
      Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
        .scaledFont(.detailTitle)
        .foregroundStyle(style.text)
        .strikethrough(isCancelled)
        .accessibilityAddTraits(.isHeader)
      if case .running(let minutes, let progress) = moment {
        SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
        LessonProgressLine(progress: progress)
      }
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        periodTime
        if case .startsIn(let minutes) = moment {
          Text(verbatim: " · ")
          Text("dayView.startsIn \(minutes)")
        }
      }
      // Zeiten und Restzeit mittel mit Tabellenziffern (UI-28.2); die Zahl wechselt ohne Animation.
      .scaledFont(.detailMeta, weight: .medium, tabular: true)
      .foregroundStyle(style.text)
      .contentTransition(.identity)
      .accessibilityElement(children: .combine)
      ForEach(statements, id: \.self) { statement in
        StatementView(statement, scale: .detailMeta)
      }
    }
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

  // MARK: Angaben

  @ViewBuilder private var notes: some View {
    if let topic = row.info.topic {
      Text(verbatim: topic)
        .scaledFont(.topic)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(style.text)
        .accessibilityLabel(Text("dayView.info.topic \(topic)"))
    }
    VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
      if let toPrepare = row.info.toPrepare {
        Text("dayView.info.toPrepare \(toPrepare)")
      }
      if let homework = row.info.homework {
        Text("dayView.info.homework \(homework)")
      }
      if let hint = row.planHint {
        PlanHintLabel(markers: hint.markers)
      }
    }
    .scaledFont(.detailMeta)
    .foregroundStyle(style.text)
  }

  // MARK: Kacheln

  /// Material in Reihenfolge, danach die Tafel (nicht bei Ausfall).
  @ViewBuilder private var tiles: some View {
    if !row.materials.isEmpty || !isCancelled {
      LazyVGrid(
        columns: [
          // Oben bündig: Kacheln mit Vorschaubild sind höher als solche ohne (UI-28.6).
          GridItem(
            .adaptive(minimum: layout == .stage ? DayViewLayout.stageTileMinWidth : DayViewLayout.tileMinWidth),
            spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        ForEach(row.materials) { material in
          tile(for: material)
        }
        if !isCancelled {
          BoardTile(key: row.lesson.key, isShown: isBoardShown, actions: actions)
          if layout == .stage {
            AddMaterialTile { source in actions.addMaterial(row.lesson.key, source) }
          }
        }
      }
    }
  }

  /// Den Zoom in die Anzeige setzt die Kachel selbst – am Vorschaubild, sonst an der ganzen Kachel (UI-28.6).
  private func tile(for material: MaterialRow) -> some View {
    MaterialTile(
      row: material, isOpening: openingIDs.contains(material.id), isShown: shownLinkID == material.id,
      inLesson: true, actions: actions, zoomNamespace: zoomNamespace
    )
    // Das erste Material ist das, mit dem die Stunde beginnt: auf der Bühne mit Rahmen im Akzent (UI-30.1).
    .overlay {
      if layout == .stage, material.id == row.materials.first?.id {
        RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
          .strokeBorder(style.accent, lineWidth: DayViewLayout.stageFirstTileBorder)
          .allowsHitTesting(false)
      }
    }
    // Nur an der ersten Kachel, sonst stünden mehrere Hinweise übereinander.
    .popoverTip(material.id == row.materials.first?.id ? MaterialTileTip() : nil)
  }

  // MARK: Stundenbühne (UI-30.1)

  /// Deckende Fläche (Radius 30) um Kopf, Angaben und Kacheln; Sitzplan und Aktionen oben rechts in der Fläche,
  /// darunter die großen Kacheln, „Letzte Stunde“ und „Bereitlegen“ und „Danach“ als ruhige Flächen. Sie füllt die
  /// Höhe auch bei wenig Inhalt (UI-35). Der Inhalt scrollt; Zeitstrahl und Smartboard-Leiste legt `DayView` darum.
  ///
  /// Swift-Hinweis: Der `GeometryReader` nimmt den ganzen angebotenen Platz und meldet dessen Höhe ohne die sicheren
  /// Ränder (Leiste unten); als `minHeight` dehnt sie die Fläche, ohne längeren Inhalt zu beschneiden.
  private var stageBody: some View {
    GeometryReader { proxy in
      stageScroll(minHeight: max(0, proxy.size.height - DayViewLayout.stageSpacing))
    }
    // `initial: true` lädt vor dem ersten Bild; die Ansicht entsteht je Stunde neu (`.id(row.id)` am Aufrufer).
    .onChange(of: environment.store.revision, initial: true) {
      lastLesson = LastLesson.load(before: row.lesson.key, store: environment.store, storage: environment.storage)
    }
    // Außerhalb von `ViewThatFits` (in `stageTopRow`), damit ein Umbruch das offene Blatt nicht schließt.
    .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
  }

  private func stageScroll(minHeight: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: DayViewLayout.stageRadius, style: .continuous)
    return ScrollView {
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        stageTopRow
        tiles
          // Swift-Hinweis: `.environment(_:_:)` reicht den Wert an alle Ansichten darunter weiter; so liest
          // `MaterialTile` die größere Vorschau, ohne einen weiteren Parameter durch die Kacheln zu fädeln.
          .environment(\.isStageTile, true)
        if let lastLesson {
          LastLessonSection(last: lastLesson, openingIDs: openingIDs, onOpen: actions.open)
        }
        stageSurfaces
      }
      .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
      .padding(.vertical, DayViewLayout.detailVerticalPadding)
      .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
      .background(shape.fill(style.background))
      .overlay(shape.strokeBorder(style.hairline))
    }
  }

  /// Kapsel „Jetzt · noch 23 Min.“ (laufend), das Thema groß, darunter Klasse · Fach · Stunde und Uhrzeit, die
  /// Aussagen, die Fortschrittslinie und die Leistungsnachweise aus dem Jahresplan. Ohne Thema steht Klasse · Fach
  /// groß (wie die Mac-Bühne, UI-29.2).
  private var stageHeader: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
      if case .running(let minutes, _) = moment {
        SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
      }
      Text(verbatim: stageTitle)
        .font(.system(size: stageTopicSize, weight: .semibold))
        .foregroundStyle(style.text)
        .strikethrough(isCancelled)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
        // UI-Rauchtest: Die Stundenbühne ist offen.
        .accessibilityIdentifier("lesson.stage.title")
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        Text(verbatim: stageMetaPrefix)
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
      // UI-Rauchtest: Klasse · Fach der offenen Stunde (steht hier, wenn der Titel das Thema ist).
      .accessibilityIdentifier("lesson.stage.meta")
      ForEach(statements, id: \.self) { statement in
        StatementView(statement, scale: .detailMeta)
      }
      if case .running(_, let progress) = moment {
        LessonProgressLine(progress: progress)
          .padding(.top, 4)
      }
      if let hint = row.planHint {
        PlanHintLabel(markers: hint.markers)
          .scaledFont(.detailMeta)
          .foregroundStyle(style.text)
      }
    }
  }

  /// Thema der Stunde, sonst das geplante Thema aus dem Jahresplan, sonst Klasse · Fach.
  private var stageTitle: String {
    row.info.topic ?? row.planHint?.plannedTopic ?? classSubject
  }

  private var classSubject: String {
    "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)"
  }

  /// „8b · Mathematik · “ vor Stunde und Uhrzeit – nur, wenn der Titel das Thema ist (sonst stünde es doppelt).
  private var stageMetaPrefix: String {
    stageTitle == classSubject ? "" : "\(classSubject) · "
  }

  /// Oben rechts auf der Bühne (UI-49): Sitzplan sichtbar, Seltenes („Ausfall markieren“, „Material weiterreichen“) im
  /// Menü. Ein von Hand markierter Ausfall lässt sich direkt aufheben.
  @ViewBuilder private var stageButtons: some View {
    if case .cancelled(.manual) = row.status {
      Button("dayView.uncancel") { actions.setCancelled(row.lesson.key, false) }
        .buttonStyle(CapsuleActionButtonStyle())
    }
    SeatingPlanButton(schoolClass: row.lesson.key.schoolClass, day: day, isPresented: $showsSeatingPlan)
    LessonMoreMenu(row: row, actions: actions)
  }

  /// Aktionen der Stunde und Sitzplan oben rechts; reicht die Breite nicht, stehen sie untereinander.
  ///
  /// Swift-Hinweis: `ViewThatFits` nimmt die erste Variante, die in der Breite ohne Kürzen passt. Es schaltet hier die
  /// ganze Kopfzeile um: Kopf und Kapseln nebeneinander, sonst die Kapseln unter dem Kopf.
  private var stageTopRow: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: DayViewLayout.tileSpacing) {
        stageHeader
          .frame(maxWidth: .infinity, alignment: .leading)
        HStack(spacing: DayViewLayout.tileSpacing) { stageButtons }
          .fixedSize()
      }
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        stageHeader
        HStack(spacing: DayViewLayout.tileSpacing) { stageButtons }
      }
    }
  }

  /// „Bereitlegen“, Hausaufgabe und „Danach“ als ruhige Flächen nebeneinander, gleich hoch.
  ///
  /// Swift-Hinweis: `.frame(maxHeight: .infinity)` dehnt jede Fläche auf die Höhe der Zeile; damit die Zeile nicht
  /// selbst unbegrenzt hoch wird, legt `.fixedSize(horizontal: false, vertical: true)` sie auf die Höhe der
  /// höchsten Fläche fest.
  @ViewBuilder private var stageSurfaces: some View {
    if row.info.toPrepare != nil || row.info.homework != nil || next != nil {
      HStack(alignment: .top, spacing: DayViewLayout.tileSpacing) {
        if let toPrepare = row.info.toPrepare {
          quietSurface(Text("dayView.info.toPrepare \(toPrepare)"))
        }
        if let homework = row.info.homework {
          quietSurface(Text("dayView.info.homework \(homework)"))
        }
        if let next {
          quietSurface(Text("stage.next \(next.nextLine)"))
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// Ruhige Fläche in der Auswahlfarbe, ohne Rahmen und Schatten (UI-5).
  private func quietSurface(_ text: Text) -> some View {
    text
      .scaledFont(.detailMeta)
      .fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(style.text)
      .padding(DayViewLayout.tilePadding)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(
        RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous).fill(style.selection))
  }

  // MARK: Aktionen der Stunde

  private var capsules: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: DayViewLayout.tileSpacing) { capsuleButtons }
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) { capsuleButtons }
    }
    // Außerhalb von `ViewThatFits`, damit ein Umbruch das offene Blatt nicht schließt.
    .seatingPlanSheet(isPresented: $showsSeatingPlan, schoolClass: row.lesson.key.schoolClass, day: day)
  }

  @ViewBuilder private var capsuleButtons: some View {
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
    // Nur mit Klassenliste (FR-22.5); zeigt nur Namen, nie Regeln (FR-22.7, Q-19).
    SeatingPlanButton(schoolClass: row.lesson.key.schoolClass, day: day, isPresented: $showsSeatingPlan)
  }
}

/// Fortschrittslinie der laufenden Stunde (UI-28.1): 4 pt hoch, Spur in der Auswahlfarbe, Füllung in Textfarbe – nie
/// Gelb, das auf Elfenbein nur etwa 1,4:1 erreicht. Für VoiceOver stumm; die Kapsel sagt die Restzeit.
///
/// Swift-Hinweis: Der `GeometryReader` im `overlay` liest die Breite der Spur; die Füllung ist ein Anteil davon.
/// Als Overlay übernimmt er die Größe der Spur, statt wie sonst allen verfügbaren Platz zu beanspruchen.
struct LessonProgressLine: View {
  let progress: Double

  @Environment(\.themeStyle) private var style

  var body: some View {
    Capsule()
      .fill(style.selection)
      .frame(height: DayViewLayout.progressHeight)
      .overlay(alignment: .leading) {
        GeometryReader { proxy in
          Capsule()
            .fill(style.text)
            .frame(width: proxy.size.width * min(1, max(0, progress)))
        }
      }
      .frame(maxWidth: .infinity)
      .accessibilityHidden(true)
  }
}
