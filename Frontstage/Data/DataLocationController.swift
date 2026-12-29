import Foundation
import FrontstageCore
import Observation
import OSLog
import SwiftData

enum DataLocationError: Error, Equatable {
  /// Die Anmeldung bei Microsoft wurde nicht abgeschlossen.
  case notSignedIn
  /// Die Zustimmung zu `Files.ReadWrite` fehlt oder wurde abgelehnt.
  case consentMissing
  /// Kein Netz (der Datenordner ließ sich nicht erreichen).
  case offline
  /// Der Umzug ist gescheitert; der alte Datenort gilt weiter.
  case moveFailed
}

/// Schmale Sicht auf die Microsoft-Anmeldung, damit Tests Zustimmung und Ablehnung nachstellen können:
/// `MicrosoftAccount(signedInUsernameForTesting:)` aus 03 wirft bei jedem MSAL-Weg `.notConfigured`.
///
/// Swift-Hinweis: `extension MicrosoftAccount: DataLocationAccount {}` genügt, weil die Klasse die
/// geforderten Mitglieder schon hat (`private(set) var` erfüllt eine reine Lese-Anforderung).
@MainActor protocol DataLocationAccount: AnyObject {
  var signedInUsername: String? { get }
  var isSignedIn: Bool { get }
  func signIn(anchor: AuthPresentationAnchor) async throws
  func requestScopes(_ scopes: [String], anchor: AuthPresentationAnchor) async throws
}

extension MicrosoftAccount: DataLocationAccount {}

/// Hält den Container, den `DataStore` und die Abgleich-Dienste des gewählten Datenorts und wechselt
/// zur Laufzeit zwischen iCloud und OneDrive (FR-14, ADR-0012).
///
/// Genau ein `ModelContainer` ist zur Zeit aktiv. Ein Wechsel baut Container, Store und Dienste neu auf und
/// erhöht `generation`; `DataScopedRoot` zeichnet daraufhin alles darunter mit `.id(generation)` neu.
/// Scheitert ein Schritt, bevor `settings.location` gesetzt ist, bleibt alles beim alten Datenort. Beim Wechsel auf
/// iCloud gilt das für die Einstellungen und den OneDrive-Speicher; in den iCloud-Speicher sind die Datensätze dann
/// womöglich schon geschrieben (nach Kennung eingefügt, nichts gelöscht).
@MainActor @Observable final class DataLocationController {
  private(set) var location: DataLocation
  private(set) var container: ModelContainer
  private(set) var store: DataStore
  /// Nur bei `.oneDrive`.
  private(set) var folderSync: DataFolderSync?
  /// Steigt bei jedem Wechsel; die Oberfläche baut sich darauf neu auf.
  private(set) var generation: Int = 0
  private(set) var isMoving: Bool = false
  /// Nach dem letzten gelungenen Wechsel auf iCloud: Der letzte Abgleich mit OneDrive war gescheitert oder ließ
  /// Änderungen ausstehend. Die Daten sind vollständig in iCloud, im Datenordner fehlen sie aber; ein späteres
  /// Zurückwechseln auf OneDrive setzt auf den Ordnerstand zurück. Die Oberfläche kann darauf hinweisen.
  private(set) var lastSwitchLeftPendingChanges: Bool = false

  var dataFolder: DataFolder? { settings.dataFolder }

