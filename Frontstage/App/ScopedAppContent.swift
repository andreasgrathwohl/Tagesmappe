import FrontstageCore
import SwiftData
import SwiftUI

/// Alle Dienste, die an einem `DataStore` hängen und deshalb mit dem Datenort wechseln.
@MainActor final class ScopedServices {
  let store: DataStore
  let storage: StorageService
  let environment: AppEnvironment
  let coordinator: TimetableSourceCoordinator

  init(
    store: DataStore, storage: StorageService, environment: AppEnvironment,
    coordinator: TimetableSourceCoordinator
  ) {
    self.store = store
    self.storage = storage
    self.environment = environment
    self.coordinator = coordinator
  }
}

/// Legt die Dienste je `DataStore` genau einmal an (Muster wie `SourceCoordinatorHolder`).
///
/// Warum ein Halter statt `@State` in jeder Ansicht: Die Bereiche (Tabs) und die Szenen-Zubehöre brauchen
/// dieselben Dienste – ein `StorageService` je Tab hielte Freigaben und Bereithalten mehrfach. Nach einem
/// Wechsel des Datenorts (neuer `DataStore`) entstehen die Dienste neu, der alte Satz wird verworfen.
@MainActor final class ScopedServicesHolder {
  private let account: MicrosoftAccount
  private let network: NetworkMonitor
  private let dataLocation: DataLocationController
  private let sourceCoordinators: SourceCoordinatorHolder
  private var current: ScopedServices?

  /// Die Ordnerfreigaben dieses Geräts, einmal für den ganzen Prozess. Je `RootView` gibt es einen Halter, am Mac also
  /// einen je Fenster (⌘N). `FolderGrantStore` liest seine Datei nur beim Anlegen und schreibt beim Speichern die
  /// ganze eigene Liste – zwei Instanzen überschrieben sich gegenseitig die Freigaben. Die Freigaben hängen am
  /// Gerät, nicht am Datenort; deshalb bleibt die Instanz auch beim Wechsel des Datenorts dieselbe.
  ///
  /// Swift-Hinweis: Eine `static let` wird beim ersten Zugriff einmal angelegt; als Mitglied einer `@MainActor`-Klasse
  /// gehört sie zum Hauptakteur, wie `FolderGrantStore` selbst.
  private static let sharedGrants = FolderGrantStore()

  init(
    account: MicrosoftAccount, network: NetworkMonitor, dataLocation: DataLocationController,
    sourceCoordinators: SourceCoordinatorHolder
  ) {
    self.account = account
    self.network = network
    self.dataLocation = dataLocation
    self.sourceCoordinators = sourceCoordinators
  }

