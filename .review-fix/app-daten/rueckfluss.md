# Rückfluss – Fix-Bereich `app-daten` (Review 2026-12-16)

## Verhaltensänderungen → nachzuziehende Dokumentstellen

- **A1** – `docs/ARCHITECTURE.md`, Area daten, Durchgang des Abgleichs (Schritt 6): Ein scheiterndes Zusammenführen hält
  den Durchgang nicht mehr an. Es wird protokolliert, Schritte 7–10 laufen weiter (Vollscan), der Status endet auf
  `failed` (Zeile „Stand des Abgleichs: fehlgeschlagen“), `lastSuccessfulSync` wird trotzdem fortgeschrieben, weil
  gelesen und geschrieben wurde. Gleiches Verhalten wie beim `SyncMergeTrigger` unter iCloud.
- **A2** – ARCHITECTURE, Area daten, Schritt 8 (Schreiben): Fehler werden je Datensatz behandelt wie in Schritt 9.
  Abbruch nur bei `offline`, `signInRequired`, `throttled`, `resyncRequired`; jeder andere Fehler (z. B. 400, 423)
  betrifft nur diesen Datensatz: er bleibt ausstehend (zählt in `pendingCount`), die übrigen werden geschrieben.
  Wenn FR-14/AK zum Abgleich eine Fehlerregel nennen: dort ergänzen.
- **A3** – NFR/FR-22.7 und ADR-0021 (Protokoll ohne Namen): neue Hilfe `LogSafeError.describe(_:)`
  (`Frontstage/Data/LogSafeError.swift`). Fehler kommen nur noch als Fallname eigener Enums bzw. Domain + Code ins
  öffentliche Protokoll, nie `userInfo`/`localizedDescription`. ARCHITECTURE (Querschnitt Protokoll) kann die Regel
  „Fehler nur über `LogSafeError.describe` protokollieren“ nennen.
- **A4** – NFR-2, ARCHITECTURE Area daten (OneDrive-Client): Auch der Datenordner-Client folgt Umleitungen nur ohne
  `Authorization` (`RedirectWithoutAuthorization`), wie `GraphClient` und `DirectOneDriveClient`.
- **A5** – ARCHITECTURE Area daten/Anmeldung: Nach HTTP 401 holt der Datenordner-Client ein neues Token mit MSAL
  `forceRefresh` (statt erneut das zwischengespeicherte); erst ein zweites 401 meldet „Anmeldung nötig“.
  `AccessTokenProviding` hat dafür `accessToken(forceRefresh:)` mit Vorgabe-Implementierung (additiv).
- **A6** – ARCHITECTURE Area daten (Auslöser): Nach `stop()` und erneutem `start()` prüft der erste Durchgang wieder
  alle Datensätze (Änderungen ohne Beobachter gehen nicht verloren).
- **A7** – FR-14 (Wechsel auf iCloud), UI-Spec des Datenorts, Hilfetext: Der Wechsel gelingt auch, wenn der letzte
  Abgleich scheiterte oder Änderungen ausstehen; der Controller hält das in `lastSwitchLeftPendingChanges` fest.
  **Die Oberfläche zeigt es noch nicht** (nicht mein Bereich): In `DataLocationSettingsViewModel.confirmSwitch` nach
  `controller.switchToICloud()` den Wert lesen (dazu `var lastSwitchLeftPendingChanges: Bool { get }` in
  `DataLocationControlling` aufnehmen; `DataLocationController` erfüllt es schon) und dann einen Hinweis zeigen, Text
  `setup.dataLocation.switchLeftPending` (siehe `strings-new.json`) – als Hinweis, nicht als Fehler (der Wechsel ist
  gelungen). Im Koppeln (`PairingFlowModel.confirm`, Fall iCloud) genauso.
- **A8** – Klassenkommentar `DataLocationController` angepasst; ARCHITECTURE Area daten (Wechsel auf iCloud): Ein
  Fehler beim Zusammenführen nach dem Übernehmen lässt den Wechsel nicht mehr scheitern.
