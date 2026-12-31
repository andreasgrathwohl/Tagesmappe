# Verschlüsselung der App-Daten Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Die App und der Rückmeldedienst verschlüsseln sensible Daten selbst, bevor sie sie speichern – lokal, in iCloud, in OneDrive und auf dem Server.

**Architecture:** Der Kern kennt Rahmenformat, Wiederherstellungscode und Dateiformat 2; das Verfahren selbst (AES-256-GCM, HKDF) kommt aus CryptoKit.
Jeder SwiftData-Datensatz bekommt ein Feld `sealedContent` und einen einzigen Zugang `content` (der vorhandene `…Payload`-Typ des Kerns): vor der
Umstellung liest und schreibt er die alten Felder, danach nur das verschlüsselte. Ein `DataVault` hält Schlüssel, Schalter und Zwischenspeicher.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, CryptoKit, Schlüsselbund; Python 3.12, FastAPI, SQLite, `cryptography`; Tests mit Swift Testing und pytest.

**Spec:** `docs/adr/0031-sensible-daten-in-der-app-verschluesseln.md` (angenommen), ergänzt durch `docs/adr/0032-…`; NFR-5, RISK-25.

> **Stand 2026-12-31:** Teile A bis F gebaut (Auslieferung mit 0.1.13). Der App-Teil liegt unter `Shared/Sealing/` und `Frontstage/Data/Sealing/`.
> Offen: der volle CI-Lauf, Bilder, CloudKit-Schema V7 (Freigabe Andreas), Prüfung am Gerät (Prüfliste Abschnitt 19).

## Global Constraints

- „sensible daten muss die app egal wo sie die daten abspeichert verschlüsseln!“ (Andreas). Im Zweifel nicht speichern statt Klartext speichern.
- AES-256-GCM aus CryptoKit, kein eigenes Verfahren, keine neue Swift-Abhängigkeit (Exportangabe: „limited to that within the Apple operating system“).
- Schema nur additiv (ADR-0020): neue optionale Felder auf oberster Ebene, V7, `MigrationStage.lightweight`; Regeln der iCloud-Spiegelung (ADR-0002).
- Umstellung erst auf Tipp (E6). Vorher schreibt die App bytegleich wie v0.1.11.
- Nie Schlüssel, Code oder Inhalte in Protokollen. Beispiele neutral (`8b`, erfundene Namen).
- Bezeichner englisch, Kommentare und Texte deutsch; neue Begriffe zuerst ins Glossar.
- App-Code baut unter Windows nicht: `scripts/swift-parse.ps1` und Durchsicht vor dem **einen** CI-Lauf.
- Die CloudKit-Übertragung von V7 nach Production ist unumkehrbar: nur nach Freigabe und Anmeldung durch Andreas.

## Entscheidungen und Gründe

- **`content` je Datensatz statt zweitem Speicher.** Verworfen: Arbeitsspeicher-Datenbank im Klartext mit verschlüsseltem Spiegel auf der Platte –
  kein Umbau der Zugriffe, aber jeder Start müsste alles entschlüsseln, und alle Tafelbilder lägen im Arbeitsspeicher.
- **Alte Felder nach der Umstellung leer.** `content` ist danach der einzige Zugang. Weil ein vergessener Zugriff auf ein altes Feld fehlerfrei
  übersetzt und nur Leeres liest, laufen die Tests des `DataStore` zusätzlich mit eingeschalteter Verschlüsselung.
- **Netz beim Speichern:** `saveAndBump()` verschlüsselt jeden geänderten Datensatz, der noch Klartext trägt; gelingt das nicht, wird nicht gespeichert.
- **Unbekannter Schlüssel:** Der Datensatz bleibt liegen und wird überall übergangen (nie zusammengeführt, nie überschrieben, nie als gelöscht gemeldet).
- **Unbekannte Felder** einer neueren Version bleiben beim Schreiben erhalten (Regel aus ADR-0020 auch im verschlüsselten Inhalt).
- **Geheimnis 128 Bit, Schlüssel 256 Bit:** Der Wiederherstellungscode ist das Geheimnis selbst (28 Zeichen, 7 Vierergruppen, zwei davon Prüfzeichen).
  Datenschlüssel und Kennung entstehen daraus per HKDF-SHA256. 128 Bit Zufall sind nicht erratbar; 256 Bit ergäben 52 Zeichen zum Abtippen.
