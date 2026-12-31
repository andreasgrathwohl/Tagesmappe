import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

/// Steuerbare Uhr, von beiden Testgeräten geteilt.
@MainActor private final class TestClock {
  var date = Date(timeIntervalSince1970: 1_800_000_000)
  func advance(_ seconds: TimeInterval = 10) { date = date.addingTimeInterval(seconds) }
}

/// Ein Testgerät: eigener In-Memory-Speicher, eigenes Buch, eigene Geräte-Kennung.
@MainActor private struct Device {
  let store: DataStore
  let sync: DataFolderSync
  let ledger: LedgerStore
}

@MainActor private func makeDevice(
  _ name: String, remote: any RemoteDataFolder, clock: TestClock, scope: SyncScope = .full,
  saveDebounce: Duration = .milliseconds(20), fastPollInterval: Duration? = nil, vault: DataVault = TestVault.standard
) throws -> Device {
  let store = try makeStore(vault: vault)
  let fileURL = FileManager.default.temporaryDirectory.appending(path: "ledger-\(UUID().uuidString).json")
  let ledger = LedgerStore(fileURL: fileURL)
  ledger.ledger = SyncLedger(deviceID: name, appFolderID: InMemoryRemoteDataFolder.appFolderID)
  let sync = DataFolderSync(
    store: store, remote: remote, ledger: ledger, scope: scope, now: { clock.date },
    saveDebounce: saveDebounce, pollInterval: .seconds(3600), fastPollInterval: fastPollInterval)
  return Device(store: store, sync: sync, ledger: ledger)
}

/// Reicht alles an den gemeinsamen Datenordner weiter und führt vor dem ersten Hochladen eine Aktion aus –
/// so entsteht ein Wettlauf, den ein einzelnes Gerät nicht herstellen kann.
private actor HookedRemote: RemoteDataFolder {
  private let inner: InMemoryRemoteDataFolder
  private var beforeUpload: (@Sendable () async -> Void)?

  init(_ inner: InMemoryRemoteDataFolder) { self.inner = inner }

  func runBeforeNextUpload(_ action: @escaping @Sendable () async -> Void) { beforeUpload = action }

  func appFolder() async throws -> AppFolderInfo { try await inner.appFolder() }
  func delta(link: String?) async throws -> DeltaPage { try await inner.delta(link: link) }
  func listAll() async throws -> [RemoteItem] { try await inner.listAll() }
  func download(itemID: String) async throws -> Data { try await inner.download(itemID: itemID) }
  func upload(_ data: Data, to path: String, ifMatch: String?) async throws -> RemoteFile {
    if let action = beforeUpload {
      beforeUpload = nil
      await action()
    }
    return try await inner.upload(data, to: path, ifMatch: ifMatch)
  }
  func delete(_ file: RemoteFile) async throws { try await inner.delete(file) }
  func ensureModelFolders() async throws { try await inner.ensureModelFolders() }
}

/// Reicht alles an den Datenordner weiter; das Hochladen auf `failingPath` scheitert dauerhaft mit `error`
/// (etwa 400 oder 423 „gesperrt“), bis `failUploads(to: nil, …)` es wieder freigibt.
private actor PathFailingRemote: RemoteDataFolder {
  private let inner: InMemoryRemoteDataFolder
  private var failingPath: String?
  private var error: RemoteDataFolderError = .server(400)

  init(_ inner: InMemoryRemoteDataFolder) { self.inner = inner }

  func failUploads(to path: String?, with error: RemoteDataFolderError) {
    failingPath = path
    self.error = error
  }

  func appFolder() async throws -> AppFolderInfo { try await inner.appFolder() }
  func delta(link: String?) async throws -> DeltaPage { try await inner.delta(link: link) }
  func listAll() async throws -> [RemoteItem] { try await inner.listAll() }
  func download(itemID: String) async throws -> Data { try await inner.download(itemID: itemID) }
  func upload(_ data: Data, to path: String, ifMatch: String?) async throws -> RemoteFile {
    if path == failingPath { throw error }
    return try await inner.upload(data, to: path, ifMatch: ifMatch)
  }
  func delete(_ file: RemoteFile) async throws { try await inner.delete(file) }
  func ensureModelFolders() async throws { try await inner.ensureModelFolders() }
}

/// Merker, den eine Aufgabe auf dem Hauptakteur setzen darf (eine gefangene `var` dürfte sie nicht ändern).
@MainActor private final class Flag {
  var isSet = false
}

@MainActor @Suite struct DataFolderSyncTests {
  let remote = InMemoryRemoteDataFolder()
  private let clock = TestClock()
  let di8b = LessonKey(date: tue17, schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 1)

  private func device(_ name: String) throws -> Device {
    try makeDevice(name, remote: remote, clock: clock)
  }

