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

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.themeStyle) private var style
  /// Blatt „Sitzplan“ (FR-22.5); hier statt im Knopf, weil `capsules` den Knopf zweimal anlegt.
  @State private var showsSeatingPlan = false

  init(
    row: LessonRow, day: CalendarDay, openingIDs: Set<UUID>, shownLinkID: UUID?, isBoardShown: Bool,
    actions: DayRowActions, zoomNamespace: Namespace.ID, moment: LessonMoment? = nil
  ) {
    self.row = row
    self.day = day
    self.openingIDs = openingIDs
    self.shownLinkID = shownLinkID
    self.isBoardShown = isBoardShown
    self.actions = actions
    self.zoomNamespace = zoomNamespace
    self.moment = moment
  }

  var body: some View {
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
            .adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        ForEach(row.materials) { material in
          tile(for: material)
        }
        if !isCancelled {
          BoardTile(key: row.lesson.key, isShown: isBoardShown, actions: actions)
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
    // Nur an der ersten Kachel, sonst stünden mehrere Hinweise übereinander.
    .popoverTip(material.id == row.materials.first?.id ? MaterialTileTip() : nil)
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