  @ObservationIgnored private let settings: DataLocationSettings
  @ObservationIgnored private let account: any DataLocationAccount
  @ObservationIgnored private let makeContainer: @MainActor (DataLocation) throws -> ModelContainer
  @ObservationIgnored private let makeRemote: @MainActor () -> any RemoteDataFolder
  @ObservationIgnored private let removeOneDriveStore: @MainActor () throws -> Void
  /// `false`: `makeContainer(.iCloud)` lieferte nur einen flüchtigen Speicher (keine iCloud-Kennung).
  @ObservationIgnored private let canUseICloud: @MainActor () -> Bool
  @ObservationIgnored private let ledgerStore: LedgerStore
  @ObservationIgnored private let deviceID: String
  /// Was dieses Gerät mit OneDrive abgleicht (iPhone: nur Stundenplan und Arbeitszeit, ADR-0025).
  @ObservationIgnored private let scope: SyncScope
  @ObservationIgnored private var trigger: SyncMergeTrigger?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "DataLocation")

  init(
    settings: DataLocationSettings = .init(), account: any DataLocationAccount,
    makeContainer: @escaping @MainActor (DataLocation) throws -> ModelContainer = {
      try ModelContainerFactory.makeContainer(for: $0)
    },
    makeRemote: @escaping @MainActor () -> any RemoteDataFolder,
    ledgerStore: LedgerStore = .init(), deviceID: String = DeviceIdentity.current(),
    removeOneDriveStore: @escaping @MainActor () throws -> Void = {
      try ModelContainerFactory.removeOneDriveStore()
    },
    removeICloudMirror: @MainActor () throws -> Void = { try ModelContainerFactory.removeICloudMirror() },
    canUseICloud: @escaping @MainActor () -> Bool = { ModelContainerFactory.isICloudStoreAvailable },
    scope: SyncScope? = nil
  ) throws {
    self.settings = settings
    self.account = account
    self.makeContainer = makeContainer
    self.makeRemote = makeRemote
    self.removeOneDriveStore = removeOneDriveStore
    self.canUseICloud = canUseICloud
    self.ledgerStore = ledgerStore
    self.deviceID = deviceID
    let scope = scope ?? .current
    self.scope = scope

    let initialLocation = settings.location
    // iPhone mit OneDrive: Der frühere iCloud-Spiegel enthält auch Klassenlisten und wird hier nicht mehr gebraucht
    // (ADR-0025, E2). Erst beim Start, weil die Datei während des Wechsels noch offen ist.
    if initialLocation == .oneDrive, scope != .full {
      do { try removeICloudMirror() } catch {
        Self.logger.error("iCloud-Spiegel nicht entfernt: \(LogSafeError.describe(error), privacy: .public)")
      }
    }
    // Kein Absturz, wenn sich der Speicher nicht öffnen lässt: Der Aufrufer zeigt eine Fehleransicht.
    let initialContainer = try makeContainer(initialLocation)
    let initialStore = DataStore(modelContext: initialContainer.mainContext)
    self.location = initialLocation
    self.container = initialContainer
    self.store = initialStore
    self.trigger = SyncMergeTrigger(store: initialStore)
    if initialLocation == .oneDrive {
      self.folderSync = DataFolderSync(
        store: initialStore, remote: makeRemote(), ledger: ledgerStore, scope: scope)
    }
  }

  // MARK: - Lebenszyklus

  /// Zusammenführen beim Start; bei OneDrive zusätzlich den Abgleich anlaufen lassen.
  func start() {
    trigger?.start()
    folderSync?.start()
  }

  func sceneDidBecomeActive() {
    trigger?.sceneDidBecomeActive()
    folderSync?.sceneDidBecomeActive()
  }

  func sceneDidEnterBackground() {
    folderSync?.sceneDidEnterBackground()
  }

  func networkDidBecomeAvailable() {
    folderSync?.networkDidBecomeAvailable()
  }

  // MARK: - Wechsel auf OneDrive

  /// Wechsel auf OneDrive: Zustimmung zu `Files.ReadWrite` (anchor), App-Ordner holen, `library.json` lesen
  /// oder anlegen, Umzug, Beitreten. Mit `expected` (Koppeln) wird vorher geprüft, ob der Datenordner der
  /// erwartete ist; bei einem anderen Urteil als `.ok` wird nichts geändert und das Urteil zurückgegeben.
  @discardableResult
  func switchToOneDrive(anchor: AuthPresentationAnchor, expected: PairingPayload? = nil) async throws
    -> PairingVerdict
  {
    guard !isMoving else { throw DataLocationError.moveFailed }
    isMoving = true
    defer { isMoving = false }
    do {
      return try await moveToOneDrive(anchor: anchor, expected: expected)
    } catch {
      Self.logger.error("Wechsel auf OneDrive gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      throw Self.map(error)
    }
  }

  private func moveToOneDrive(anchor: AuthPresentationAnchor, expected: PairingPayload?) async throws
    -> PairingVerdict
  {
    // 1. Anmeldung und Zustimmung
    if !account.isSignedIn {
      do { try await account.signIn(anchor: anchor) } catch { throw DataLocationError.notSignedIn }
    }
    do {
      try await account.requestScopes(MicrosoftAccount.dataLocationScopes, anchor: anchor)
    } catch {
      throw DataLocationError.consentMissing
    }

    // 2. App-Ordner und library.json
    let remote = makeRemote()
    let folder = try await remote.appFolder()
    var index = RemoteIndex(appFolderID: folder.folderItemID)
    index.apply(try await remote.listAll())
    var marker: LibraryMarker?
    if let file = index.file(at: RemoteLayout.libraryPath) {
      marker = try Self.decodeMarker(try await remote.download(itemID: file.itemID))
    }

    // 3. Koppeln: stimmt der Datenordner? Sonst nichts ändern.
    if let expected {
      let verdict = PairingVerifier.verify(
        expected, foundDriveID: folder.driveID, foundFolderItemID: folder.folderItemID, library: marker)
      guard verdict == .ok else { return verdict }
    } else if let marker, marker.formatVersion > RecordEnvelope.currentFormatVersion {
      return .needsNewerApp
    }

    // Schon auf OneDrive: der offene Container ist die OneDrive-Datei und darf nicht überschrieben werden.
    if location == .oneDrive {
      if let current = settings.dataFolder, current.driveID == folder.driveID,
        current.folderItemID == folder.folderItemID, current.libraryID == marker?.libraryID
      {
        await folderSync?.runCycle()
        return .ok
      }
      throw DataLocationError.moveFailed
    }

    // 4. Datenordner vorbereiten; fehlt library.json, wird sie angelegt.
    try await remote.ensureModelFolders()
    let library: LibraryMarker
    if let marker {
      library = marker
    } else {
      library = LibraryMarker(libraryID: UUID(), createdAt: Date())
      _ = try await remote.upload(try Self.encodeMarker(library), to: RemoteLayout.libraryPath, ifMatch: nil)
    }

    // 5. Umzug: alles aus dem aktuellen Container in den neuen OneDrive-Container. Mit kleinem Umfang (iPhone) bleibt
    //    der Rest in iCloud; dort holt ihn das iPad bei seinem eigenen Wechsel ab. Tritt das iPhone einem gefüllten
    //    Datenordner bei, bringt es nur Arbeitszeit-Einträge mit: Alles Übrige pflegen iPad und Mac, und ein alter
    //    iCloud-Stand brächte dort längst gelöschte Stunden zurück.
    let joinsLibrary = marker != nil
    let records = Self.inApplyOrder(try RecordCodec.exportAll(from: store.modelContext))
      .filter { record in
        let model = record.payload.model
        return scope == .full || (scope.contains(model) && (!joinsLibrary || model == .workTimeEntry))
      }
    let states = try records.map { try RecordCodec.state(of: $0) }
    try removeOneDriveStore()
    let newContainer = try makeContainer(.oneDrive)
    let newStore = DataStore(modelContext: newContainer.mainContext)
    try Self.apply(records, to: newStore)

    // 6. Ab hier gibt es kein Zurück mehr: nichts davon kann scheitern.
    ledgerStore.ledger = DataFolderJoin.ledger(
      local: states, deviceID: deviceID, appFolderID: folder.folderItemID)
    settings.dataFolder = DataFolder(
      driveID: folder.driveID, folderItemID: folder.folderItemID, libraryID: library.libraryID,
      accountUsername: account.signedInUsername ?? "")
    settings.location = .oneDrive

    stopServices()
    location = .oneDrive
    container = newContainer
    store = newStore
    let newTrigger = SyncMergeTrigger(store: newStore)
    trigger = newTrigger
    let sync = DataFolderSync(store: newStore, remote: remote, ledger: ledgerStore, scope: scope)
    folderSync = sync
    generation += 1

    newTrigger.start()
    // `start()` stößt selbst einen Durchgang an; unserer läuft zuerst und wird hier abgewartet.
    sync.start()
    await sync.runCycle()
    return .ok
  }

  // MARK: - Wechsel auf iCloud

  /// Nimmt die Daten mit zurück nach iCloud. Der Datenordner in OneDrive bleibt unberührt.
  /// Ist der letzte Abgleich gescheitert oder bleibt etwas ausstehend, gelingt der Wechsel trotzdem;
  /// `lastSwitchLeftPendingChanges` hält das fest.
  func switchToICloud() async throws {
    guard !isMoving else { throw DataLocationError.moveFailed }
    guard location == .oneDrive else { return }
    // Ohne iCloud-Kennung entstünde nur ein Speicher im Arbeitsspeicher: Die Daten wären beim nächsten Start fort.
    guard canUseICloud() else {
      Self.logger.error("Wechsel auf iCloud nicht möglich: kein iCloud-Container eingerichtet")
      throw DataLocationError.moveFailed
    }
    isMoving = true
    defer { isMoving = false }
    do {
      var leftPending = false
      if let sync = folderSync {
        // Ausstehende Änderungen noch hinaus; offline geht es trotzdem weiter (Hinweis im Status des Abgleichs).
        // `runCycle()` wartet auch einen schon laufenden Durchgang (Abfrage, Entprellung) samt Wiederholung ab.
        await sync.runCycle()
        // Gescheitert (offline, Anmeldung …) oder nicht alles geschrieben: Der Datenordner hinkt hinterher.
        leftPending =
          sync.status.phase != .idle || sync.status.pendingCount > 0
          || ledgerStore.ledger?.dirtyIDs.isEmpty == false
        // Danach darf der alte Abgleich nichts mehr schreiben: Ein später fertig werdender Durchgang legte
        // sonst das Buch nach `remove()` neu an und überschriebe beim Zurückwechseln das Buch des Beitritts.
        await sync.stopAndWait()
      }
      // Ab hier bis zum Ende kein `await` mehr: Nichts kann sich zwischen Auslesen und Umschalten drängen.

      let records = Self.inApplyOrder(try RecordCodec.exportAll(from: store.modelContext))
      let newContainer = try makeContainer(.iCloud)
      let newStore = DataStore(modelContext: newContainer.mainContext)
      try Self.apply(records, to: newStore)  // nach Kennung einfügen oder überschreiben, nichts löschen
      // Die Daten sind gespeichert; ein scheiterndes Zusammenführen lässt den Wechsel nicht scheitern (sonst bliebe
      // der Datenort OneDrive, obwohl der iCloud-Speicher schon verändert ist). Der `SyncMergeTrigger` führt beim
      // Start und nach jeder Fernänderung erneut zusammen.
      newStore.mergeDuplicatesLoggingFailure()

      ledgerStore.remove()
      settings.dataFolder = nil
      settings.location = .iCloud

      stopServices()
      location = .iCloud
      container = newContainer
      store = newStore
      folderSync = nil
      let newTrigger = SyncMergeTrigger(store: newStore)
      trigger = newTrigger
      lastSwitchLeftPendingChanges = leftPending
      generation += 1
      newTrigger.start()
    } catch {
      // Es bleibt bei OneDrive: den angehaltenen Abgleich wieder anlaufen lassen.
      if location == .oneDrive { folderSync?.start() }
      Self.logger.error("Wechsel auf iCloud gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      throw Self.map(error)
    }
  }

  // MARK: - Hilfen

  private func stopServices() {
    trigger?.stop()
    folderSync?.stop()
  }

  /// Eltern vor Kindern (`SyncModel.applyOrder`); die Reihenfolge innerhalb eines Modells bleibt.
  private static func inApplyOrder(_ records: [ExportedRecord]) -> [ExportedRecord] {
    var rank: [SyncModel: Int] = [:]
    for (position, model) in SyncModel.applyOrder.enumerated() { rank[model] = position }
    return records.enumerated().sorted { lhs, rhs in
      let left = rank[lhs.element.payload.model] ?? Int.max
      let right = rank[rhs.element.payload.model] ?? Int.max
      return left != right ? left < right : lhs.offset < rhs.offset
    }.map(\.element)
  }

  /// Schreibt alle Datensätze in einem Zug und speichert; scheitert einer, wird alles verworfen.
  private static func apply(_ records: [ExportedRecord], to store: DataStore) throws {
    try store.applyExternalChanges { context in
      for record in records {
        try RecordCodec.upsert(
          record.payload, id: record.id, attachmentData: record.attachmentData, into: context)
      }
    }
  }

  private static func encodeMarker(_ marker: LibraryMarker) throws -> Data {
    try DataFolderCoding.encodeMarker(marker)
  }

  /// Liest `library.json`; eine nicht lesbare Datei bricht den Wechsel ab (nichts wird überschrieben).
  private static func decodeMarker(_ data: Data) throws -> LibraryMarker {
    do {
      return try DataFolderCoding.decodeMarker(data)
    } catch {
      throw DataLocationError.moveFailed
    }
  }

  private static func map(_ error: Error) -> DataLocationError {
    if let known = error as? DataLocationError { return known }
    if let remote = error as? RemoteDataFolderError {
      switch remote {
      case .offline: return .offline
      case .signInRequired: return .consentMissing
      default: return .moveFailed
      }
    }
    return .moveFailed
  }
}
