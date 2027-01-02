import Foundation
import FrontstageCore
import Observation

/// Ergebnis von „Neu verknüpfen“.
enum RelinkResult: Equatable {
  case relinked(MaterialReference)
  /// Die gewählte Datei liegt in keinem freigegebenen Ordner dieses Geräts.
  case outsideGrants
  /// Die Zuordnungen ließen sich nicht speichern; der alte Ort bleibt bestehen.
  case saveFailed
}

enum StorageReadError: Error, Equatable {
  /// Freigabe oder Datei löst auf diesem Gerät nicht auf.
  case unresolvable
  case unavailable(UnavailableReason)
  case readFailed
}

/// Was nach dem Öffnen geschieht; die Oberfläche übersetzt es in Anzeige oder Meldung.
enum OpenOutcome {
  /// An die zuständige App übergeben.
  case handedOff
  /// Als Cloud-Dokument in der Office-App geöffnet (FR-5.1).
  case openedAsCloudDocument
  /// Teilplan 06 zeigt die Datei an und ruft danach `close()`.
  case showInViewer(ScopedFile)
  /// Präsentation in der Anzeige über ihre Folien-Fassung (FR-6.4); die Anzeige holt die Fassung selbst und fällt
  /// bei einem Fehler auf `openInPowerPoint` zurück.
  case showPresentation
  /// Für diese Datei wartet schon ein anderer Aufruf auf das Herunterladen; er öffnet sie von selbst.
  case waitingForDownload
  /// Die Oberfläche bietet „Neu verknüpfen“ an.
  case unavailable(UnavailableReason)
  case failed
}

/// Fassade der Ablage für die Oberflächen (Teilplan 04, 06, 07): Freigaben, Neu verknüpfen, Öffnen,
/// Bereithalten. Sie verdrahtet nur; entschieden wird in `OpenRouter`, `CloudOpenPolicy` und `PrefetchPlanner`.
@MainActor @Observable final class StorageService {
  /// Aktuelle Ordnerfreigaben dieses Geräts (Spiegel des Speichers, damit Ansichten sie beobachten).
  private(set) var grants: [FolderGrant]
  /// Zustand je Ort (Schlüssel `MaterialReference.locationKey`) für die Tagesansicht.
  private(set) var availability: [String: MaterialAvailability] = [:]
  /// Gesetzt nach einer Cloud-Übergabe; Teilplan 04 fragt beim Zurückkehren `offerOpenWithoutAutoSave(now:)`.
  private(set) var lastCloudHandOver: (reference: MaterialReference, at: ContinuousClock.Instant)?

  /// Wie weit im Voraus vorgeladen wird (FR-3.8); gilt für dieses Gerät.
  var preloadHorizon: PreloadHorizon {
    didSet { UserDefaults.standard.set(preloadHorizon.rawValue, forKey: Self.horizonKey) }
  }
  private static let horizonKey = "preload.horizon"
  /// Läuft gerade ein Vorladen?
  private(set) var isPreloading = false
  /// Zuletzt eingelesener Zustand je Ort (Schlüssel `MaterialReference.locationKey`).
  private var preloadStates: [String: PreloadSummary.Item] = [:]
  @ObservationIgnored private var queuedPreload: [MaterialReference] = []
  @ObservationIgnored private var preloadRun: Task<Void, Never>?
  @ObservationIgnored private var downloadWatch: Task<Void, Never>?
  /// Wann Material aus freigegebenen Ordnern zuletzt geprüft wurde (Sitzung).
  @ObservationIgnored private var folderChecks: [String: Date] = [:]

  @ObservationIgnored private let grantStore: FolderGrantStore
  @ObservationIgnored private let references: any MaterialReferenceStore
  @ObservationIgnored private let resolver: MaterialResolver
  @ObservationIgnored private let prefetcher: Prefetcher
  @ObservationIgnored private let network: NetworkMonitor
  @ObservationIgnored private let account: MicrosoftAccount
  @ObservationIgnored private let oneDrive: OneDriveService
  @ObservationIgnored private let handOff: any DocumentHandingOff
  @ObservationIgnored private let uriForm: OfficeURIForm
  @ObservationIgnored private let preparationLimit: Duration
  @ObservationIgnored private let handOverLimit: Duration
  @ObservationIgnored private let pollInterval: Duration
  @ObservationIgnored private let downloadLimit: Duration
  @ObservationIgnored private let clock = ContinuousClock()
  /// Orte, für die schon ein Aufruf auf das Herunterladen wartet.
  @ObservationIgnored private var waiting: Set<String> = []
  /// Folien-Fassungen (FR-6.4); `nil` = Präsentationen öffnen wie bisher. Gesetzt von `ScopedServicesHolder`, weil der
  /// Dienst seinerseits `oneDriveIdentifiers(for:)` dieses Objekts nutzt.
  @ObservationIgnored var presentationRenditions: PresentationRenditionService?
  /// Übernehmen der Striche in die Präsentation (FR-6.6); gesetzt in `ScopedServicesHolder`.
  @ObservationIgnored var inkCommits: InkCommitService?
  /// Direkt gewähltes OneDrive-Material (ADR-0022, FR-3.5); `nil` = dieser Weg fehlt (Verweise lösen dann nicht auf).
  /// Gesetzt in `ScopedServicesHolder`.
  @ObservationIgnored var directMaterial: DirectMaterialService?