- **A9** – FR-14, ARCHITECTURE Area daten: Ohne iCloud-Container-Kennung (`FrontstageCloudKitContainer`) bricht der
  Wechsel auf iCloud mit `DataLocationError.moveFailed` ab (Text vorhanden: `setup.dataLocation.error.failed`); der
  flüchtige Ersatz bleibt nur für Tests, Beispieldaten (`DebugLaunch.demoData`) und den Start ohne Kennung.

## Delegierte Entscheidungen (two-way)

- **A1 Status nach gescheitertem Zusammenführen: `failed` statt `idle`, `lastSuccess` trotzdem gesetzt** (delegiert).
  Grund: Der Fehler soll sichtbar bleiben, die Daten sind aber abgeglichen. Verworfen: `idle` mit Log allein
  (verschweigt den Fehler); den Durchgang als ganz gescheitert werten (wäre der alte Zustand).
- **A1 Testnaht:** `DataFolderSync.init` hat einen zusätzlichen Parameter `mergeDuplicates` mit Vorgabe (echtes
  Zusammenführen); sonst ließe sich ein Scheitern nicht testen. Verworfen: Fehler über einen kaputten Speicher
  erzwingen (mit SwiftData im Speicher nicht zuverlässig herstellbar).
- **A2 Grenze „Infrastruktur“:** wie `isInfrastructure` plus `resyncRequired` (delegiert). Verworfen: `throttled` je
  Datensatz weiterversuchen (verschärft die Drosselung).
- **A3 Ausgabeform:** Fallname über `Mirror` (ohne Werte), sonst `NSError`-Domain + Code. Ein Enum-Fall ohne Werte
  mit eigener Beschreibung ergibt nur den Typnamen (delegiert). Verworfen: `privacy: .private` an allen Stellen (Fehler
  wären im Feld gar nicht mehr lesbar).
- **A5 additiv über eine Protokoll-Anforderung mit Vorgabe-Implementierung** (delegiert): keine Signatur eines
  Aufrufers oder einer Test-Attrappe ändert sich. Nur `DataLocationTokenProvider` erzwingt das Erneuern; der Lese-
  Lieferant (`MicrosoftAccount.tokenProvider`, `Files.Read`) bleibt beim bisherigen Verhalten, `GraphClient` und
  `DirectOneDriveClient` wiederholen nach 401 ohnehin nicht.
- **A7 Beobachtbarer Wert statt geänderter Rückgabe** (delegiert): `switchToICloud()` ist Teil von
  `PairingControlling`; eine andere Rückgabe hätte Oberfläche und Test-Attrappen außerhalb meines Bereichs geändert.
  „Ausstehend“ heißt: Phase nach dem letzten Durchgang nicht `idle`, oder `pendingCount > 0`, oder das Buch hat
  ausstehende Kennungen. Verworfen: Wechsel abbrechen (Nutzer käme offline nie von OneDrive weg).
- **A8 Zusammenführen nach dem Übernehmen nur protokollieren** (`mergeDuplicatesLoggingFailure`, delegiert) statt den
  Kommentar zu ändern: Die Datensätze sind zu diesem Zeitpunkt schon gespeichert, ein Abbruch ließe den Datenort auf
  OneDrive und den iCloud-Speicher trotzdem verändert. Der `SyncMergeTrigger` des neuen Speichers führt beim Start
  erneut zusammen. Zusätzlich den Klassenkommentar ehrlich gemacht: Scheitert `apply`, ist der iCloud-Speicher
  womöglich schon teilweise beschrieben (nichts gelöscht).
- **A9 Fehlerfall `.moveFailed` wiederverwendet** (delegiert): Ein neuer Fall hätte den vollständigen `switch` in
  `DataLocationSettingsViewModel.errorKey(for:)` gebrochen. Prüfung über eine einspritzbare Funktion `canUseICloud`
  (Vorgabe `ModelContainerFactory.isICloudStoreAvailable`); Tests und Beispieldaten gelten als verfügbar.

## Vorlage (nicht geändert, Entscheidung offen)

