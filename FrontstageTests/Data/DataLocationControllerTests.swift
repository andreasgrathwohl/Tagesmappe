import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// Attrappe der Anmeldung: Zustimmung und Ablehnung lassen sich nachstellen, ohne MSAL.
@MainActor private final class FakeDataLocationAccount: DataLocationAccount {
  var signedInUsername: String? = "max@example.com"
  var isSignedIn: Bool { signedInUsername != nil }
  /// Gesetzt: `requestScopes` wirft diesen Fehler (Zustimmung abgelehnt).
  var consentError: (any Error)?
  /// `nil`: Die Zustimmung liegt schon vor. Vorgabe: Sie fehlt.
  var silentError: (any Error)? = MicrosoftAccountError.interactionRequired
  private(set) var requestedScopes: [[String]] = []
  private(set) var signInScopes: [[String]] = []

  func signIn(anchor: AuthPresentationAnchor, scopes: [String]) async throws {
    signInScopes.append(scopes)
    signedInUsername = "max@example.com"
  }

  func accessToken(scopes: [String], forceRefresh: Bool) async throws -> String {
    if let silentError { throw silentError }
    return "test-token"
  }

  func requestScopes(_ scopes: [String], anchor: AuthPresentationAnchor) async throws {
    requestedScopes.append(scopes)
    if let consentError { throw consentError }
  }
}

/// Zählt Gerätesignale, ohne iCloud.
private actor FakeDeviceSignal: DeviceSignaling {
  private(set) var subscribeCount = 0
  private(set) var sendCount = 0
  func subscribe() async { subscribeCount += 1 }
  func send() async { sendCount += 1 }
}

@MainActor private func makeAnchor() -> AuthPresentationAnchor {
  #if os(iOS)
    UIViewController()
  #else
    NSViewController()
  #endif
}

/// Hält die Container der Testgeräte bis zum Ende des Testlaufs. Nach dem Wechsel auf OneDrive läuft der erste Durchgang im Hintergrund; endet
/// der Test vorher, arbeitete er sonst auf einem Kontext ohne Speicher, und SwiftData bricht den ganzen Prozess ab (Lauf 52959564652). In der
/// App lebt der Controller so lange wie sie selbst, und ein Wechsel wartet den Durchgang ab (`stopAndWait`).
@MainActor private var keptContainers: [ModelContainer] = []

@MainActor private func makeKeptContainer() throws -> ModelContainer {
  let container = try ModelContainerFactory.makeInMemoryContainer()
  keptContainers.append(container)
  return container
}

/// Ein Testgerät: In-Memory-Container je Datenort, eigene Einstellungen, eigenes Buch.
@MainActor private struct Device {
  let controller: DataLocationController
  let settings: DataLocationSettings
  let ledger: LedgerStore
  let account: FakeDataLocationAccount
}

@MainActor private func makeDevice(
  _ name: String, remote: any RemoteDataFolder, account: FakeDataLocationAccount = .init(),
  iCloudAvailable: Bool = true, scope: SyncScope = .full, signal: (any DeviceSignaling)? = nil,
  vault: DataVault = TestVault.plain
) -> Device {
  let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
  let settings = DataLocationSettings(defaults: defaults)
  let ledger = LedgerStore(
    fileURL: FileManager.default.temporaryDirectory.appending(path: "ledger-\(UUID().uuidString).json"))
  let controller = try! DataLocationController(
    settings: settings, account: account,
    makeContainer: { _ in try makeKeptContainer() },
    makeRemote: { remote }, ledgerStore: ledger, deviceID: name,
    removeOneDriveStore: {}, canUseICloud: { iCloudAvailable }, scope: scope, signal: signal,
    vault: vault)
  return Device(controller: controller, settings: settings, ledger: ledger, account: account)
}

/// Verliert die Verbindung, nachdem `library.json` gelesen ist.
private actor NoFoldersRemote: RemoteDataFolder {
  let inner: InMemoryRemoteDataFolder
  init(inner: InMemoryRemoteDataFolder) { self.inner = inner }
  func appFolder() async throws -> AppFolderInfo { try await inner.appFolder() }
  func delta(link: String?) async throws -> DeltaPage { try await inner.delta(link: link) }
  func listAll() async throws -> [RemoteItem] { try await inner.listAll() }
  func download(itemID: String) async throws -> Data { try await inner.download(itemID: itemID) }
  func upload(_ data: Data, to path: String, ifMatch: String?) async throws -> RemoteFile {
    try await inner.upload(data, to: path, ifMatch: ifMatch)
  }
  func delete(_ file: RemoteFile) async throws { try await inner.delete(file) }
  func ensureModelFolders() async throws { throw RemoteDataFolderError.offline }
}

