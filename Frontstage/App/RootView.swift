import FrontstageCore
import SwiftUI

/// Wurzel der Oberfläche: Tab- bzw. Seitenleiste mit den sechs Bereichen, dazu der Schnellzugriff (FR-23): am iPad als
/// Eintrag der Leiste, am Mac als Palette über dem Fenster.
///
/// Die Leiste selbst steht **außerhalb** von `DataScopedRoot`: Nur der datenabhängige Inhalt eines Bereichs
/// hängt über `ScopedAppContent` am Datenort und wird beim Wechsel neu aufgebaut. Einrichten › Datenort und
/// die Kopplung (QR-Sheet) liegen deshalb im äußeren Teil – ein Wechsel des Datenorts mitten im Koppeln
/// reißt das Sheet nicht ab (Entscheidung Bündel A, Teilplan 08).
struct RootView: View {
  private let dataLocation: DataLocationController
  private let account: MicrosoftAccount
  private let network: NetworkMonitor
  @State private var services: ScopedServicesHolder
  @State private var selection: AppSection
  // Hilfecenter und Rückmeldung: Zustand außerhalb der Ansicht, damit auch das Menü „Hilfe“ ihn erreicht.
  @State private var support = SupportCoordinator.shared
  #if os(macOS)
    /// Schnellzugriff dieses Fensters (⌘K, UI-40).
    @State private var quickAccess = QuickAccessPresenter()
  #endif
  // Swift-Hinweis: `@Environment(\.scenePhase)` liefert den Lebenszyklus der Szene (aktiv, inaktiv, Hintergrund).
  @Environment(\.scenePhase) private var scenePhase

  init(
    dataLocation: DataLocationController, account: MicrosoftAccount, network: NetworkMonitor,
    sourceCoordinators: SourceCoordinatorHolder
  ) {
    self.dataLocation = dataLocation
    self.account = account
    self.network = network
    _services = State(
      initialValue: ScopedServicesHolder(
        account: account, network: network, dataLocation: dataLocation,
        sourceCoordinators: sourceCoordinators))
    #if os(macOS)
      let isMac = true
    #else
      let isMac = false
    #endif
    // `try?` auf eine Funktion mit optionalem Ergebnis liefert hier ein einfaches Optional (Swift 5+).
    let hasTimetable = (try? dataLocation.store.timetable()) != nil
    var initial = AppSection.initial(isMac: isMac, hasTimetable: hasTimetable)
    #if DEBUG
      // Nur für die Bildschirmfotos im CI-Lauf: Startargument `-FrontstageInitialSection workTime` öffnet direkt
      // diesen Bereich. Swift-Hinweis: Startargumente der Form `-Schlüssel Wert` landen in der Argument-Domäne von
      // `UserDefaults` und gelten nur für diesen Start.
      if let raw = UserDefaults.standard.string(forKey: "FrontstageInitialSection"),
        let requested = AppSection(rawValue: raw)
      {
        initial = requested
      }
    #endif
    _selection = State(initialValue: initial)
  }