- **Mehrere Schlüssel:** Schalten zwei Geräte zugleich ein, bleiben beide Schlüssel lesbar; geschrieben wird mit dem älteren.
- **Andere Geräte** erkennen die Umstellung am ersten verschlüsselten Datensatz bzw. an `library.json` Version 2 und ziehen von selbst nach.
- **Datenordner:** Umgeschriebene Dateien behalten `updatedAt` und `deviceID`, sonst verlöre eine noch nicht gesendete Änderung eines anderen Geräts.
  Anhänge behalten ihren Namen und werden überschrieben, damit die lesbare Fassung sofort ersetzt ist.
- **Geräteablagen** (Buch, Entwurf, Vorschau, Notiz-Zwischenspeicher, Widget) sind immer verschlüsselt, ohne Schalter, mit einem Schlüssel, der das
  Gerät nie verlässt. Fehlt der Schlüsselbund, gilt ein Schlüssel nur für diesen Lauf; nach dem Neustart gilt die Datei als nicht vorhanden.
- **Zwischenspeicher für Material bleibt lesbar:** Er enthält Kopien des ausgenommenen Materials, und PDF- und Videoanzeige brauchen eine Datei.
  Abweichung von E1, festgehalten in ADR-0032.
- **Dienst:** Ohne Variable `DATA_KEY` läuft er wie bisher weiter (mit Warnung), weil Dockhand `main` von selbst ausrollt. Mit ihr verschlüsselt er beim
  Start auch den Bestand.

## Review Focus

1. Schlüssel fehlt (neues Gerät, Schlüsselbund leer): Die App fragt nach dem Code und verändert keinen Datensatz.
2. Abbruch mitten in der Umstellung: Der nächste Start macht weiter; gemischter Bestand bleibt vollständig lesbar.
3. Ein altes Gerät schreibt nach der Umstellung noch Klartext: wird übernommen und verschlüsselt.
4. Falsch abgetippter Code: Meldung an der Eingabe, kein Schlüssel gespeichert; `0/O`, `1/I/L` und Kleinschreibung werden verstanden.
5. Verändertes Byte: Datensatz wird übergangen, nicht geleert und nicht als gelöscht abgeglichen.

---

## Teil A – Rückmeldedienst (unabhängig, eigener Branch `feature/dienst-verschluesselung`)

### Task A1: Verschlüsseln und Bestand umstellen

**Files:** Create `server/src/frontstage_service/crypto.py`, `server/tests/test_crypto.py`; Modify `settings.py`, `repository.py`, `attachments.py`, `db.py`
(Migration), `deps.py`/`app.py` (Verdrahtung), `server/pyproject.toml` (`cryptography`), `server/deploy/docker-compose.yml`, `server/README.md`.

**Interfaces:** Produces `class ContentCipher: __init__(key: bytes)`, `encrypt(plain: bytes, context: str) -> bytes`, `decrypt(blob: bytes, context: str) -> bytes`,
`encrypt_text(value, context) -> str`, `decrypt_text(value, context) -> str`; Rahmen `b"FSV1" + nonce(12) + ciphertext+tag`, Text als `"fsv1:" + base64`.

- [x] Tests: `text`, `topic`, `note`, `device_info` und Bilddateien enthalten den Beispieltext nicht (Rohbytes der Datenbank samt `-wal`, jede Datei unter
  `DATA_DIR`); Lesen, Export und Verwaltung zeigen ihn unverändert; falscher Schlüssel und vertauschte Kennung werfen; Bestand im Klartext ist nach dem
  Start verschlüsselt, zweiter Start ändert nichts, `VACUUM` entfernt Klartextreste; ohne `DATA_KEY` läuft alles wie bisher und meldet eine Warnung;
  ist schon verschlüsselt und `DATA_KEY` fehlt oder ist falsch, startet der Dienst nicht.
- [x] Kontext: `feedback:<id>:<spalte>` bzw. `attachment:<id>:<position>`. `DATA_KEY`: 32 Byte als base64.
- [x] `uv run pytest`, `uv run ruff check`; Commit.

## Teil B – Kern (lokal testbar)

### Task B1: Rahmen, Kontext und Verfahren

**Files:** Create `Packages/FrontstageCore/Sources/FrontstageCore/Sealing/{SealedFrame,SealingContext,ContentSealer,AESContentSealer}.swift`; Test `…/Sealing/…Tests.swift`.