  /// Bei Microsoft angemeldet? Die Oberfläche bietet dann „Aus OneDrive“ an (UI-25).
  var isMicrosoftSignedIn: Bool { account.isSignedIn }

  /// Graph-Zugang der OneDrive-Auswahl (UI-25); `nil` ohne direkten Weg.
  var directOneDrive: (any DirectOneDriveAccessing)? { directMaterial?.client }

  convenience init(
    grants: FolderGrantStore, references: any MaterialReferenceStore, resolver: MaterialResolver,
    prefetcher: Prefetcher, network: NetworkMonitor, account: MicrosoftAccount, oneDrive: OneDriveService,
    handOff: any DocumentHandingOff, uriForm: OfficeURIForm = .webStyle
  ) {
    self.init(
      grants: grants, references: references, resolver: resolver, prefetcher: prefetcher, network: network,
      account: account, oneDrive: oneDrive, handOff: handOff, uriForm: uriForm,
      preparationLimit: CloudOpenPolicy.preparationLimit, handOverLimit: CloudOpenPolicy.handOverLimit)
  }

  /// Interner Initialisierer für Tests: verkürzte Fristen (sonst `CloudOpenPolicy.preparationLimit`/`handOverLimit`).
  /// Abfrage-Takt und Höchstdauer des Wartens auf einen Download sind hier ebenfalls einstellbar.
  init(
    grants: FolderGrantStore, references: any MaterialReferenceStore, resolver: MaterialResolver,
    prefetcher: Prefetcher, network: NetworkMonitor, account: MicrosoftAccount, oneDrive: OneDriveService,
    handOff: any DocumentHandingOff, uriForm: OfficeURIForm, preparationLimit: Duration, handOverLimit: Duration,
    pollInterval: Duration = .seconds(2), downloadLimit: Duration = .seconds(120)
  ) {
    self.preloadHorizon = PreloadHorizon(storedRaw: UserDefaults.standard.string(forKey: Self.horizonKey))
    self.grantStore = grants
    self.grants = grants.grants
    self.references = references
    self.resolver = resolver
    self.prefetcher = prefetcher
    self.network = network
    self.account = account
    self.oneDrive = oneDrive
    self.handOff = handOff
    self.uriForm = uriForm
    self.preparationLimit = preparationLimit
    self.handOverLimit = handOverLimit
    self.pollInterval = pollInterval
    self.downloadLimit = downloadLimit
    // Nach der Anmeldung die OneDrive-Ordner der Freigaben suchen (Teilplan 03, Task 9).
    account.onSignedIn = { [weak self] in await self?.detectOneDriveFolders() }
  }

  // MARK: Freigaben

  func suggestedGrantName(for folderURL: URL) -> GrantNameSuggestion {
    // Ein Lesefehler im Speicher heißt nur: kein Namensvorschlag aus anderen Geräten.
    let mirrored = (try? references.folderGrantNames()) ?? []
    return FolderGrantNaming.suggestion(
      folderName: folderURL.lastPathComponent, localGrantNames: Set(grants.map(\.name)), mirroredNames: mirrored)
  }

  /// Legt die Freigabe an und sucht danach den OneDrive-Ordner, falls ein Konto angemeldet ist.
  func addGrant(folderURL: URL, name: String) async throws -> FolderGrant {
    let grant = try grantStore.add(folderURL: folderURL, name: name)
    grants = grantStore.grants
    await detectOneDriveFolders()
    return grantStore.grants.first { $0.id == grant.id } ?? grant
  }

  func renameGrant(id: UUID, to name: String) throws {
    try grantStore.rename(id: id, to: name)
    grants = grantStore.grants
  }

  func removeGrant(id: UUID) {
    grantStore.remove(id: id)
    grants = grantStore.grants
  }

  private func detectOneDriveFolders() async {
    guard account.isSignedIn else { return }
    await oneDrive.detectOneDriveFolders()
    grants = grantStore.grants
  }

  /// Dateien einer Freigabe für das Materialregal (UI-29.3, FR-4.3): eine Ebene, nur Dateien, ohne versteckte,
  /// nach Namen sortiert (wie der Finder: „Blatt 2“ vor „Blatt 10“). Der Zugriff auf die Freigabe ist nur während
  /// des Auflistens offen; das spätere Zuordnen geht über `reference(forPickedFile:)` und braucht ihn nicht.
  /// Wirft `StorageReadError.unresolvable`, wenn die Freigabe auf diesem Gerät nicht auflöst, sonst den Lesefehler.
  ///
  /// Swift-Hinweis: `.skipsHiddenFiles` lässt Punkt-Dateien weg; `isRegularFileKey` trennt Dateien von Ordnern,
  /// ohne jede Datei einzeln zu öffnen (der Wert wird beim Auflisten gleich mitgeholt).
  func files(in grant: FolderGrant) throws -> [URL] {
    guard let folder = grantStore.resolvedURL(for: grant) else { throw StorageReadError.unresolvable }
    let accessing = folder.startAccessingSecurityScopedResource()
    defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
    let entries = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
    return entries
      .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
      .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
  }

  // MARK: Zuordnen und Neu verknüpfen

  /// Datei aus der Ordnerauswahl → Verweis; `nil` = außerhalb der freigegebenen Ordner.
  func reference(forPickedFile url: URL) -> MaterialReference? {
    resolver.reference(forPickedFile: url)
  }

  /// Lösung im Ordner des Blatts vorschlagen (FR-6.3); `nil` ohne Treffer.
  func suggestedSolution(for sheet: MaterialReference) -> MaterialReference? {
    resolver.suggestedSolution(for: sheet)
  }

