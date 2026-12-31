import Foundation
import FrontstageCore
import Observation
import OSLog
import SwiftData

/// Die Kennungen aus einer `ModelContext.didSave`-Mitteilung.
private struct SavedIdentifiers: Sendable {
  var changed: [PersistentIdentifier] = []
  var deleted: [PersistentIdentifier] = []

  /// Start, Stopp oder Änderung einer Erfassung: soll sofort an den anderen Geräten ankommen (ADR-0027).
  var touchesWorkTime: Bool {
    (changed + deleted).contains { $0.entityName == Schema.entityName(for: WorkTimeEntryRecord.self) }
  }

  init(_ notification: Notification) {
    changed =
      Self.identifiers(notification, .insertedIdentifiers) + Self.identifiers(notification, .updatedIdentifiers)
    deleted = Self.identifiers(notification, .deletedIdentifiers)
  }

  /// Swift-Hinweis: Die Schlüssel des `userInfo` sind die Rohwerte (`String`) der `NotificationKey`-Werte.
  private static func identifiers(_ notification: Notification, _ key: ModelContext.NotificationKey)
    -> [PersistentIdentifier]
  {
    let info = notification.userInfo
    return (info?[key.rawValue] as? [PersistentIdentifier]) ?? []
  }
}

/// Gleicht die lokale Datenbank mit dem Datenordner in OneDrive ab (ADR-0012, Teilplan 08).
///
/// Ein Durchgang (`runCycle()`): lesen → anwenden → zusammenführen → schreiben. Nie zwei Durchgänge
/// gleichzeitig. Fehler werden protokolliert und im `status` gemeldet, nie als Dialog gezeigt; das Buch
/// bleibt in jedem Fall gültig gespeichert, ausstehende Änderungen gehen nie verloren.
///
/// Swift-Hinweis: Die Klasse läuft auf dem Hauptakteur. Zwischen zwei `await`-Punkten kann nichts anderes
/// auf dem Hauptakteur dazwischenfunken; deshalb sind „Datenbank ändern und Buch fortschreiben“
/// (Schritte 4–5) ein unteilbarer Schritt, solange kein `await` dazwischen steht.
@MainActor @Observable final class DataFolderSync {
  private(set) var status = DataFolderSyncStatus()
  /// Anzahl begonnener Durchgänge (für Tests: zwei gleichzeitige Aufrufe laufen nacheinander).
  private(set) var cycleCount = 0

  @ObservationIgnored private let store: DataStore
  @ObservationIgnored private let remote: any RemoteDataFolder
  @ObservationIgnored private let ledgerStore: LedgerStore
  /// Was dieses Gerät abgleicht; Dateien und Datensätze außerhalb bleiben unberührt (ADR-0025).
  @ObservationIgnored private let scope: SyncScope
  @ObservationIgnored private let now: @MainActor () -> Date
  @ObservationIgnored private let saveDebounce: Duration
  @ObservationIgnored private let pollInterval: Duration
  /// Abstand der schnellen Abfragen; sie enden ohne Neues nach dem Delta.
  @ObservationIgnored private let fastPollInterval: Duration
  /// Arbeitszeit-Einträge sind im Datenordner angekommen: die anderen Geräte wecken (ADR-0027).
  @ObservationIgnored var onWorkTimeWritten: (@MainActor () -> Void)?
  /// Schritt 6; `true`, wenn der Plan des `SyncMerger` etwas geändert hat. Austauschbar nur für Tests
  /// (ein scheiterndes Zusammenführen lässt sich mit einem echten Speicher nicht herbeiführen).
  @ObservationIgnored private let mergeDuplicates: @MainActor (DataStore) throws -> Bool

  @ObservationIgnored private var observer: NSObjectProtocol?
  @ObservationIgnored private var pollTask: Task<Void, Never>?
  @ObservationIgnored private var debounceTask: Task<Void, Never>?

  /// Der laufende Durchgang samt seiner Wiederholungen; `nil`, wenn keiner läuft.
  @ObservationIgnored private var currentRun: Task<Void, Never>?
  /// Ein Durchgang läuft (für Tests: das Ende eines Durchgangs im Hintergrund abwarten).
  var isRunning: Bool { currentRun != nil }
  @ObservationIgnored private var rerunRequested = false
  /// Ein Aufruf während des laufenden Durchgangs wollte den Fortschritt sichtbar haben (`runCycle()`).
  @ObservationIgnored private var rerunVisible = false
  /// Nach `stop()`: kein neuer Durchgang, kein weiterer Schritt eines laufenden, kein Schreiben des Buchs.
  /// Das Buch gehört dann womöglich schon einem anderen Datenort (Wechsel auf iCloud und zurück).
  @ObservationIgnored private var isStopped = false

  /// Ein erster Durchgang prüft alles; danach genügen die im `didSave` gesammelten Kennungen.
  @ObservationIgnored private var didInitialScan = false
  @ObservationIgnored private var changedIDs: Set<PersistentIdentifier> = []
  @ObservationIgnored private var localChangeSeen = false
  /// Zuletzt ausgelesene Datensätze mit lokaler Änderung (samt Anhängen), bis sie geschrieben sind.
  @ObservationIgnored private var exportCache: [UUID: ExportedRecord] = [:]

  @ObservationIgnored private var wroteWorkTime = false
  /// Der Abgleich speichert gerade selbst: kein sofortiges Schreiben auslösen.
  @ObservationIgnored private var isApplyingRemote = false
  /// Übernommene Datensätze seit dem Anlegen.
  @ObservationIgnored private var appliedCount = 0
  @ObservationIgnored private var lastRemoteCheck: ContinuousClock.Instant?
  @ObservationIgnored private var lastFullCycle: ContinuousClock.Instant?
  /// Nach dem letzten vollen Durchgang ungelesen geblieben (neueres Format, wartet auf Anhang): erst der nächste volle
  /// Durchgang liest sie erneut.
  @ObservationIgnored private var leftoverFiles: Set<RemoteFile> = []
  /// Bis dahin bittet der Server um Ruhe (429, `Retry-After`).
  @ObservationIgnored private var throttledUntil: ContinuousClock.Instant?

