import OSLog
import SwiftData
import SwiftUI

#if os(iOS)
  import UIKit
#endif

// Container, DataStore und Zusammenführen gehören seit Teilplan 08 dem `DataLocationController` (Datenort
// zur Laufzeit wählbar); alles, was einen `DataStore` braucht, entsteht in `ScopedAppContent` (Teilplan 04).
@main
struct FrontstageApp: App {
  // Swift-Hinweis: `@State` hält die Objekte über Neuberechnungen des `body` hinweg am Leben; der
  // Anfangswert wird in `init` gesetzt, damit die Objekte einander kennen können.
  @State private var account: MicrosoftAccount
  @State private var network: NetworkMonitor
  /// `nil`, wenn der Datenspeicher beim Start nicht geöffnet werden konnte (Fehleransicht statt Absturz).
  @State private var dataLocation: DataLocationController?
  // Der Halter legt den Koordinator der Stundenplan-Quelle je `DataStore` an (Teilplan 05, Aufgabe 10).
  // Kein Koordinator als `@State` hier: er hielte sonst einen veralteten `DataStore` nach einem Datenort-Wechsel.
  @State private var sourceCoordinators = SourceCoordinatorHolder()
  // Swift-Hinweis: `@Environment(\.scenePhase)` liefert den Lebenszyklus der Szene (aktiv, inaktiv, Hintergrund).
  @Environment(\.scenePhase) private var scenePhase
  #if os(macOS)
    // Uhr in der Menüleiste (FR-20.9): je Gerät, nicht abgeglichen, Vorgabe an.
    // Swift-Hinweis: `@AppStorage` liest und schreibt `UserDefaults.standard`; `$menuBarEnabled` ist die Bindung,
    // die das System auch selbst auf `false` setzt, wenn die Uhr mit ⌘-Ziehen aus der Menüleiste genommen wird.
    @AppStorage(WorkTimeDeviceSettings.menuBarEnabledKey) private var menuBarEnabled = true
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
  #endif
  #if os(iOS)
    // Swift-Hinweis: verbindet einen UIKit-App-Delegate mit dem SwiftUI-Lebenszyklus (Szene des Zweitbildschirms).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  #endif

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "App")

  /// `App.init` läuft auf dem Hauptakteur (`App` ist `@MainActor`), daher darf hier `mainContext` gelesen werden.
  init() {
    // Als Erstes: TipKit muss vor der ersten Tip-Ansicht konfiguriert sein (Zurücksetzen davor).
    #if DEBUG
      // UI-Rauchtests (`-FrontstageUITestSeed`): ohne `Tips.configure` erscheinen keine Kurz-Tipps, deren Blasen
      // sonst über den Knöpfen lägen, die der Test antippt.
      if !DebugLaunch.uiTestSeed, !DebugShowcase.isOn { HelpTipsConfiguration.configureAtLaunch() }
    #else
      HelpTipsConfiguration.configureAtLaunch()
    #endif
    LegacyPlaintext.cleanUpAtLaunch()
    // Die Anmeldung hängt nicht am Datenort und entsteht deshalb einmal, vor dem Controller.
    let account = MicrosoftAccount()
    let network = NetworkMonitor()
    _account = State(initialValue: account)
    _network = State(initialValue: network)

    _dataLocation = State(initialValue: Self.startDataLocation(account: account, network: network))
  }

  /// Öffnet den Speicher des gespeicherten Datenorts und verdrahtet Controller, Netz und Arbeitszeit.
  /// `nil`, wenn sich der Speicher nicht öffnen lässt: Die App zeigt dann `DataUnavailableView`, deren
  /// „Erneut versuchen“ diese Funktion noch einmal aufruft (Review 2026-12-03).
  private static func startDataLocation(account: MicrosoftAccount, network: NetworkMonitor)
    -> DataLocationController?
  {
    // Der Container des gespeicherten Datenorts wird vorab geöffnet, der Controller (Teilplan 08) bekommt genau
    // diesen Container.
    let settings = DataLocationSettings()
    let initialLocation = settings.location
    let controller: DataLocationController
    // Nur hier ist sicher noch keine Datenbank offen.
    ModelContainerFactory.compactStoresIfPending()
    do {
      let opened = try ModelContainerFactory.makeContainer(for: initialLocation)
      let preopened = PreopenedContainer(opened)
      controller = try DataLocationController(
        settings: settings, account: account,
        makeContainer: { location in
          if location == initialLocation, let container = preopened.take() { return container }
          return try ModelContainerFactory.makeContainer(for: location)
        },
        makeRemote: { OneDriveDataClient(tokens: DataLocationTokenProvider(account: account)) },
        signal: CloudDeviceSignal.makeDefault())
    } catch {
      // Für die Fehlersuche am Gerät (Konsole bzw. `log collect`); die Oberfläche zeigt nur die Fehleransicht.
      logger.fault(
        "Datenspeicher beim Start nicht geöffnet (\(String(describing: initialLocation), privacy: .public)): \(LogSafeError.describe(error), privacy: .public)"
      )
      return nil
    }

    // `onBecameOnline` ist eine einzelne Closure: einen schon gesetzten Wert verketten, nicht überschreiben.
    let previous = network.onBecameOnline
    network.onBecameOnline = { [weak controller] in
      previous?()
      MainActor.assumeIsolated { controller?.networkDidBecomeAvailable() }
    }
    #if DEBUG
      // Nur mit `-FrontstageDemoData YES`: erfundene Woche in den flüchtigen Speicher (nur für Bildschirmfotos).
      if DebugLaunch.demoData { DebugLaunch.seed(controller.store) }
    #endif
    network.start()
    controller.start()

    // Arbeitszeit außerhalb des Bereichs (FR-20.7 bis FR-20.9, ADR-0018): Intents schreiben über die Brücke in den
    // Store des aktuellen Datenorts; Schnappschuss, Widget, Live-Aktivität, Menü und Menüleisten-Uhr folgen ihm.
    // Bewusst beim Start und nicht in einer Ansicht: Startet das System die App nur für einen Intent (Widget-Knopf,
    // Siri), entsteht kein Fenster, `init` läuft aber trotzdem.
    WorkTimeIntentBridge.shared.storeProvider = { [weak controller] in controller?.store }
    WorkTimeIntentBridge.shared.willChange = { [weak controller] in await controller?.refreshBeforeIntent() }
    WorkTimeIntentBridge.shared.didChange = { [weak controller] in await controller?.flushAfterIntent() }
    WorkTimeSurfaces.shared.bind(to: controller)
    DeviceSignalReceiver.shared.handler = { [weak controller] in
      guard let controller else { return false }
      let changed = await controller.remoteSignalReceived()
      // Abwarten, nicht nur anstoßen: Danach hält iOS die App wieder an.
      await WorkTimeSurfaces.shared.refreshAndWait(origin: .signal)
      return changed
    }
    // Laufende Stunde in der Menüleiste (UI-29.4): gleicher Zeitpunkt wie die Arbeitszeit; nach einem Wechsel des
    // Datenorts bindet `RootView` den neuen Speicher.
    LessonStatusSource.shared.bind(store: controller.store)
    return controller
  }

  var body: some Scene {
    // Swift-Hinweis: Mit der Kennung kann `openWindow(id:)` das Hauptfenster wieder öffnen, etwa aus der
    // Menüleisten-Uhr, nachdem es am Mac geschlossen wurde.
    WindowGroup(id: Self.mainWindowID) {
      if let dataLocation {
        root(dataLocation)
        // Ein offenes Fenster nimmt jede Adresse selbst an, statt dass am Mac für jeden Widget-Link (FR-20.7) oder
        // die Rückkehr der Anmeldung ein weiteres Fenster aufgeht.
        // Swift-Hinweis: Der Ansichts-Modifikator gilt für schon offene Szenen, der Szenen-Modifikator unten an
        // `WindowGroup` entscheidet, welche Szene neu geöffnet wird, wenn keine offen ist.
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        // `frontstage://worktime…` (Widget, FR-20.7) führt die Arbeitszeit aus; alles andere ist die Rückkehr der
        // MSAL-Anmeldung, ohne die sie am iPad nicht in die App zurückkehrt.
        .onOpenURL { url in
          if let action = WorkTimeURL.action(for: url) {
            Self.perform(action)
          } else {
            _ = MicrosoftAccount.handleRedirect(url)
          }
        }
      } else {
        DataUnavailableView {
          dataLocation = Self.startDataLocation(account: account, network: network)
        }
      }
    }
    // Ist kein Fenster offen, öffnet eine eingehende Adresse genau dieses Hauptfenster.
    .handlesExternalEvents(matching: ["*"])
    #if os(macOS)
      // Swift-Hinweis: `defaultSize` gilt nur für ein neues Fenster; danach zählt die zuletzt gewählte Größe.
      .defaultSize(width: Self.defaultWindowSize.width, height: Self.defaultWindowSize.height)
    #endif
    .onChange(of: scenePhase) { _, newPhase in
      switch newPhase {
      case .active:
        dataLocation?.sceneDidBecomeActive()
        // Neuer Tag oder Unterricht seitdem: „heute“ und „diese Woche“ im Widget neu rechnen.
        WorkTimeSurfaces.shared.refresh()
      case .background: dataLocation?.sceneDidEnterBackground()
      default: break
      }
    }
    // Menü „Hilfe“ (Mac) und Tastaturkürzel ⌘? (iPad mit Tastatur); Menü „Arbeitszeit“ (FR-20.8).
    // Swift-Hinweis: Der Block ist ein `CommandsBuilder`; mehrere Befehlsgruppen stehen einfach untereinander.
    .commands {
      HelpCommands(support: .shared)
      WorkTimeCommands()
      #if os(macOS)
        // Menü „Darstellung“: Bereiche ⌘1 bis ⌘6, Heute ⌘T, Blättern ⌘← ⌘→ (UI-26).
        NavigationCommands()
      #endif
    }
    #if os(iOS)
      // Swift-Hinweis: SwiftUI ruft den Block auf, wenn das System die Aufgabe startet; die nächste Aufgabe muss
      // man selbst wieder anmelden. Die Closure läuft nicht auf dem Haupt-Actor – der Zugriff auf Halter und
      // Controller steckt deshalb in einer `@MainActor`-Methode.
      .backgroundTask(.appRefresh(MorningRefresh.taskIdentifier)) {
        await runMorningRefresh()
      }
    #endif
    #if os(macOS)
      // Hilfecenter als eigenes Fenster (UI-26); das iPad zeigt es weiter als Blatt in `RootView`.
      // Swift-Hinweis: `Window` ist eine Szene mit genau einem Fenster; `openWindow(id:)` holt es nach vorn,
      // statt ein zweites zu öffnen. Das Erscheinungsbild fehlt hier von Haus aus, daher `appTheme` wie in `RootView`.
      Window("help.menu.helpCenter", id: Self.helpWindowID) {
        if let dataLocation {
          HelpWindowContent(support: .shared)
            .appTheme(store: dataLocation.store, unlock: ClassroomServices.shared.unlock)
            .fontDesign(.rounded)
        }
      }
      .defaultSize(width: 560, height: 680)
      // Uhr in der Menüleiste (FR-20.9), abschaltbar je Gerät. Nur echte Änderungen schreiben: sonst schaukeln sich
      // Sichtbarkeit der Uhr und `@AppStorage` zu einer Endlosschleife auf (siehe `settingOnlyChanges()`).
      WorkTimeMenuBarExtra(isEnabled: $menuBarEnabled.settingOnlyChanges())
    #endif
  }

  /// Oberfläche des Hauptfensters: am iPhone nur die Arbeitszeit (ADR-0025), an iPad und Mac die ganze App.
  @ViewBuilder private func root(_ dataLocation: DataLocationController) -> some View {
    #if os(iOS)
      if showsPhoneInterface {
        PhoneRootView(
          dataLocation: dataLocation, account: account, network: network, sourceCoordinators: sourceCoordinators)
      } else {
        fullRoot(dataLocation)
      }
    #else
      fullRoot(dataLocation)
    #endif
  }

  #if os(iOS)
    private var showsPhoneInterface: Bool {
      #if DEBUG
        // Der UI-Test des Wischens läuft am iPad-Simulator (`-FrontstagePhoneTab`).
        if DebugLaunch.showsPhone { return true }
      #endif
      return UIDevice.current.userInterfaceIdiom == .phone
    }
  #endif

  private func fullRoot(_ dataLocation: DataLocationController) -> some View {
    RootView(
      dataLocation: dataLocation, account: account, network: network,
      sourceCoordinators: sourceCoordinators
    )
    #if DEBUG && os(iOS)
      .debugSmartboard()
    #endif
    // Außen, nicht in `ScopedAppContent`: Zubehör und Umgebung überstehen einen Wechsel des Datenorts.
    .secondScreenEnvironment()
    #if os(macOS)
      // Mindestgröße (UI-26): App-Seitenleiste, Listenspalte und Detail müssen nebeneinander passen.
      .frame(minWidth: Self.minWindowSize.width, minHeight: Self.minWindowSize.height)
      // Zweitbildschirm als eigenes Fenster (Teilplan 26); `start()` wirkt nur beim ersten Aufruf.
      .onAppear {
        #if DEBUG
          // Mit `-FrontstageFakeSecondScreen YES` ist der Bildschirm nur vorgetäuscht; ein echter darf das
          // nicht überschreiben.
          if !DebugLaunch.fakeSecondScreen { MacExternalDisplayController.shared.start() }
        #else
          MacExternalDisplayController.shared.start()
        #endif
      }
    #endif
    #if os(iOS)
      .registersSecondScreenAccessory()
      #if DEBUG
        .debugLandscapeCanvas()
      #endif
    #endif
  }

  /// Kennung des Hauptfensters (`openWindow(id:)`).
  static let mainWindowID = "main"
  #if os(macOS)
    /// Mindestgröße des Hauptfensters am Mac (UI-26.5): 900 × 560 pt. Die Rechnung aus UI-26.5 galt Liste und Detail:
    /// App-Seitenleiste (~200, Systemwert) + Listenspalte (~260) + Detail für zwei Kacheln. Mit den heutigen Maßen
    /// ergibt das Detail 2 × `DayViewLayout.tileMinWidth` 200 + `tileSpacing` 12 + 2 × `detailHorizontalPadding` 24
    /// = 460, nicht 440. Seit UI-29 zeigt der Mac aber Übersicht und Wochenraster mit Materialregal
    /// (`MaterialShelfView.width` 280) statt Liste und Detail; für diese Flächen ist das Minimum nicht nachgerechnet
    /// (offen, siehe Prüfung vom 2026-12-16). Höhe: wie die Anzeige als Blatt (560, `DayView`). Am Gerät zu bestätigen
    /// (UI-26, Q-64).
    static let minWindowSize = CGSize(width: 900, height: 560)
    /// Anfangsgröße (UI-26): 1180 × 760 pt – gut ein Drittel breiter als das Minimum, damit die Detailspalte drei
    /// Kacheln nebeneinander zeigt, und niedrig genug für den sichtbaren Bereich eines 13-Zoll-Bildschirms.
    static var defaultWindowSize: CGSize {
      #if DEBUG
        // 16:10 wie die Bildschirmfotos im Mac App Store.
        if DebugShowcase.isOn { return CGSize(width: 1280, height: 800) }
      #endif
      return CGSize(width: 1180, height: 760)
    }
  #endif
  /// Kennung des Hilfefensters am Mac (`openWindow(id:)`).
  static let helpWindowID = "help"

  /// Adresse `frontstage://worktime…` ausführen. Starten und Stoppen laufen über die Befehlszentrale wie im Menü.
  @MainActor private static func perform(_ action: WorkTimeURL.Action) {
    let center = WorkTimeCommandCenter.shared
    switch action {
    case .show: center.request(.showSection)
    case .start(let activity): center.start(activity, countedAs: .workTimeStartSystem)
    case .pause: center.pause()
    case .resume: center.resume()
    case .stop: center.stop()
    }
  }

  #if os(iOS)
    /// Hintergrund-Aktualisierung: Koordinator des aktuellen Datenorts abfragen, danach die nächste anmelden.
    @MainActor private func runMorningRefresh() async {
      if let dataLocation {
        let coordinator = sourceCoordinators.coordinator(for: dataLocation.store)
        await coordinator.refresh(.backgroundRefresh)
      }
      MorningRefresh.schedule()
    }
  #endif
}

/// Gibt den vorab geöffneten Container genau einmal her; spätere Wechsel öffnen frisch.
@MainActor final class PreopenedContainer {
  private var container: ModelContainer?
  init(_ container: ModelContainer) { self.container = container }
  func take() -> ModelContainer? {
    defer { container = nil }
    return container
  }
}