**Interfaces:** Produces
- `struct DataKeyID: Hashable, Codable, Sendable { init(bytes: Data)?; bytes: Data (4); text: String (8 Hexziffern) }`
- `struct SealedFrame { keyID; box: Data; init(keyID:box:); init?(_ data: Data); var data: Data }`, Aufbau `"FSE1" + keyID + box`
- `enum SealingContext { record(SyncModel, UUID), attachment(UUID, field), envelope(SyncModel, UUID, updatedAtText, deviceID), penNoteFile, local(String); var bytes: Data }`
- `protocol ContentSealer: Sendable { keyID; func seal(_:as:) throws -> Data; func open(_:as:) throws(SealingError) -> Data }`
- `enum SealingError { notSealed, unknownKey(DataKeyID), notAuthentic }`
- `struct AESContentSealer` nur `#if canImport(CryptoKit)`: `init(secret: RecoverySecret)`, `init(localKey: Data)`

- [x] Tests: Rahmen hin und zurück; zu kurz oder fremd → `nil`; Kontexte paarweise verschieden; unter macOS feste Prüfwerte (aus Python `cryptography`),
  falscher Schlüssel, vertauschter Kontext, jedes veränderte Byte → `notAuthentic`.

### Task B2: Wiederherstellungscode

**Files:** Create `Sealing/RecoverySecret.swift`. **Interfaces:** `struct RecoverySecret { bytes: Data (16); static func random(); var code: String; init?(code: String) }`

- [x] Tests: 28 Zeichen in 7 Vierergruppen, Alphabet ohne I L O U; `o→0`, `i/l→1`, Kleinschreibung, Leerzeichen und Bindestriche egal; jede Änderung
  eines Zeichens und jede Vertauschung zweier verschiedener Nachbarn wird abgelehnt.

### Task B3: Inhalt verschlüsseln, Unbekanntes erhalten

**Files:** Create `Sealing/SealedPayload.swift`. **Interfaces:** `enum SealedPayload { static func seal<P: Codable>(_:previous: Data?, as:with:) throws -> Data;
static func open<P: Codable>(_:from:as:with:) throws -> (payload: P, raw: Data) }`

- [x] Tests: Beispielname steht in keinem Byte (jede der 18 Arten); ein unbekanntes Feld überlebt Lesen–Ändern–Schreiben; ein auf `nil` gesetztes
  bekanntes Feld kommt nicht zurück.

### Task B4: Datenordner Format 2

**Files:** Modify `RecordEnvelope.swift`, `DataFolderCoding.swift`, `LibraryMarker.swift`, `SyncLedger.swift`, `DataFolderPlanner.swift`, `IncomingResolver.swift`.

**Interfaces:** `RecordEnvelope.sealedFormatVersion = 2`, `currentFormatVersion = 2`; `DataFolderCoding.encode(_:sealer: (any ContentSealer)? = nil)`,
`decode(_:sealers: [DataKeyID: any ContentSealer] = [:])`, `encodeAttachment/decodeAttachment`; `ReadOutcome.locked(DataKeyID)`;
`LedgerEntry.isSealed: Bool?`; `DataFolderPlanner.resealing(ledger:payloads:) -> [RecordEnvelope]`; `LibraryMarker.keyID: DataKeyID?`.

- [x] Tests: ohne `sealer` bytegleich wie bisher; Format 2 ohne `payload`-Schlüssel und ohne Klartext; fehlender Schlüssel → Kennung wartet, Datei
  unberührt; Umschreiben behält `updatedAt`/`deviceID`, lässt Ausstehende und Löschmarken aus; ein v1-Leser meldet `unsupportedFormatVersion(2)`.

### Task B5: Koppeln mit Geheimnis

**Files:** Modify `PairingPayload.swift`. **Interfaces:** `secret: RecoverySecret?`, `expiresAt: Date?`, Version 2 nur mit Geheimnis; `isExpired(now:)`; Gültigkeit 5 Minuten.

- [x] Tests: ohne Geheimnis Text wie bisher (`v=1`); mit Geheimnis `v=2`; abgelaufen erkannt; `description` nennt das Geheimnis nie.

## Teil C – App-Speicher

### Task C1: Schlüsselbund und `DataVault`

**Files:** Create `Frontstage/Data/Sealing/{DataKeyStore,DataVault,SealedRecord}.swift`; Test `FrontstageTests/Data/Sealing/…`.