  /// Q-33: Der Server kennt Delta nicht (HTTP 400/501); gilt bis zum nächsten Start der App.
  @ObservationIgnored private var deltaUnsupported = false
  /// Zuletzt in den Nutzungsdaten gezählter Fehler; ein gelungener Durchgang setzt ihn zurück.
  @ObservationIgnored private var countedFailure: DataFolderSyncStatus.Phase?
  @ObservationIgnored private var lastWaitingCount = 0
  @ObservationIgnored private var lastNewerFormatCount = 0

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "DataFolderSync")

  init(
    store: DataStore, remote: any RemoteDataFolder, ledger: LedgerStore, scope: SyncScope = .full,
    now: @escaping @MainActor () -> Date = { .now },
    saveDebounce: Duration = .seconds(1), pollInterval: Duration = .seconds(60), fastPollInterval: Duration? = nil,
    mergeDuplicates: @escaping @MainActor (DataStore) throws -> Bool = { try !$0.mergeDuplicates().isEmpty }
  ) {
    self.store = store
    self.remote = remote
    self.ledgerStore = ledger
    self.scope = scope
    self.now = now
    self.saveDebounce = saveDebounce
    self.pollInterval = pollInterval
    self.fastPollInterval = fastPollInterval ?? pollInterval
    self.mergeDuplicates = mergeDuplicates
  }

  // MARK: - Auslöser

  /// `didSave` beobachten, Abfrage alle `pollInterval` starten, einmal `runCycle()`.
  ///
  /// Swift-Hinweis: Der Beobachter-Block ist nicht als `@MainActor` markiert, läuft mit `queue: .main` aber
  /// auf der Hauptwarteschlange; `MainActor.assumeIsolated` sagt das dem Compiler zu (wie `SyncMergeTrigger`).
  func start() {
    isStopped = false
    if observer == nil {
      // Ohne Beobachter (vor dem ersten Start oder nach `stop()`) wurde kein Speichern gesammelt: Änderungen aus
      // dieser Zeit kennt nur ein voller Scan. Der erste Durchgang nach dem Start prüft deshalb wieder alles.
      didInitialScan = false
      observer = NotificationCenter.default.addObserver(
        forName: ModelContext.didSave, object: store.modelContext, queue: .main
      ) { [weak self] notification in
        let saved = SavedIdentifiers(notification)
        MainActor.assumeIsolated { self?.contextDidSave(saved) }
      }
    }
    startPolling()
    Task { await runSerialized(writeOnly: false, quiet: true) }
  }

  /// Beobachter und Abfrage beenden. Ein laufender Durchgang bricht beim nächsten Schritt ab und schreibt
  /// das Buch nicht mehr; wer darauf warten muss, nimmt `stopAndWait()`.
  func stop() {
    isStopped = true
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    pollTask?.cancel()
    pollTask = nil
    debounceTask?.cancel()
    debounceTask = nil
  }

  /// `stop()` und warten, bis ein laufender Durchgang beendet ist. Danach fasst dieses Objekt weder Buch
  /// noch Datenbank noch an – Voraussetzung, bevor der Controller das Buch entfernt oder neu anlegt.
  func stopAndWait() async {
    stop()
    await currentRun?.value
  }

  func sceneDidBecomeActive() {
    guard !isStopped else { return }
    startPolling()
    Task { await runSerialized(writeOnly: false, quiet: true) }
  }

  /// Ausstehende Änderungen sofort schreiben (Schritte 8–10); am iPad und iPhone ruht die Abfrage, bis die App wieder
  /// vorn ist. Am Mac läuft sie weiter: Dort zeigt die Menüleiste die Uhr auch ohne offenes Fenster.
  func sceneDidEnterBackground() {
    #if os(iOS)
      pollTask?.cancel()
      pollTask = nil
    #endif
    BackgroundWork.run("folder-sync-upload") { await self.flush() }
  }

  /// Ausstehende Änderungen jetzt schreiben, ohne Entprellzeit.
  func flush() async {
    debounceTask?.cancel()
    debounceTask = nil
    await runSerialized(writeOnly: true, quiet: true)
  }

  /// Fragt nach Neuem und wartet höchstens `limit`; war die letzte Abfrage eben erst, geschieht nichts.
  func pull(atMost limit: Duration) async {
    if isThrottled { return }
    if status.phase == .idle, let lastRemoteCheck, ContinuousClock.now - lastRemoteCheck < .seconds(10) { return }
    let work = Task { await runSerialized(writeOnly: false, quiet: true, probe: true) }
    await BackgroundWork.wait(for: work, atMost: limit)
  }

  /// Ein anderes Gerät hat gemeldet, dass es Arbeitszeit geschrieben hat. OneDrive zeigt die Datei womöglich erst kurz
  /// danach, deshalb bis zu zweimal nachfragen. `true`, wenn Neues ankam.
  func remoteSignalReceived(retryAfter delays: [Duration] = [.seconds(2), .seconds(5)]) async -> Bool {
    guard !isThrottled else { return false }
    let before = appliedCount
    await runSerialized(writeOnly: false, quiet: true, probe: true)
    for delay in delays {
      guard appliedCount == before, !isStopped, !isThrottled else { break }
      try? await Task.sleep(for: delay)
      await runSerialized(writeOnly: false, quiet: true, probe: true)
    }
    return appliedCount != before
  }

  func networkDidBecomeAvailable() {
    Task { await runSerialized(writeOnly: false, quiet: true) }
  }

  /// Die Abfrage hält den Abgleich nur schwach (`[weak self]`, wie die Entprellung): Ohne `stop()`
  /// verworfen, darf er seinen Besitzer und dessen Container nicht überleben und danach auf einem
  /// Kontext ohne Speicher abgleichen (wie `SyncMergeTrigger`).
  private func startPolling() {
    pollTask?.cancel()
    pollTask = Task { [weak self] in
      while !Task.isCancelled {
        guard let delay = self?.nextPollDelay else { return }
        do { try await Task.sleep(for: delay) } catch { return }
        guard let self else { return }
        // Die Wartezeit begann womöglich vor der Drosselung.
        if self.isThrottled { continue }
        await self.runSerialized(writeOnly: false, quiet: true, probe: true)
      }
    }
  }

  private var isThrottled: Bool { throttledUntil.map { ContinuousClock.now < $0 } ?? false }

  /// Schnell nur, solange der Abgleich gelingt und der Server Delta kennt; sonst jede Minute, nach 429 so lange, wie der
  /// Server verlangt.
  private var nextPollDelay: Duration {
    if let throttledUntil, ContinuousClock.now < throttledUntil { return throttledUntil - ContinuousClock.now }
    return status.phase == .idle && !deltaUnsupported ? fastPollInterval : pollInterval
  }

  /// Sammelt Kennungen und startet die Entprellzeit neu; danach werden die Schritte 7–10 ausgeführt. Arbeitszeit geht
  /// ohne Wartezeit hinaus.
  private func contextDidSave(_ saved: SavedIdentifiers) {
    changedIDs.formUnion(saved.changed)
    // Gelöschte Datensätze nicht mehr exportieren; ihre Löschmarke ergibt sich aus der Prüfung der lebenden Kennungen.
    changedIDs.subtract(saved.deleted)
    localChangeSeen = true
    let isUrgent = saved.touchesWorkTime && !isApplyingRemote
    debounceTask?.cancel()
    debounceTask = Task { [weak self, saveDebounce] in
      if !isUrgent {
        do { try await Task.sleep(for: saveDebounce) } catch { return }
      }
      guard let self else { return }
      await self.runSerialized(writeOnly: true, quiet: true)
    }
  }

  // MARK: - Durchgang

  /// Lesen → anwenden → zusammenführen → schreiben. Nie doppelt: Ein Aufruf während eines laufenden
  /// Durchgangs merkt sich „noch einmal“ und wartet, bis der laufende Durchgang samt dieser Wiederholung
  /// fertig ist – danach sind ausstehende Änderungen geschrieben (soweit das Netz es zuließ).
  /// Der Status zeigt dabei „wird abgeglichen“; Durchgänge im Hintergrund (Abfrage, Speichern) behalten
  /// die bisherige Aussage – auch einen Fehlerstand –, damit „Stand des Abgleichs“ nicht jede Minute flackert.
  func runCycle() async {
    await runSerialized(writeOnly: false, quiet: false)
  }

  /// Swift-Hinweis: `Task { … }` in einer Methode des Hauptakteurs läuft selbst auf dem Hauptakteur. Der
  /// Durchgang steckt in einer eigenen Aufgabe, damit spätere Aufrufer auf genau diese warten können
  /// (`await currentRun.value`), statt sofort zurückzukehren.
  ///
  /// `probe`: Die Abfrage endet nach dem Delta, wenn es nichts Neues gibt (`isUpToDate`).
  private func runSerialized(writeOnly: Bool, quiet: Bool, probe: Bool = false) async {
    guard !isStopped else { return }
    if let currentRun {
      rerunRequested = true
      if !quiet { rerunVisible = true }
      await currentRun.value
      return
    }
    // Hier zurücksetzen, nicht erst in der Schleife: Die neue Aufgabe beginnt erst, wenn dieser Aufruf
    // wartet. Wer bis dahin „noch einmal“ meldet, bekommt einen eigenen Durchgang nach dem ersten.
    rerunRequested = false
    rerunVisible = false
    let run = Task { await self.runLoop(writeOnly: writeOnly, quiet: quiet, probe: probe) }
    currentRun = run
    await run.value
  }

  private func runLoop(writeOnly: Bool, quiet: Bool, probe: Bool) async {
    // Im selben Hauptakteur-Schritt wie die letzte Prüfung von `rerunRequested`: Wer `currentRun` noch
    // gesetzt sieht, dessen Wunsch wird von dieser Schleife noch bedient.
    defer { currentRun = nil }
    var writeOnly = writeOnly
    var quiet = quiet
    var probe = probe
    var directRerunUsed = false
    var firstPass = true
    while !isStopped {
      // Ein Wunsch, der vor dem ersten Durchgang kam, gilt erst nach ihm als bedient.
      if !firstPass {
        rerunRequested = false
        rerunVisible = false
      }
      firstPass = false
      let conflict = await execute(writeOnly: writeOnly, quiet: quiet, probe: probe)
      probe = false
      if isStopped { return }
      // Nach einem 412 höchstens einmal direkt hintereinander noch einmal (Schritt 8).
      if conflict && !directRerunUsed {
        directRerunUsed = true
        writeOnly = false
        continue
      }
      // Gedrosselt: Die Abfrage holt alles nach, sobald der Server es wieder erlaubt.
      if rerunRequested, !isThrottled {
        writeOnly = false
        quiet = !rerunVisible
        continue
      }
      return
    }
  }

  /// Bricht einen Durchgang ab, sobald `stop()` gerufen wurde (nach jedem `await` geprüft).
  private struct Stopped: Error {}

  private func checkStopped() throws {
    if isStopped { throw Stopped() }
  }

  /// Schreibt das Buch – nie nach `stop()`.
  private func persist(_ ledger: SyncLedger) {
    guard !isStopped else { return }
    ledgerStore.ledger = ledger
  }

  /// Ein Durchgang; `true`, wenn ein Schreiben an `preconditionFailed` scheiterte.
  /// `writeOnly`: nur die Schritte 7–10 (nach einem Speichern, beim Wechsel in den Hintergrund).
  /// `quiet`: „wird abgeglichen“ nur zeigen, wenn bisher noch gar keine Aussage steht (nie abgeglichen).
  /// Ein Fehlerstand bleibt bei Hintergrund-Durchgängen stehen, bis ein Durchgang gelingt (kein Flackern).
  /// `probe`: ohne neue Dateien nach Schritt 1 enden.
  private func execute(writeOnly: Bool, quiet: Bool, probe: Bool) async -> Bool {
    cycleCount += 1
    // Swift-Hinweis: `defer` läuft bei jedem Verlassen der Methode, auch nach einem Fehler mitten im Schreiben.
    defer {
      if wroteWorkTime {
        wroteWorkTime = false
        onWorkTimeWritten?()
      }
    }
    if !quiet || (status.phase == .idle && status.lastSuccess == nil) {
      status.phase = .syncing
    }
    let cycleNow = now()

    var ledger: SyncLedger
    do {
      ledger = try await currentLedger()
      try checkStopped()
      // Nach einem Versionswechsel einmal die gemerkten Zusatzfelder übernehmen (Q-53), in jedem Durchgang
      // geprüft, auch bei `writeOnly`. Ohne Versionswechsel kehrt die Methode sofort zurück.
      try absorbKnownExtras(&ledger)
    } catch {
      if isStopped { return false }
      fail(with: error, pending: status.pendingCount)
      return false
    }

    var conflict = false
    var resolution = IncomingResolution()
    var waiting = Set<UUID>()
    var forceFullScan = false
    var mergeFailed = false
    do {
      if !writeOnly {
        // 1. Delta abholen (bzw. auflisten).
        let before = ledger
        try await fetchRemoteIndex(&ledger)
        try checkStopped()
        lastRemoteCheck = .now
        throttledUntil = nil
        if probe, isUpToDate(ledger) {
          // Nur schreiben, wenn sich mehr als der Delta-Link geändert hat; der alte Link bleibt gültig.
          var remoteBefore = before.remote
          remoteBefore.deltaLink = ledger.remote.deltaLink
          if ledger.remote != remoteBefore || ledger.seenETags != before.seenETags { persist(ledger) }
          return false
        }
        // 2./3. Lesen und entscheiden.
        let read = try await readChangedFiles(ledger)
        try checkStopped()
        resolution = IncomingResolver.resolve(read: read, ledger: ledger, now: cycleNow, scope: scope)
        store.vault.noteMissing(resolution.missingKeys)
        // 4./5. Anwenden und Buch fortschreiben, ohne `await` dazwischen.
        let extraWaiting = try await applyIncoming(resolution, ledger: &ledger)
        try checkStopped()
        ledger.recordSealed(resolution.sealedIDs)
        waiting = resolution.waitingIDs.union(extraWaiting)
        resolution.removeFiles.removeAll { file in
          if case .record(_, let id)? = RemoteLayout.classify(path: file.path) { return extraWaiting.contains(id) }
          if case .conflictCopy(_, let id)? = RemoteLayout.classify(path: file.path) { return extraWaiting.contains(id) }
          return false
        }
        resolution.rewriteCanonical.removeAll { extraWaiting.contains($0.id) }
        persist(ledger)
        lastWaitingCount = waiting.count
        lastNewerFormatCount = resolution.newerFormatCount
        // 6. Doppelte zusammenführen.
        // Nach eigenen Änderungen durch Anwenden oder Zusammenführen ist die Menge der gesammelten Kennungen
        // womöglich veraltet (gelöschte Datensätze): dann wird alles geprüft.
        // Hinweis: `mergeDuplicates` meldet nur den `SyncMerger`-Plan. Ein Zusammenführen, das allein Jahrespläne betrifft
        // (`CoursePlanMerger`) oder das Erscheinungsbild (`ThemeMerger`), sieht diese Zeile nicht; die gelöschten Datensätze erfasst dann der
        // Speicher-Beobachter über `changedIDs`. Wer `mergeDuplicates()` ändert, muss das mitbedenken.
        do {
          isApplyingRemote = true
          defer { isApplyingRemote = false }
          let merged = try mergeDuplicates(store)
          forceFullScan = !resolution.apply.isEmpty || merged
        } catch {
          // Wie beim `SyncMergeTrigger`: protokollieren und weiterschreiben, statt den ganzen Abgleich anzuhalten;
          // der nächste Durchgang führt erneut zusammen. `mergeDuplicates()` verändert vor dem Speichern nichts
          // und verwirft beim Scheitern des Speicherns alles (`saveAndBump`): Der Kontext ist hier unverändert.
          // Vorsichtshalber wird trotzdem alles geprüft; der Status meldet den Fehler am Ende des Durchgangs.
          Self.logger.error("Zusammenführen fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
          mergeFailed = true
          forceFullScan = true
        }
      }
      // Verschlüsselte Dateien, aber kein Schlüssel: Dieses Gerät schriebe sonst Lesbares daneben (NFR-5).
      try store.vault.requireWritable()
      try await sealLibraryIfNeeded(&ledger)
      try checkStopped()
      // 7. Lokale Änderungen erfassen.
      try captureLocalChanges(&ledger, now: cycleNow, forceFull: forceFullScan)
      // 8. Schreiben.
      // Nach einem frischen Delta ist das Bild des Ordners aktuell; nach einem reinen Schreiben nicht.
      let outcome = try await writeOutgoing(
        &ledger, resolution: resolution, waiting: waiting, indexIsFresh: !writeOnly, now: cycleNow)
      try checkStopped()
      conflict = outcome.conflict
      // Konfliktkopien, deren Gewinner nicht ins Original zurückgeschrieben werden konnte, bleiben liegen:
      // sonst ginge der Gewinner verloren (das Buch führt ihn als sauber, localWins verhindert Neuschreiben).
      if !outcome.failedRewrites.isEmpty {
        resolution.removeFiles.removeAll { file in
          if case .conflictCopy(_, let id)? = RemoteLayout.classify(path: file.path) {
            return outcome.failedRewrites.contains(id)
          }
          return false
        }
      }
      // 9. Entschiedene Dateien entfernen. Alle Schreibvorgänge sind da schon gelungen: Ein Fehler beim
      //    Entfernen einer einzelnen Datei bricht den Durchgang nicht ab. Ihr eTag wird vergessen, damit der
      //    nächste Durchgang sie erneut liest und neu entscheidet (sonst bliebe sie als „gesehen“ liegen).
      for file in resolution.removeFiles {
        if isStopped { break }
        do {
          try await remote.delete(file)
        } catch let error as RemoteDataFolderError {
          ledger.seenETags[file.path] = nil
          if case .preconditionFailed = error { continue }  // zwischenzeitlich geändert
          Self.logger.notice(
            "Entfernen verschoben: \(file.path, privacy: .public) – \(LogSafeError.describe(error), privacy: .public)")
          // Ohne Netz, ohne Anmeldung oder gedrosselt scheitern auch alle weiteren: aufhören, nicht abbrechen.
          if Self.isInfrastructure(error) { break }
        } catch {
          ledger.seenETags[file.path] = nil
          Self.logger.notice("Entfernen verschoben: \(file.path, privacy: .public)")
        }
      }
      try checkStopped()
      // 10. Erfolg.
      // Gelesen und geschrieben ist; nur ein gescheitertes Zusammenführen (Schritt 6) meldet der Status als Fehler.
      ledger.lastSuccessfulSync = now()
      persist(ledger)
      if !writeOnly {
        lastFullCycle = .now
        leftoverFiles = Set(DataFolderPlanner.filesToRead(ledger: ledger, scope: scope))
      }
      status = DataFolderSyncStatus(
        phase: mergeFailed ? .failed : .idle, lastSuccess: ledger.lastSuccessfulSync,
        pendingCount: ledger.dirtyIDs.count,
        waitingCount: lastWaitingCount, newerFormatCount: lastNewerFormatCount)
      if mergeFailed { countFailure(.failed) } else { countedFailure = nil }
      return conflict
    } catch {
      // Nach `stop()` gehört das Buch womöglich schon einem anderen Datenort: nichts mehr schreiben.
      if isStopped { return false }
      // Lokale Änderungen trotzdem erfassen, damit sie ausstehend vermerkt sind und nichts verloren geht.
      try? captureLocalChanges(&ledger, now: cycleNow)
      persist(ledger)
      fail(with: error, pending: ledger.dirtyIDs.count)
      return false
    }
  }

  /// Nichts Neues im Datenordner, und der letzte volle Durchgang ist jünger als `pollInterval`. Lokale Änderungen stößt
  /// `contextDidSave` selbst an. Nach einem Fehler zählt es nicht: Dann wartet womöglich noch eine Änderung aufs Schreiben.
  private func isUpToDate(_ ledger: SyncLedger) -> Bool {
    guard status.phase == .idle, let lastFullCycle, ContinuousClock.now - lastFullCycle < pollInterval else { return false }
    return DataFolderPlanner.filesToRead(ledger: ledger, scope: scope).allSatisfy(leftoverFiles.contains)
  }

  /// 10. Fehler protokollieren (nie Token oder Inhalte) und als Status melden.
  private func fail(with error: Error, pending: Int) {
    let phase: DataFolderSyncStatus.Phase
    switch error as? RemoteDataFolderError {
    case .offline?: phase = .offline
    case .signInRequired?: phase = .signInRequired
    default: phase = .failed
    }
    if case .throttled(let seconds)? = error as? RemoteDataFolderError {
      throttledUntil = ContinuousClock.now + .seconds(seconds ?? 60)
    }
    Self.logger.error("Abgleich fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    status.phase = phase
    status.pendingCount = pending
    countFailure(phase)
  }

  /// Nutzungsdaten (FR-24): nur der Wechsel in den Fehler zählt, nicht jeder erneute Versuch.
  private func countFailure(_ phase: DataFolderSyncStatus.Phase) {
    guard phase == .failed || phase == .signInRequired, phase != countedFailure else { return }
    countedFailure = phase
    UsageRecorder.shared.record(phase == .failed ? .errorSyncFailed : .errorSignInRequired)
  }

  /// Das Buch dieses Geräts; beim ersten Mal wird es angelegt.
  private func currentLedger() async throws -> SyncLedger {
    if let existing = try ledgerStore.ledgerForCycle() { return existing }
    let folder = try await remote.appFolder()
    let created = SyncLedger(deviceID: DeviceIdentity.current(), appFolderID: folder.folderItemID)
    persist(created)
    return created
  }

  /// Q-53 (ADR-0020): Nach einem Wechsel der Schemaversion kennt das Modell womöglich Felder, die bisher nur als
  /// Zusatzfelder im Buch lagen (`LedgerEntry.extraPayloadFields`, der zuletzt gelesene Dateistand). Sie werden
  /// hier lokal mit dem Datensatz gemischt und übernommen – ohne Netz und auch bei ausstehender Änderung; lokale
  /// Werte gewinnen (`DataFolderCoding.absorbExtras`).
  ///
  /// Reihenfolge, damit nichts verloren geht: erst alle Datensätze übernehmen und speichern, erst nach einem
  /// gelungenen Speichern das Buch fortschreiben. Scheitert das Speichern, wirft die Methode und das Buch bleibt
  /// unberührt; der nächste Durchgang versucht es erneut. Scheitert ein einzelner Datensatz (etwa ein jetzt
  /// bekanntes Feld mit unpassendem Typ), wird nur er übergangen; die Version wird trotzdem gesetzt, damit der
  /// Abgleich nicht bei jedem Durchgang hängt. Ein Datensatz, bei dem nichts übernommen wurde, bleibt unberührt.
  private func absorbKnownExtras(_ ledger: inout SyncLedger) throws {
    let current = FrontstageSchema.currentVersionNumber
    // Buch ohne Version gilt als 1 (`SyncLedger.schemaVersion`); ein neueres Buch wird nie herabgesetzt.
    guard (ledger.schemaVersion ?? 1) < current else { return }
    let ids = Set(ledger.idsNeedingAbsorb(currentSchemaVersion: current))

    // Vorbereiten ohne Datenbank: Inhalt mischen, Prüfsumme bilden. Nur Datensätze, bei denen sich etwas ändert.
    var prepared: [(record: ExportedRecord, payload: RecordPayload, hash: String, remaining: Data?)] = []
    if !ids.isEmpty {
      for record in try RecordCodec.exportAll(from: store.modelContext) where ids.contains(record.id) {
        guard let extras = ledger.entries[record.id]?.extraPayloadFields else { continue }
        do {
          let absorbed = try DataFolderCoding.absorbExtras(into: record.payload, extras: extras)
          // Nichts übernommen: kein Überschreiben, kein Fortschreiben (sonst würden etwa Zeitpunkte über das
          // Dateiformat auf Millisekunden gerundet und Anhänge neu gesetzt).
          if absorbed.remaining == extras { continue }
          let hash = try DataFolderCoding.payloadHash(absorbed.payload)
          prepared.append((record, absorbed.payload, hash, absorbed.remaining))
        } catch {
          // Ohne Inhalt protokollieren: nur das Modell, keine Kennung, keine Werte.
          Self.logger.notice(
            "Zusatzfelder eines Datensatzes nicht übernommen (\(record.payload.model.rawValue, privacy: .public))")
        }
      }
    }

    // Übernehmen und speichern. Ein Fehler beim Speichern wirft hier heraus, das Buch bleibt unberührt.
    var applied: [(id: UUID, hash: String, remaining: Data?)] = []
    if !prepared.isEmpty {
      try store.applyExternalChanges { context in
        for item in prepared {
          do {
            try RecordCodec.upsert(
              item.payload, id: item.record.id, attachmentData: item.record.attachmentData, into: context)
            applied.append((item.record.id, item.hash, item.remaining))
          } catch {
            Self.logger.notice(
              "Zusatzfelder eines Datensatzes nicht übernommen (\(item.record.payload.model.rawValue, privacy: .public))")
          }
        }
      }
    }

    // Erst nach dem Speichern: Buch fortschreiben. Im selben Hauptakteur-Schritt wie das Speichern (kein `await`),
    // damit die Prüfsummen im Buch stimmen, bevor das `didSave` ausgewertet wird (wie in `applyIncoming`).
    for item in applied {
      ledger.recordAbsorbed(id: item.id, payloadHash: item.hash, remaining: item.remaining)
    }
    ledger.schemaVersion = current
    persist(ledger)
  }

  /// Fehler, die den ganzen Durchgang betreffen (nicht eine einzelne Datei).
  private static func isInfrastructure(_ error: RemoteDataFolderError) -> Bool {
    switch error {
    case .offline, .signInRequired, .throttled: true
    default: false
    }
  }

  // MARK: - 1. Delta

  private func fetchRemoteIndex(_ ledger: inout SyncLedger) async throws {
    if deltaUnsupported {
      try await listAllFallback(&ledger)
      return
    }
    var link = ledger.remote.deltaLink
    // Ohne Delta-Link beginnt eine frische Aufzählung: nichts Altes darf im Bild stehen bleiben.
    var fullEnumeration = link == nil
    if fullEnumeration { ledger.remote.beginResync() }
    var firstCall = true
    var restarted = false
    while true {
      do {
        let page = try await remote.delta(link: link)
        // Entfernte Dateien vergessen dabei ihr eTag (kein `If-Match` mehr auf eine verschwundene Datei).
        ledger.applyRemote(page.items)
        if let next = page.nextLink {
          link = next
          firstCall = false
          continue
        }
        ledger.remote.deltaLink = page.deltaLink
        // Eine vollständige Aufzählung meldet keine Löschungen: eTags fehlender Dateien hier vergessen.
        if fullEnumeration { ledger.pruneSeenETags() }
        return
      } catch RemoteDataFolderError.resyncRequired {
        // 410: von vorn. Die gemerkten eTags vorhandener Dateien bleiben, es wird also nichts doppelt gelesen.
        guard !restarted else { throw RemoteDataFolderError.resyncRequired }
        restarted = true
        ledger.remote.beginResync()
        link = nil
        fullEnumeration = true
        firstCall = true
      } catch RemoteDataFolderError.server(let code) where firstCall && (code == 400 || code == 501) {
        deltaUnsupported = true
        Self.logger.notice("Delta wird nicht unterstützt (\(code)); es wird aufgelistet")
        try await listAllFallback(&ledger)
        return
      }
    }
  }

  private func listAllFallback(_ ledger: inout SyncLedger) async throws {
    let items = try await remote.listAll()
    ledger.remote.beginResync()
    ledger.applyRemote(items)
    ledger.pruneSeenETags()
  }

  // MARK: - 2. Lesen

  private func readChangedFiles(_ ledger: SyncLedger) async throws -> [ReadFile] {
    var result: [ReadFile] = []
    for file in DataFolderPlanner.filesToRead(ledger: ledger, scope: scope) {
      var outcome: ReadOutcome = .unreadable
      do {
        let data = try await remote.download(itemID: file.itemID)
        do {
          let envelope = try DataFolderCoding.decode(data, ring: store.vault.ring)
          // Kennung und Modell der Hülle müssen zum Pfad passen, sonst gilt die Datei als kaputt.
          switch RemoteLayout.classify(path: file.path) {
          case .record(let model, let id)?, .conflictCopy(let model, let id)?:
            if envelope.id == id && envelope.model == model { outcome = .decoded(envelope) }
          default: break
          }
        } catch DataFolderCodingError.unsupportedFormatVersion(let version) {
          outcome = .newerFormat(version)
        } catch SealingError.unknownKey(let keyID) {
          outcome = .locked(keyID)
        } catch {
          outcome = .unreadable
        }
      } catch let error as RemoteDataFolderError where Self.isInfrastructure(error) {
        throw error
      } catch {
        outcome = .unreadable  // z. B. 404: der nächste Durchgang liest erneut
      }
      result.append(ReadFile(file: file, outcome: outcome))
    }
    return result
  }

  // MARK: - 4./5. Anwenden

  /// Lädt erst die Anhänge, wendet dann alle Hüllen in einem Speichern an und schreibt das Buch fort.
  /// Gibt die Kennungen zurück, die zusätzlich warten müssen (Anhang fehlt, Elterndatensatz fehlt).
  private func applyIncoming(_ resolution: IncomingResolution, ledger: inout SyncLedger) async throws
    -> Set<UUID>
  {
    var extraWaiting = Set<UUID>()
    var prepared: [(envelope: RecordEnvelope, attachments: [String: Data], hash: String?)] = []

    // 4. Anhänge zuerst: Die Closure von `applyExternalChanges` ist synchron, ein `await` darin geht nicht.
    //    Das Wörterbuch der Dateien einmal bilden, nicht je Anhang (läuft auf dem Hauptakteur).
    let remoteFiles: [String: RemoteFile] = resolution.apply.isEmpty ? [:] : ledger.remote.filesByPath
    for envelope in resolution.apply {
      guard let attachments = try await downloadAttachments(of: envelope, files: remoteFiles) else {
        extraWaiting.insert(envelope.id)
        continue
      }
      let hash = try envelope.payload.map { try DataFolderCoding.payloadHash($0) }
      prepared.append((envelope, attachments, hash))
    }
    // Nach `stop()` gehört die Datenbank womöglich nicht mehr zum aktuellen Datenort: nichts anwenden.
    try checkStopped()

    // Ab hier kein `await` mehr bis zum Fortschreiben des Buchs (Schritt 5).
    var applied: [(envelope: RecordEnvelope, hash: String?)] = []
    if !prepared.isEmpty {
      isApplyingRemote = true
      defer { isApplyingRemote = false }
      try store.applyExternalChanges { context in
        for item in prepared {
          do {
            if item.envelope.deleted {
              try RecordCodec.delete(id: item.envelope.id, model: item.envelope.model, from: context)
            } else if let payload = item.envelope.payload {
              try RecordCodec.upsert(
                payload, id: item.envelope.id, attachmentData: item.attachments, into: context)
            }
            applied.append((item.envelope, item.hash))
          } catch RecordCodecError.missingParent {
            extraWaiting.insert(item.envelope.id)  // der Elterndatensatz kommt womöglich erst noch
          }
        }
      }
    }

    // 5. Im selben Haupt-Akteur-Schritt: Das `didSave` wirkt erst nach der Entprellzeit, dann stimmen die
    //    Prüfsummen schon mit dem Buch, und übernommene Stände werden nicht zurückgeschrieben.
    for item in applied { ledger.recordApplied(item.envelope, payloadHash: item.hash) }
    appliedCount += applied.count
    let allWaiting = resolution.waitingIDs.union(extraWaiting)
    for file in resolution.seenFiles {
      switch RemoteLayout.classify(path: file.path) {
      case .record(_, let id)?, .conflictCopy(_, let id)?:
        if !allWaiting.contains(id) { ledger.recordSeen(file) }
      default: break
      }
    }
    // Vergessen samt eTag: Die Datei wird in diesem Durchgang entfernt.
    for id in resolution.forgetIDs { ledger.forget(id) }
    persist(ledger)
    return extraWaiting
  }

  /// `nil`, wenn ein Anhang fehlt oder nicht geladen werden konnte (die Kennung wartet dann).
  private func downloadAttachments(of envelope: RecordEnvelope, files: [String: RemoteFile]) async throws
    -> [String: Data]?
  {
    guard let payload = envelope.payload else { return [:] }
    var result: [String: Data] = [:]
    for (field, ref) in payload.attachments {
      let path = RemoteLayout.attachmentPath(
        model: envelope.model, id: envelope.id, field: field, hash: ref.hash)
      guard let file = files[path] else { return nil }
      do {
        let data = try await remote.download(itemID: file.itemID)
        result[field] = try DataFolderCoding.decodeAttachment(
          data, id: envelope.id, field: field, requiresSealed: envelope.isSealed, ring: store.vault.ring)
      } catch let error as RemoteDataFolderError where Self.isInfrastructure(error) {
        throw error
      } catch {
        return nil
      }
    }
    return result
  }

  // MARK: - 7. Lokale Änderungen

  private func captureLocalChanges(_ ledger: inout SyncLedger, now: Date, forceFull: Bool = false) throws {
    // Ohne Beobachter wird nichts gesammelt: dann wird jedes Mal alles geprüft.
    let fullScan = forceFull || !didInitialScan || observer == nil
    guard fullScan || localChangeSeen else { return }

    let context = store.modelContext
    let candidates =
      fullScan
      ? try RecordCodec.exportAll(from: context)
      : try RecordCodec.export(changedIDs, from: context)
    // Was nicht zum Umfang gehört, kommt nie ins Buch – und kann deshalb auch keine Löschmarke bekommen.
    let exported = candidates.filter { scope.contains($0.payload.model) }
    let states = try exported.map { try RecordCodec.state(of: $0) }
    let liveIDs = try RecordCodec.liveIDs(in: context)
    ledger = DataFolderPlanner.markLocalChanges(changed: states, liveIDs: liveIDs, ledger: ledger, now: now)

    // Nur Datensätze aufheben, die noch geschrieben werden müssen.
    for record in exported { exportCache[record.id] = record }
    let dirty = ledger.dirtyIDs
    exportCache = exportCache.filter { dirty.contains($0.key) }

    didInitialScan = true
    changedIDs.removeAll()
    localChangeSeen = false
  }

  // MARK: - 8. Schreiben

  /// Kennzeichnet den Datenordner als verschlüsselt, bevor die erste verschlüsselte Datei entsteht: Geräte mit einer älteren App lehnen
  /// das Beitreten danach ab, und dieses Gerät erfährt, ob schon ein anderes mit einem anderen Schlüssel eingeschaltet hat.
  private func sealLibraryIfNeeded(_ ledger: inout SyncLedger) async throws {
    guard let active = store.vault.ring.activeKeyID, ledger.sealingKeyID != active else { return }
    var previous: DataKeyID?
    if let file = ledger.remote.file(at: RemoteLayout.libraryPath) {
      var marker = try DataFolderCoding.decodeMarker(try await remote.download(itemID: file.itemID))
      previous = marker.keyID
      if marker.keyID != active {
        if let other = marker.keyID, !store.vault.keyIDs.contains(other) {
          store.vault.noteMissing([other])
          throw DataVaultError.keyMissing
        }
        marker.markSealed(with: active)
        _ = try await remote.upload(
          try DataFolderCoding.encodeMarker(marker), to: RemoteLayout.libraryPath, ifMatch: file.eTag)
      }
    }
    ledger.beginSealing(with: active, replacing: previous)
    persist(ledger)
  }

  /// `conflict`: ein Schreiben scheiterte an `preconditionFailed` oder an einer ungelesenen Datei (Datensatz bleibt
  /// ausstehend). `failedRewrites`: Kennungen der Zurückschreibungen eines Konfliktgewinners, die nicht gelangen.
  /// `indexIsFresh`: Das Bild des Ordners stammt aus dem Delta dieses Durchgangs. Nur dann heißt „gemerktes eTag,
  /// aber keine Datei“, dass die Datei wirklich fort ist (nach einem reinen Schreiben fehlen dort eigene, eben
  /// geschriebene Dateien noch).
  private func writeOutgoing(
    _ ledger: inout SyncLedger, resolution: IncomingResolution, waiting: Set<UUID>, indexIsFresh: Bool,
    now: Date
  ) async throws -> (conflict: Bool, failedRewrites: Set<UUID>) {
    // Ausstehende, lebende Datensätze, die nicht im Zwischenspeicher liegen, werden neu ausgelesen.
    let ring = store.vault.ring
    let sealingRing = ring.active == nil ? nil : ring
    var neededLive = ledger.dirtyIDs.subtracting(waiting).filter { ledger.entries[$0]?.deleted == false }
    if sealingRing != nil {
      neededLive.formUnion(DataFolderPlanner.idsToReseal(ledger: ledger).subtracting(waiting))
      // Der Gewinner einer Konfliktkopie: Seine Anhänge liegen im Ordner womöglich noch lesbar.
      neededLive.formUnion(resolution.rewriteCanonical.filter { !$0.deleted }.map(\.id))
    }
    if neededLive.contains(where: { exportCache[$0] == nil }) {
      for record in try RecordCodec.exportAll(from: store.modelContext) where neededLive.contains(record.id) {
        exportCache[record.id] = record
      }
    }
    var payloads: [UUID: RecordPayload] = [:]
    for (id, record) in exportCache { payloads[id] = record.payload }

    let rewrites = resolution.rewriteCanonical
    let rewriteIDs = Set(rewrites.map(\.id))
    var outgoing =
      rewrites
      + DataFolderPlanner.outgoing(
        ledger: ledger, payloads: payloads, excluding: waiting.union(rewriteIDs), now: now)
    var resealIDs = Set<UUID>()
    if sealingRing != nil {
      for index in outgoing.indices { outgoing[index].formatVersion = RecordEnvelope.sealedFormatVersion }
      // Noch lesbare Dateien zuletzt: Eigene Änderungen gehen vor.
      let resealing = DataFolderPlanner.resealing(
        ledger: ledger, payloads: payloads, excluding: waiting.union(rewriteIDs))
      resealIDs = Set(resealing.map(\.id))
      outgoing += resealing
    }

    var conflict = false
    var failedWrites = 0
    var writtenIDs = Set<UUID>()
    var uploadedAttachments = Set<String>()
    // Einmal je Durchgang statt je Datensatz und Anhang (`file(at:)` baut die ganze Liste neu).
    let remoteFiles: [String: RemoteFile] = outgoing.isEmpty ? [:] : ledger.remote.filesByPath
    let attachmentFiles = sealingRing == nil ? [:] : DataFolderPlanner.attachmentFiles(ledger: ledger)
    var leftovers: [RemoteFile] = []
    for envelope in outgoing {
      if isStopped { break }
      do {
        // Erst prüfen, ob die JSON-Datei geschrieben werden darf – sonst blieben hochgeladene Anhänge verwaist.
        let path = RemoteLayout.recordPath(model: envelope.model, id: envelope.id)
        if indexIsFresh, remoteFiles[path] == nil, ledger.seenETags[path] != nil {
          // Die Datei ist fort (abgelaufene Löschmarke anderswo entfernt, im Browser gelöscht): neu anlegen.
          ledger.seenETags[path] = nil
        }
        let ifMatch = DataFolderPlanner.ifMatch(for: path, ledger: ledger)
        // Eine Datei, die wir noch nie gelesen haben, nie blind überschreiben.
        if ifMatch == nil, remoteFiles[path] != nil {
          conflict = true
          continue
        }

        // Dann die Anhänge (inhaltsadressiert, daher ohne If-Match), zuletzt die JSON-Datei.
        var attachmentsComplete = true
        for (field, ref) in envelope.payload?.attachments ?? [:] {
          let attachmentPath = RemoteLayout.attachmentPath(
            model: envelope.model, id: envelope.id, field: field, hash: ref.hash)
          // Der Name bleibt beim Verschlüsseln gleich. Liegt dort noch die lesbare Fassung, wird sie überschrieben.
          let isCurrent = sealingRing == nil || ledger.entries[envelope.id]?.isSealed == true
          if uploadedAttachments.contains(attachmentPath) || (isCurrent && remoteFiles[attachmentPath] != nil) { continue }
          guard let data = exportCache[envelope.id]?.attachmentData[field] else {
            attachmentsComplete = false  // Daten nicht greifbar: ausstehend lassen
            break
          }
          _ = try await remote.upload(
            try DataFolderCoding.encodeAttachment(data, id: envelope.id, field: field, ring: sealingRing),
            to: attachmentPath, ifMatch: nil)
          uploadedAttachments.insert(attachmentPath)
        }
        guard attachmentsComplete else { continue }

        let data = try DataFolderCoding.encode(envelope, ring: sealingRing)
        let file: RemoteFile
        do {
          file = try await remote.upload(data, to: path, ifMatch: ifMatch)
        } catch RemoteDataFolderError.server(let code) where code == 404 && ifMatch != nil {
          // 404 auf ein bedingtes Schreiben: Die Datei gibt es nicht mehr. Ohne If-Match neu anlegen.
          ledger.seenETags[path] = nil
          file = try await remote.upload(data, to: path, ifMatch: nil)
        }
        let hash = try envelope.payload.map { try DataFolderCoding.payloadHash($0) }
        let wasSealed = ledger.entries[envelope.id]?.isSealed == true
        ledger.recordWritten(envelope, payloadHash: hash, file: file)
        exportCache[envelope.id] = nil
        writtenIDs.insert(envelope.id)
        // Frühere Fassungen der Anhänge lägen sonst lesbar neben dem verschlüsselten Datensatz.
        if sealingRing != nil, !wasSealed {
          leftovers += DataFolderPlanner.supersededAttachments(of: envelope, among: attachmentFiles[envelope.id] ?? [])
        }
        if envelope.model == .workTimeEntry, !resealIDs.contains(envelope.id) { wroteWorkTime = true }
        // Die Umstellung schreibt den ganzen Ordner: Zwischenstand sichern, damit ein Abbruch nicht von vorn beginnt.
        if !resealIDs.isEmpty, writtenIDs.count.isMultiple(of: 50) { persist(ledger) }
      } catch RemoteDataFolderError.preconditionFailed {
        conflict = true  // 412: nicht überschreiben, der nächste Durchgang liest und entscheidet
      } catch let error as RemoteDataFolderError where Self.isInfrastructure(error) || error == .resyncRequired {
        // Ohne Netz, ohne Anmeldung, gedrosselt oder Neuaufzählung nötig: Auch alle weiteren scheitern.
        // Das Buch mit den bisher geschriebenen Datensätzen bleibt erhalten (der Aufrufer speichert es).
        throw error
      } catch {
        // Nur dieser Datensatz (z. B. 400, 423 gesperrt, nicht kodierbar): Er bleibt ausstehend und wird im
        // nächsten Durchgang erneut versucht; die übrigen werden trotzdem geschrieben (wie das Entfernen in Schritt 9).
        failedWrites += 1
        Self.logger.notice(
          "Schreiben verschoben (\(envelope.model.rawValue, privacy: .public)): \(LogSafeError.describe(error), privacy: .public)")
      }
    }
    if failedWrites > 0 {
      Self.logger.notice("\(failedWrites) Datensätze nicht geschrieben; sie bleiben ausstehend")
    }
    persist(ledger)
    if sealingRing != nil, indexIsFresh {
      leftovers += DataFolderPlanner.attachmentsOfDeleted(ledger: ledger, among: attachmentFiles, now: now)
    }
    await removeLeftovers(leftovers)
    return (conflict, rewriteIDs.subtracting(writtenIDs))
  }

  /// Gelingt es nicht, bleibt die Datei liegen; der Durchgang scheitert daran nicht.
  private func removeLeftovers(_ files: [RemoteFile]) async {
    for file in files {
      if isStopped { return }
      do { try await remote.delete(file) } catch {
        Self.logger.notice("Alter Anhang nicht entfernt: \(LogSafeError.describe(error), privacy: .public)")
        if let error = error as? RemoteDataFolderError, Self.isInfrastructure(error) { return }
      }
    }
  }
}
