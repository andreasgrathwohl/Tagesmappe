import FrontstageCore
import SwiftUI
import TipKit
import UniformTypeIdentifiers

/// Hinweis nach einer Aktion; ein Alert mit einer Taste (bei „außerhalb“ zusätzlich „Ordner freigeben“).
private enum DayNotice: Equatable {
  case openFailed
  case relinkSaveFailed
  case outsideGrantedFolders
  case noNextLesson
  case carryNotesFailed
  /// Der Ordner der Datei ist auf diesem Gerät nicht freigegeben – „Ordner freigeben“ statt „Neu verknüpfen“.
  case grantMissing
  /// Direkt aus OneDrive gewähltes Material (FR-3.5) ohne Microsoft-Anmeldung – „Einrichten“ statt „Neu verknüpfen“.
  case directSignInRequired
  /// Die Datei liegt nicht auf dem Gerät und es gibt kein Netz – Neu verknüpfen hilft hier nicht.
  case notDownloadedOffline
  /// Die Lösung ließ sich nicht entfernen (FR-6.3).
  case solutionSaveFailed

  var messageKey: LocalizedStringKey {
    switch self {
    case .openFailed: "dayView.openFailed"
    case .relinkSaveFailed: "dayView.relinkSaveFailed"
    case .outsideGrantedFolders: "dayView.outsideGrants"
    case .noNextLesson: "dayView.noNextLesson"
    case .carryNotesFailed: "lesson.relink.carryNotesFailed"
    case .grantMissing: "dayView.grantMissing"
    case .directSignInRequired: "dayView.directSignInRequired"
    case .notDownloadedOffline: "dayView.notDownloadedOffline"
    case .solutionSaveFailed: "solution.saveFailed"
    }
  }
}

/// Ziel für `.fullScreenCover(item:)`: `UUID` selbst ist nicht `Identifiable`.
private struct ViewerTarget: Identifiable {
  let id: UUID
}

#if os(iOS)
  /// Gastgeber einer eingebetteten Anzeige oder Tafel (Q-69): die Stunde und der Tag, in deren Regieansicht sie geöffnet
  /// wurde. Wechselt einer davon, ist es ein anderer Gastgeber – die eingebettete Ansicht schließt, statt dort neu zu
  /// entstehen.
  private struct EmbeddedHost: Equatable {
    let rowID: String
    let day: CalendarDay
  }
#endif

/// Angebot nach „Neu verknüpfen“: Stiftnotizen vom alten Ort mitnehmen (ADR-0011).
private struct CarryOffer {
  let old: MaterialReference
  let new: MaterialReference
  let count: Int
}

/// Legt das View-Modell der Tagesansicht an; es entsteht je Datenort neu (`DataScopedRoot`). Am Mac beginnt „Heute“
/// mit der Übersicht (UI-29.1), die eine Stunde als Stundenbühne öffnet (UI-29.2); am iPad bleibt die Tagesansicht.
struct DayScreen: View {
  @Environment(AppEnvironment.self) private var environment
  #if os(macOS)
    @Environment(DataStore.self) private var dataStore
  #endif

  var body: some View {
    #if os(macOS)
      OverviewHost(environment: environment, workTime: dataStore)
    #else
      DayViewHost(environment: environment)
    #endif
  }
}

#if os(macOS)
  /// Hält beide Modelle: die Übersicht für die Kacheln, das Modell der Tagesansicht für Bühne, Blättern und Öffnen.
  /// Beide Modelle entstehen genau einmal (`ModelHost`), nicht bei jeder Auswertung von `DayScreen`.
  private struct OverviewHost: View {
    let environment: AppEnvironment
    let workTime: any WorkTimeStore

    var body: some View {
      ModelHost {
        (DayViewModel(environment: environment), OverviewModel(environment: environment, workTime: workTime))
      } content: { models in
        DayView(model: models.0, overview: models.1)
      }
    }
  }
#endif

private struct DayViewHost: View {
  let environment: AppEnvironment

  var body: some View {
    ModelHost { DayViewModel(environment: environment) } content: { model in DayView(model: model) }
  }
}

/// Tagesansicht (FR-4, UI-3): links die Liste der Stunden des Tages, rechts die gewählte Stunde mit Material,
/// Tafel und Aktionen. Teilplan 06 legt die Smartboard-Leiste per `.safeAreaInset(edge: .bottom)` darunter.
struct DayView: View {
  /// Swift-Hinweis: `@Bindable` erlaubt `$model.selection` für ein `@Observable`-Objekt, das als `let`
  /// übergeben wird.
  @Bindable var model: DayViewModel
  #if os(macOS)
    /// Übersicht am Mac (UI-29.1): Mit ihr zeigt die Ansicht Kacheln und öffnet Stunden als Bühne statt Liste und
    /// Detail. `nil` = Liste und Detail wie am iPad.
    var overview: OverviewModel? = nil
  #endif