**Interfaces:** `protocol DataKeyStoring { func load() throws -> [StoredDataKey]; func add(_:) throws }`, `KeychainDataKeyStore` (synchronisiert, `AfterFirstUnlock`),
`InMemoryDataKeyStore`; `final class DataVault: Sendable { isSealing; keyIDs; activeKeyID; sealer(for:); enable(secret); add(secret); … }`;
`protocol SealedRecord: PersistentModel { associatedtype Content; static var syncModel; var sealedContent: Data?; var plainContent: Content {get set}; func clearPlainContent() }`
mit `content`, `isReadable`.

### Task C2: Schema V7 und alle Zugriffe über `content`

**Files:** Create `FrontstageSchemaV6.swift` (eingefroren); Modify `FrontstageSchema.swift`, alle 18 `Records/*.swift` (`sealedContent`; Anhänge zusätzlich
`sealedDrawing`, `sealedBackgroundImage` mit `.externalStorage`), `RecordConversion.swift`, `CoursePlanRecordConversion.swift`, `DataStore*.swift`,
`RecordCodec.swift`, `BoardSession.swift`, `BoardStore.swift`, `PreparationStore.swift`, `PenNoteStore.swift`, `InkAutoSaver.swift`, `ViewerModel.swift`.

- [x] Vorhandene Tests bleiben unverändert grün (Klartextbetrieb); dieselben Suiten laufen ein zweites Mal verschlüsselt.
- [x] Datenbankdatei samt `-wal` und externer Ablage nach dem Beispielnamen durchsuchen: kein Treffer.

### Task C3: Umstellung und Datenordner

**Files:** Create `Sealing/SealingMigrator.swift`; Modify `DataFolderSync.swift`, `DataLocationController.swift`, `SyncMergeTrigger.swift`.

- [x] Tests: Einschalten verschlüsselt alles in Schritten von 200 und ist wiederholbar; zweites Gerät zieht nach; Datenordner enthält danach keinen
  Klartext (JSON und Anhänge); Umzug iCloud ↔ OneDrive bleibt verschlüsselt; unlesbare Datensätze brechen den Umzug ab.

## Teil D – Geräteablagen

### Task D1: `LocalSealer`

**Files:** Create `Shared/LocalSealer.swift`; Modify `LedgerStore`, `FeedbackDraftStore`, `PendingImportStore`, `DirectPenNoteCache`, `PendingPenNoteMoves`,
`PresentationRenditionStore` (nur Textstruktur), `WorkTimeAppGroup`, `QuickAccessHistoryStore`, `project.yml` (gemeinsame Schlüsselbund-Gruppe für App und Widget).

- [x] Alte Klartextdatei wird gelesen und beim nächsten Schreiben ersetzt; kein Beispielname in Datei oder App-Gruppe.

### Task D2: Notiz-Dateien neben dem Material

**Files:** Modify `PenNoteFileStore.swift`, `GraphPenNoteFiles.swift`. Nach der Umstellung verschlüsselt, davor wie bisher; lesbare Dateien bleiben lesbar.

## Teil E – Oberfläche

### Task E1: Einschalten, Code, Eingabe, Koppeln

**Files:** Create `Frontstage/UI/Setup/Encryption/{EncryptionSettingsView,EncryptionSetupModel,RecoveryCodeView,KeyMissingView}.swift`; Modify `SetupView`,
`RootView`, `PhoneRootView`, `PhoneSetupView`, `PairingFlowModel`, `PairingSheet`, `PairingCodeView`, `Localizable.xcstrings`, Hilfeartikel.

- [x] Ablauf: Hinweis „erst alle Geräte aktualisieren“ → Code zeigen, drucken, teilen → zwei Gruppen abtippen → Umstellung mit Fortschritt.
- [x] Heute zeigt einen Hinweis, bis eingeschaltet ist. Fehlt der Schlüssel, steht statt der Bereiche die Eingabe des Codes.

## Teil F – Dokumente und Abnahme

ADR-0032, PRD (NFR-5, FR-29 ff., AK, Glossar), ARCHITECTURE, DESIGN (UI-47), Hilfe, Datenschutzseite, README, wiki, `docs/release/README.md` (Export, CloudKit),
Prüfliste. Danach Kern-Tests, `swift-parse`, Durchsicht, **ein** voller Lauf, Bilder ansehen, PR.