- **A7, Folge 1 – Zurückwechseln auf OneDrive setzt auf den Ordnerstand zurück und belebt dort Gelöschtes.** Beim
  Beitreten gewinnt der Ordner (`DataFolderJoin`, lokale Stände mit `.distantPast`); in iCloud Geändertes oder
  Gelöschtes geht so verloren bzw. kehrt zurück. Empfehlung: beim Beitreten eines Ordners, dem dieses Gerät schon
  angehörte, lokale Stände mit ihrem echten `updatedAt` gegen die Dateien entscheiden lassen (wie im laufenden
  Abgleich), und für lokal fehlende Kennungen, die im Ordner leben, vorher fragen statt still zu beleben. Aufwand
  mittel (Kern `DataFolderJoin` + Controller + Tests), Risiko mittel (Nutzerdaten; one-way-nah, braucht ADR-Nachtrag
  zu ADR-0012).
- **A7, Folge 2 – Wechsel auf iCloud belebt in iCloud zwischenzeitlich Gelöschtes.** `apply` fügt nach Kennung ein und
  löscht nichts; was ein anderes Gerät in iCloud gelöscht hat, während dieses auf OneDrive war, kommt zurück.
  Empfehlung: kurzfristig dokumentieren (Hilfetext beim Wechsel); mittelfristig Löschmarken (wie im Datenordner) auch
  für iCloud – das ist eine Modelländerung (one-way, ADR-0020), deshalb hier nicht angefasst. Aufwand hoch, Risiko
  mittel.
- **A10 (a) – Vollscan nach jeder Fernänderung liest alle Zeichnungen und Bilder auf dem Hauptthread.** Empfehlung:
  `forceFullScan` nach `applyIncoming` auf die angewandten/gelöschten Kennungen begrenzen (`changedIDs` um
  `resolution.apply`-IDs und die Löschungen des Zusammenführens erweitern; `mergeDuplicates` müsste dazu die
  gelöschten Kennungen aller Merger zurückgeben) und `RecordCodec.exportAll` für den Prüfsummenvergleich ohne
  `attachmentData` laufen lassen (Anhänge erst beim Schreiben laden). Aufwand mittel, Risiko mittel (eine übersehene
  Kennung würde nicht geschrieben – Tests für jeden Merger nötig).
- **A10 (b) – Keine Regel gegen Duplikate für Klassenliste, Sitzregel, Sitzplan von zwei Geräten.** Empfehlung: je
  Modell einen natürlichen Schlüssel festlegen (Klassenliste: Klasse; Sitzplan/Sitzregel: Klasse + Raum bzw. Klasse)
  und im Kern einen Merger nach dem Muster `ThemeMerger` (ältester bleibt, Inhalt des zuletzt geänderten) ergänzen,
  in `mergeDuplicates()` einhängen. Für Schüler einer zusammengeführten Klassenliste zusätzlich die Zuordnungen im
  Sitzplan umhängen. Aufwand mittel bis hoch, Risiko mittel (falscher Schlüssel führt Getrenntes zusammen; vorher
  Glossar/PRD klären, welcher Schlüssel fachlich gilt).
- **A3 außerhalb meines Bereichs:** Dieselbe Form `String(describing: error), privacy: .public` steht noch in
  `Frontstage/App/DebugLaunch.swift`, `App/FrontstageApp.swift:77`, `Board/BoardScreen.swift:95`,
  `UI/DayView/DayViewModel.swift`, `UI/Preparation/LessonInfoEditor.swift`, `UI/Setup/HolidayImportModel.swift`,
  `UI/Setup/NonTeachingPeriodsViewModel.swift`, `UI/Shared/LessonActions.swift` (12 Stellen, u. a. „Klassenliste
  gescheitert“), `UI/WorkTime/WorkTimeCommandCenter.swift`, `Viewer/SolutionPaneModel.swift`,
  `WorkTime/WorkTimeLiveActivityController.swift`. Empfehlung: alle auf `LogSafeError.describe(error)` umstellen
  (mechanisch, Risiko gering), sobald die Branches zusammengeführt sind.
