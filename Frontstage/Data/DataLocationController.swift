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
  /// Der Datenordner oder der eigene Bestand ist verschlüsselt, und dieses Gerät hat den Schlüssel nicht.
  case keyMissing
}

/// Schmale Sicht auf die Microsoft-Anmeldung, damit Tests Zustimmung und Ablehnung nachstellen können:
/// `MicrosoftAccount(signedInUsernameForTesting:)` aus 03 wirft bei jedem MSAL-Weg `.notConfigured`.
///
/// Swift-Hinweis: `extension MicrosoftAccount: DataLocationAccount {}` genügt, weil die Klasse die
/// geforderten Mitglieder schon hat (`private(set) var` erfüllt eine reine Lese-Anforderung).
@MainActor protocol DataLocationAccount: AnyObject {
  var signedInUsername: String? { get }
  var isSignedIn: Bool { get }
  func signIn(anchor: AuthPresentationAnchor, scopes: [String]) async throws
  /// Still, ohne Oberfläche; wirft, wenn die Zustimmung zu `scopes` fehlt.
  func accessToken(scopes: [String], forceRefresh: Bool) async throws -> String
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

  /// Stand der Verschlüsselung (NFR-5). Der `DataVault` ist nicht beobachtbar; `refreshEncryption()` zieht nach.
  private(set) var encryption: EncryptionState = .off
  /// Schlüssel eines Datenordners, dem dieses Gerät ohne ihn nicht beitreten konnte. Bewusst kein fehlender Schlüssel des eigenen
  /// Bestands: Der ist lesbar und bleibt beschreibbar.
  private(set) var folderKey: DataKeyID?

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
  /// Weckt die anderen Geräte nach einer geänderten Arbeitszeit (ADR-0027); nur bei OneDrive gebraucht, iCloud meldet
  /// Änderungen selbst.
  @ObservationIgnored private let signal: (any DeviceSignaling)?
  @ObservationIgnored private var signalTask: Task<Void, Never>?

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
    scope: SyncScope? = nil, signal: (any DeviceSignaling)? = nil, vault: DataVault = .shared
  ) throws {
    self.settings = settings
    self.signal = signal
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
    // Der frühere Speicher von OneDrive ist nach dem Wechsel auf iCloud nur noch eine lesbare Kopie; ein neuer Wechsel legt ihn neu an.
    if initialLocation == .iCloud, vault.isSealing {
      do { try removeOneDriveStore() } catch {
        Self.logger.error("Früherer Speicher nicht entfernt: \(LogSafeError.describe(error), privacy: .public)")
      }
    }
    // Kein Absturz, wenn sich der Speicher nicht öffnen lässt: Der Aufrufer zeigt eine Fehleransicht.
    let initialContainer = try makeContainer(initialLocation)
    let initialStore = DataStore(modelContext: initialContainer.mainContext, vault: vault)
    self.location = initialLocation
    self.container = initialContainer
    self.store = initialStore
    self.trigger = SyncMergeTrigger(store: initialStore)
    if initialLocation == .oneDrive {
      self.folderSync = makeFolderSync(store: initialStore, remote: makeRemote())
    }
  }

  private func makeFolderSync(store: DataStore, remote: any RemoteDataFolder) -> DataFolderSync {
    let sync = DataFolderSync(
      store: store, remote: remote, ledger: ledgerStore, scope: scope, fastPollInterval: Self.fastPollInterval)
    sync.onWorkTimeWritten = { [weak self] in self?.sendSignal() }
    return sync
  }

  /// Abfrage, solange die App offen ist (ADR-0027). Eine Abfrage ohne Neues ist eine einzige kleine Anfrage.
  static let fastPollInterval: Duration = .seconds(5)

  private func sendSignal() {
    guard let signal else { return }
    signalTask = BackgroundWork.run("work-time-signal") { await signal.send() }
  }

  private func listenForSignals() {
    guard location == .oneDrive, let signal else { return }
    Task { await signal.subscribe() }
  }

  // MARK: - Lebenszyklus

  /// Zusammenführen beim Start; bei OneDrive zusätzlich den Abgleich anlaufen lassen.
  func start() {
    trigger?.start()
    folderSync?.start()
    listenForSignals()
    refreshEncryption()
  }

  /// Ein anderes Gerät hat etwas geändert (stille Mitteilung). `true`, wenn Neues ankam.
  func remoteSignalReceived() async -> Bool {
    if let folderSync { return await folderSync.remoteSignalReceived() }
    // iCloud lädt nach derselben Mitteilung selbst; iOS darf die App erst danach wieder anhalten.
    try? await Task.sleep(for: .seconds(8))
    trigger?.sceneDidBecomeActive()
    return true
  }

  /// Vor einem Stopp aus Widget, Siri oder Live-Aktivität: Hat ein anderes Gerät inzwischen etwas geändert?
  func refreshBeforeIntent() async { await folderSync?.pull(atMost: .seconds(2)) }

  /// Danach: gleich hochladen und melden. Nach dem Intent hält iOS die App an; mehr als drei Sekunden wartet der Knopf
  /// nicht, der Rest läuft im Hintergrund zu Ende.
  func flushAfterIntent() async {
    guard let folderSync else { return }
    let work = BackgroundWork.run("work-time-upload") { [weak self] in
      await folderSync.flush()
      await self?.signalTask?.value
    }
    await BackgroundWork.wait(for: work, atMost: .seconds(3))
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
      let verdict = try await moveToOneDrive(anchor: anchor, expected: expected)
      if verdict == .ok {
        folderKey = nil
        if expected?.secret != nil { keysDidChange() } else { refreshEncryption() }
      }
      return verdict
    } catch {
      Self.logger.error("Wechsel auf OneDrive gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      throw Self.map(error)
    }
  }

  private func moveToOneDrive(anchor: AuthPresentationAnchor, expected: PairingPayload?) async throws
    -> PairingVerdict
  {
    // 1. Anmeldung und Zustimmung
    try await authorize(anchor: anchor)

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

    // Der Schlüssel kommt mit dem Koppeln, über den iCloud-Schlüsselbund oder als Wiederherstellungscode. Er wird vor den eigenen
    // eingereiht: Im Datenordner schreiben alle Geräte mit dem Schlüssel des Ordners.
    let vault = store.vault
    // Abgelegt wird er erst unmittelbar vor dem Umzug: Bräche das Koppeln vorher ab, verschlüsselte dieses Gerät sonst seinen
    // iCloud-Bestand, ohne dass jemand eingeschaltet hat.
    let pairedKeyID = expected?.secret.map { AESContentSealer(secret: $0).keyID }
    if let keyID = marker?.keyID, keyID != pairedKeyID, !vault.keyIDs.contains(keyID) {
      vault.reload()
      guard vault.keyIDs.contains(keyID) else {
        folderKey = keyID
        throw DataLocationError.keyMissing
      }
    }

    // Schon auf OneDrive: der offene Container ist die OneDrive-Datei und darf nicht überschrieben werden.
    if location == .oneDrive {
      if let current = settings.dataFolder, current.driveID == folder.driveID,
        current.folderItemID == folder.folderItemID, current.libraryID == marker?.libraryID
      {
        if let secret = expected?.secret { try vault.adopt(secret) }
        await folderSync?.runCycle()
        return .ok
      }
      throw DataLocationError.moveFailed
    }

    // Vor der ersten Änderung am Datenordner.
    try requireReadableRecords(in: store.modelContext, orSealedBy: pairedKeyID)

    // 4. Datenordner vorbereiten; fehlt library.json, wird sie angelegt.
    try await remote.ensureModelFolders()
    let library: LibraryMarker
    if let marker {
      library = marker
    } else {
      var created = LibraryMarker(libraryID: UUID(), createdAt: Date())
      if let active = vault.ring.activeKeyID { created.markSealed(with: active) }
      library = created
      _ = try await remote.upload(try Self.encodeMarker(library), to: RemoteLayout.libraryPath, ifMatch: nil)
    }

    // 5. Umzug: alles aus dem aktuellen Container in den neuen OneDrive-Container. Mit kleinem Umfang (iPhone) bleibt
    //    der Rest in iCloud; dort holt ihn das iPad bei seinem eigenen Wechsel ab. Tritt das iPhone einem gefüllten
    //    Datenordner bei, bringt es nur Arbeitszeit-Einträge mit: Alles Übrige pflegen iPad und Mac, und ein alter
    //    iCloud-Stand brächte dort längst gelöschte Stunden zurück.
    let joinsLibrary = marker != nil
    // Ab hier kein `await` mehr bis nach dem Umschalten.
    if let secret = expected?.secret { try vault.adopt(secret) }
    let records = Self.inApplyOrder(try RecordCodec.exportAll(from: store.modelContext))
      .filter { record in
        let model = record.payload.model
        return scope == .full || (scope.contains(model) && (!joinsLibrary || model == .workTimeEntry))
      }
    let states = try records.map { try RecordCodec.state(of: $0) }
    try removeOneDriveStore()
    let newContainer = try makeContainer(.oneDrive)
    let newStore = DataStore(modelContext: newContainer.mainContext, vault: vault)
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
    let sync = makeFolderSync(store: newStore, remote: remote)
    folderSync = sync
    generation += 1

    newTrigger.start()
    listenForSignals()
    // `start()` stößt selbst einen Durchgang an; unserer läuft zuerst und wird hier abgewartet.
    sync.start()
    await sync.runCycle()
    return .ok
  }

  /// Fragt höchstens einmal bei Microsoft nach. Bis v0.1.9 folgten Anmeldung und Zustimmung als zwei Anfragen direkt
  /// aufeinander; die zweite scheiterte in der Authenticator-App oft, und beim nächsten Versuch war erneut zuzustimmen.
  private func authorize(anchor: AuthPresentationAnchor) async throws {
    let scopes = MicrosoftAccount.dataLocationScopes
    guard account.isSignedIn else {
      do {
        try await account.signIn(anchor: anchor, scopes: MicrosoftAccount.scopes + scopes)
      } catch MicrosoftAccountError.offline {
        throw DataLocationError.offline
      } catch {
        throw DataLocationError.notSignedIn
      }
      return
    }
    // Schon zugestimmt (früher oder an einem anderen Gerät): keine weitere Seite zeigen.
    if try await hasAccess(to: scopes) { return }
    do {
      try await account.requestScopes(scopes, anchor: anchor)
    } catch {
      // Die Authenticator-App kann einen Fehler melden, obwohl die Zustimmung schon gespeichert ist.
      guard try await hasAccess(to: scopes) else { throw DataLocationError.consentMissing }
    }
  }

  private func hasAccess(to scopes: [String]) async throws -> Bool {
    do {
      // Frisch vom Server: Ein gespeichertes Token kann er längst ablehnen, etwa nach einem Passwortwechsel.
      _ = try await account.accessToken(scopes: scopes, forceRefresh: true)
      return true
    } catch MicrosoftAccountError.offline {
      throw DataLocationError.offline
    } catch {
      return false
    }
  }

  // MARK: - Wechsel auf iCloud

  /// Nimmt die Daten mit zurück nach iCloud. Der Datenordner in OneDrive bleibt unberührt.
  /// Ist der letzte Abgleich gescheitert oder bleibt etwas ausstehend, gelingt der Wechsel trotzdem;
  /// `lastSwitchLeftPendingChanges` hält das fest.
  ///
  /// `secret`: Schlüssel des iCloud-Bestands aus dem Koppeln. Er wird erst abgelegt, wenn feststeht, dass der Wechsel gelingt; vorher
  /// schriebe der Abgleich den Datenordner damit um.
  func switchToICloud(with secret: RecoverySecret? = nil) async throws {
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

      try requireReadableRecords(in: store.modelContext)
      let records = Self.inApplyOrder(try RecordCodec.exportAll(from: store.modelContext))
      let newContainer = try makeContainer(.iCloud)
      let newStore = DataStore(modelContext: newContainer.mainContext, vault: store.vault)
      // Der iCloud-Spiegel kann inzwischen Verschlüsseltes enthalten; ohne Schlüssel überschriebe der Umzug womöglich Neueres.
      try requireReadableRecords(
        in: newStore.modelContext, orSealedBy: secret.map { AESContentSealer(secret: $0).keyID })
      if let secret { try store.vault.adopt(secret) }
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
      refreshEncryption()
    } catch {
      // Es bleibt bei OneDrive: den angehaltenen Abgleich wieder anlaufen lassen.
      if location == .oneDrive { folderSync?.start() }
      Self.logger.error("Wechsel auf iCloud gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      throw Self.map(error)
    }
  }

  // MARK: - Schlüssel

  /// Ein Schlüssel ist dazugekommen (eingeschaltet, Code eingegeben, Schlüsselbund): neu lesen, umstellen, abgleichen.
  func keysDidChange() {
    store.noteRemoteChange()
    trigger?.sceneDidBecomeActive()
    folderSync?.sceneDidBecomeActive()
    refreshEncryption()
  }

  /// Billig genug für jede Änderung am Bestand: liest nur den Zustand des `DataVault`.
  func refreshEncryption() {
    var state = store.vault.encryptionState
    #if DEBUG
      if DebugLaunch.encryption == .missing { state = .keyMissing }
    #endif
    if encryption != state { encryption = state }
  }

  /// Der iCloud-Schlüsselbund meldet neue Schlüssel nicht. `true`, wenn seit dem letzten Lesen einer dazugekommen ist.
  @discardableResult
  func lookForKey() -> Bool {
    guard store.vault.reload() else { return false }
    keysDidChange()
    return true
  }

  /// Schaltet die Verschlüsselung ein (FR-29) und stellt den Bestand um. `secret` ist `nil`, wenn der Schlüssel schon da ist.
  func turnOnEncryption(with secret: RecoverySecret?, progress: @MainActor (Double) -> Void) async throws {
    let store = self.store
    // Neben einem fehlenden Schlüssel entstünde ein zweiter Bestand.
    guard !isMoving, store.vault.encryptionState != .keyMissing else { throw DataLocationError.keyMissing }
    if let secret {
      if !store.vault.isSealing { try store.vault.add(secret) }
      // Ein anderes Gerät war schneller: Der gezeigte Code öffnete nichts. Das Blatt zeigt den, der gilt.
      if store.vault.ring.activeKeyID != AESContentSealer(secret: secret).keyID {
        guard let active = activeSecret else { throw DataLocationError.keyMissing }
        throw EncryptionSetupError.replaced(by: active)
      }
    }
    refreshEncryption()
    do { try await store.sealEverything(progress: progress) } catch {
      Self.logger.error("Umstellung unvollständig: \(LogSafeError.describe(error), privacy: .public)")
      throw error
    }
    keysDidChange()
  }

  /// Wiederherstellungscode von Hand (FR-29.1).
  func enterRecoveryCode(_ code: String) throws(RecoveryCodeError) {
    try store.vault.unlock(with: code, folderKey: folderKey)
    folderKey = nil
    keysDidChange()
  }

  /// Für Koppeln und Anzeige des Codes; `nil`, solange nicht eingeschaltet oder der Schlüsselbund nicht lesbar ist.
  var activeSecret: RecoverySecret? { try? store.vault.activeSecret() }

  func adoptPairedKey(_ secret: RecoverySecret) throws {
    try store.vault.adopt(secret)
    keysDidChange()
  }

  // MARK: - Hilfen

  /// Ein Umzug nähme unlesbare Datensätze nicht mit; sie gingen verloren.
  /// `key`: Schlüssel, der gleich dazukommt; was nur seinetwegen unlesbar ist, zählt nicht.
  private func requireReadableRecords(in context: ModelContext, orSealedBy key: DataKeyID? = nil) throws {
    guard try !RecordCodec.unreadableIDs(in: context).isEmpty else { return }
    guard let key, store.vault.missingKeys == [key] else { throw DataLocationError.keyMissing }
  }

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
    if error is DataVaultError { return .keyMissing }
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