  /// Ersetzt den Ort an allen Zuordnungen mit dem alten Ort (ADR-0003); Zuordnungen und Stiftnotizen bleiben.
  /// Zuerst auf demselben Weg wie bisher (Freigabe oder OneDrive): Nur dann lassen sich Notizen mitnehmen (ADR-0011).
  func relink(_ old: MaterialReference, toPickedFile url: URL) async -> RelinkResult {
    if !old.isDirectOneDrive, let granted = reference(forPickedFile: url) { return relink(old, to: granted) }
    guard let new = await assignableReference(forPickedFile: url) else { return .outsideGrants }
    return relink(old, to: new)
  }

  /// Neu verknüpfen auf einen direkt aus OneDrive gewählten Verweis (FR-3.5); sonst wie `relink(_:toPickedFile:)`.
  func relink(_ old: MaterialReference, to new: MaterialReference) -> RelinkResult {
    // Bei einem Speicherfehler bleibt der alte Ort bestehen.
    guard (try? references.replaceReferences(atLocation: old.locationKey, with: new)) != nil else {
      return .saveFailed
    }
    availability[old.locationKey] = nil
    refreshAvailability(for: [new])
    return .relinked(new)
  }

  /// Nach dem Abmelden von Microsoft (ADR-0022): Zwischenspeicher leeren, Zustand der direkten Verweise vergessen.
  /// Die Zuordnungen bleiben unverändert.
  func didSignOutOfMicrosoft() {
    directMaterial?.signedOut()
    let prefix = DirectOneDrive.grantName.precomposedStringWithCanonicalMapping.lowercased() + "\u{1F}"
    availability = availability.filter { !$0.key.hasPrefix(prefix) }
    preloadStates = [:]
  }

  var isOnline: Bool { network.isOnline }

  func directWriteConsentMissing() async -> Bool {
    guard account.isSignedIn else { return false }
    do {
      _ = try await account.accessToken(scopes: MicrosoftAccount.dataLocationScopes)
      return false
    } catch MicrosoftAccountError.interactionRequired {
      return true
    } catch {
      return false
    }
  }

  func requestDirectWriteAccess(anchor: AuthPresentationAnchor) async -> Bool {
    do {
      try await InkCommitService.requestWriteAccess(account: account, anchor: anchor)
      return true
    } catch {
      return false
    }
  }

  /// Schreibt nachgezogene Verweise (Datei in OneDrive umbenannt oder verschoben) an alle Zuordnungen des alten Ortes.
  private func applyUpdates(_ updates: [(old: MaterialReference, new: MaterialReference)]) {
    for update in updates {
      // Ein Schreibfehler ist folgenlos: Der nächste Zugriff findet die Datei wieder über ihre Kennung.
      _ = try? references.replaceReferences(atLocation: update.old.locationKey, with: update.new)
      availability[update.old.locationKey] = nil
    }
  }

  // MARK: Zustand

  func refreshAvailability(for references: [MaterialReference]) {
    for reference in references { updateAvailability(of: reference) }
  }

  @discardableResult
  private func updateAvailability(of reference: MaterialReference) -> MaterialAvailability {
    #if DEBUG
      if DebugLaunch.isDemoVideo(reference) || DebugLaunch.isDemoDocument(reference)
        || DebugShowcase.isMaterial(reference)
      {
        availability[reference.locationKey] = .onDevice(isCurrent: true)
        return .onDevice(isCurrent: true)
      }
    #endif
    let state: MaterialAvailability
    if reference.isDirectOneDrive, let directMaterial {
      state = directMaterial.availability(of: reference)
    } else {
      state = resolver.availability(of: reference, isOnline: network.isOnline)
    }
    availability[reference.locationKey] = state
    return state
  }

  // MARK: Öffnen