  /// Wartet, bis die Bedingung gilt (höchstens `timeout`).
  ///
  /// Swift-Hinweis: Die Bedingung ist `@MainActor`, weil sie Zustand des Hauptakteurs liest. Ein schlichtes
  /// `() async -> Bool` liefe als nicht isolierte Funktion woanders, und der Aufruf vom Hauptakteur aus
  /// gälte unter Swift 6 als mögliches Datenrennen.
  private func waitUntil(
    timeout: Duration = .seconds(5), _ condition: @MainActor () async -> Bool
  ) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
      if await condition() { return true }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
  }

  private func syncBoth(_ first: Device, _ second: Device) async {
    clock.advance()
    await first.sync.runCycle()
    clock.advance()
    await second.sync.runCycle()
  }

  @Test("AK-43 (Daten): Zuordnung am Mac erscheint nach einem Durchgang am iPad")
  func linkTravelsBetweenDevices() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await syncBoth(mac, ipad)
    #expect(try ipad.store.links(for: di8b).map(\.content.displayName) == ["Vokabeln.pdf"])
    #expect(mac.sync.status.phase == .idle)
    #expect(mac.sync.status.pendingCount == 0)
  }

  @Test("iPhone: Material wird weder geladen noch entfernt, Arbeitszeit kommt an (FR-20.10)")
  func workTimeScopeIgnoresExcludedFiles() async throws {
    let ipad = try device("ipad")
    let phone = try makeDevice("iphone", remote: remote, clock: clock, scope: .workTime)
    try ipad.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let linkID = try #require(try ipad.store.links(for: di8b).first).id
    let entryID = try ipad.store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: clock.date)
    await syncBoth(ipad, phone)
    #expect(try phone.store.links(for: di8b).isEmpty)
    #expect(try phone.store.runningWorkTimeEntry()?.id == entryID)
    #expect(phone.ledger.ledger?.entries[linkID] == nil)
    // Stoppen am iPhone und ein weiterer voller Durchgang lassen das Material in Ruhe.
    try phone.store.stopWork(at: clock.date.addingTimeInterval(600))
    await syncBoth(phone, ipad)
    await syncBoth(phone, ipad)
    #expect(try ipad.store.runningWorkTimeEntry() == nil)
    #expect(try ipad.store.links(for: di8b).count == 1)
    let stored = try #require(await remote.content(at: RemoteLayout.recordPath(model: .materialLink, id: linkID)))
    #expect(try !DataFolderCoding.decode(stored, ring: TestVault.standard.ring).deleted)
  }

  @Test("iPhone: Vorhandenes Material wird nicht hochgeladen (FR-20.10)")
  func workTimeScopeDoesNotUploadExcludedRecords() async throws {
    let phone = try makeDevice("iphone", remote: remote, clock: clock, scope: .workTime)
    try phone.store.assign(reference("Vokabeln.pdf"), to: di8b)
    _ = try phone.store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: clock.date)
    await phone.sync.runCycle()
    let paths = await remote.paths
    #expect(paths.contains { $0.hasPrefix("WorkTimeEntry/") })
    #expect(!paths.contains { $0.hasPrefix("MaterialLink/") })
    #expect(phone.sync.status.pendingCount == 0)
  }

  @Test("AK-43 (Daten): Stiftnotiz (Ersatz im Datenort) samt Zeichnung kommt an")
  func penNoteWithDrawingTravels() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let link = try #require(try mac.store.links(for: di8b).first)
    try mac.store.savePenNote(
      for: link, pageIndex: 0, drawingData: Data([1, 2, 3]), pageWidth: 595, pageHeight: 842)
    await syncBoth(mac, ipad)
    let ipadLink = try #require(try ipad.store.link(id: link.id))
    let note = try #require(try ipad.store.penNote(for: ipadLink, pageIndex: 0))
    #expect(note.drawing == Data([1, 2, 3]))
  }

  @Test("Löschen erreicht das andere Gerät als Löschmarke")
  func deletionTravelsAsTombstone() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let link = try #require(try mac.store.links(for: di8b).first)
    let id = link.id
    await syncBoth(mac, ipad)
    #expect(try ipad.store.links(for: di8b).count == 1)

    try mac.store.removeLink(link)
    await syncBoth(mac, ipad)
    #expect(try ipad.store.links(for: di8b).isEmpty)
    let stored = try #require(await remote.content(at: RemoteLayout.recordPath(model: .materialLink, id: id)))
    #expect(try DataFolderCoding.decode(stored, ring: TestVault.standard.ring).deleted)
  }

  // MARK: Verschlüsselung (NFR-5, ADR-0031)

  /// Beispielwerte, die nach der Umstellung nirgends mehr lesbar stehen dürfen.
  private static let secrets = ["Vokabeln", "Max Mustermann", "Lesestrategien"]

  /// Kein Wert aus `secrets` und keine Zeichnung im Klartext; Rückgabe: die Pfade mit Fund.
  private func readablePaths(drawing: Data) async -> [String] {
    var found: [String] = []
    for path in await remote.paths {
      guard let data = await remote.content(at: path) else { continue }
      if Self.secrets.contains(where: { data.range(of: Data($0.utf8)) != nil }) || data.range(of: drawing) != nil {
        found.append(path)
      }
    }
    return found
  }

  private func seedPlain(_ device: Device, drawing: Data) throws {
    try device.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let link = try #require(try device.store.links(for: di8b).first)
    try device.store.savePenNote(for: link, pageIndex: 0, drawingData: drawing, pageWidth: 595, pageHeight: 842)
    try device.store.setLessonInfo(LessonInfo(topic: "Lesestrategien"), for: di8b)
    let student = StudentRecord()
    device.store.modelContext.insert(student)
    student.content.displayName = "Max Mustermann"
    try device.store.saveAndBump()
  }

  private func uploadMarker() async throws {
    let marker = LibraryMarker(libraryID: UUID(), createdAt: clock.date)
    _ = try await remote.upload(try DataFolderCoding.encodeMarker(marker), to: RemoteLayout.libraryPath, ifMatch: nil)
  }

  @Test("Einschalten: Der Datenordner enthält danach keinen Klartext; Zeitpunkt und Gerät bleiben, das zweite Gerät liest alles")
  func sealingRewritesWholeFolder() async throws {
    let drawing = Data("Zeichnung mit genug Bytes".utf8)
    let vault = TestVault.plain
    let mac = try makeDevice("mac", remote: remote, clock: clock, vault: vault)
    try await uploadMarker()
    try seedPlain(mac, drawing: drawing)
    clock.advance()
    await mac.sync.runCycle()
    #expect(await !readablePaths(drawing: drawing).isEmpty)
    let id = try #require(try mac.store.links(for: di8b).first).id
    let path = RemoteLayout.recordPath(model: .materialLink, id: id)
    let before = try DataFolderCoding.decode(try #require(await remote.content(at: path)))

    // Eine frühere Fassung der Zeichnung, wie sie nach jeder Änderung liegen bleibt.
    let noteLink = try #require(try mac.store.links(for: di8b).first)
    let note = try #require(try mac.store.penNote(for: noteLink, pageIndex: 0))
    let oldPath = RemoteLayout.attachmentPath(model: .penNote, id: note.id, field: "drawing", hash: "0123456789abcdef")
    _ = try await remote.upload(drawing, to: oldPath, ifMatch: nil)

    try vault.add(TestVault.secret)
    while try mac.store.sealRemaining() > 0 {}
    clock.advance()
    await mac.sync.runCycle()
    clock.advance()
    await mac.sync.runCycle()

    #expect(await remote.content(at: oldPath) == nil)
    #expect(await readablePaths(drawing: drawing) == [])
    #expect(mac.sync.status.phase == .idle)
    let after = try DataFolderCoding.decode(try #require(await remote.content(at: path)), ring: vault.ring)
    #expect(after.isSealed)
    #expect(after.updatedAt == before.updatedAt)
    #expect(after.deviceID == before.deviceID)
    #expect(after.payload == before.payload)
    let marker = try DataFolderCoding.decodeMarker(try #require(await remote.content(at: RemoteLayout.libraryPath)))
    #expect(marker.isSealed)
    #expect(marker.keyID == vault.ring.activeKeyID)

    // Fertig heißt fertig: Ein weiterer Durchgang schreibt nichts mehr.
    let uploads = await remote.uploadCount
    clock.advance()
    await mac.sync.runCycle()
    #expect(await remote.uploadCount == uploads)

    let ipad = try makeDevice("ipad", remote: remote, clock: clock, vault: TestVault.sealing())
    clock.advance()
    await ipad.sync.runCycle()
    let link = try #require(try ipad.store.links(for: di8b).first)
    #expect(link.content.displayName == "Vokabeln.pdf")
    #expect(try ipad.store.penNote(for: link, pageIndex: 0)?.drawing == drawing)
    // Lesen allein schreibt den Ordner nicht um.
    #expect(await remote.uploadCount == uploads)
  }

  @Test("Gerät ohne Schlüssel schreibt nichts in den verschlüsselten Datenordner und holt es mit dem Schlüssel nach")
  func deviceWithoutKeyWritesNothing() async throws {
    let mac = try makeDevice("mac", remote: remote, clock: clock, vault: TestVault.sealing())
    try await uploadMarker()
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    clock.advance()
    await mac.sync.runCycle()

    let vault = TestVault.plain
    let ipad = try makeDevice("ipad", remote: remote, clock: clock, vault: vault)
    try ipad.store.setLessonInfo(LessonInfo(topic: "Lesestrategien"), for: di8b)
    let uploads = await remote.uploadCount
    clock.advance()
    await ipad.sync.runCycle()
    #expect(await remote.uploadCount == uploads)
    #expect(ipad.sync.status.phase == .failed)
    #expect(!vault.missingKeys.isEmpty)
    #expect(try ipad.store.links(for: di8b).isEmpty)

    try vault.adopt(TestVault.secret)
    while try ipad.store.sealRemaining() > 0 {}
    clock.advance()
    await ipad.sync.runCycle()
    #expect(ipad.sync.status.phase == .idle)
    #expect(try ipad.store.links(for: di8b).count == 1)
    #expect(await readablePaths(drawing: Data("fehlt".utf8)) == [])
    clock.advance()
    await mac.sync.runCycle()
    #expect(try mac.store.lessonInfo(for: di8b).topic == "Lesestrategien")
  }

  @Test("Zwei Geräte schalten zugleich ein: Mit beiden Schlüsseln schreibt der ältere alles neu")
  func olderKeyWinsInFolder() async throws {
    let vault = DataVault(keys: InMemoryDataKeyStore([
      StoredDataKey(secret: TestVault.otherSecret, createdAt: Date(timeIntervalSince1970: 200))
    ]))
    let mac = try makeDevice("mac", remote: remote, clock: clock, vault: vault)
    try await uploadMarker()
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    clock.advance()
    await mac.sync.runCycle()

    try vault.add(TestVault.secret, createdAt: Date(timeIntervalSince1970: 100))
    while try mac.store.sealRemaining() > 0 {}
    clock.advance()
    await mac.sync.runCycle()
    clock.advance()
    await mac.sync.runCycle()

    let ipad = try makeDevice("ipad", remote: remote, clock: clock, vault: TestVault.sealing())
    clock.advance()
    await ipad.sync.runCycle()
    #expect(ipad.sync.status.phase == .idle)
    #expect(try ipad.store.links(for: di8b).count == 1)
  }

  @Test("Übernommene Stände werden nicht zurückgeschrieben")
  func appliedStateIsNotEchoed() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    clock.advance()
    await mac.sync.runCycle()
    let uploadsAfterMac = await remote.uploadCount
    clock.advance()
    await ipad.sync.runCycle()
    clock.advance()
    await ipad.sync.runCycle()
    #expect(await remote.uploadCount == uploadsAfterMac)
    #expect(ipad.sync.status.pendingCount == 0)
  }

  @Test("Speichern löst nach der Entprellzeit das Schreiben aus")
  func saveTriggersWrite() async throws {
    let mac = try device("mac")
    mac.sync.start()
    defer { mac.sync.stop() }
    let started = await waitUntil { mac.sync.cycleCount >= 1 && mac.sync.status.phase == .idle }
    #expect(started)

    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let written = await waitUntil { await remote.paths.contains { $0.hasPrefix("MaterialLink/") } }
    #expect(written)
  }

  @Test("Doppelter Ausfall von zwei Geräten wird nach dem Abgleich eins")
  func duplicatesMergeAfterSync() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    try ipad.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await syncBoth(mac, ipad)
    await syncBoth(mac, ipad)
    #expect(try mac.store.links(for: di8b).count == 1)
    #expect(try ipad.store.links(for: di8b).count == 1)
  }

  @Test("Review Focus 1: Anmeldung nötig → Änderungen bleiben ausstehend, nach Anmeldung geschrieben")
  func signInRequiredKeepsChangesPending() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await remote.failNextCalls(with: .signInRequired)
    clock.advance()
    await mac.sync.runCycle()
    #expect(mac.sync.status.phase == .signInRequired)
    #expect(mac.sync.status.pendingCount > 0)
    #expect(await remote.paths.isEmpty)

    await syncBoth(mac, ipad)
    #expect(mac.sync.status.phase == .idle)
    #expect(try ipad.store.links(for: di8b).count == 1)
  }

  @Test("Review Focus 1: offline → Status offline, nichts verloren")
  func offlineKeepsChangesPending() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await remote.failNextCalls(with: .offline)
    clock.advance()
    await mac.sync.runCycle()
    #expect(mac.sync.status.phase == .offline)
    #expect(mac.sync.status.pendingCount > 0)

    await syncBoth(mac, ipad)
    #expect(try ipad.store.links(for: di8b).count == 1)
  }

  @Test("Review Focus 2: 412 → kein Überschreiben, nächster Durchgang entscheidet nach Zeitpunkt")
  func preconditionFailedRereadsInsteadOfOverwriting() async throws {
    let mac = try device("mac")
    let hooked = HookedRemote(remote)
    let ipad = try makeDevice("ipad", remote: hooked, clock: clock)

    try mac.store.setLessonInfo(LessonInfo(topic: "alt"), for: di8b)
    await syncBoth(mac, ipad)
    #expect(try ipad.store.lessonInfo(for: di8b).topic == "alt")

    // iPad und Mac ändern je für sich; der Mac schreibt, nachdem das iPad seinen Stand gelesen hat.
    clock.advance()
    try ipad.store.setLessonInfo(LessonInfo(topic: "iPad"), for: di8b)
    try mac.store.setLessonInfo(LessonInfo(topic: "Mac"), for: di8b)
    let macClock = clock
    await hooked.runBeforeNextUpload {
      await MainActor.run {
        macClock.advance()
      }
      await mac.sync.runCycle()
    }
    clock.advance()
    await ipad.sync.runCycle()

    // Der spätere Stand (Mac) gewinnt am iPad; das iPad hat ihn nicht überschrieben.
    #expect(try ipad.store.lessonInfo(for: di8b).topic == "Mac")
    let path = RemoteLayout.recordPath(model: .lessonInfo, id: try #require(try lessonInfoID(mac)))
    let stored = try #require(await remote.content(at: path))
    #expect(try DataFolderCoding.decode(stored, ring: TestVault.standard.ring).deviceID == "mac")
  }

  private func lessonInfoID(_ device: Device) throws -> UUID? {
    try device.store.modelContext.fetch(FetchDescriptor<LessonInfoRecord>()).first?.id
  }

  @Test("Review Focus 3: nach 410 wird nichts doppelt gelesen und nichts gelöscht")
  func resyncAfterGoneReadsNothingTwice() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await syncBoth(mac, ipad)
    let downloads = await remote.downloadCount
    let paths = await remote.paths

    await remote.expireDeltaLinks()
    clock.advance()
    await ipad.sync.runCycle()
    #expect(await remote.downloadCount == downloads)
    #expect(await remote.paths == paths)
    #expect(try ipad.store.links(for: di8b).count == 1)
    #expect(ipad.sync.status.phase == .idle)
  }

  @Test("Ohne Delta (Q-33): Auflisten liefert dasselbe Ergebnis")
  func listFallbackSyncs() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    clock.advance()
    await mac.sync.runCycle()
    await remote.failNextCalls(with: .server(501))
    clock.advance()
    await ipad.sync.runCycle()
    #expect(try ipad.store.links(for: di8b).map(\.content.displayName) == ["Vokabeln.pdf"])
    #expect(ipad.sync.status.phase == .idle)
  }

  @Test("Zweiter gleichzeitiger Aufruf läuft danach, nicht parallel")
  func cyclesDoNotOverlap() async throws {
    let mac = try device("mac")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    async let first: Void = mac.sync.runCycle()
    async let second: Void = mac.sync.runCycle()
    _ = await (first, second)
    #expect(mac.sync.cycleCount == 2)
    #expect(mac.sync.status.phase == .idle)
  }

  @Test("runCycle wartet einen laufenden Durchgang samt Wiederholung ab")
  func runCycleAwaitsRunningCycle() async throws {
    let gated = GatedRemoteDataFolder(remote)
    let mac = try makeDevice("mac", remote: gated, clock: clock)
    await gated.closeGate()
    let first = Task { await mac.sync.runCycle() }
    #expect(await waitUntil { await gated.waitingCount >= 1 })

    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let returned = Flag()
    let second = Task {
      await mac.sync.runCycle()
      returned.isSet = true
    }
    try await Task.sleep(for: .milliseconds(50))
    #expect(!returned.isSet)

    await gated.openGate()
    await second.value
    await first.value
    #expect(returned.isSet)
    #expect(mac.sync.cycleCount == 2)
    #expect(await remote.paths.contains { $0.hasPrefix("MaterialLink/") })
  }

  @Test("Review Focus 5: Nach stop() schreibt ein laufender Durchgang weder Buch noch Datenordner")
  func stoppedCycleWritesNothing() async throws {
    let gated = GatedRemoteDataFolder(remote)
    let mac = try makeDevice("mac", remote: gated, clock: clock)
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    await gated.closeGate()
    let running = Task { await mac.sync.runCycle() }
    #expect(await waitUntil { await gated.waitingCount >= 1 })

    // Wie beim Wechsel des Datenorts: anhalten, Buch entfernen – dann erst kommt der Durchgang weiter.
    mac.sync.stop()
    mac.ledger.remove()
    await gated.openGate()
    await running.value
    await mac.sync.stopAndWait()

    #expect(mac.ledger.ledger == nil)
    #expect(await remote.paths.isEmpty)
    // Ein späterer Auslöser startet keinen Durchgang mehr.
    let cycles = mac.sync.cycleCount
    await mac.sync.runCycle()
    #expect(mac.sync.cycleCount == cycles)
  }

  @Test("Abfrage im Hintergrund lässt den Stand stehen, runCycle zeigt den Abgleich")
  func backgroundCycleKeepsSummary() async throws {
    let gated = GatedRemoteDataFolder(remote)
    let mac = try makeDevice("mac", remote: gated, clock: clock)
    await mac.sync.runCycle()
    #expect(mac.sync.status.phase == .idle)

    await gated.closeGate()
    mac.sync.networkDidBecomeAvailable()
    #expect(await waitUntil { await gated.waitingCount >= 1 })
    #expect(mac.sync.status.phase == .idle)
    await gated.openGate()
    // `cycleCount` steigt schon zu Beginn eines Durchgangs, und der Status bleibt dabei ruhig: Erst
    // `!isRunning` zeigt das Ende. Sonst fängt das wieder geschlossene Tor den Hintergrund-Durchgang noch
    // einmal, und `runCycle()` hängt sich nur als Wiederholung an ihn an.
    #expect(await waitUntil { mac.sync.cycleCount == 2 && !mac.sync.isRunning })
    #expect(mac.sync.status.phase == .idle)

    await gated.closeGate()
    let visible = Task { await mac.sync.runCycle() }
    #expect(await waitUntil { await gated.waitingCount >= 2 })
    #expect(mac.sync.status.phase == .syncing)
    await gated.openGate()
    await visible.value
    #expect(mac.sync.status.phase == .idle)
  }

  @Test("Abfrage im Hintergrund lässt einen Fehlerstand stehen, bis ein Durchgang gelingt")
  func backgroundCycleKeepsErrorState() async throws {
    let gated = GatedRemoteDataFolder(remote)
    let mac = try makeDevice("mac", remote: gated, clock: clock)
    await remote.failNextCalls(with: .offline)
    await mac.sync.runCycle()
    #expect(mac.sync.status.phase == .offline)

    await gated.closeGate()
    mac.sync.networkDidBecomeAvailable()
    #expect(await waitUntil { await gated.waitingCount >= 1 })
    #expect(mac.sync.status.phase == .offline)
    await gated.openGate()
    #expect(await waitUntil { mac.sync.cycleCount == 2 && !mac.sync.isRunning })
    #expect(mac.sync.status.phase == .idle)
  }

  @Test("Im Datenordner verschwundene Datei wird beim nächsten Schreiben neu angelegt")
  func vanishedRecordFileIsRecreated() async throws {
    let mac = try device("mac")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let link = try #require(try mac.store.links(for: di8b).first)
    let path = RemoteLayout.recordPath(model: .materialLink, id: link.id)
    clock.advance()
    await mac.sync.runCycle()
    // Ein zweiter Durchgang sieht die eigene Datei im Delta; danach kennt das Bild des Ordners sie.
    clock.advance()
    await mac.sync.runCycle()
    #expect(await remote.content(at: path) != nil)
    #expect(mac.ledger.ledger?.seenETags[path] != nil)

    // Anderswo entfernt (z. B. im Browser); danach ändert der Mac den Datensatz.
    try await remote.delete(RemoteFile(path: path, itemID: "", eTag: "", size: 0, lastModified: .now))
    clock.advance()
    await mac.sync.runCycle()  // liest die Löschung: das eTag wird vergessen
    #expect(mac.ledger.ledger?.seenETags[path] == nil)

    link.content.displayName = "Neu.pdf"
    try mac.store.saveAndBump()
    clock.advance()
    await mac.sync.runCycle()

    let stored = try #require(await remote.content(at: path))
    #expect(try DataFolderCoding.decode(stored, ring: TestVault.standard.ring).payload != nil)
    #expect(mac.sync.status.phase == .idle)
    #expect(mac.sync.status.pendingCount == 0)
  }

  @Test("Veraltetes eTag einer fehlenden Datei blockiert das Schreiben nicht")
  func staleETagOfMissingFileDoesNotBlock() async throws {
    let mac = try device("mac")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    let link = try #require(try mac.store.links(for: di8b).first)
    let path = RemoteLayout.recordPath(model: .materialLink, id: link.id)
    clock.advance()
    await mac.sync.runCycle()
    try await remote.delete(RemoteFile(path: path, itemID: "", eTag: "", size: 0, lastModified: .now))
    clock.advance()
    await mac.sync.runCycle()  // liest die Löschung

    // Buch aus einer Zeit, in der Löschungen das eTag noch nicht vergaßen.
    var ledger = try #require(mac.ledger.ledger)
    ledger.seenETags[path] = "\"stale\""
    mac.ledger.ledger = ledger
    link.content.displayName = "Neu.pdf"
    try mac.store.saveAndBump()
    clock.advance()
    await mac.sync.runCycle()

    #expect(await remote.content(at: path) != nil)
    #expect(mac.sync.status.pendingCount == 0)
    #expect(mac.sync.status.phase == .idle)
  }

  @Test("Fehler beim Entfernen entschiedener Dateien lassen den Durchgang gelingen")
  func deleteFailuresDoNotFailCycle() async throws {
    for error in [RemoteDataFolderError.server(403), .throttled(retryAfter: nil)] {
      let shared = InMemoryRemoteDataFolder()
      let gated = GatedRemoteDataFolder(shared)
      await gated.failDeletes(with: error)
      let copyPath = "MaterialLink/\(UUID().uuidString)-copy.bin"
      _ = try await shared.upload(Data([1]), to: copyPath, ifMatch: nil)
      let mac = try makeDevice("mac", remote: gated, clock: clock)
      try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
      clock.advance()
      await mac.sync.runCycle()

      #expect(mac.sync.status.phase == .idle)
      #expect(mac.sync.status.pendingCount == 0)
      #expect(mac.ledger.ledger?.lastSuccessfulSync != nil)
      #expect(await shared.paths.contains(copyPath))
    }
  }

  @Test("revision steigt nach übernommenen Änderungen")
  func revisionBumpsOnApply() async throws {
    let mac = try device("mac"), ipad = try device("ipad")
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    clock.advance()
    await mac.sync.runCycle()
    let before = ipad.store.revision
    clock.advance()
    await ipad.sync.runCycle()
    #expect(ipad.store.revision > before)
  }

  @Test("Q-53: Erster Durchgang nach dem Versionswechsel übernimmt Schlüsselfelder aus dem Buch, ohne neu zu schreiben")
  func absorbsExtrasOnFirstCycleAfterSchemaBump() async throws {
    let mac = try device("mac")
    let planID = try mac.store.createCoursePlan(
      CoursePlanKey(subject: Subject("Englisch"), gradeLevel: GradeLevel(8)!, startYear: 2026))
    let ka = Assessment(
      id: UUID(), monday: nil, day: nil, kind: .classTest, title: "KA 1",
      updatedAt: Date(timeIntervalSince1970: 0))
    try mac.store.saveAssessment(ka, planID: planID)
    clock.advance()
    await mac.sync.runCycle()
    #expect(mac.ledger.ledger?.schemaVersion == FrontstageSchema.currentVersionNumber)
    let uploads = await remote.uploadCount

    // Buch wie unter Version 1: ohne Schemaversion, die Schlüsselfelder als Zusatzfelder des zuletzt gelesenen
    // Dateistands (eine neuere App hatte sie geschrieben, die alte kannte sie nicht).
    var ledger = try #require(mac.ledger.ledger)
    ledger.schemaVersion = nil
    var entry = try #require(ledger.entries[ka.id])
    entry.extraPayloadFields = Data(
      #"{"gradingFormatRaw":"whole","gradingMaxQuarterPoints":160,"gradingSchemeRaw":"ihk","gradingStepRaw":2,"gradingThresholdsText":"9200;8100;6700;5000;3000"}"#
        .utf8)
    ledger.entries[ka.id] = entry
    mac.ledger.ledger = ledger

    clock.advance()
    await mac.sync.runCycle()

    let key = try #require(GradingKey.standard(maxQuarterPoints: 160))
    let stored = try #require(try mac.store.coursePlan(id: planID)?.assessments.first)
    #expect(stored.gradingKey == key)
    #expect(mac.ledger.ledger?.schemaVersion == FrontstageSchema.currentVersionNumber)
    #expect(mac.ledger.ledger?.entries[ka.id]?.extraPayloadFields == nil)
    // Übernommen ist der zuletzt gelesene Dateistand: nichts davon gilt als lokale Änderung.
    #expect(await remote.uploadCount == uploads)
    #expect(mac.sync.status.pendingCount == 0)
    #expect(mac.sync.status.phase == .idle)
  }

  @Test("Ein dauerhaft scheiternder Datensatz (400, 423) hält das Schreiben der übrigen nicht auf")
  func failingRecordDoesNotBlockOthers() async throws {
    for code in [400, 423] {
      let shared = InMemoryRemoteDataFolder()
      let failing = PathFailingRemote(shared)
      let mac = try makeDevice("mac", remote: failing, clock: clock)
      try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
      try mac.store.assign(reference("Arbeitsblatt.pdf"), to: di8b)
      let links = try mac.store.links(for: di8b)
      let blocked = try #require(links.first { $0.content.displayName == "Vokabeln.pdf" })
      let other = try #require(links.first { $0.content.displayName == "Arbeitsblatt.pdf" })
      let blockedPath = RemoteLayout.recordPath(model: .materialLink, id: blocked.id)
      await failing.failUploads(to: blockedPath, with: .server(code))

      clock.advance()
      await mac.sync.runCycle()

      #expect(await shared.content(at: RemoteLayout.recordPath(model: .materialLink, id: other.id)) != nil)
      #expect(await shared.content(at: blockedPath) == nil)
      #expect(mac.sync.status.phase == .idle)
      #expect(mac.sync.status.pendingCount >= 1)
      #expect(mac.ledger.ledger?.dirtyIDs.contains(blocked.id) == true)
      #expect(mac.ledger.ledger?.dirtyIDs.contains(other.id) == false)

      // Ist die Störung vorbei, holt der nächste Durchgang den Datensatz nach.
      await failing.failUploads(to: nil, with: .server(code))
      clock.advance()
      await mac.sync.runCycle()
      #expect(await shared.content(at: blockedPath) != nil)
      #expect(mac.sync.status.pendingCount == 0)
    }
  }

  @Test("Scheiterndes Zusammenführen hält das Schreiben nicht auf; der Status meldet den Fehler")
  func mergeFailureStillWrites() async throws {
    struct MergeFailed: Error {}
    let store = try makeStore()
    let ledger = LedgerStore(
      fileURL: FileManager.default.temporaryDirectory.appending(path: "ledger-\(UUID().uuidString).json"))
    ledger.ledger = SyncLedger(deviceID: "mac", appFolderID: InMemoryRemoteDataFolder.appFolderID)
    let sync = DataFolderSync(
      store: store, remote: remote, ledger: ledger, now: { clock.date },
      saveDebounce: .milliseconds(20), pollInterval: .seconds(3600),
      mergeDuplicates: { _ in throw MergeFailed() })
    try store.assign(reference("Vokabeln.pdf"), to: di8b)
    let id = try #require(try store.links(for: di8b).first).id

    clock.advance()
    await sync.runCycle()

    #expect(await remote.content(at: RemoteLayout.recordPath(model: .materialLink, id: id)) != nil)
    #expect(sync.status.phase == .failed)
    #expect(sync.status.pendingCount == 0)
    #expect(ledger.ledger?.lastSuccessfulSync != nil)
  }

  @Test("Neustart nach stop(): Änderungen aus der Zeit dazwischen werden geschrieben")
  func restartAfterStopWritesChangesMadeWhileStopped() async throws {
    let mac = try device("mac")
    mac.sync.start()
    #expect(await waitUntil { mac.sync.cycleCount >= 1 && !mac.sync.isRunning })
    await mac.sync.stopAndWait()

    // Ohne Beobachter: Dieses Speichern sammelt der Abgleich nicht.
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)
    mac.sync.start()
    defer { mac.sync.stop() }

    let written = await waitUntil { await remote.paths.contains { $0.hasPrefix("MaterialLink/") } }
    #expect(written)
  }

  @Test("Start und Stopp gehen ohne Entprellzeit in den Datenordner (AK-145)")
  func workTimeIsWrittenAtOnce() async throws {
    let phone = try makeDevice("iphone", remote: remote, clock: clock, scope: .workTime, saveDebounce: .seconds(30))
    phone.sync.start()
    #expect(await waitUntil { phone.sync.cycleCount == 1 && !phone.sync.isRunning })
    var signals = 0
    phone.sync.onWorkTimeWritten = { signals += 1 }

    let id = try phone.store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: clock.date)

    let path = RemoteLayout.recordPath(model: .workTimeEntry, id: id)
    #expect(await waitUntil { await remote.content(at: path) != nil && signals == 1 })
    phone.sync.stop()
  }

  @Test("Ein Signal bringt Start, Änderung und Stopp des anderen Geräts; das Übernehmen löst keins aus (ADR-0027)")
  func signalBringsRunningEntry() async throws {
    let mac = try device("mac"), phone = try device("iphone")
    await syncBoth(mac, phone)
    var signals = 0
    mac.sync.onWorkTimeWritten = { signals += 1 }

    let id = try phone.store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: clock.date)
    clock.advance()
    await phone.sync.flush()
    #expect(await mac.sync.remoteSignalReceived(retryAfter: []))
    var running = try #require(try mac.store.runningWorkTimeEntry())
    #expect(running.id == id)
    #expect(signals == 0)

    running.activity = .preparation
    try mac.store.saveWorkTimeEntry(running)
    clock.advance()
    await mac.sync.flush()
    #expect(signals == 1)
    #expect(await phone.sync.remoteSignalReceived(retryAfter: []))
    #expect(try phone.store.runningWorkTimeEntry()?.activity == .preparation)

    try mac.store.stopWork(at: clock.date)
    clock.advance()
    await mac.sync.flush()
    #expect(await phone.sync.remoteSignalReceived(retryAfter: []))
    #expect(try phone.store.runningWorkTimeEntry() == nil)
  }

  @Test("Kommt die Datei erst nach dem Signal an, fragt das Gerät noch einmal nach")
  func signalRetriesUntilFileArrives() async throws {
    let mac = try device("mac"), phone = try device("iphone")
    await syncBoth(mac, phone)
    try phone.store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: clock.date)
    let cycles = mac.sync.cycleCount

    async let changed = mac.sync.remoteSignalReceived(
      retryAfter: [.milliseconds(200), .milliseconds(200), .milliseconds(200)])
    #expect(await waitUntil { mac.sync.cycleCount > cycles && !mac.sync.isRunning })
    await phone.sync.flush()

    #expect(await changed)
    #expect(try mac.store.runningWorkTimeEntry() != nil)
  }

  @Test("Schnelle Abfrage: ohne Neues kein Schreiben des Buchs, Neues kommt sofort an")
  func fastPollStopsEarly() async throws {
    let mac = try makeDevice("mac", remote: remote, clock: clock, fastPollInterval: .milliseconds(300))
    let phone = try device("iphone")
    mac.sync.start()
    #expect(await waitUntil { mac.sync.status.lastSuccess != nil && !mac.sync.isRunning })
    let lastSuccess = mac.sync.status.lastSuccess
    let cycles = mac.sync.cycleCount
    clock.advance()
    #expect(await waitUntil { mac.sync.cycleCount >= cycles + 3 })
    #expect(mac.sync.status.lastSuccess == lastSuccess)  // kein voller Durchgang

    try phone.store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: clock.date)
    await phone.sync.runCycle()
    #expect(await waitUntil { (try? mac.store.runningWorkTimeEntry()) != nil })
    mac.sync.stop()
  }

  @Test("Gedrosselt (429): Die Abfrage wartet, statt schnell weiterzufragen")
  func throttledPollBacksOff() async throws {
    let mac = try makeDevice("mac", remote: remote, clock: clock, fastPollInterval: .milliseconds(30))
    await remote.failNextCalls(with: .throttled(retryAfter: 120))
    mac.sync.start()
    #expect(await waitUntil { mac.sync.status.phase == .failed })
    let cycles = mac.sync.cycleCount
    try await Task.sleep(for: .milliseconds(300))
    #expect(mac.sync.cycleCount == cycles)
    mac.sync.stop()
  }

  @Test("Scheitert das Hochladen, holt es die nächste Abfrage nach, auch ohne Neues im Datenordner")
  func failedUploadIsRetriedByPoll() async throws {
    let phone = try device("iphone")
    await phone.sync.runCycle()
    await remote.failNextCalls(with: .throttled(retryAfter: 0))
    let id = try phone.store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: clock.date)
    await phone.sync.flush()
    #expect(phone.sync.status.phase == .failed)

    await phone.sync.pull(atMost: .seconds(5))

    let path = RemoteLayout.recordPath(model: .workTimeEntry, id: id)
    #expect(await remote.content(at: path) != nil)
    #expect(phone.sync.status.phase == .idle)
  }

  /// Wie bei `SyncMergeTrigger`: Abfrage und Entprellung dürfen einen ohne `stop()` verworfenen Abgleich
  /// nicht festhalten – er glich sonst später auf dem Kontext eines freigegebenen Containers ab.
  @Test("Ohne stop() verworfener Abgleich wird trotz Abfrage und Entprellung freigegeben")
  func droppedSyncIsReleased() async throws {
    let mac = try device("mac")
    var sync: DataFolderSync? = DataFolderSync(
      store: mac.store, remote: remote, ledger: mac.ledger, now: { clock.date },
      saveDebounce: .seconds(30), pollInterval: .seconds(3600))
    weak var released = sync
    sync?.start()
    try mac.store.assign(reference("Vokabeln.pdf"), to: di8b)  // startet die Entprellung
    sync = nil
    #expect(await waitUntil { released == nil })
  }
}