@MainActor @Suite struct DataLocationControllerTests {
  let remote = InMemoryRemoteDataFolder()
  let di8b = LessonKey(date: tue17, schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 1)

  /// Stundenplan der Fixture B (Klasse 8b) und eine Zuordnung am Di 17.11.
  private func seed(_ device: Device, material: String = "Vokabeln.pdf") throws {
    for entry in fixtureB.entries { try device.controller.store.addEntry(entry) }
    try device.controller.store.assign(reference(material), to: di8b)
  }

  @Test("Datenspeicher nicht zu öffnen: Fehler statt Absturz (Review 2026-12-03)")
  func initThrowsWhenContainerCannotOpen() {
    struct OpenFailed: Error {}
    let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    #expect(throws: OpenFailed.self) {
      _ = try DataLocationController(
        settings: DataLocationSettings(defaults: defaults), account: FakeDataLocationAccount(),
        makeContainer: { _ in throw OpenFailed() },
        makeRemote: { InMemoryRemoteDataFolder() }, removeOneDriveStore: {})
    }
  }

  @Test("FR-14: Wechsel auf OneDrive nimmt alle Daten mit und schreibt sie in den Datenordner")
  func switchToOneDriveMovesAllData() async throws {
    let device = makeDevice("mac", remote: remote)
    try seed(device)
    let linkID = try #require(try device.controller.store.links(for: di8b).first).id

    let verdict = try await device.controller.switchToOneDrive(anchor: makeAnchor())

    #expect(verdict == .ok)
    #expect(device.controller.location == .oneDrive)
    #expect(device.controller.folderSync != nil)
    #expect(device.controller.generation == 1)
    #expect(!device.controller.isMoving)
    #expect(try device.controller.store.links(for: di8b).count == 1)
    #expect(device.settings.location == .oneDrive)
    #expect(device.settings.dataFolder?.folderItemID == InMemoryRemoteDataFolder.appFolderID)
    #expect(device.account.requestedScopes == [MicrosoftAccount.dataLocationScopes])
    let paths = await remote.paths
    #expect(paths.contains("MaterialLink/\(linkID.uuidString).json"))
    #expect(paths.contains(RemoteLayout.libraryPath))
  }

  @Test("Verschlüsselter Datenordner ohne Schlüssel: nichts ändert sich; mit dem Schlüssel aus dem Koppeln klappt es (NFR-5)")
  func sealedFolderNeedsKey() async throws {
    let mac = makeDevice("mac", remote: remote, vault: TestVault.sealing())
    try seed(mac)
    #expect(try await mac.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)
    let paths = await remote.paths
    let folder = try #require(mac.settings.dataFolder)

    let ipad = makeDevice("ipad", remote: remote)
    try ipad.controller.store.assign(reference("NurLokal.pdf"), to: di8b)
    let anchor = makeAnchor()
    await #expect(throws: DataLocationError.keyMissing) {
      _ = try await ipad.controller.switchToOneDrive(anchor: anchor)
    }
    #expect(ipad.controller.location == .iCloud)
    #expect(ipad.settings.dataFolder == nil)
    #expect(await remote.paths == paths)

    let payload = PairingPayload(
      dataLocation: .oneDrive, libraryID: folder.libraryID, driveID: folder.driveID, folderItemID: folder.folderItemID
    ).withSecret(TestVault.secret, now: .now)
    #expect(try await ipad.controller.switchToOneDrive(anchor: anchor, expected: payload) == .ok)
    let names = try ipad.controller.store.links(for: di8b).map(\.content.displayName)
    #expect(Set(names) == ["Vokabeln.pdf", "NurLokal.pdf"])
  }

  @Test("Bricht das Koppeln ab, bleibt der iCloud-Bestand unverschlüsselt: Eingeschaltet wird nur auf Tipp")
  func abortedPairingDoesNotTurnOn() async throws {
    let mac = makeDevice("mac", remote: remote, vault: TestVault.sealing())
    try seed(mac)
    let anchor = makeAnchor()
    #expect(try await mac.controller.switchToOneDrive(anchor: anchor) == .ok)
    let folder = try #require(mac.settings.dataFolder)
    let payload = PairingPayload(
      dataLocation: .oneDrive, libraryID: folder.libraryID, driveID: folder.driveID, folderItemID: folder.folderItemID
    ).withSecret(TestVault.secret, now: .now)

    let ipad = makeDevice("ipad", remote: NoFoldersRemote(inner: remote))
    await #expect(throws: DataLocationError.offline) {
      _ = try await ipad.controller.switchToOneDrive(anchor: anchor, expected: payload)
    }
    #expect(ipad.controller.location == .iCloud)
    #expect(!ipad.controller.store.vault.isSealing)
  }

  @Test("Verschlüsselter Datenordner: Der Wiederherstellungscode öffnet ihn, ein fremder nicht; bis dahin bleibt der eigene Bestand beschreibbar")
  func recoveryCodeOpensSealedFolder() async throws {
    let mac = makeDevice("mac", remote: remote, vault: TestVault.sealing())
    try seed(mac)
    let anchor = makeAnchor()
    #expect(try await mac.controller.switchToOneDrive(anchor: anchor) == .ok)

    let ipad = makeDevice("ipad", remote: remote)
    await #expect(throws: DataLocationError.keyMissing) {
      _ = try await ipad.controller.switchToOneDrive(anchor: anchor)
    }
    #expect(ipad.controller.encryption == .off)
    try ipad.controller.store.assign(reference("NurLokal.pdf"), to: di8b)

    #expect(throws: RecoveryCodeError.otherData) {
      try ipad.controller.enterRecoveryCode(TestVault.otherSecret.code)
    }
    #expect(ipad.controller.encryption == .off)
    try ipad.controller.enterRecoveryCode(TestVault.secret.code)
    #expect(ipad.controller.encryption == .on(isIncomplete: false))
    #expect(try await ipad.controller.switchToOneDrive(anchor: anchor) == .ok)
    let names = try ipad.controller.store.links(for: di8b).map(\.content.displayName)
    #expect(Set(names) == ["Vokabeln.pdf", "NurLokal.pdf"])
  }

  @Test("Einschalten: Schlüssel abgelegt, Bestand umgestellt, Fortschritt bis 1; ohne Schlüssel zu fremden Daten geht es nicht (FR-29)")
  func turnOnEncryption() async throws {
    let device = makeDevice("mac", remote: remote)
    try seed(device)
    #expect(device.controller.encryption == .off)
    #expect(device.controller.activeSecret == nil)
    var last = 0.0
    try await device.controller.turnOnEncryption(with: TestVault.secret) { last = $0 }
    #expect(last == 1)
    #expect(device.controller.encryption == .on(isIncomplete: false))
    #expect(device.controller.activeSecret == TestVault.secret)
    #expect(try device.controller.store.unsealedRecordCount() == 0)
    #expect(try device.controller.store.links(for: di8b).map(\.content.displayName) == ["Vokabeln.pdf"])

    let locked = makeDevice("ipad", remote: remote)
    locked.controller.store.vault.noteMissing([AESContentSealer(secret: TestVault.secret).keyID])
    await #expect(throws: DataLocationError.keyMissing) {
      try await locked.controller.turnOnEncryption(with: TestVault.otherSecret) { _ in }
    }
    locked.controller.refreshEncryption()
    #expect(locked.controller.encryption == .keyMissing)
  }

  @Test("Unlesbare Datensätze: Der Umzug bricht vor der ersten Änderung am Datenordner ab (NFR-5)")
  func unreadableRecordsStopTheMove() async throws {
    let device = makeDevice("mac", remote: remote, vault: TestVault.sealing())
    try seed(device)
    device.controller.store.modelContext.vault = TestVault.plain
    let anchor = makeAnchor()
    await #expect(throws: DataLocationError.keyMissing) {
      _ = try await device.controller.switchToOneDrive(anchor: anchor)
    }
    #expect(device.controller.location == .iCloud)
    #expect(await remote.paths.isEmpty)
  }

  @Test("iPhone: Der Wechsel auf OneDrive nimmt nur Stundenplan und Arbeitszeit mit (FR-20.10)")
  func moveWithWorkTimeScopeLeavesMaterialOut() async throws {
    let device = makeDevice("iphone", remote: remote, scope: .workTime)
    try seed(device)
    let linkID = try #require(try device.controller.store.links(for: di8b).first).id

    let verdict = try await device.controller.switchToOneDrive(anchor: makeAnchor())

    #expect(verdict == .ok)
    #expect(try device.controller.store.links(for: di8b).isEmpty)
    #expect(try device.controller.store.timetable() != nil)
    #expect(device.ledger.ledger?.entries[linkID] == nil)
    let paths = await remote.paths
    #expect(paths.contains { $0.hasPrefix("TimetableEntry/") })
    #expect(!paths.contains { $0.hasPrefix("MaterialLink/") })
  }

  @Test("iPhone: Der Beitritt zu einem gefüllten Datenordner bringt nur Arbeitszeit-Einträge mit (ADR-0025)")
  func joinWithWorkTimeScopeBringsOnlyEntries() async throws {
    let ipad = makeDevice("ipad", remote: remote)
    #expect(try await ipad.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)
    // Alter iCloud-Stand am iPhone: Stunden, die es im Datenordner nicht (mehr) gibt.
    let phone = makeDevice("iphone", remote: remote, scope: .workTime)
    try seed(phone)
    let start = Date(timeIntervalSince1970: 1_796_000_000)
    let entry = WorkTimeEntry(
      start: start, end: start.addingTimeInterval(3600), activity: .grading, createdAt: start)
    try phone.controller.store.saveWorkTimeEntry(entry)

    #expect(try await phone.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)

    #expect(try phone.controller.store.workTimeEntries().map(\.id) == [entry.id])
    let paths = await remote.paths
    #expect(!paths.contains { $0.hasPrefix("TimetableEntry/") })
    #expect(paths.contains("WorkTimeEntry/\(entry.id.uuidString).json"))
  }

  @Test("Nur das iPhone entfernt beim Start mit OneDrive den iCloud-Spiegel (ADR-0025)")
  func removesICloudMirrorOnlyOnPhone() throws {
    func removals(_ location: DataLocation, _ scope: SyncScope) throws -> Int {
      let settings = DataLocationSettings(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
      settings.location = location
      var count = 0
      _ = try DataLocationController(
        settings: settings, account: FakeDataLocationAccount(),
        makeContainer: { _ in try makeKeptContainer() },
        makeRemote: { InMemoryRemoteDataFolder() }, removeOneDriveStore: {},
        removeICloudMirror: { count += 1 }, scope: scope)
      return count
    }
    #expect(try removals(.oneDrive, .workTime) == 1)
    #expect(try removals(.oneDrive, .full) == 0)
    #expect(try removals(.iCloud, .workTime) == 0)
  }

  @Test("FR-14.1: library.json mit Millisekunden im Datenordner lässt sich beitreten")
  func joiningFolderWithMillisecondMarkerWorks() async throws {
    let libraryID = UUID()
    let json = Data(
      """
      {"createdAt":"2026-11-14T10:00:00.123Z","formatVersion":1,"libraryID":"\(libraryID.uuidString)"}
      """.utf8)
    _ = try await remote.upload(json, to: RemoteLayout.libraryPath, ifMatch: nil)
    let device = makeDevice("ipad", remote: remote)
    try seed(device)

    let verdict = try await device.controller.switchToOneDrive(anchor: makeAnchor())

    #expect(verdict == .ok)
    #expect(device.settings.dataFolder?.libraryID == libraryID)
  }

  @Test("Review Focus 5: Beitreten – Stand im Datenordner gewinnt, nur lokal Vorhandenes kommt dazu")
  func joiningFilledFolderKeepsFolderState() async throws {
    let mac = makeDevice("mac", remote: remote)
    try seed(mac)
    // Das iPad hat denselben Bestand (gleiche Kennungen), ändert aber einen Namen und legt eine Zuordnung an.
    let ipad = makeDevice("ipad", remote: remote)
    let copy = try RecordCodec.exportAll(from: mac.controller.store.modelContext)
    try ipad.controller.store.applyExternalChanges { context in
      for record in copy {
        try RecordCodec.upsert(
          record.payload, id: record.id, attachmentData: record.attachmentData, into: context)
      }
    }
    let localLink = try #require(try ipad.controller.store.links(for: di8b).first)
    localLink.displayName = "Lokal.pdf"
    try ipad.controller.store.saveAndBump()
    try ipad.controller.store.assign(reference("NurLokal.pdf"), to: di8b)

    _ = try await mac.controller.switchToOneDrive(anchor: makeAnchor())
    _ = try await ipad.controller.switchToOneDrive(anchor: makeAnchor())

    let names = try ipad.controller.store.links(for: di8b).map(\.displayName)
    #expect(Set(names) == ["Vokabeln.pdf", "NurLokal.pdf"])
    #expect(names.count == 2)
  }

  @Test("Wechsel zurück auf iCloud übernimmt die Daten, der Datenordner bleibt unberührt")
  func switchToICloudKeepsFolderFiles() async throws {
    let device = makeDevice("mac", remote: remote)
    try seed(device)
    _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())
    let pathsBefore = await remote.paths

    try await device.controller.switchToICloud()

    #expect(device.controller.location == .iCloud)
    #expect(device.controller.folderSync == nil)
    #expect(device.controller.generation == 2)
    #expect(try device.controller.store.links(for: di8b).map(\.displayName) == ["Vokabeln.pdf"])
    #expect(device.settings.location == .iCloud)
    #expect(device.settings.dataFolder == nil)
    #expect(device.ledger.ledger == nil)
    #expect(await remote.paths == pathsBefore)
    #expect(!device.controller.lastSwitchLeftPendingChanges)
  }

  @Test("Wechsel auf iCloud ohne Netz: alle Daten kommen mit, der Hinweis auf Ausstehendes bleibt")
  func switchToICloudOfflineFlagsPendingChanges() async throws {
    let device = makeDevice("mac", remote: remote)
    try seed(device)
    _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())
    try device.controller.store.assign(reference("Arbeitsblatt.pdf"), to: di8b)
    await remote.failNextCalls(with: .offline)

    try await device.controller.switchToICloud()

    #expect(device.controller.location == .iCloud)
    #expect(device.controller.lastSwitchLeftPendingChanges)
    let names = try device.controller.store.links(for: di8b).map(\.displayName)
    #expect(Set(names) == ["Vokabeln.pdf", "Arbeitsblatt.pdf"])
    #expect(device.ledger.ledger == nil)
  }

  @Test("Ohne iCloud-Container: Wechsel auf iCloud bricht ab, statt in einen flüchtigen Speicher umzuziehen")
  func switchToICloudWithoutContainerFails() async throws {
    let device = makeDevice("mac", remote: remote, iCloudAvailable: false)
    try seed(device)
    _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())

    do {
      try await device.controller.switchToICloud()
      Issue.record("Der Wechsel hätte scheitern müssen")
    } catch {
      #expect(error as? DataLocationError == .moveFailed)
    }

    #expect(device.controller.location == .oneDrive)
    #expect(device.controller.folderSync != nil)
    #expect(!device.controller.isMoving)
    #expect(device.settings.location == .oneDrive)
    #expect(device.ledger.ledger != nil)
    #expect(try device.controller.store.links(for: di8b).count == 1)
  }

  @Test("Review Focus 5: Wechsel auf iCloud wartet den laufenden Abgleich ab; das Buch bleibt entfernt")
  func switchToICloudWaitsForRunningCycle() async throws {
    let gated = GatedRemoteDataFolder(remote)
    let device = makeDevice("mac", remote: gated)
    try seed(device)
    _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())
    let oldSync = try #require(device.controller.folderSync)

    // Ein Durchgang im Hintergrund hängt mitten im Lauf, als der Wechsel beginnt.
    await gated.closeGate()
    let waitingBefore = await gated.waitingCount
    device.controller.networkDidBecomeAvailable()
    var tries = 0
    while await gated.waitingCount == waitingBefore, tries < 500 {
      tries += 1
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(await gated.waitingCount > waitingBefore)

    let switching = Task { try await device.controller.switchToICloud() }
    try await Task.sleep(for: .milliseconds(50))
    #expect(device.controller.location == .oneDrive)  // wartet noch auf den Durchgang

    await gated.openGate()
    try await switching.value
    // Ein übrig gebliebener Durchgang hätte jetzt noch Zeit, das Buch neu anzulegen.
    try await Task.sleep(for: .milliseconds(100))

    #expect(device.controller.location == .iCloud)
    #expect(device.ledger.ledger == nil)
    let cycles = oldSync.cycleCount
    await oldSync.runCycle()
    #expect(oldSync.cycleCount == cycles)
  }

  @Test("Erste Kopplung: genau eine Anfrage bei Microsoft, mit allen Berechtigungen (Rückmeldung 2026-12-30)")
  func firstConnectionAsksOnce() async throws {
    let account = FakeDataLocationAccount()
    account.signedInUsername = nil
    let device = makeDevice("iphone", remote: remote, account: account)

    #expect(try await device.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)

    #expect(account.signInScopes == [["Files.Read", "Files.ReadWrite"]])
    #expect(account.requestedScopes.isEmpty)
  }

  @Test("Schon zugestimmt: Der Wechsel zeigt keine Microsoft-Seite")
  func existingConsentAsksNothing() async throws {
    let account = FakeDataLocationAccount()
    account.silentError = nil
    let device = makeDevice("iphone", remote: remote, account: account)

    #expect(try await device.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)

    #expect(account.signInScopes.isEmpty)
    #expect(account.requestedScopes.isEmpty)
  }

  @Test("Ohne Netz meldet der Wechsel „offline“ statt fehlender Zustimmung")
  func offlineIsNotMissingConsent() async throws {
    let account = FakeDataLocationAccount()
    account.silentError = MicrosoftAccountError.offline
    let device = makeDevice("iphone", remote: remote, account: account)
    let anchor = makeAnchor()

    await #expect(throws: DataLocationError.offline) {
      _ = try await device.controller.switchToOneDrive(anchor: anchor)
    }
    #expect(account.requestedScopes.isEmpty)
  }

  @Test("OneDrive: Eine gestartete Erfassung weckt die anderen Geräte, eine Zuordnung nicht (ADR-0027)")
  func workTimeSendsSignal() async throws {
    let signal = FakeDeviceSignal()
    let device = makeDevice("iphone", remote: remote, signal: signal)
    #expect(try await device.controller.switchToOneDrive(anchor: makeAnchor()) == .ok)

    try device.controller.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await device.controller.flushAfterIntent()
    #expect(await signal.sendCount == 0)

    try device.controller.store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: .now)
    await device.controller.flushAfterIntent()
    #expect(await signal.sendCount == 1)
    #expect(await signal.subscribeCount == 1)
  }

  @Test("Zustimmung abgelehnt → Datenort bleibt iCloud, nichts geändert")
  func consentDeniedKeepsLocation() async throws {
    let account = FakeDataLocationAccount()
    account.consentError = MicrosoftAccountError.cancelled
    let device = makeDevice("mac", remote: remote, account: account)
    try seed(device)

    do {
      _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())
      Issue.record("Der Wechsel hätte scheitern müssen")
    } catch {
      #expect(error as? DataLocationError == .consentMissing)
    }

    #expect(device.controller.location == .iCloud)
    #expect(device.controller.generation == 0)
    #expect(!device.controller.isMoving)
    #expect(device.settings.location == .iCloud)
    #expect(device.settings.dataFolder == nil)
    #expect(try device.controller.store.links(for: di8b).count == 1)
    #expect(await remote.paths.isEmpty)
  }

  @Test("Kennung und Anlagezeit bleiben beim Umzug erhalten")
  func moveKeepsIDsAndCreatedAt() async throws {
    let device = makeDevice("mac", remote: remote)
    try seed(device)
    let link = try #require(try device.controller.store.links(for: di8b).first)
    let id = link.id
    let created = Date(timeIntervalSince1970: 1_700_000_000)
    link.createdAt = created
    try device.controller.store.saveAndBump()

    _ = try await device.controller.switchToOneDrive(anchor: makeAnchor())

    let moved = try #require(try device.controller.store.links(for: di8b).first)
    #expect(moved.id == id)
    #expect(moved.createdAt == created)
  }
}