  func open(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome {
    await perform(reference, anchor: anchor, allowCloud: true, allowPresentation: true)
  }

  /// Übergabe der Datei erzwingen, auch wenn ein Cloud-Dokument möglich wäre.
  func openWithoutAutoSave(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome {
    await perform(reference, anchor: anchor, allowCloud: false, allowPresentation: false)
  }

  /// Wie bisher öffnen, ohne die Anzeige der Folien-Fassung: Cloud-Dokument oder Übergabe (Kontextmenü „In PowerPoint
  /// öffnen“, Ausweg beim Laden und Rückfall der Anzeige, FR-6.4).
  func openInPowerPoint(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome {
    await perform(reference, anchor: anchor, allowCloud: true, allowPresentation: false)
  }

  /// Öffnet ein Tipp diese Präsentation in der Anzeige (Kachel-Fuß, Kontextmenü)? Dieselben Fakten wie beim Öffnen.
  func presentationOpensInApp(_ reference: MaterialReference) -> Bool {
    guard let renditions = presentationRenditions, reference.fileKind == .presentation,
      PresentationRendition.isSupported(fileExtension: reference.fileExtension),
      account.isSignedIn, hasOneDriveLocation(reference)
    else { return false }
    return network.isOnline || renditions.hasCachedRendition(for: reference)
  }

  /// Laufwerks- und Elementkennung zum Verweis: gespeichert oder über Graph gesucht (Frist wie beim Öffnen); neu
  /// gefundene Kennungen werden an alle Zuordnungen des Ortes geschrieben. `nil` = nicht in OneDrive oder nicht
  /// gefunden.
  func oneDriveIdentifiers(for reference: MaterialReference) async -> OneDriveIdentifiers? {
    if let known = OneDriveIdentifiers(reference) { return known }
    guard account.isSignedIn, network.isOnline, hasOneDriveLocation(reference),
      let item = await fetchItem(for: reference)
    else { return nil }
    return OneDriveIdentifiers(storeIdentifiers(of: item, in: reference))
  }

  /// Nach der Rückkehr in die App: der Verweis der letzten Cloud-Übergabe, wenn sie höchstens
  /// `CloudOpenPolicy.returnWindow` zurückliegt. Das Angebot gilt einmal.
  func offerOpenWithoutAutoSave(now: ContinuousClock.Instant) -> MaterialReference? {
    guard let last = lastCloudHandOver else { return nil }
    lastCloudHandOver = nil
    return CloudOpenPolicy.offersOpenWithoutAutoSave(returnedAfter: last.at.duration(to: now)) ? last.reference : nil
  }

  /// Anzeige (Teilplan 06) ohne Wegentscheidung; `nil` = löst nicht auf.
  func readableFile(for reference: MaterialReference) -> ScopedFile? {
    if reference.isDirectOneDrive {
      // Direkt gewählt: nur eine aktuelle Fassung aus dem Zwischenspeicher (kein Sicherheitsbereich nötig).
      guard let directMaterial, let url = directMaterial.currentCachedFile(for: reference) else { return nil }
      return ScopedFile(url: url, reference: reference, grantURL: directMaterial.cache.directory)
    }
    return resolver.open(reference)
  }

  /// Vorlage (Teilplan 07): liest die Datei nur lesend (koordiniert, `.withoutChanges`), ruft `body` mit der
  /// URL außerhalb des Hauptthreads und beendet den Zugriff danach in jedem Fall.
  ///
  /// Swift-Hinweis: `Task.detached` verlässt den Hauptakteur; `NSFileCoordinator` blockiert den
  /// aufrufenden Thread, bis die Datei bereit ist, und gehört deshalb nie auf den Hauptthread.
  func withFileURL<T: Sendable>(
    for reference: MaterialReference, _ body: @escaping @Sendable (URL) throws -> T
  ) async throws -> T {
    #if DEBUG
      if DebugLaunch.isDemoDocument(reference) { return try body(DebugLaunch.demoDocumentFile()) }
      if DebugShowcase.isMaterial(reference) { return try body(DebugShowcase.writeWorksheet()) }
    #endif
    if reference.isDirectOneDrive {
      return try await withDirectFileURL(for: reference, body)
    }
    guard let file = resolver.open(reference) else { throw StorageReadError.unresolvable }
    defer { file.close() }
    if case .unavailable(let reason) = updateAvailability(of: reference) {
      throw StorageReadError.unavailable(reason)
    }
    let url = file.url
    do {
      return try await Task.detached { try Self.coordinatedRead(of: url, body) }.value
    } catch {
      throw StorageReadError.readFailed
    }
  }

  /// Videodatei zum Abspielen (FR-25): wartet, bis sie auf dem Gerät liegt, und hält den Zugriff offen, bis der Aufrufer
  /// `close()` ruft. Anders als bei PDF und Bild wird der Inhalt nicht in den Arbeitsspeicher gelesen.
  func openVideoFile(for reference: MaterialReference) async throws -> ScopedFile {
    #if DEBUG
      if DebugLaunch.isDemoVideo(reference) { return try await DebugLaunch.demoVideoFile(for: reference) }
    #endif
    var current = reference
    if reference.isDirectOneDrive {
      guard let directMaterial else { throw StorageReadError.unresolvable }
      guard let fetched = await directMaterial.localFile(for: reference) else {
        if case .unavailable(let reason) = updateAvailability(of: reference) {
          throw StorageReadError.unavailable(reason)
        }
        throw StorageReadError.unresolvable
      }
      if let updated = fetched.updated {
        applyUpdates([(old: reference, new: updated)])
        current = updated
      }
      updateAvailability(of: current)
      return ScopedFile(url: fetched.url, reference: current, grantURL: directMaterial.cache.directory)
    }
    // Das koordinierte Lesen lädt eine Datei, die nur in der Cloud liegt.
    try await withFileURL(for: reference) { _ in }
    guard let file = resolver.open(reference) else { throw StorageReadError.unresolvable }
    updateAvailability(of: reference)
    return file
  }

  /// Zugang zum Ordner des Dokuments (Teilplan 06, Stiftnotizen neben dem Dokument): löst nur die Ordner auf,
  /// öffnet den Zugriff auf die Freigabe, ruft `body` mit der (möglicherweise noch nicht vorhandenen)
  /// Dokument-URL außerhalb des Hauptthreads und beendet den Zugriff danach in jedem Fall. Keine
  /// Entscheidung über Wege – nur Zugang; Koordinieren und Schreiben macht `body`.
  ///
  /// Swift-Hinweis: Der Zugriff bleibt über das `await` hinweg offen, weil `defer` erst beim Verlassen der
  /// Funktion läuft. Fehler aus `body` werden unverändert weitergereicht.
  func withDocumentLocation<T: Sendable>(
    for reference: MaterialReference, _ body: @escaping @Sendable (URL) throws -> T
  ) async throws -> T {
    guard let resolved = resolver.resolveFolder(of: reference) else { throw StorageReadError.unresolvable }
    let accessing = resolved.grantURL.startAccessingSecurityScopedResource()
    defer { if accessing { resolved.grantURL.stopAccessingSecurityScopedResource() } }
    let url = resolved.fileURL
    return try await Task.detached { try body(url) }.value
  }

  /// Wie `withDocumentLocation`, für zwei Orte zugleich (Neu verknüpfen: alter und neuer Ort liegen in
  /// verschiedenen Freigaben). Beide Zugriffe bleiben bis zum Ende von `body` offen.
  ///
  /// Swift-Hinweis: Ein `body` ist synchron und läuft abseits des Hauptakteurs; ein verschachtelter
  /// `withDocumentLocation`-Aufruf darin wäre asynchron und deshalb nicht möglich. Darum öffnet diese Methode
  /// beide Zugriffe selbst, bevor sie `body` startet.
  func withDocumentLocations<T: Sendable>(
    for first: MaterialReference, and second: MaterialReference,
    _ body: @escaping @Sendable (URL, URL) throws -> T
  ) async throws -> T {
    guard let a = resolver.resolveFolder(of: first), let b = resolver.resolveFolder(of: second) else {
      throw StorageReadError.unresolvable
    }
    let accessingA = a.grantURL.startAccessingSecurityScopedResource()
    defer { if accessingA { a.grantURL.stopAccessingSecurityScopedResource() } }
    let accessingB = b.grantURL.startAccessingSecurityScopedResource()
    defer { if accessingB { b.grantURL.stopAccessingSecurityScopedResource() } }
    let urls = (a.fileURL, b.fileURL)
    return try await Task.detached { try body(urls.0, urls.1) }.value
  }

  /// `withFileURL` für direkt gewähltes Material: aktuelle Fassung über Graph in den Zwischenspeicher, dann lesen.
  /// Die Datei gehört der App; Koordination und Sicherheitsbereich entfallen.
  private func withDirectFileURL<T: Sendable>(
    for reference: MaterialReference, _ body: @escaping @Sendable (URL) throws -> T
  ) async throws -> T {
    guard let directMaterial else { throw StorageReadError.unresolvable }
    guard let fetched = await directMaterial.localFile(for: reference) else {
      if case .unavailable(let reason) = updateAvailability(of: reference) {
        throw StorageReadError.unavailable(reason)
      }
      throw StorageReadError.unresolvable
    }
    if let updated = fetched.updated { applyUpdates([(old: reference, new: updated)]) }
    updateAvailability(of: fetched.updated ?? reference)
    let url = fetched.url
    do {
      return try await Task.detached { try body(url) }.value
    } catch {
      throw StorageReadError.readFailed
    }
  }

  nonisolated private static func coordinatedRead<T: Sendable>(
    of url: URL, _ body: @Sendable (URL) throws -> T
  ) throws -> T {
    var coordinationError: NSError?
    var result: Result<T, Error>?
    NSFileCoordinator(filePresenter: nil).coordinate(
      readingItemAt: url, options: .withoutChanges, error: &coordinationError
    ) { readURL in
      result = Result { try body(readURL) }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw StorageReadError.readFailed }
    return try result.get()
  }

  // MARK: Bereithalten

  /// Material dieser Stunden samt Lösungen, ohne Doppelte, in der Reihenfolge der Stunden. Ein Lesefehler ergibt
  /// nichts; das Bereithalten läuft beim nächsten Anlass erneut.
  func material(for keys: [LessonKey]) -> [MaterialReference] {
    guard let links = try? references.linkedReferences(for: keys) else { return [] }
    return PrefetchPlanner.references(for: keys, links: links)
  }

  /// Hält das Material des eingestellten Zeitraums bereit (NFR-1, FR-3.8).
  func prepareForTeaching(
    today: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]
  ) async {
    await preload(
      material(
        for: PrefetchPlanner.lessonKeys(
          today: today, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes,
          horizon: preloadHorizon)))
  }

  /// Lädt diese Materialien vor und vergleicht Vorhandenes mit der Ablage (FR-3.8). Es läuft immer nur ein Durchgang:
  /// Kommt währenddessen ein Auftrag dazu (Aktivwerden, neues Netz, Knopf), hängt er sich hinten an, und alle
  /// Aufrufer warten auf das Ende.
  ///
  /// Swift-Hinweis: Zwischen der letzten Prüfung von `queuedPreload` und `preloadRun = nil` steht kein `await`. Auf
  /// dem Hauptakteur kann deshalb kein Auftrag dazwischenkommen und liegen bleiben.
  func preload(_ references: [MaterialReference]) async {
    guard !references.isEmpty else { return }
    queuedPreload += references
    if let preloadRun {
      await preloadRun.value
      return
    }
    let run = Task {
      isPreloading = true
      while !queuedPreload.isEmpty {
        let batch = Self.unique(queuedPreload)
        queuedPreload = []
        await runPreload(batch)
      }
      isPreloading = false
      preloadRun = nil
    }
    preloadRun = run
    await run.value
  }

  private func runPreload(_ references: [MaterialReference]) async {
    downloadWatch?.cancel()
    refreshPreloadStates(for: references)
    await prefetcher.prefetch(references)
    var current = references
    // Direkt gewählte PDFs, Bilder und Videos über Graph (FR-3.5); der Prefetcher überspringt sie (keine Freigabe).
    if let directMaterial {
      let updates = await directMaterial.prefetch(references) { refreshPreloadStates(for: [$0]) }
      applyUpdates(updates)
      for update in updates {
        preloadStates[update.old.locationKey] = nil
        current = current.map { $0.locationKey == update.old.locationKey ? update.new : $0 }
      }
    }
    if network.isOnline {
      // Bei freigegebenen Ordnern meldet der Anbieter selbst, ob ein neuerer Stand vorliegt.
      for reference in current where !reference.isDirectOneDrive { folderChecks[reference.locationKey] = Date() }
    }
    current = await prepareOfficeFiles(current)
    refreshPreloadStates(for: current)
    watchDownloads(of: current)
  }

  /// Holt fehlende OneDrive-Kennungen der Office-Dateien (FR-5.1), damit das Öffnen später nicht suchen muss, und die
  /// Folien-Fassungen der Präsentationen (FR-6.4). Liefert die Verweise mit den gefundenen Kennungen.
  private func prepareOfficeFiles(_ references: [MaterialReference]) async -> [MaterialReference] {
    guard account.isSignedIn, network.isOnline else { return references }
    var identified = references
    for (index, reference) in references.enumerated()
    where OfficeApp(fileExtension: reference.fileExtension) != nil && (reference.oneDriveItemID ?? "").isEmpty
      && hasOneDriveLocation(reference)
    {
      if let item = await fetchItem(for: reference) { identified[index] = storeIdentifiers(of: item, in: reference) }
    }
    // Nur mit Kennungen: Ohne sie suchte der Dienst erneut (zweite Frist für denselben Fehlschlag).
    await presentationRenditions?.prefetch(
      identified.filter { OneDriveIdentifiers($0) != nil && presentationOpensInApp($0) }
    ) { refreshPreloadStates(for: [$0]) }
    return identified
  }

  /// Dateien aus freigegebenen Ordnern lädt das System nebenher, ohne sich zu melden: Der Stand wird deshalb eine
  /// Weile nachgelesen, damit die Anzeige nicht bei „wird geladen“ stehen bleibt.
  private func watchDownloads(of references: [MaterialReference]) {
    let waiting = references.filter { !$0.isDirectOneDrive && isDownloading($0) }
    guard network.isOnline, !waiting.isEmpty else { return }
    downloadWatch = Task { [weak self, pollInterval, downloadLimit] in
      let end = ContinuousClock.now.advanced(by: downloadLimit)
      while ContinuousClock.now < end {
        guard (try? await Task.sleep(for: pollInterval)) != nil, let self else { return }
        self.refreshPreloadStates(for: waiting)
        if !waiting.contains(where: { self.isDownloading($0) }) { return }
      }
    }
  }

  private func isDownloading(_ reference: MaterialReference) -> Bool {
    if case .downloading? = availability[reference.locationKey] { return true }
    return false
  }

  /// Liest Zustand und Zeitpunkt des letzten Vergleichs neu ein, ohne etwas zu laden.
  func refreshPreloadStates(for references: [MaterialReference]) {
    for reference in references {
      let slides = slideState(of: reference)
      let item = PreloadSummary.Item(
        reference: reference,
        state: .of(reference, availability: updateAvailability(of: reference), slides: slides),
        checkedAt: lastCheck(of: reference, slides: slides))
      if preloadStates[reference.locationKey] != item { preloadStates[reference.locationKey] = item }
    }
  }

  /// Überblick für die Oberfläche; noch nicht Eingelesenes gilt als fehlend.
  func preloadSummary(for references: [MaterialReference]) -> PreloadSummary {
    PreloadSummary(
      items: references.map {
        preloadStates[$0.locationKey] ?? PreloadSummary.Item(reference: $0, state: .missing, checkedAt: nil)
      })
  }

  private func slideState(of reference: MaterialReference) -> PreloadSlides {
    guard let presentationRenditions, reference.fileKind == .presentation,
      PresentationRendition.isSupported(fileExtension: reference.fileExtension),
      account.isSignedIn, hasOneDriveLocation(reference)
    else { return .notUsed }
    return presentationRenditions.slides(of: reference)
  }

  private func lastCheck(of reference: MaterialReference, slides: PreloadSlides) -> Date? {
    if slides != .notUsed { return presentationRenditions?.checkedAt(reference) }
    if reference.isDirectOneDrive { return directMaterial?.checkedAt(reference) }
    return folderChecks[reference.locationKey]
  }

  private static func unique(_ references: [MaterialReference]) -> [MaterialReference] {
    var seen = Set<String>()
    return references.filter { seen.insert($0.locationKey).inserted }
  }

  /// Beim Zuordnen sofort bereithalten. Auf die Folien-Fassung einer Präsentation wartet der Aufrufer nicht: Die
  /// Umwandlung bei Microsoft dauert, und das Blatt „Material hinzufügen“ soll so lange nicht stehen bleiben.
  func didAssign(_ references: [MaterialReference]) async {
    await prefetcher.prefetch(references)
    if let directMaterial { applyUpdates(await directMaterial.prefetch(references)) }
    refreshPreloadStates(for: references)
    let presentations = references.filter { $0.fileKind == .presentation }
    if !presentations.isEmpty { Task { await preload(presentations) } }
  }

  // MARK: Öffnen – Ablauf

  private func perform(
    _ original: MaterialReference, anchor: HandOffAnchor, allowCloud: Bool, allowPresentation: Bool
  ) async -> OpenOutcome {
    if original.isDirectOneDrive {
      return await performDirect(original, anchor: anchor, allowCloud: allowCloud, allowPresentation: allowPresentation)
    }
    var reference = original
    let officeApp = allowCloud ? OfficeApp(fileExtension: reference.fileExtension) : nil
    var context = OpenContext(
      // Erzwungene Übergabe: Dateiart „andere“ führt den Router auf den Weg „übergeben“.
      fileKind: allowCloud ? reference.fileKind : .other,
      officeApp: officeApp,
      availability: updateAvailability(of: reference),
      isOnline: network.isOnline,
      isMicrosoftSignedIn: account.isSignedIn,
      isOfficeAppInstalled: officeApp.map { handOff.isInstalled($0) } ?? false,
      oneDriveDocumentURL: nil,
      presentationInApp: allowPresentation && presentationOpensInApp(reference))

    // Die Präsentation erscheint in der Anzeige; die Cloud-Adresse wird dafür nicht gebraucht.
    if context.presentationInApp {
      return await execute(OpenRouter.route(context), reference: reference, context: context, anchor: anchor)
    }
    // Die Adresse wird nur gesucht, wenn der Router sie auch verwenden könnte.
    if officeApp != nil, context.isMicrosoftSignedIn, context.isOnline, context.isOfficeAppInstalled,
      hasOneDriveLocation(reference), let item = await fetchItem(for: reference)
    {
      reference = storeIdentifiers(of: item, in: reference)
      context.oneDriveDocumentURL = OfficeAddress.documentURL(for: item)
    }
    return await execute(OpenRouter.route(context), reference: reference, context: context, anchor: anchor)
  }

  /// Öffnen direkt gewählten Materials (FR-3.5): Weg aus `DirectOneDrive.route`. PDFs und Bilder kommen aus dem
  /// Zwischenspeicher (vorher über Graph aktualisiert), alles, was sonst als Datei übergeben würde, öffnet über die
  /// Webadresse – nie eine Kopie (FR-3.4).
  private func performDirect(
    _ original: MaterialReference, anchor: HandOffAnchor, allowCloud: Bool, allowPresentation: Bool
  ) async -> OpenOutcome {
    guard let directMaterial else { return .unavailable(.grantMissing) }
    let reference = original
    let officeApp = allowCloud ? OfficeApp(fileExtension: reference.fileExtension) : nil
    var context = OpenContext(
      fileKind: allowCloud ? reference.fileKind : .other,
      officeApp: officeApp,
      availability: updateAvailability(of: reference),
      isOnline: network.isOnline,
      isMicrosoftSignedIn: account.isSignedIn,
      isOfficeAppInstalled: officeApp.map { handOff.isInstalled($0) } ?? false,
      oneDriveDocumentURL: nil,
      presentationInApp: allowPresentation && presentationOpensInApp(reference))
    if !context.presentationInApp, officeApp != nil, context.isMicrosoftSignedIn, context.isOnline,
      context.isOfficeAppInstalled, let item = await fetchItem(for: reference)
    {
      context.oneDriveDocumentURL = OfficeAddress.documentURL(for: item)
    }
    switch DirectOneDrive.route(context, isSignedIn: account.isSignedIn) {
    case .webAddress:
      return await openWebAddress(of: reference)
    case .route(.viewer), .route(.waitForDownload):
      guard let fetched = await directMaterial.localFile(for: reference) else {
        if case .unavailable(let reason) = updateAvailability(of: reference) { return .unavailable(reason) }
        return .failed
      }
      var shown = reference
      if let updated = fetched.updated {
        applyUpdates([(old: reference, new: updated)])
        shown = updated
      }
      updateAvailability(of: shown)
      return .showInViewer(ScopedFile(url: fetched.url, reference: shown, grantURL: directMaterial.cache.directory))
    case .route(let route):
      return await execute(route, reference: reference, context: context, anchor: anchor)
    }
  }

  /// Öffnet die OneDrive-Webadresse der Datei (OneDrive-App oder Browser).
  private func openWebAddress(of reference: MaterialReference) async -> OpenOutcome {
    guard let url = await directMaterial?.webAddress(for: reference) else {
      if case .unavailable(let reason) = updateAvailability(of: reference) { return .unavailable(reason) }
      return .failed
    }
    return await handOff.openWebAddress(url) ? .handedOff : .failed
  }

  private func execute(
    _ route: OpenRoute, reference: MaterialReference, context: OpenContext, anchor: HandOffAnchor
  ) async -> OpenOutcome {
    switch route {
    case .viewer:
      guard let file = resolver.open(reference) else { return .failed }
      return .showInViewer(file)
    case .presentationViewer:
      return .showPresentation
    case .handOff:
      return await handOffFile(reference, anchor: anchor)
    case .officeCloud(let documentURL):
      return await openCloudDocument(documentURL, reference: reference, context: context, anchor: anchor)
    case .waitForDownload(let target):
      return await waitForDownload(reference, then: target, context: context, anchor: anchor)
    case .unavailable(let reason):
      return .unavailable(reason)
    }
  }

  private func handOffFile(_ reference: MaterialReference, anchor: HandOffAnchor) async -> OpenOutcome {
    guard let file = resolver.open(reference) else { return .failed }
    let accepted = await handOff.handOff(file, anchor: anchor)
    // Nach einer Übergabe hält die Übergabe den Zugriff; sonst endet er hier (zweites `close()` schadet nicht).
    if !accepted { file.close() }
    return accepted ? .handedOff : .failed
  }

  private func openCloudDocument(
    _ documentURL: String, reference: MaterialReference, context: OpenContext, anchor: HandOffAnchor
  ) async -> OpenOutcome {
    guard let app = context.officeApp else {
      return await fallBackToFile(reference, context: context, anchor: anchor)
    }
    let uri = OfficeAddress.officeURI(
      app: app, documentURL: documentURL, form: uriForm, origin: UUID(), correlation: UUID(),
      timestampMillis: Int64(Date().timeIntervalSince1970 * 1000))
    let start = clock.now
    let accepted = await handOff.openOfficeURI(uri, limit: handOverLimit)
    // `nil` heißt: keine Antwort binnen Frist – die Frist ist dann per Definition erreicht.
    let elapsed = accepted == nil ? max(start.duration(to: clock.now), CloudOpenPolicy.handOverLimit) : start.duration(to: clock.now)
    switch CloudOpenPolicy.afterHandOver(accepted: accepted, elapsed: elapsed) {
    case .done:
      lastCloudHandOver = (reference, clock.now)
      return .openedAsCloudDocument
    case .keepWaiting, .fallBackToHandOff:
      // Die Adresse kann veraltet sein (Datei in OneDrive verschoben oder umbenannt): beim nächsten Mal neu suchen.
      oneDrive.forgetItem(for: reference)
      return await fallBackToFile(reference, context: context, anchor: anchor)
    }
  }

  /// Rückfall: dieselbe Entscheidung des Routers, nur ohne Cloud-Adresse (Übergabe der Datei).
  private func fallBackToFile(
    _ reference: MaterialReference, context: OpenContext, anchor: HandOffAnchor
  ) async -> OpenOutcome {
    // Direkt gewählt: Es gibt keine Datei zum Übergeben, der Rückfall ist die Webadresse.
    if reference.isDirectOneDrive, !reference.fileKind.opensInApp {
      return await openWebAddress(of: reference)
    }
    var local = context
    local.oneDriveDocumentURL = nil
    local.availability = updateAvailability(of: reference)
    return await execute(OpenRouter.route(local), reference: reference, context: local, anchor: anchor)
  }

  /// Fordert das Herunterladen an und liest den Zustand alle `pollInterval` neu; höchstens `downloadLimit`.
  private func waitForDownload(
    _ reference: MaterialReference, then target: OpenRoute, context: OpenContext, anchor: HandOffAnchor
  ) async -> OpenOutcome {
    let key = reference.locationKey
    guard waiting.insert(key).inserted else { return .waitingForDownload }
    defer { waiting.remove(key) }

    await prefetcher.prefetch([reference])
    let start = clock.now
    while start.duration(to: clock.now) < downloadLimit {
      do { try await Task.sleep(for: pollInterval) } catch { return .failed }
      switch updateAvailability(of: reference) {
      case .onDevice:
        return await execute(target, reference: reference, context: context, anchor: anchor)
      case .unavailable(let reason):
        return .unavailable(reason)
      case .downloading:
        continue
      }
    }
    return .failed
  }

  // MARK: OneDrive

  /// Nur Verweise mit Kennung oder mit einer Freigabe, deren OneDrive-Ordner bekannt ist, haben eine Adresse.
  private func hasOneDriveLocation(_ reference: MaterialReference) -> Bool {
    if let id = reference.oneDriveItemID, !id.isEmpty { return true }
    return grantStore.grant(named: reference.folderGrantName)?.oneDrivePath != nil
  }

  /// Element zum Verweis mit harter Frist `preparationLimit`; `nil` = nicht gefunden, Fehler oder Frist.
  ///
  /// Swift-Hinweis: kein `withTaskGroup` – die Gruppe wartet nach `cancelAll()` auf alle Kind-Aufgaben, und
  /// die Token-Abfrage (MSAL `acquireTokenSilent` hinter einer Fortsetzung) ist nicht abbrechbar. `FirstOutcome`
  /// kehrt beim ersten Ergebnis zurück; eine verspätete Abfrage läuft im Hintergrund aus und wird verworfen.
  private func fetchItem(for reference: MaterialReference) async -> OneDriveItem? {
    let service = oneDrive
    let limit = preparationLimit
    return await withCheckedContinuation { (continuation: CheckedContinuation<OneDriveItem?, Never>) in
      let outcome = FirstOutcome(continuation)
      outcome.adopt(Task { @MainActor in outcome.finish(try? await service.item(for: reference)) })
      outcome.adopt(
        Task { @MainActor in
          // Abbruch (Ergebnis kam zuerst) darf keine Frist melden.
          guard (try? await Task.sleep(for: limit)) != nil else { return }
          outcome.finish(nil)
        })
    }
  }

  /// Schreibt neue OneDrive-Kennungen an alle Zuordnungen des Ortes zurück (gespiegelt: das zweite Gerät
  /// muss dann nicht erneut suchen) und liefert den aktualisierten Verweis.
  private func storeIdentifiers(of item: OneDriveItem, in reference: MaterialReference) -> MaterialReference {
    let driveID = item.parentReference.driveId
    guard reference.oneDriveItemID != item.id || reference.oneDriveDriveID != driveID else { return reference }
    var updated = reference
    updated.oneDriveItemID = item.id
    updated.oneDriveDriveID = driveID
    // Ein Schreibfehler ist folgenlos: Das Öffnen nutzt die Kennung trotzdem, der nächste Anlass schreibt erneut.
    _ = try? references.replaceReferences(atLocation: reference.locationKey, with: updated)
    return updated
  }
}