  @Environment(AppEnvironment.self) private var environment
  @Environment(SecondScreenState.self) private var secondScreen
  @Environment(TimetableSourceCoordinator.self) private var coordinator
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.showSetup) private var showSetup
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// Spalten der geteilten Ansicht am iPad: bei regulärer Breite anfangs nur die Stundenbühne (UI-30.1); die
    /// Liste kommt über den Knopf der Seitenleiste zurück (UI-23). Bei schmaler Breite wirkt der Wert nicht.
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
  #endif

  @State private var relinkTarget: MaterialRow?
  @State private var isImporting = false
  /// Neu verknüpfen eines direkt aus OneDrive gewählten Materials: über die OneDrive-Auswahl (FR-3.5).
  @State private var oneDriveRelinkTarget: MaterialRow?
  @State private var notice: DayNotice?
  @State private var carryOffer: CarryOffer?
  @State private var autoSaveOffer: MaterialReference?
  @State private var assignTarget: MaterialLinkItem?
  /// Ablauf „Lösung hinzufügen“ (FR-6.3).
  @State private var solutionTarget: SolutionTarget?
  /// Video, dessen Ausschnitte bearbeitet werden (FR-25.1).
  @State private var clipsTarget: VideoClipsTarget?
  /// Zuordnung, die gerade im Betrachter offen ist (Teilplan 06).
  @State private var viewerTarget: ViewerTarget?
  /// Stunde, deren Tafel gerade offen ist (Teilplan 07).
  @State private var boardTarget: BoardTarget?
  #if os(iOS)
    /// Form der Detailspalte beim Öffnen von Anzeige oder Tafel; `nil`, solange beide zu sind. Solange sie offen sind,
    /// gilt diese Form weiter, auch wenn der Zweitbildschirm verbunden oder getrennt wird (Teilplan 27): Ein Wechsel des
    /// Gastgebers (Vollbild ↔ Regieansicht) baute Anzeige bzw. Tafel neu auf.
    @State private var frozenMode: LessonDetailMode?
    /// Gastgeber, in dem Anzeige oder Tafel gerade eingebettet offen ist; `nil` = nichts eingebettet (zu oder Vollbild).
    @State private var embeddedHost: EmbeddedHost?
    /// Die Tagesansicht ist zu sehen. Erst dann erfüllt sie Wünsche aus dem Schnellzugriff (FR-23): Ein versteckter Tab
    /// kann nichts präsentieren.
    @State private var isOnScreen = false
    /// Ort in der Detailspalte für „Öffnen in …“, wenn keine angetippte Kachel den Anker liefert (Schnellzugriff).
    @State private var detailAnchor = HandOffAnchor()
  #endif
  /// Anker der zuletzt geöffneten Zeile – für „ohne AutoSpeichern öffnen“ nach der Rückkehr.
  @State private var lastAnchor = HandOffAnchor()
  /// Zuletzt geöffnete Zeile. Sie kann von einem anderen Tag sein („Letzte Stunde“ auf der Bühne, UI-35) oder dieselbe
  /// Datei an einer anderen Stunde dieses Tages meinen; `currentRow(for:)` nimmt sie deshalb zuerst.
  @State private var lastOpenedRow: MaterialRow?
  /// Verbindet die Material-Kachel mit dem Betrachter (Zoom-Übergang, UI-14).
  @Namespace private var zoomNamespace
  /// Richtung des letzten Tageswechsels (UI-28.11).
  @State private var pagingEdge: Edge = .trailing
  #if os(macOS)
    /// Objekte des Datenorts, die die Bühne ausdrücklich mitbekommt (siehe `stage`).
    @Environment(DataStore.self) private var dataStore
    @Environment(StorageService.self) private var storage
    /// Die Stundenbühne steht über der Übersicht (UI-29.2).
    @State private var showsStage = false
    /// Die Bühne ist wirklich zu sehen (nicht nur angefordert); erst dann nimmt sie Anzeige und Tafel an.
    @State private var isStageOnScreen = false
    /// Schnellzugriff dieses Fensters (FR-23.4).
    @Environment(\.quickAccessRouter) private var quickAccessRouter
    /// Der Debug-Start (`-FrontstageOpenStage`) öffnet die Bühne nur beim ersten Erscheinen.
    @State private var didOpenDebugStage = false
  #endif

  var body: some View {
    #if os(macOS)
      presentations(on: content, isActive: !showsStage)
    #else
      presentations(on: content, isActive: true)
    #endif
  }

  private var content: some View {
    root
    // Direktes Speichern in die Präsentation (ADR-0026): über der Smartboard-Leiste.
    .overlay(alignment: .bottom) { InkSaveStatusView() }
    // Smartboard-Leiste schwebt als Glas über beiden Spalten (Teilplan 06, UI-28.4); Inhalte laufen darunter durch.
    // In der Regieansicht entfällt sie, ihre Funktionen stehen dort in der Spalte (UI-30.3).
    #if os(iOS)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if effectiveMode == .stage {
          SmartboardBar()
            .transition(.opacity)
        }
      }
      // Wechsel zwischen Bühne und Regieansicht beim Verbinden und Trennen ohne Handgriff, mit der kurzen
      // Überblendung aus UI-14 (UI-30.4).
      .animation(.smooth(duration: 0.2), value: effectiveMode)
      // Form einfrieren, solange Anzeige oder Tafel offen sind (Teilplan 27): Hier statt an jeder Stelle, die
      // `viewerTarget` oder `boardTarget` setzt, damit kein Weg zum Öffnen oder Schließen fehlt – auch nicht das
      // Wegwischen des Vollbilds, das die Bindung auf `nil` setzt.
      .onChange(of: isPresentingContent) { _, isPresenting in
        frozenMode = isPresenting ? detailMode : nil
      }
      // Gastgeber weg oder gewechselt (andere Stunde, anderer Tag, schmale Breite, keine Stunde gewählt): die
      // eingebettete Ansicht schließen. Reihenfolge: Schon in der Aktualisierung, in der der Gastgeber wechselt, liefert
      // `hostsEmbedded` `false` – `controlRoomEmbedded` und die Vollbild-Bindungen geben dann kein Ziel mehr heraus, es
      // entsteht also keine zweite Instanz. Erst danach leert dieser Handler die Ziele; nur die alte Instanz verschwindet,
      // ihr `onDisappear` (`model.close()` bzw. Schließen der Tafel) läuft einmal und trifft nichts Neues.
      .onChange(of: hostsEmbedded) { wasHosted, isHosted in
        if wasHosted, !isHosted { closeEmbedded() }
      }
      // Tab-Wechsel (RootView hält besuchte Tabs am Leben): Die eingebettete Ansicht verschwindet mit, ihr `onDisappear`
      // schließt Modell bzw. Tafelsitzung. Ziele und Gastgeber müssen dann mit zu, sonst käme sie bei der Rückkehr mit
      // geschlossenem Modell wieder (Material nicht mehr am Zweitbildschirm, FR-11.8). Sicher für das Vollbild der
      // Bühne: `closeEmbedded()` tut nur etwas, solange eingebettet ist – und dann gibt es kein Vollbild dieser Ansicht
      // (`isEmbedded` hält die Bindungen leer); auch Anzeige und Tafel selbst zeigen kein Vollbild, nur Blätter.
      .onDisappear {
        if isEmbedded { closeEmbedded() }
      }
    #endif
    // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
    .onChange(of: environment.store.revision) { model.reload() }
    #if os(macOS)
      // Menü „Darstellung“: Heute ⌘T, Tag zurück ⌘←, Tag vor ⌘→ (UI-26).
      .focusedSceneValue(
        \.dayNavigation,
        TimeNavigation(
          previousTitle: "dayView.previous", todayTitle: "dayView.today", nextTitle: "dayView.next",
          previous: { pageFromMenu(.leading) { model.showPreviousDay() } }, today: { showTodayFromMenu() },
          next: { pageFromMenu(.trailing) { model.showNextDay() } }))
    #endif
    // Zurück in der App: nach einer Cloud-Übergabe „ohne AutoSpeichern öffnen“ anbieten, Uhrzeit und Tag nachführen.
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        autoSaveOffer = environment.storage.offerOpenWithoutAutoSave(now: .now)
        model.sceneDidBecomeActive()
      }
    }
    // Takt für Automatik und „Jetzt“; kein automatisches Scrollen (UI-14). Endet mit dem Tageswechsel.
    // Swift-Hinweis: `.task` startet bei jedem Erscheinen neu (auch nach einem Tab-Wechsel) – deshalb zuerst ein
    // Takt, sonst stünde bis zu 30 s die beim Verlassen gewählte Stunde als „Jetzt“ da (UI-3, UI-28.1).
    .task(id: model.day) {
      model.tick()
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(30))
        model.tick()
      }
    }
    // „Am Smartboard“ ansagen (UI-12): die Kapsel allein erreicht VoiceOver beim Wechsel nicht.
    .onChange(of: secondScreen.shownMaterialLinkID) { _, linkID in
      guard let linkID, let name = materialName(for: linkID) else { return }
      AccessibilityNotification.Announcement(
        String(localized: "dayView.onSmartboard.announcement \(name)")
      ).post()
    }
    #if os(iOS)
      .sensoryFeedback(.selection, trigger: secondScreen.shownMaterialLinkID)
    #endif
  }

  /// Alle Blätter, Meldungen und Auswahlen der Tagesansicht. Am Mac hängen sie zweimal: an der Übersicht und an der
  /// Bühne, aktiv ist nur die sichtbare Seite. Grund: Liegt die Bühne über der Übersicht, nimmt SwiftUI die Übersicht aus
  /// dem Fenster, und was an ihr hängt, erscheint nie – Material ließ sich von der Bühne aus nicht öffnen (gemessen in
  /// Lauf 52845934519).
  ///
  /// Swift-Hinweis: `.constant(nil)` ist eine Bindung, die nie etwas zeigt und Schreiben ignoriert.
  private func presentations(on content: some View, isActive: Bool) -> some View {
    content
    .fileImporter(isPresented: isActive ? $isImporting : .constant(false), allowedContentTypes: [.item]) { result in
      guard let target = relinkTarget else { return }
      relinkTarget = nil
      if case .success(let url) = result {
        Task { await relink(target, to: url) }
      }
    }
    // Eigener Knoten für das Blatt (mehrere Präsentationen am selben Knoten stören sich).
    .background {
      Color.clear.sheet(item: isActive ? $oneDriveRelinkTarget : .constant(nil)) { target in
        OneDrivePickerSheet(kinds: nil, startPath: DirectOneDrive.folderPath(of: target.item.reference)) {
          reference in
          Task { await relink(target, toDirect: reference) }
        }
      }
    }
    .alert(
      Text(notice?.messageKey ?? ""), isPresented: isPresent(isActive ? $notice : .constant(nil)), presenting: notice
    ) { notice in
      if notice == .outsideGrantedFolders || notice == .grantMissing {
        Button("dayView.grantFolder") { showSetup() }
      }
      if notice == .directSignInRequired {
        Button("dayView.signIn") { showSetup() }
      }
      Button("dayView.ok", role: .cancel) {}
    }
    .confirmationDialog(
      Text("lesson.relink.carryNotes \(carryOffer?.count ?? 0)"),
      isPresented: isPresent(isActive ? $carryOffer : .constant(nil)),
      titleVisibility: .visible, presenting: carryOffer
    ) { offer in
      Button("lesson.relink.carryNotes.yes") { Task { await carryNotes(offer) } }
      Button("lesson.relink.carryNotes.no", role: .cancel) {}
    }
    .confirmationDialog(
      Text("dayView.openWithoutAutoSave.title"),
      isPresented: isPresent(isActive ? $autoSaveOffer : .constant(nil)),
      titleVisibility: .visible, presenting: autoSaveOffer
    ) { reference in
      Button("dayView.openWithoutAutoSave") {
        let anchor = lastAnchor
        Task { handle(await environment.storage.openWithoutAutoSave(reference, anchor: anchor), reference) }
      }
      // Auf die Frage „Lieber ohne AutoSpeichern öffnen?“ klänge „OK“ nach Zustimmung, bewirkt aber nichts.
      Button("dayView.openWithoutAutoSave.keep", role: .cancel) {}
    }
    #if os(iOS)
      .fullScreenCover(item: viewerCoverTarget) { target in
        ViewerView(linkID: target.id)
          .modifier(ZoomTransition(sourceID: target.id, namespace: zoomNamespace, isEnabled: !reduceMotion))
      }
    #else
      // Eigener Knoten für das Blatt (mehrere Präsentationen am selben Knoten stören sich, siehe oben).
      .background {
        Color.clear.sheet(item: isActive ? $viewerTarget : .constant(nil)) { target in
          ViewerView(linkID: target.id).frame(minWidth: 720, minHeight: 560)
        }
      }
    #endif
    .solutionPicking(target: isActive ? $solutionTarget : .constant(nil)) { model.reload() }
    .videoClipsEditing(target: isActive ? $clipsTarget : .constant(nil)) { model.reload() }
    // Eigener Knoten, nicht neben `fileImporter` und dem Blatt des Betrachters am Wurzelknoten.
    .background {
      Color.clear.sheet(item: isActive ? $assignTarget : .constant(nil)) { item in
        AssignLessonSheet(item: item, lessons: model.assignableLessons()) { lesson in
          model.actions.move(linkID: item.id, to: lesson.key)
          model.reload()
        }
      }
    }
  }

  // MARK: Listenspalte

  private var dayTitle: String {
    let day = model.day
    let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    return (date ?? .now).formatted(.dateTime.weekday(.wide).day().month(.wide).year())
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    // Rechts, auch am Mac (UI-42): Links steht dort der Zurück-Knopf der Bühne, und zwei gleiche Pfeile nebeneinander
    // hießen Verschiedenes. „Heute“ entfällt am Mac: Zurück führt zur Übersicht, und die zeigt heute (⌘T bleibt).
    ToolbarItemGroup(placement: .primaryAction) {
      Button("dayView.previous", systemImage: "chevron.left") { page(.leading) { model.showPreviousDay() } }
        .help("dayView.previous")
      #if os(iOS)
        Button("dayView.today") { showTodayFromMenu() }
          // UI-Rauchtest: „Heute“ heißt auch der Tab.
          .accessibilityIdentifier("dayView.today")
      #endif
      Button("dayView.next", systemImage: "chevron.right") { page(.trailing) { model.showNextDay() } }
        .help("dayView.next")
    }
    ToolbarItem { HelpButton(topic: .dayView).popoverTip(HelpButtonTip()) }
  }

  /// Tageswechsel mit Richtung (UI-28.11): Der neue Tag schiebt sich von der Seite des Pfeils herein, bei
  /// „Bewegung reduzieren“ blendet er über. Zahlen der Tagesansicht bleiben dabei unanimiert.
  private func page(_ edge: Edge, _ change: () -> Void) {
    pagingEdge = edge
    withAnimation(PagingMotion.animation) { change() }
  }

  /// „Heute“ schiebt aus der Richtung, in der heute liegt.
  private func showToday() {
    let today = environment.today()
    page(today < model.day ? .leading : .trailing) { model.showToday() }
  }

  /// Sprung zu einem späteren Tag, z. B. „Nächste Stunde: …“ (UI-28.10). Am Mac mit Übersicht öffnet er die Bühne
  /// dieses Tages, denn die Übersicht zeigt immer heute.
  private func show(_ day: CalendarDay) {
    page(day < model.day ? .leading : .trailing) { model.show(day) }
    #if os(macOS)
      if overview != nil { showsStage = true }
    #endif
  }

  /// Blättern aus dem Menü (⌘←, ⌘→). Am Mac mit Übersicht öffnet es die Bühne des neuen Tages.
  private func pageFromMenu(_ edge: Edge, _ change: () -> Void) {
    page(edge, change)
    #if os(macOS)
      if overview != nil { showsStage = true }
    #endif
  }

  /// „Heute“ aus dem Menü (⌘T). Am Mac mit Übersicht zurück zur Übersicht – sie ist „heute“.
  private func showTodayFromMenu() {
    #if os(macOS)
      if overview != nil {
        showsStage = false
        model.showToday()
        return
      }
    #endif
    showToday()
  }

  // MARK: Wurzel

  /// Liste und Detail (iPad, Mac ohne Übersicht) oder am Mac die Übersicht mit der Bühne.
  @ViewBuilder private var root: some View {
    #if os(macOS)
      if let overview {
        overviewRoot(overview)
      } else {
        splitView
      }
    #else
      splitView
    #endif
  }

  private var splitView: some View {
    #if os(iOS)
      // Swift-Hinweis: Mit `columnVisibility:` bestimmt die Bindung, welche Spalten sichtbar sind; der Knopf der
      // Seitenleiste in der Werkzeugleiste schreibt sie zurück.
      NavigationSplitView(columnVisibility: $columnVisibility) {
        list
      } detail: {
        detail
          .overlay(alignment: .top) {
            HandOffAnchorReader { resolved, _ in detailAnchor = resolved }
              .frame(width: 1, height: 1)
              .accessibilityHidden(true)
          }
      }
      // Wünsche aus dem Schnellzugriff (FR-23): beim Erscheinen nach dem Bereichswechsel, sonst sofort.
      .onAppear {
        isOnScreen = true
        takeQuickAccessRequest()
      }
      .onDisappear { isOnScreen = false }
      .onChange(of: QuickAccessRouter.shared.requestID) { _, _ in takeQuickAccessRequest() }
    #else
      NavigationSplitView {
        list
      } detail: {
        detail
      }
    #endif
  }

  /// Die Stunden des Tages (UI-3, UI-4); darunter nur „Material ohne Stunde“, wenn es welches gibt (UI-13).
  private var list: some View {
    PagingContainer(page: model.day, edge: pagingEdge) {
      lessonList
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      // Mit Bühne sitzen Statusleiste, Titel und Werkzeugleiste an der Detailspalte (sichtbar bei `.detailOnly`);
      // an beiden Spalten erschienen sie doppelt, sobald die Seitenleiste offen ist.
      if !usesStage {
        SourceStatusBar()
          .padding(.horizontal)
          .padding(.bottom, 8)
      }
    }
    .overlay { compactEmptyState }
    .navigationTitle(usesStage ? Text(verbatim: "") : Text(dayTitle))
    .toolbar {
      if !usesStage { toolbar }
    }
  }

  private var lessonList: some View {
    List(selection: $model.selection) {
      // Kein Tipp im laufenden Unterricht: er verschöbe die Liste um eine Zeile (UI-14).
      if case .rows = model.content, model.runningLessonKey == nil {
        TipView(DaySelectionTip())
          .selectionDisabled()
          .listRowSeparator(.hidden)
      }
      if case .rows(let rows) = model.content {
        ForEach(rows) { row in
          switch row {
          case .lesson(let lesson):
            DayListRow(
              row: lesson, line: lesson.listLine(availability: liveAvailability),
              isRunning: model.runningLessonKey == lesson.lesson.key,
              remainingMinutes: moment(for: lesson.lesson.key)?.remainingMinutes
            )
            .tag(lesson.lesson.key)
            .contextMenu { lessonMenu(lesson) }
            .modifier(SelectionRowBackground(isSelected: model.selection == lesson.lesson.key))
            .listRowSeparator(.hidden)
          case .noLesson(let period, let time):
            DayGapRow(period: period, time: time, day: model.day)
              .selectionDisabled()
              .modifier(SelectionRowBackground(isSelected: false))
              .listRowSeparator(.hidden)
          }
        }
      }
      if !model.materialsWithoutLesson.isEmpty {
        Section {
          ForEach(model.materialsWithoutLesson) { item in
            OrphanMaterialRow(
              row: MaterialRow(
                item: item, availability: environment.storage.availability[item.reference.locationKey]),
              isOpening: model.openingLinkIDs.contains(item.id), actions: rowActions
            )
            .selectionDisabled()
            .modifier(SelectionRowBackground(isSelected: false))
            .listRowSeparator(.hidden)
          }
        } header: {
          Text("dayView.withoutLesson")
        }
      }
    }
    .listStyle(.plain)
    #if os(iOS)
      .listRowSpacing(DayViewLayout.rowSpacing)
    #endif
    // Kein eigener deckender Grund: die Spalte ist Glas des Systems (UI-28.3).
    .glassColumnBackground()
  }

  /// Kontextmenü einer Stundenzeile: dieselben Aktionen wie die Kapseln im Detail (UI-26). Ein Ausfall aus der
  /// Stundenplan-Quelle lässt sich nicht aufheben (FR-8) – dann bleibt „Ausfall“ weg.
  @ViewBuilder private func lessonMenu(_ lesson: LessonRow) -> some View {
    let key = lesson.lesson.key
    switch lesson.status {
    case .cancelled(let origin):
      if origin == .manual {
        Button("dayView.uncancel", systemImage: "arrow.uturn.backward") { rowActions.setCancelled(key, false) }
      }
    case .regular, .substitute:
      Button("dayView.cancel", systemImage: "xmark.circle") { rowActions.setCancelled(key, true) }
    }
    if !lesson.materials.isEmpty {
      Button("dayView.passOn", systemImage: "arrow.right.circle") { rowActions.passOn(key) }
    }
  }

  /// Zustand der Quelle und des Tages zur Renderzeit; `nil`, solange es Zeilen gibt.
  private var emptyState: DayEmptyState? {
    emptyState(for: model.content)
  }

  /// Zustand eines Tagesinhalts (auch des heutigen in der Übersicht); `nil` bei Zeilen.
  private func emptyState(for content: DayContent) -> DayEmptyState? {
    // Mitlesen, damit ein Abgleich vom anderen Gerät (Quelle, Stand) neu zeichnet.
    _ = coordinator.repository.revision
    return DayEmptyState.make(
      content: content,
      sourceKind: (try? coordinator.repository.timetableSourceKind()) ?? .manual,
      fetchedAt: try? coordinator.repository.sourceFetchedAt(),
      lastError: coordinator.status.lastError,
      hasTimetableEntries: hasTimetableEntries)
  }

  /// Ob der Stundenplan wenigstens einen Eintrag hat. Unlesbarer Speicher zählt als „ja“: lieber „keine Stunde“
  /// als ein falscher Erststart.
  private var hasTimetableEntries: Bool {
    do {
      guard let timetable = try coordinator.repository.timetable() else { return false }
      return !timetable.entries.isEmpty
    } catch {
      return true
    }
  }

  /// Schmale Breite (z. B. Split View): Das Detail ist ohne Zeilen nicht erreichbar, also zeigt die Liste
  /// den Zustand selbst. Unter macOS gibt es keine `horizontalSizeClass`.
  @ViewBuilder private var compactEmptyState: some View {
    #if os(iOS)
      if horizontalSizeClass == .compact, let state = emptyState {
        emptyView(state)
      }
    #endif
  }

  // MARK: Detailspalte

  private var detail: some View {
    PagingContainer(page: model.day, edge: pagingEdge) {
      detailContent
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    // Der Grund läuft unter die schwebende Glasspalte (UI-28.3).
    .extendedThemedBackground()
    // Die Tafel hängt an der Detailspalte, nicht am Wurzelknoten: dort sitzt schon die Anzeige des Betrachters,
    // und zwei Präsentationen am selben Knoten stören sich.
    .boardPresentation(boardCoverTarget)
    // Bei `.detailOnly` ist die Seitenleiste zu: Tageswechsel, „Heute“ und Hilfe gehören dann in die Detailspalte.
    #if os(iOS)
      .navigationTitle(usesStage ? Text(dayTitle) : Text(verbatim: ""))
      .toolbar {
        if usesStage { toolbar }
      }
    #endif
  }

  private var detailContent: some View {
    Group {
      if let state = emptyState {
        if usesStage { stageEmptyContent(state) } else { emptyView(state) }
      } else if usesStage {
        if effectiveMode == .controlRoom {
          controlRoomContent
        } else {
          stageContent
        }
      } else if let row = model.selectedRow {
        DayLessonDetail(
          row: row, day: model.day, openingIDs: model.openingLinkIDs,
          shownLinkID: secondScreen.shownMaterialLinkID,
          isBoardShown: secondScreen.isBoardShown && secondScreen.boardLessonKey == row.lesson.key,
          actions: rowActions, zoomNamespace: zoomNamespace, moment: moment(for: row.lesson.key)
        )
        .id(row.id)
        .transition(.opacity)
      } else {
        emptyView(.selectLesson)
      }
    }
    // Überblendung beim Stundenwechsel, kurz; sie bleibt auch bei „Bewegung reduzieren“ (UI-14).
    .animation(.smooth(duration: 0.2), value: model.selection)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  /// Stundenbühne statt Liste und Detail: am iPad bei regulärer Breite (UI-30.1); am Mac und bei schmaler Breite
  /// bleibt das bisherige Detail.
  private var usesStage: Bool {
    #if os(iOS)
      horizontalSizeClass == .regular
    #else
      false
    #endif
  }

  /// Bühne oder Regieansicht (UI-30.4): Regieansicht nur bei verbundenem Zweitbildschirm mit eigenem Bild – bei
  /// reiner Spiegelung meldet `SecondScreenState.isConnected` `false` (FR-6.2) – und nicht bei schmaler Breite. Am Mac
  /// gibt es keine Regieansicht.
  private var detailMode: LessonDetailMode {
    #if os(iOS)
      LessonDetailMode.make(
        isSecondScreenConnected: secondScreen.isConnected, isCompactWidth: horizontalSizeClass == .compact)
    #else
      .stage
    #endif
  }

  /// Wirksame Form: solange Anzeige oder Tafel offen sind, die beim Öffnen gemerkte, sonst `detailMode`
  /// (Review Focus 1 und 2 in Teilplan 27). Am Mac immer die Bühne.
  private var effectiveMode: LessonDetailMode {
    #if os(iOS)
      frozenMode ?? detailMode
    #else
      .stage
    #endif
  }

  /// Anzeige oder Tafel ist offen – als Vollbild oder in der Regieansicht.
  private var isPresentingContent: Bool {
    viewerTarget != nil || boardTarget != nil
  }

  /// Ob Anzeige und Tafel in der Regieansicht statt als Vollbild erscheinen (Q-69): nur wenn die Regieansicht wirklich
  /// steht – wirksame Form `.controlRoom`, reguläre Breite, ein Tag mit Zeilen und eine gewählte Stunde. Sonst bliebe
  /// die Anzeige unsichtbar, weil `controlRoomContent` dann keine `ControlRoomView` zeigt; sie öffnet dann als Vollbild.
  private var hostsInControlRoom: Bool {
    #if os(iOS)
      effectiveMode == .controlRoom && usesStage && model.selectedRow != nil && emptyState == nil
    #else
      false
    #endif
  }

  /// Ob gerade etwas eingebettet offen ist (dann nie als Vollbild).
  private var isEmbedded: Bool {
    #if os(iOS)
      embeddedHost != nil
    #else
      false
    #endif
  }

  /// Ziel des Vollbilds der Anzeige: keins, solange sie in der Regieansicht eingebettet steht.
  ///
  /// Swift-Hinweis: Eine selbst gebaute `Binding` liest über `get` und schreibt über `set`. Schließt das Vollbild
  /// („Fertig“ oder Wegwischen), schreibt SwiftUI `nil` zurück – das landet in `viewerTarget`. Ein `nil`, das
  /// SwiftUI schreibt, weil `get` hier selbst `nil` liefert (eingebettet), darf die eingebettete Anzeige nicht
  /// schließen; deshalb die Prüfung im `set`.
  private var viewerCoverTarget: Binding<ViewerTarget?> {
    Binding(
      get: { isEmbedded ? nil : viewerTarget },
      set: { newValue in
        if newValue == nil, isEmbedded { return }
        viewerTarget = newValue
      })
  }

  /// Ziel des Vollbilds der Tafel, wie `viewerCoverTarget`. Am Mac unverändert das Blatt.
  private var boardCoverTarget: Binding<BoardTarget?> {
    #if os(iOS)
      Binding(
        get: { isEmbedded ? nil : boardTarget },
        set: { newValue in
          if newValue == nil, isEmbedded { return }
          boardTarget = newValue
        })
    #else
      $boardTarget
    #endif
  }

  /// Öffnet die Anzeige einer Zuordnung. In der Regieansicht wird nie ausgetauscht: Ist dort schon Anzeige oder Tafel
  /// offen, bleibt der Wunsch ohne Wirkung („Fertig“ zuerst). Als Vollbild wie bisher.
  private func presentViewer(_ linkID: UUID) {
    #if DEBUG
      DebugLaunch.traceVideo("Anzeige angefordert")
    #endif
    #if os(iOS)
      guard beginPresenting() else { return }
    #endif
    viewerTarget = ViewerTarget(id: linkID)
  }

  /// Öffnet die Tafel einer Stunde; Regeln wie `presentViewer`.
  private func presentBoard(_ key: LessonKey) {
    #if os(iOS)
      guard beginPresenting() else { return }
    #endif
    boardTarget = BoardTarget(key: key)
  }

  #if os(iOS)
    /// Gastgeber, den die Regieansicht jetzt böte; `nil`, wenn sie nicht steht.
    private var currentHost: EmbeddedHost? {
      guard hostsInControlRoom, let row = model.selectedRow else { return nil }
      return EmbeddedHost(rowID: row.id, day: model.day)
    }

    /// Die eingebettete Ansicht steht in genau dem Gastgeber, in dem sie geöffnet wurde.
    private var hostsEmbedded: Bool {
      guard let embeddedHost else { return false }
      return embeddedHost == currentHost
    }

    /// Vor dem Öffnen: `false` = ignorieren, weil eingebettet schon etwas offen ist. Sonst merkt es sich bei stehender
    /// Regieansicht den Gastgeber (eingebettet); ohne sie bleibt `embeddedHost` `nil` (Vollbild wie bisher).
    private func beginPresenting() -> Bool {
      if embeddedHost != nil { return false }
      guard let host = currentHost else { return true }
      if isPresentingContent { return false }
      embeddedHost = host
      return true
    }

    /// Was in der Regieansicht an der Stelle des Live-Bilds steht; `nil` = das Live-Bild. Nur im Gastgeber, in dem es
    /// geöffnet wurde: Eine neue `ControlRoomView` (andere Stunde, `.id(row.id)`; anderer Tag, `PagingContainer`) bekommt
    /// `nil` und baut nichts neu auf.
    private var controlRoomEmbedded: ControlRoomEmbedded? {
      guard hostsEmbedded else { return nil }
      if let boardTarget { return .board(boardTarget) }
      if let viewerTarget { return .viewer(viewerTarget.id) }
      return nil
    }

    /// „Fertig“ in der eingebetteten Anzeige oder Tafel, oder ihr Gastgeber ist weg: Ziele leeren;
    /// `onChange(of: isPresentingContent)` gibt danach die Form frei. Die Anzeige sichert ihre Striche selbst
    /// (`model.close()` vor „Fertig“ bzw. in `onDisappear`).
    private func closeEmbedded() {
      // Ohne Eingebettetes keine Wirkung: Ein Vollbild der Bühne bleibt unberührt.
      guard embeddedHost != nil else { return }
      viewerTarget = nil
      boardTarget = nil
      embeddedHost = nil
    }
  #endif

  /// Regieansicht der gewählten Stunde statt Zeitstrahl und Bühne (UI-30.3). Ohne gewählte Stunde die Aussage wie auf
  /// der Bühne; die Liste der Stunden bleibt über den Knopf der Seitenleiste erreichbar. Anzeige und Tafel stehen hier
  /// an der Stelle des Live-Bilds (Q-69). Wird der Bildschirm dabei getrennt, bleibt die Regieansicht bis „Fertig“
  /// (`frozenMode`).
  @ViewBuilder private var controlRoomContent: some View {
    #if os(iOS)
      if let row = model.selectedRow {
        ControlRoomView(
          row: row, day: model.day, next: model.nextRow(after: row.lesson.key), moment: moment(for: row.lesson.key),
          openingIDs: model.openingLinkIDs, actions: rowActions, zoomNamespace: zoomNamespace,
          embedded: controlRoomEmbedded, onOpenShownMaterial: { linkID in presentViewer(linkID) },
          onCloseEmbedded: { closeEmbedded() }
        )
        .id(row.id)
        .transition(.opacity)
      } else {
        // Die Liste ist anfangs eingeklappt: ein Knopf öffnet die Seitenleiste zur Wahl der Stunde.
        ContentUnavailableView {
          Label("dayView.selectLesson", systemImage: "hand.tap")
        } actions: {
          Button("controlRoom.showLessons") { columnVisibility = .all }
            .buttonStyle(CapsuleActionButtonStyle())
        }
      }
    #endif
  }

  /// Oben der Tag als Zeitstrahl in Glas (Tippen wählt die Stunde), darunter die Bühne der gewählten Stunde. Ohne
  /// gewählte Stunde bleibt der Zeitstrahl stehen – die Liste ist anfangs eingeklappt, er ist dann der Weg zur Wahl.
  @ViewBuilder private var stageContent: some View {
    #if os(iOS)
      VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
        SourceStatusBar()
        DayTimelineView(
          rows: dayRows, selected: model.selection, now: model.currentTime,
          onSelect: { key in model.selection = key }
        )
        .environment(\.timetableSubjects, model.subjects)
        withoutLessonLink
        if let row = model.selectedRow {
          DayLessonDetail(
            row: row, day: model.day, openingIDs: model.openingLinkIDs,
            shownLinkID: secondScreen.shownMaterialLinkID,
            isBoardShown: secondScreen.isBoardShown && secondScreen.boardLessonKey == row.lesson.key,
            actions: rowActions, zoomNamespace: zoomNamespace, moment: moment(for: row.lesson.key),
            layout: .stage, next: model.nextRow(after: row.lesson.key)
          )
          .id(row.id)
          .transition(.opacity)
        } else {
          emptyView(.selectLesson)
        }
      }
      .padding(.horizontal, DayViewLayout.stageSpacing + 8)
      .padding(.top, DayViewLayout.stageSpacing)
    #endif
  }

  /// Leerer Tag in der Stundenbühne (Ferien, kein Unterricht, Fehler): Die Liste ist anfangs eingeklappt, deshalb
  /// stehen Statusleiste der Quelle und der Weg zu „Material ohne Stunde“ auch hier über der Aussage (UI-13, FR-7).
  @ViewBuilder private func stageEmptyContent(_ state: DayEmptyState) -> some View {
    #if os(iOS)
      VStack(alignment: .leading, spacing: DayViewLayout.stageSpacing) {
        SourceStatusBar()
        withoutLessonLink
        emptyView(state)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .padding(.horizontal, DayViewLayout.stageSpacing + 8)
      .padding(.top, DayViewLayout.stageSpacing)
    #else
      emptyView(state)
    #endif
  }

  #if os(iOS)
    /// Material ohne Stunde steht sonst nur in der Seitenleiste: ruhige Zeile, die sie öffnet.
    @ViewBuilder private var withoutLessonLink: some View {
      if !model.materialsWithoutLesson.isEmpty {
        Button {
          columnVisibility = .all
        } label: {
          Label("dayView.withoutLesson", systemImage: "tray")
        }
        .buttonStyle(.plain)
        .scaledFont(.detailMeta)
      }
    }

    /// Zeilen des Tages für den Zeitstrahl; leer, solange der Tag keine hat.
    private var dayRows: [DayRow] {
      if case .rows(let rows) = model.content { return rows }
      return []
    }
  #endif

  /// Ruhige Aussage statt leerer Fläche (UI-13); dazu, wie es weitergeht (UI-28.10).
  @ViewBuilder private func emptyView(_ state: DayEmptyState) -> some View {
    switch state {
    case .noLessons:
      ContentUnavailableView {
        Label("dayView.noLesson", systemImage: DayStatement.noLesson.symbolName)
      } actions: {
        // „Nächste Stunde: Dienstag, 1. Stunde · 8b Englisch“ als Knopf zu diesem Tag (UI-28.10).
        if let next = model.nextLessonAfterDay {
          Button {
            show(next.key.date)
          } label: {
            Text(
              "dayView.empty.nextLesson \(Self.nextLessonDay(next.key.date, from: model.day)) \(next.period) \(next.key.schoolClass.normalized) \(next.key.subject.display)"
            )
          }
          .buttonStyle(CapsuleActionButtonStyle())
        }
      }
    case .loadFailed:
      ContentUnavailableView {
        Label("dayView.loadFailed", systemImage: "exclamationmark.triangle")
      } description: {
        Text("dayView.loadFailed.description")
      } actions: {
        // Ausweg beim Fehler ohne Stand (UI-13): denselben Tag noch einmal lesen.
        Button("dayView.retry") { model.reload() }
      }
    case .noTimetable:
      ContentUnavailableView {
        Label("dayView.empty.noTimetable", systemImage: "calendar.badge.plus")
      } description: {
        Text("dayView.empty.noTimetable.description")
      } actions: {
        Button("dayView.empty.noTimetable.action") { showSetup() }
      }
    case .nonTeachingDay(let title):
      ContentUnavailableView {
        Label(title, systemImage: "sun.max")
      } description: {
        // „Unterricht wieder ab Montag, 3. November“ (UI-28.10).
        if let next = model.nextLessonAfterDay {
          Text("dayView.empty.resumes \(PreparationFormat.longDate(next.key.date))")
        }
      }
    case .sourceFailed(let error):
      ContentUnavailableView {
        Label("dayView.empty.sourceFailed", systemImage: "calendar.badge.exclamationmark")
      } description: {
        if case .server(let status) = error {
          Text("timetableSource.error.server \(status)")
        } else {
          Text(LocalizedStringKey(error.settingsMessageKey))
        }
      } actions: {
        Button("dayView.retry") { Task { await coordinator.refresh(.userRequest) } }
      }
    case .selectLesson:
      ContentUnavailableView("dayView.selectLesson", systemImage: "hand.tap")
    }
  }

  /// Tag der nächsten Stunde: innerhalb einer Woche nur der Wochentag („Dienstag“), sonst mit Datum
  /// („Dienstag, 15. September“), damit nach langen Pausen kein Wochentag mehrdeutig ist.
  private static func nextLessonDay(_ day: CalendarDay, from shown: CalendarDay) -> String {
    let date = PreparationFormat.date(day)
    if day.dayNumber - shown.dayNumber <= 6 {
      return date.formatted(.dateTime.weekday(.wide))
    }
    return PreparationFormat.longDate(day)
  }

  /// Jetzt-Moment der Stunde (UI-28.1), sonst `nil`.
  private func moment(for key: LessonKey) -> LessonMoment? {
    guard let current = model.currentMoment, current.key == key else { return nil }
    return current.moment
  }

  // MARK: Übersicht und Bühne (Mac)

  #if os(macOS)
    /// Übersicht in einem `NavigationStack`; eine Stunde schiebt die Bühne darüber, der Zurück-Knopf der
    /// Werkzeugleiste führt zurück (UI-29.1, UI-29.2).
    ///
    /// Swift-Hinweis: `navigationDestination(isPresented:)` schiebt die Zielansicht, solange die Bindung `true` ist;
    /// der Zurück-Knopf setzt sie wieder auf `false`.
    private func overviewRoot(_ overview: OverviewModel) -> some View {
      NavigationStack {
        OverviewView(
          model: overview, actions: rowActions, openingIDs: model.openingLinkIDs,
          onOpen: { key in openStage(key) }
        ) {
          // Nur ohne Zeilen gefragt (Ferien, kein Unterricht, Fehler); Zeilen ohne „Jetzt“ zeigt die Übersicht selbst.
          if let state = emptyState(for: overview.content) {
            emptyView(state)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .extendedThemedBackground()
        .navigationTitle(Text(dayTitle))
        .toolbar {
          ToolbarItem { HelpButton(topic: .dayView).popoverTip(HelpButtonTip()) }
        }
        .navigationDestination(isPresented: $showsStage) { stage }
      }
      // Die Übersicht liest nur in `reload()`: beim Erscheinen und bei neuem Stand von diesem oder dem anderen Gerät.
      .onAppear {
        overview.reload()
        #if DEBUG
          // Bildschirmfotos (`-FrontstageOpenStage YES`): gleich die Bühne der laufenden, sonst der ersten Stunde.
          if DebugLaunch.openStage, !didOpenDebugStage, let key = overview.focus?.row.lesson.key ?? Self.firstLessonKey(overview.rows) {
            didOpenDebugStage = true
            openStage(key)
          }
        #endif
      }
      .onChange(of: environment.store.revision) { overview.reload() }
      // „Stunde zeigen“ aus der Menüleiste (UI-29.4): Bühne der laufenden Stunde. `initial: true`, weil der Wunsch auch
      // einen Bereichswechsel auslöst und diese Ansicht dann erst entsteht.
      .onChange(of: LessonStatusSource.shared.stageRequestID, initial: true) { _, _ in
        if let key = LessonStatusSource.shared.takePendingStage(today: environment.today()) {
          openStage(key)
        }
      }
      // Wünsche aus dem Schnellzugriff (FR-23.4), aus demselben Grund mit `initial: true`.
      .onChange(of: quickAccessRouter?.requestID, initial: true) { _, _ in takeQuickAccessRequest() }
      // Zurück in der Übersicht: Sie zeigt heute, also auch das Modell der Bühne wieder auf heute.
      .onChange(of: showsStage) { _, shown in
        if !shown && model.day != environment.today() { model.showToday() }
      }
      // Takt für „Jetzt“ der Übersicht (30 s wie die Tagesansicht).
      .task {
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(30))
          overview.tick()
        }
      }
    }

    /// Öffnet die Bühne einer Stunde von heute.
    private func openStage(_ key: LessonKey) {
      if model.day != key.date { model.show(key.date) }
      model.selection = key
      showsStage = true
    }

    /// Die Bühne der gewählten Stunde des angezeigten Tages; ohne Stunde die Aussage des Tages (UI-13).
    private var stage: some View {
      presentations(on: overviewStage, isActive: showsStage)
        // Absturz beim Öffnen einer Stunde (0.1.2): Am Mac hängt SwiftUI die geschobene Bühne in der TabView mit
        // Seitenleiste außerhalb von `ScopedAppContent` ein; dort fehlen die Objekte des Datenorts, und das erste
        // `@Environment(AppEnvironment.self)` bricht ab. Deshalb reicht die Übersicht sie hier ausdrücklich weiter,
        // außen um die Präsentationen, damit auch die Blätter sie bekommen.
        .environment(environment)
        .environment(dataStore)
        .environment(storage)
        .environment(coordinator)
    }

    private var overviewStage: some View {
      Group {
        if case .rows(let rows) = model.content, let row = model.selectedRow {
          LessonStageView(
            row: row, rows: rows, now: stageNow, next: Self.lesson(after: row, in: rows), actions: rowActions,
            openingIDs: model.openingLinkIDs, onSelect: { key in model.selection = key }
          )
          .environment(\.timetableSubjects, model.subjects)
          .id(row.id)
          .transition(.opacity)
        } else {
          if let emptyState {
            emptyView(emptyState)
          } else {
            // Am Mac gibt es keine Liste, auf die „selectLesson“ verweisen könnte.
            ContentUnavailableView("stage.noLesson", systemImage: "hand.tap")
          }
        }
      }
      // Überblendung beim Stundenwechsel, kurz; sie bleibt auch bei „Bewegung reduzieren“ (UI-14).
      .animation(.smooth(duration: 0.2), value: model.selection)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .extendedThemedBackground()
      // Die Tafel hängt an der Bühne, nicht am Wurzelknoten (der ist unter der Bühne nicht im Fenster).
      .boardPresentation($boardTarget)
      .navigationTitle(Text(dayTitle))
      .toolbar { toolbar }
      .onAppear { isStageOnScreen = true }
      .onDisappear { isStageOnScreen = false }
    }

    /// Uhrzeit für Zeitstrahl und Restzeit, nur am heutigen Tag. `currentMoment` wird mitgelesen, damit der
    /// Minutentakt des Modells die Bühne neu zeichnet.
    private var stageNow: TimeOfDay? {
      _ = model.currentMoment
      guard model.day == environment.today() else { return nil }
      return TimeOfDay(environment.now(), calendar: .current)
    }

    /// Die erste stattfindende Stunde nach `row` in der Reihenfolge der Tageszeilen („Danach“).
    private static func lesson(after row: LessonRow, in rows: [DayRow]) -> LessonRow? {
      let lessons = rows.compactMap { dayRow -> LessonRow? in
        if case .lesson(let lesson) = dayRow { return lesson }
        return nil
      }
      guard let index = lessons.firstIndex(where: { $0.lesson.key == row.lesson.key }) else { return nil }
      return lessons[(index + 1)...].first { !$0.lesson.isCancelled }
    }

    /// Erste Stunde des Tages (für den Debug-Start der Bühne).
    private static func firstLessonKey(_ rows: [DayRow]) -> LessonKey? {
      for row in rows {
        if case .lesson(let lesson) = row { return lesson.lesson.key }
      }
      return nil
    }
  #endif

  // MARK: Material

  /// Zustand zur Renderzeit aus der Ablage (beobachtet); die Zeile trägt nur den Stand des letzten Lesens.
  private func liveAvailability(_ row: MaterialRow) -> MaterialAvailability? {
    environment.storage.availability[row.item.reference.locationKey] ?? row.availability
  }

  /// Name des Materials, das am Zweitbildschirm erscheint (aus den Zeilen des Tages).
  private func materialName(for linkID: UUID) -> String? {
    if case .rows(let rows) = model.content {
      for case .lesson(let lesson) in rows {
        if let material = lesson.materials.first(where: { $0.id == linkID }) {
          return material.item.reference.displayName
        }
      }
    }
    if let item = model.materialsWithoutLesson.first(where: { $0.id == linkID }) { return item.reference.displayName }
    // Material der letzten Stunde (UI-35) gehört nicht zum angezeigten Tag.
    return lastOpenedRow?.id == linkID ? lastOpenedRow?.item.reference.displayName : nil
  }

  // MARK: Schnellzugriff (FR-23)

  #if os(macOS)
    /// Öffnet die Bühne der gewünschten Stunde; Material und Tafel folgen, sobald sie steht (FR-23.4).
    private func takeQuickAccessRequest() {
      guard let request = quickAccessRouter?.takePendingLesson() else { return }
      let key = request.key
      model.tick()
      // Auch am selben Tag neu lesen: Das Material kann eben erst zugeordnet worden sein.
      if model.day == key.date { model.reload() }
      openStage(key)
      switch request {
      case .lesson:
        break
      case .board:
        Task {
          await waitForStage()
          presentBoard(key)
        }
      case .material(let linkID, _):
        Task {
          await waitForStage()
          openMaterial(linkID: linkID, anchor: HandOffAnchor())
        }
      }
    }

    /// Wartet, bis die Bühne im Fenster steht (höchstens zwei Sekunden) und ihr Hereinschieben vorbei ist: Ein Blatt an
    /// einer Ansicht, die noch nicht zu sehen ist, verwirft SwiftUI still.
    private func waitForStage() async {
      if isStageOnScreen { return }
      for _ in 0..<80 where !isStageOnScreen {
        try? await Task.sleep(for: .milliseconds(25))
      }
      try? await Task.sleep(for: .milliseconds(350))
    }
  #endif

  #if os(iOS)
    /// Zeigt Tag und Stunde des Wunsches; Material und Tafel gehen danach den gewohnten Weg dieser Ansicht. Ist in der
    /// Regieansicht schon etwas offen, gilt deren Regel (`beginPresenting`).
    private func takeQuickAccessRequest() {
      guard isOnScreen, let request = QuickAccessRouter.shared.takePendingLesson() else { return }
      let key = request.key
      // Zuerst der Takt: Ist seit dem letzten Blick ein neuer Tag angebrochen, springt er auf heute – nach dem Wunsch
      // (`.task` beim Erscheinen) nähme er ihm Tag und Stunde wieder weg.
      model.tick()
      // Auch am selben Tag neu lesen: Das Material kann eben erst zugeordnet worden sein.
      if model.day == key.date { model.reload() } else { model.show(key.date) }
      model.selection = key
      switch request {
      case .lesson:
        break
      case .board:
        Task {
          await waitForWindow()
          presentBoard(key)
        }
      case .material(let linkID, _):
        Task {
          await waitForWindow()
          openMaterial(linkID: linkID, anchor: detailAnchor)
        }
      }
    }

    /// Wartet, bis die Ansicht nach dem Bereichswechsel im Fenster hängt (höchstens eine halbe Sekunde): Vorher nimmt das
    /// System kein Vollbild an, und „Öffnen in …“ hätte keinen Ort.
    private func waitForWindow() async {
      for _ in 0..<20 where detailAnchor.view?.window == nil {
        try? await Task.sleep(for: .milliseconds(25))
      }
    }
  #endif

  private func openMaterial(linkID: UUID, anchor: HandOffAnchor) {
    let known = dayMaterialRows.first { $0.id == linkID } ?? storedRow(linkID: linkID)
    guard let row = known else {
      notice = .openFailed
      return
    }
    open(row, anchor: anchor)
  }

  /// Zeile einer Zuordnung, die nicht am angezeigten Tag hängt.
  private func storedRow(linkID: UUID) -> MaterialRow? {
    guard let item = try? environment.store.materialLinkItem(id: linkID) else { return nil }
    return MaterialRow(item: item, availability: environment.storage.availability[item.reference.locationKey])
  }

  /// Vermerkt wirklich geöffnetes Material für „Zuletzt geöffnet“ (FR-23.2).
  private func noteOpened(_ row: MaterialRow) {
    QuickAccessHistoryStore.shared.noteOpened(row.id)
    UsageRecorder.shared.record(.materialOpen)
  }

  // MARK: Aktionen

  private var rowActions: DayRowActions {
    DayRowActions(
      open: { row, anchor in open(row, anchor: anchor) },
      relink: { row in beginRelink(row) },
      moveToNext: { row in
        if model.actions.moveToNextLesson(linkID: row.id) == nil { notice = .noNextLesson }
        model.reload()
      },
      assign: { item in assignTarget = item },
      setCancelled: { key, cancelled in
        _ = model.actions.setCancelled(cancelled, key: key)
        model.reload()
      },
      passOn: { key in
        if model.actions.passOnAll(from: key) == nil { notice = .noNextLesson }
        model.reload()
      },
      openBoard: { key in presentBoard(key) },
      editSolution: { row in solutionTarget = SolutionTarget(linkID: row.id, sheet: row.item.reference) },
      removeSolution: { row in
        if (try? environment.store.setSolution(nil, forLinkID: row.id)) == nil { notice = .solutionSaveFailed }
        model.reload()
      },
      openInPowerPoint: { row, anchor in
        lastAnchor = anchor
        let reference = row.item.reference
        Task { handle(await environment.storage.openInPowerPoint(reference, anchor: anchor), reference) }
      },
      editClips: { row in
        clipsTarget = VideoClipsTarget(linkID: row.id, reference: row.item.reference, clips: row.item.videoClips)
      })
  }

  private func beginRelink(_ row: MaterialRow) {
    if row.item.reference.isDirectOneDrive {
      oneDriveRelinkTarget = row
      return
    }
    relinkTarget = row
    isImporting = true
  }

  private func open(_ row: MaterialRow, anchor: HandOffAnchor) {
    switch model.openAction(for: row) {
    case .unavailable:
      if case .unavailable(let reason)? = row.availability {
        offer(for: reason, row: row)
      } else {
        beginRelink(row)
      }
    case .viewer(let item):
      // Eigener Betrachter (Teilplan 06): liest die Datei selbst, ohne Übergabe an eine andere App.
      lastAnchor = anchor
      lastOpenedRow = row
      // Ist in der Regieansicht schon etwas offen, bleibt der Tipp ohne Wirkung (`presentViewer`).
      if !isEmbedded { noteOpened(row) }
      presentViewer(item.id)
    case .open(let reference):
      start(reference, row: row, anchor: anchor)
    }
  }

  private func start(_ reference: MaterialReference, row: MaterialRow, anchor: HandOffAnchor) {
    lastAnchor = anchor
    lastOpenedRow = row
    Task {
      let outcome = await model.open(row, anchor: anchor)
      switch outcome {
      case .handedOff, .openedAsCloudDocument, .showPresentation, .showInViewer: noteOpened(row)
      case .waitingForDownload, .failed, .unavailable: break
      }
      handle(outcome, reference)
    }
  }

  /// Übersetzt das Ergebnis von `StorageService.open` in Anzeige oder Meldung.
  private func handle(_ outcome: OpenOutcome, _ reference: MaterialReference) {
    switch outcome {
    case .handedOff, .openedAsCloudDocument:
      break
    case .waitingForDownload:
      // Ein erster Aufruf wartet schon; er öffnet die Datei von selbst, der Ladezustand bleibt.
      break
    case .failed:
      notice = .openFailed
    case .unavailable(let reason):
      offer(for: reason, row: currentRow(for: reference))
    case .showPresentation:
      // Präsentation über die Folien-Fassung (FR-6.4): Die Anzeige holt sie selbst und fällt bei Bedarf zurück.
      if environment.viewerAvailable, let row = currentRow(for: reference) {
        presentViewer(row.id)
      } else {
        Task { handle(await environment.storage.openInPowerPoint(reference, anchor: lastAnchor), reference) }
      }
    case .showInViewer(let file):
      // Der Betrachter liest die Datei selbst: Zugriff freigeben, dann anzeigen.
      file.close()
      if environment.viewerAvailable, let row = currentRow(for: reference) {
        presentViewer(row.id)
      } else {
        // Ohne Betrachter oder ohne Zuordnung zum Verweis: an die zuständige App übergeben.
        Task { handle(await environment.storage.openWithoutAutoSave(reference, anchor: lastAnchor), reference) }
      }
    }
  }

  /// Angebot je Grund (Review-Schwerpunkt 3): fehlende Freigabe → „Ordner freigeben“, offline nicht geladen →
  /// Hinweis, sonst (Datei fehlt, Laden gescheitert) „Neu verknüpfen“.
  private func offer(for reason: UnavailableReason, row: MaterialRow?) {
    UsageRecorder.shared.record(.errorMaterialUnavailable)
    switch reason {
    case .grantMissing:
      notice = row?.item.reference.isDirectOneDrive == true ? .directSignInRequired : .grantMissing
    case .notDownloadedOffline:
      notice = .notDownloadedOffline
    case .fileMissing, .downloadFailed:
      if let row { beginRelink(row) } else { notice = .openFailed }
    }
  }

  /// Die Zeile zum Verweis (Zuordnung desselben Orts) – für die Anzeige und für „Neu verknüpfen“ nach `.unavailable`.
  /// Zuerst die zuletzt geöffnete Zeile: Dieselbe Datei kann an mehreren Stunden hängen, jede mit eigenen Notizen.
  private func currentRow(for reference: MaterialReference) -> MaterialRow? {
    let candidates = dayMaterialRows
    if let last = lastOpenedRow, last.item.reference.locationKey == reference.locationKey {
      // Am angezeigten Tag den frischen Stand derselben Zuordnung nehmen.
      return candidates.first { $0.id == last.id } ?? last
    }
    return candidates.first { $0.item.reference.locationKey == reference.locationKey }
  }

  /// Alles Material des angezeigten Tages, auch das ohne Stunde.
  private var dayMaterialRows: [MaterialRow] {
    var candidates: [MaterialRow] = []
    if case .rows(let rows) = model.content {
      for case .lesson(let lesson) in rows { candidates += lesson.materials }
    }
    candidates += model.materialsWithoutLesson.map {
      MaterialRow(item: $0, availability: environment.storage.availability[$0.reference.locationKey])
    }
    return candidates
  }

  private func relink(_ row: MaterialRow, to url: URL) async {
    let new: MaterialReference
    do throws(AssignError) {
      new = try model.actions.relink(row.item, fileURL: url)
    } catch {
      switch error {
      case .saveFailed: notice = .relinkSaveFailed
      case .outsideGrantedFolders: notice = .outsideGrantedFolders
      }
      return
    }
    await offerCarry(from: row.item.reference, to: new)
  }

  /// Neu verknüpfen auf einen in der OneDrive-Auswahl gewählten Verweis (FR-3.5).
  private func relink(_ row: MaterialRow, toDirect reference: MaterialReference) async {
    let new: MaterialReference
    do throws(AssignError) {
      new = try model.actions.relink(row.item, to: reference)
    } catch {
      notice = .relinkSaveFailed
      return
    }
    await offerCarry(from: row.item.reference, to: new)
  }

  /// Notizen mitnehmen anbieten (ADR-0011). Zwischen einer Ordnerfreigabe und direkt gewähltem Material wandern sie
  /// nicht (Plan Teilplan 22); dann sagt ein Hinweis, dass sie am alten Ort bleiben.
  private func offerCarry(from old: MaterialReference, to new: MaterialReference) async {
    model.reload()
    let count = await model.actions.notesToCarry(from: old)
    guard count > 0 else { return }
    if old.isDirectOneDrive == new.isDirectOneDrive {
      carryOffer = CarryOffer(old: old, new: new, count: count)
    } else {
      notice = .carryNotesFailed
    }
  }

  private func carryNotes(_ offer: CarryOffer) async {
    do {
      try await model.actions.carryNotes(from: offer.old, to: offer.new)
    } catch {
      notice = .carryNotesFailed
    }
  }

  /// `Bool`-Bindung für Dialoge, die an einem Optional hängen.
  private func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding(
      get: { value.wrappedValue != nil },
      set: { if !$0 { value.wrappedValue = nil } })
  }
}