  var body: some View {
    TabView(selection: $selection) {
      Tab(AppSection.dayView.titleKey, systemImage: AppSection.dayView.systemImage, value: AppSection.dayView) {
        scoped { DayScreen() }
          .fontDesign(.rounded)
      }
      Tab(
        AppSection.preparation.titleKey, systemImage: AppSection.preparation.systemImage,
        value: AppSection.preparation
      ) {
        scoped { PreparationScreen() }
          .fontDesign(.rounded)
      }
      Tab(
        AppSection.coursePlan.titleKey, systemImage: AppSection.coursePlan.systemImage,
        value: AppSection.coursePlan
      ) {
        scoped { CoursePlanScreen() }
          .fontDesign(.rounded)
      }
      Tab(
        AppSection.workTime.titleKey, systemImage: AppSection.workTime.systemImage,
        value: AppSection.workTime
      ) {
        scoped { WorkTimeScreen() }
          .fontDesign(.rounded)
      }
      // Klassenlisten, Sitzpläne und Sitzregeln als eigener Bereich (UI-31), vorher unter „Einrichten › Klassen“.
      Tab(
        AppSection.seatingPlans.titleKey, systemImage: AppSection.seatingPlans.systemImage,
        value: AppSection.seatingPlans
      ) {
        scoped { SeatingPlansScreen() }
          .fontDesign(.rounded)
      }
      Tab(AppSection.setup.titleKey, systemImage: AppSection.setup.systemImage, value: AppSection.setup) {
        setup
          .fontDesign(.rounded)
      }
      #if os(iOS)
        // Schnellzugriff (FR-23, UI-34): eigener Eintrag am Ende der Leiste, nur am iPad.
        // Swift-Hinweis: Mit `role: .search` heftet das System den Eintrag ans Ende und zeigt ihn immer, auch wenn die
        // übrigen Bereiche nicht alle in die Leiste passen.
        Tab(
          AppSection.quickAccess.titleKey, systemImage: AppSection.quickAccess.systemImage,
          value: AppSection.quickAccess, role: .search
        ) {
          scoped { QuickAccessScreen() }
            .fontDesign(.rounded)
        }
      #endif
    }
    // iPad: Leiste oder Seitenleiste nach Wahl der Lehrkraft; Mac: Seitenleiste.
    .tabViewStyle(.sidebarAdaptable)
    #if os(iOS)
      // UI-23: Am iPad beginnt die App mit der schmalen Leiste oben; die Seitenleiste (Breite legt iPadOS fest)
      // klappt man bei Bedarf auf, und das iPad merkt sich die Wahl. Am Mac ohne Wirkung.
      .defaultAdaptableTabBarPlacement(.tabBar)
      // Regieansicht über allem, auch über Leiste und Seitenleiste (UI-52.1).
      .controlRoomCover(isActive: selection == .dayView)
    #endif
    #if os(macOS)
      // Menü „Darstellung“ (⌘1 bis ⌘6) wählt den Bereich dieses Fensters (UI-26).
      // Swift-Hinweis: `focusedSceneValue` gilt für die ganze Szene, unabhängig davon, welches Feld den Fokus hat.
      .focusedSceneValue(\.appSection, $selection)
      // Schnellzugriff als Palette (FR-23.4): innerhalb von `appTheme`, damit sie das Erscheinungsbild erbt.
      .modifier(
        QuickAccessPaletteHost(selection: $selection, presenter: quickAccess) {
          scoped { QuickAccessPaletteScreen(presenter: quickAccess) }
            .fontDesign(.rounded)
        })
    #endif
    .modifier(EncryptionWatch(controller: dataLocation))
    .environment(account)
    .environment(dataLocation)
    // Rückmeldung (FR-17): Geräteangaben aus dem aktuellen Datenort, Erscheinungsbild und Kaufstand.
    .environment(\.feedbackContext, feedbackContext)
    .onAppear { support.context = feedbackContext }
    #if DEBUG
      // Querlage für Bildschirmfotos (`-FrontstageForceLandscape YES`), nur Debug-Bau.
      .onAppear { DebugLaunch.applyOnAppear() }
    #endif
    // Nutzungsdaten (FR-24), vor `appTheme`, damit das Blatt das Erscheinungsbild erbt.
    .modifier(UsageTracking(dataLocation: dataLocation, section: selection.usageMetric))
    // Abgelaufene Abos erkennen (FR-13).
    .modifier(UnlockRefresh())
    // Erscheinungsbild (FR-16): Farben, Akzent, Hell/Dunkel; ohne Kauf der Standard (FR-13).
    .appTheme(store: dataLocation.store, unlock: ClassroomServices.shared.unlock)
    // Hilfecenter aus dem Menü „Hilfe“ (nach `appTheme`, damit das Blatt das Erscheinungsbild erbt); die
    // Rückmeldung daraus beginnt erst nach dem Schließen des Blatts.
    #if os(iOS)
      // Am Mac ist das Hilfecenter ein eigenes Fenster (`HelpWindowContent`, UI-26).
      .sheet(isPresented: $support.showsHelpCenter, onDismiss: { support.helpCenterDidDismiss() }) {
        HelpSheet(root: .center) { kind, _ in support.requestFeedbackFromHelpCenter(kind: kind) }
      }
    #endif
    // Eigener Hintergrund: ein Blatt am selben View wie das Hilfecenter-Blatt verträgt SwiftUI nicht.
    .background { Color.clear.feedbackSheet($support.feedbackSession) }
    // „Ordner freigeben“ aus der Tagesansicht führt hierher.
    .environment(\.showSetup, ShowSectionAction(.setup) { selection = .setup })
    // „In der Woche öffnen“ der Mac-Übersicht führt nach Vorbereiten (UI-29.1).
    .environment(\.showPreparation, ShowSectionAction(.preparation) { selection = .preparation })
    // `initial: true` ruft den Block auch beim ersten Erscheinen auf – sonst fehlt der Abruf, wenn die Szene
    // beim Kaltstart schon aktiv ist, bevor diese Ansicht steht. „Erstes Öffnen am Tag“ ist der Wechsel nach
    // `.active`, nicht der App-Start (AK-21); die Abfrage-Regeln entscheiden, ob gefragt wird.
    .onChange(of: scenePhase, initial: true) { _, newPhase in
      switch newPhase {
      case .active:
        activate(currentServices())
      case .background:
        #if os(iOS)
          MorningRefresh.schedule()
        #endif
      default:
        break
      }
    }
    // Solange die App vorne ist, alle 15 Minuten vergleichen (FR-3.8): Am Mac und auf einem iPad, das auf dem Pult
    // liegen bleibt, gäbe es sonst den ganzen Vormittag keinen Anlass.
    // Swift-Hinweis: `.task(id:)` bricht die Schleife ab und beginnt neu, sobald sich die Phase ändert.
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      while (try? await Task.sleep(for: .seconds(15 * 60))) != nil {
        if network.isOnline { prepareForTeaching(currentServices()) }
      }
    }
    // Nicht `network.onBecameOnline`: die Closure ist einzeln und gehört dem `DataLocationController`.
    .onChange(of: network.isOnline) { _, isOnline in
      guard isOnline else { return }
      let current = currentServices()
      prepareForTeaching(current)
      // Striche, die ohne Netz warten mussten (ADR-0026).
      Task { await current.environment.inkAutoSaver?.processPending() }
    }
    // Neuer Datenort: neue Dienste, neu bereithalten.
    // Der Szenen-Haken sitzt außerhalb des Teilbaums und feuert dabei nicht neu: der Abruf des neuen
    // Stundenplan-Koordinators läuft deshalb hier mit.
    .onChange(of: dataLocation.generation) { _, _ in
      activate(currentServices())
    }
    // Klassenbildschirm und Tafel (Teilplan 07) an den aktuellen Datenort binden. Bewusst hier und nicht im
    // `body` von `ScopedAppContent`: ein Zustandswechsel darf nicht während des View-Updates geschehen.
    // `initial: true` bindet auch beim ersten Erscheinen; `bind(store:)` tut bei gleichem Store nichts.
    .onChange(of: dataLocation.generation, initial: true) { _, _ in
      ClassroomServices.shared.bind(store: dataLocation.store)
    }
    // Menü „Arbeitszeit“ und Menüleisten-Uhr (FR-20.8, FR-20.9): jeder Wunsch führt in den Bereich; Blätter öffnet
    // `WorkTimeView` und setzt den Wunsch dann zurück, „Arbeitszeit zeigen“ ist mit dem Wechsel erledigt.
    // Auf `requestID` statt `pendingAction`: derselbe Wunsch zweimal löst zweimal aus, auch wenn der erste nie
    // erledigt wurde. `initial: true`: Ein Fenster, das für den Wunsch erst geöffnet wird (Mac, „Arbeitszeit
    // öffnen“ bei geschlossenem Fenster), erledigt einen noch offenen Wunsch beim Erscheinen.
    .onChange(of: WorkTimeCommandCenter.shared.requestID, initial: true) { _, _ in
      guard let action = WorkTimeCommandCenter.shared.pendingAction else { return }
      selection = .workTime
      if action == .showSection { WorkTimeCommandCenter.shared.pendingAction = nil }
    }
    // Laufende Stunde in der Menüleiste an den aktuellen Datenort binden; derselbe Speicher noch einmal tut nichts.
    .onChange(of: dataLocation.generation, initial: true) { _, _ in
      LessonStatusSource.shared.bind(store: dataLocation.store)
    }
    #if os(macOS)
      // „Stunde zeigen“ der Menüleiste (UI-29.4): nach Heute wechseln; die Bühne öffnet die Tagesansicht selbst.
      // `initial: true`: Ein Fenster, das dafür erst geöffnet wird, erledigt den offenen Wunsch beim Erscheinen.
      .onChange(of: LessonStatusSource.shared.stageRequestID, initial: true) { _, _ in
        if LessonStatusSource.shared.takePendingSection() { selection = .dayView }
      }
    #else
      // Wünsche aus dem Schnellzugriff und ⌘K (FR-23).
      .modifier(QuickAccessNavigation(selection: $selection))
    #endif
    // Das Szenen-Zubehör für den Zweitbildschirm hängt in `FrontstageApp` an dieser Ansicht (Teilplan 06).
  }

  /// Kontext der Rückmeldung; gemeinsam mit dem iPhone (`PhoneRootView`).
  private var feedbackContext: FeedbackContext { .app(dataLocation: dataLocation) }

  /// Datenabhängiger Inhalt eines Bereichs.
  private func scoped<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
    EncryptionGate(controller: dataLocation) {
      ScopedAppContent(controller: dataLocation, services: services, content: content)
    }
  }

  /// Einrichten: der Rahmen samt Datenort und Kopplung steht außerhalb des datengebundenen Teilbaums,
  /// Datenabhängiges öffnet sich darin über `ScopedAppContent` (siehe `SetupView`).
  private var setup: some View {
    SetupView(dataLocation: dataLocation, account: account, services: services)
  }

  private func currentServices() -> ScopedServices {
    services.services(for: dataLocation.store)
  }

  /// Abruf beim Aktivwerden und Material bereithalten; gemeinsam für Szenenwechsel und neuen Datenort.
  private func activate(_ current: ScopedServices) {
    Task { await current.coordinator.refresh(.appBecameActive) }
    // Ausstehende Umbenennungen von Notiz-Dateien nachholen (Aktivwerden und neuer Datenort, ADR-0011).
    // Danach wartende Striche in ihre Präsentationen schreiben (ADR-0026) – erst müssen die Notizen am richtigen Ort liegen.
    BackgroundWork.run("save-ink") {
      await current.environment.penNotes.retryPending()
      await current.environment.inkAutoSaver?.processPending()
    }
    prepareForTeaching(current)
  }

  /// Hält Material des eingestellten Zeitraums bereit und vergleicht Vorhandenes mit der Ablage (FR-3.8); ohne
  /// Stundenplan gibt es nichts zu tun.
  private func prepareForTeaching(_ current: ScopedServices) {
    guard let timetable = try? current.store.timetable() else { return }
    let periods = (try? current.store.nonTeachingPeriods()) ?? []
    let changes = (try? current.store.scheduleChanges()) ?? []
    let today = current.environment.today()
    Task {
      await current.storage.prepareForTeaching(
        today: today, timetable: timetable, nonTeachingPeriods: periods, changes: changes)
    }
  }
}