  /// Gleicher Store (nach Identität) → gleiche Dienste; anderer Store → neu anlegen.
  func services(for store: DataStore) -> ScopedServices {
    if let current, current.store === store { return current }
    let grants = Self.sharedGrants
    let resolver = MaterialResolver(grants: grants)
    let graph = GraphClient(tokens: account.tokenProvider)
    let storage = StorageService(
      grants: grants, references: store, resolver: resolver,
      prefetcher: Prefetcher(resolver: resolver, store: store, downloader: SystemFileDownloader()),
      network: network, account: account,
      oneDrive: OneDriveService(account: account, graph: graph, grants: grants, resolver: resolver),
      handOff: SystemDocumentHandOff())
    // Präsentationen in der Anzeige über ihre Folien-Fassung (FR-6.4). Die Kennungen sucht die Ablage (mit Frist
    // und Rückschreiben); `weak`, weil die Ablage den Dienst hält.
    storage.presentationRenditions = PresentationRenditionService(
      source: graph, isSignedIn: { [account] in account.isSignedIn }, isOnline: { [network] in network.isOnline },
      identify: { [weak storage] reference in await storage?.oneDriveIdentifiers(for: reference) })
    // Direkt aus OneDrive gewähltes Material (FR-3.5, ADR-0022): Auswahl, Bereithalten und Webadresse mit `Files.Read`.
    storage.directMaterial = DirectMaterialService(
      client: DirectOneDriveClient(tokens: account.tokenProvider),
      isSignedIn: { [account] in account.isSignedIn }, isOnline: { [network] in network.isOnline })
    // Übernehmen (FR-6.6) schreibt in die Präsentation: eigener Graph-Zugang mit `Files.ReadWrite`, beim ersten Mal
    // über `requestScopes` nachgefragt.
    storage.inkCommits = InkCommitService(
      files: GraphClient(tokens: DataLocationTokenProvider(account: account)),
      authorize: { [account] anchor in
        try await InkCommitService.requestWriteAccess(account: account, anchor: anchor)
      },
      isOnline: { [network] in network.isOnline },
      identify: { [weak storage] reference in await storage?.oneDriveIdentifiers(for: reference) })
    let location = dataLocation
    var today: @MainActor () -> CalendarDay = { CalendarDay(Date(), calendar: .current) }
    var now: @MainActor () -> Date = { Date() }
    #if DEBUG
      // Beispieldaten (DebugLaunch): fester Werktag und feste Uhrzeit, damit die Tagesansicht eine laufende Stunde hat.
      if DebugLaunch.demoData {
        today = { DebugLaunch.demoDay }
        now = { DebugLaunch.demoNow }
      }
    #endif
    let environment = AppEnvironment(
      store: store, storage: storage, today: today,
      dataLocation: { location.location }, now: now)
    // Teilplan 06: Anzeige und Stiftnotizen neben dem Dokument (ADR-0011). Die Notiz-Dienste hängen am
    // `StorageService` dieses Satzes; die Warteliste der Umbenennungen liegt in einer Datei und geht beim Wechsel
    // des Datenorts nicht verloren.
    environment.viewerAvailable = true
    environment.youTubeAvailable = YouTubeAccess.shared.isAvailable
    // Notizen neben direkt gewähltem OneDrive-Material schreiben über Graph mit `Files.ReadWrite` (ADR-0022);
    // ohne Zustimmung landen sie im Ersatz in den App-Daten.
    let penNoteFiles = StoragePenNoteFiles(
      storage: storage,
      graph: GraphPenNoteFiles(client: DirectOneDriveClient(tokens: DataLocationTokenProvider(account: account))))
    environment.penNoteFiles = penNoteFiles
    // Direktes Speichern (ADR-0026): schreibt neue Striche nach dem Schließen der Anzeige in die Präsentation.
    if let renditions = storage.presentationRenditions, let inkCommits = storage.inkCommits {
      environment.inkAutoSaver = InkAutoSaver(
        store: store, files: penNoteFiles, renditions: renditions, committer: inkCommits)
    }
    let reader = ScopedFileReader(storage: storage)
    environment.penNotes = PenNoteFileService(
      files: penNoteFiles, pending: PendingPenNoteMoves(),
      makePDF: { reference, key in
        await PenNotePDFRegenerator.regenerate(
          reference: reference, key: key, reader: reader, files: penNoteFiles)
      })
    // Weitere Dienste je Store ergänzen hier. Teilplan 07 bindet seine Dienste nicht hier (läuft im `body`),
    // sondern in `RootView` (`ClassroomServices.shared.bind(store:)`). Haken beim Aktivwerden gehören in `RootView.activate(_:)`.
    let services = ScopedServices(
      store: store, storage: storage, environment: environment,
      coordinator: sourceCoordinators.coordinator(for: store))
    current = services
    return services
  }
}

/// Hängt Inhalt an den aktuellen Datenort: `DataStore`, Container und Dienste kommen aus `DataScopedRoot`
/// und werden beim Wechsel mit `.id(generation)` neu aufgebaut.
///
/// Bewusst nur für Inhalt, der an Daten hängt: Einrichten › Datenort und die Kopplung leben außerhalb
/// (siehe `RootView`), damit ein Wechsel ihr offenes Sheet nicht abreißt.
struct ScopedAppContent<Content: View>: View {
  let controller: DataLocationController
  let services: ScopedServicesHolder
  @ViewBuilder let content: () -> Content

  var body: some View {
    DataScopedRoot(controller: controller) { store, container in
      let scoped = services.services(for: store)
      content()
        .modelContainer(container)
        .environment(store)
        .environment(scoped.storage)
        .environment(scoped.environment)
        .environment(scoped.coordinator)
    }
  }
}