/// Auswahl einer Unterrichtsstunde der nächsten 14 Tage für „Material ohne Stunde“ (FR-7).
struct AssignLessonSheet: View {
  let item: MaterialLinkItem
  let lessons: [Lesson]
  let onPick: (Lesson) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style

  var body: some View {
    NavigationStack {
      List {
        if lessons.isEmpty {
          // Kein Grau als Rangmittel (UI-6, UI-28.7): Textfarbe und Meta-Stufe der Skala.
          Text("dayView.assign.empty").scaledFont(.detailMeta).foregroundStyle(style.text)
        }
        ForEach(lessons, id: \.key) { lesson in
          Button {
            onPick(lesson)
            dismiss()
          } label: {
            Text(
              "dayView.assign.lesson \(Self.dateText(lesson.key.date)) \(lesson.period) \(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)"
            )
            .frame(minHeight: DayViewLayout.rowHeight, alignment: .leading)
          }
        }
      }
      .navigationTitle(Text("dayView.assign.title"))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("dayView.assign.cancel") { dismiss() }
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; eine `List` möchte wenig und fiel zusammen (wie beim
    // Sitzplan-Blatt, 3538dc0). Deshalb eine Größe wie bei den übrigen Blättern.
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 420, idealHeight: 560)
    #endif
  }

  private static func dateText(_ day: CalendarDay) -> String {
    let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    return (date ?? .now).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
  }
}

/// Zeilenfläche der Liste: gewählt mit gerundeter Auswahlfläche, sonst durchsichtig, damit das Glas der Spalte
/// durchscheint (UI-28.3). Beim Grundton „System“ zeichnet die gewählte Zeile die Systemauswahl.
private struct SelectionRowBackground: ViewModifier {
  let isSelected: Bool
  @Environment(\.themeStyle) private var style

  func body(content: Content) -> some View {
    if !isSelected {
      content.listRowBackground(Color.clear)
    } else if style.usesSystemNeutrals {
      content
    } else {
      content.listRowBackground(
        RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous)
          .fill(style.selection))
    }
  }
}

#if os(iOS)
  /// Zoom-Übergang vom Material zum Betrachter; bei „Bewegung reduzieren“ die Systemdarstellung (UI-14).
  private struct ZoomTransition: ViewModifier {
    let sourceID: UUID
    let namespace: Namespace.ID
    let isEnabled: Bool

    func body(content: Content) -> some View {
      if isEnabled {
        content.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
      } else {
        content
      }
    }
  }
#endif
