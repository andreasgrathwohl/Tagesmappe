# OneDrive-Material direkt wählen — Implementation Plan (Teilplan 22)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ist die Lehrkraft bei Microsoft angemeldet, wählt sie Material direkt aus ihrem OneDrive, ohne Ordnerfreigabe, auf jedem Gerät (FR-3.5, ADR-0022). Öffnen, Bereithalten, Stiftnotizen neben dem Dokument und Neu verknüpfen funktionieren dafür über Microsoft Graph. Für alle übrigen Anbieter bleibt die Ordnerfreigabe (ADR-0003).

**Architecture:**
- Ein direkt gewählter Verweis ist ein gewöhnlicher `MaterialReference` (keine neuen Felder, ADR-0020): `folderGrantName` = fester Name `DirectOneDrive.grantName`, `relativePath` = Pfad ab der OneDrive-Wurzel (NFC), `oneDriveItemID` und `oneDriveDriveID` gesetzt. Erkannt wird er an `MaterialReference.isDirectOneDrive` (berechnet, ändert die Kodierung nicht).
- Reine Entscheidungen liegen im Kern (`Packages/FrontstageCore/Sources/FrontstageCore/Storage/OneDrive/`): Verweis bauen und nach Umbenennen nachziehen, Zustand des Materials, Öffnen-Weg, Ordnerliste der Auswahl, Abgleich des Notiz-Spiegels. Unter Windows testbar.
- In der App spricht `DirectOneDriveClient` Graph (eigener schmaler Client, Token nur an `graph.microsoft.com`, NFR-2). `DirectMaterialService` hält PDFs und Bilder im Zwischenspeicher `Caches/DirectMaterial/` bereit (nie in der Ablage, FR-3.4). `StorageService` verzweigt bei direkten Verweisen in diese Wege; Oberflächen sprechen weiter nur `StorageService` an.
- Stiftnotizen (ADR-0011): `GraphPenNoteFiles` spiegelt den Notiz-Ordner und die Notiz-PDFs eines Dokuments in einen temporären Ordner, lässt `PenNoteFileStore` unverändert darauf arbeiten und lädt danach nur die Unterschiede hoch bzw. löscht sie (`Files.ReadWrite`). Fehlt die Zustimmung, landen die Notizen wie heute bei schreibgeschützten Orten im Ersatz in den App-Daten.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, Microsoft Graph v1.0 (REST), MSAL (vorhandene Hülle `MicrosoftAccount`).

**Spec:** ADR-0022 (accepted, Option 2) und FR-3.5 in `docs/PRD.md`. Dieser Plan legt die vier offenen Punkte der ADR fest (Abschnitt „Entscheidungen“). Bindend daneben: ADR-0002, ADR-0003, ADR-0009, ADR-0011, ADR-0019, ADR-0020, FR-3.4, FR-6.1, FR-6.3, NFR-1, NFR-2.

**Grundlage im Repo:** Branch `feature/onedrive-direkt` auf `fix/testflight-rueckmeldungen` (dort liegen ADR-0022 und FR-3.5, noch nicht auf `main`). Gemergt wird nach diesem Branch.

## Bestand (vorhanden, wird genutzt) und Neues

Vorhanden, unverändert genutzt:
- `MaterialReference` (Felder s. o.) — `Packages/FrontstageCore/Sources/FrontstageCore/Data/MaterialReference.swift`
- `OneDriveIdentifiers(reference)` — `Frontstage/Presentation/PresentationRenditionStore.swift`; `PresentationRenditionStore.baseName(for:)` für sichere Dateinamen
- `RedirectWithoutAuthorization`, `GraphError` — `Frontstage/Storage/OneDrive/GraphClient.swift`
- `MicrosoftAccount.dataLocationScopes`, `accessToken(scopes:)`, `requestScopes(_:anchor:)`, `DataLocationTokenProvider`, `tokenProvider` — `Frontstage/Storage/OneDrive/MicrosoftAccount.swift`
- `InkCommitService.requestWriteAccess(account:anchor:)` — `Frontstage/Presentation/InkCommitService.swift` (still, sonst interaktiv)
- `PenNoteFileStore` (`read`, `write`, `removeCommitted`, `writePDF`, `removePDF`, `existingNotesPaths`, `apply`) — `Frontstage/Viewer/PenNotes/PenNoteFileStore.swift`; `PenNoteWriteError.notWritable` → Ersatz in `PenNoteStore` (`location = .appDataFallback`)
- `PenNoteFileLayout.isNotesPath`, `notesFolderName`, `notesPDFSuffix` — `Packages/FrontstageCore/Sources/FrontstageCore/PenNotes/PenNoteFileLayout.swift`
- `OpenRouter.route`, `OpenContext`, `OpenRoute`, `MaterialAvailability`, `UnavailableReason` — `Packages/FrontstageCore/Sources/FrontstageCore/Storage/{OpenRouter,MaterialAvailability}.swift`
- `OneDriveFolderMatching.rootRelativePath(of:)` (Muster für `parentReference.path`) — `…/Storage/OneDrive/OneDriveFolderMatching.swift`
- `MaterialReferenceStore.replaceReferences(atLocation:with:)`, `folderGrantNames()` — `Frontstage/Storage/MaterialReferenceStore.swift`
- `FolderGrantStore.add/rename`, `FolderGrantError.nameInUse` — `Frontstage/Storage/FolderGrantStore.swift`, `FolderGrant.swift`
- `AnchorHolder`, `AnchorReader` — `Frontstage/UI/Setup/Pairing/PairingSheet.swift`
- `StubURLProtocol`, `FakeTokens` — `FrontstageTests/Storage/StubURLProtocol.swift`; `SpyHandOff` (Übergabe-Attrappe) — `FrontstageTests/Storage/StorageServiceTests.swift`; `FakeStorage` (`MaterialStorage`-Attrappe) — `FrontstageTests/TestSupport/FakeStorage.swift`
- `HelpContentTests` — `Packages/FrontstageCore/Tests/FrontstageCoreTests/Help/HelpContentTests.swift`

Geändert (vorhanden, erweitert): `StorageService`, `DocumentHandingOff` + `SystemDocumentHandOff` (neue Methode `openWebAddress(_:)`), `MaterialStorage`, `StoragePenNoteFiles`, `ScopedServicesHolder.services(for:)` in `Frontstage/App/ScopedAppContent.swift`, `LessonActions`, `LessonDetailView`, `SolutionPicking`, `DayView`, `StorageSettingsViewModel`/`StorageSettingsView`, `FolderGrantStore`, `Localizable.xcstrings`.

Neu: alles unter „Create“ in den Tasks.

## Global Constraints

- **One-way-Entscheidungen, die ADR-0022 nicht trifft** (z. B. ein neues gespeichertes Feld, ein neuer gespeicherter Enum-Fall, eine Änderung der Bedeutung von `relativePath` für Freigaben): nicht treffen, anhalten und mit Empfehlung an die Hauptsitzung melden.

- **Datenformat (ADR-0020):** `MaterialReference` bekommt kein gespeichertes Feld. Erlaubt sind berechnete Eigenschaften und Konstanten in Erweiterungen; ein Test hält fest, dass die JSON-Kodierung eines direkten Verweises genau die sechs bekannten Schlüssel trägt (Task 2). Keine neue `VersionedSchema`-Version, kein neuer Fall in einem gespeicherten Enum (auch nicht in `UnavailableReason`).
- **Fester Freigabename:** `DirectOneDrive.grantName = "OneDrive (direkt)"`. Er ist reserviert: Eine Ordnerfreigabe mit diesem Namen lässt sich nicht anlegen oder umbenennen (`FolderGrantError.nameInUse`), und „Auf diesem Gerät noch nicht freigegeben“ zeigt ihn nie.
- **Nie in die Ablage (FR-3.4):** PDFs und Bilder liegen nur in `Caches/DirectMaterial/`. Graph schreibt ausschließlich Pfade, die `PenNoteFileLayout.isNotesPath` zulässt (Notiz-Ordner, Notiz-PDF), nie das Original. Ein Test prüft, dass der Spiegelabgleich andere Pfade verwirft.
- **Token (NFR-2):** nur an `graph.microsoft.com`; Inhalte über die 302-Umleitung ohne `Authorization` (`RedirectWithoutAuthorization`). Ein `@odata.nextLink`, der nicht auf `https://graph.microsoft.com/` zeigt, wird nicht angefragt.
- **Berechtigungen:** Auswahl, Öffnen und Bereithalten mit `Files.Read` (vorhandener Token). Stiftnotizen mit `Files.ReadWrite` (`MicrosoftAccount.dataLocationScopes`, still; fehlt die Zustimmung → `PenNoteWriteError.notWritable` → Ersatz).
- **Graph-Belege (Context7, `/microsoftgraph/microsoft-graph-docs-contrib`, 2026-12-12):**
  - `GET /drives/{d}/items/{id}/children` und `GET /me/drive/root/children`: Seiten zu 200, weiter über `@odata.nextLink`.
  - `GET /me/drive/root/search(q='…')`: Treffer mit `@odata.nextLink`.
  - `GET /me/drive/recent` ist abgekündigt und liefert ab November 2026 nichts mehr → keine Liste „zuletzt verwendet“ aus Graph.
  - `PUT /drives/{d}/items/{parent-id}:/{filename}:/content` bis 250 MB, `Content-Type: text/plain` → Notiz-Dateien ohne Upload-Sitzung.
  - `DELETE /drives/{d}/items/{id}` legt in den Papierkorb, optional `If-Match`.
- **Code-Sprache (ADR-0009):** Bezeichner englisch, Kommentare deutsch, nicht offensichtliche Swift-Idiome als `Swift-Hinweis:`. Glossar: `Bereithalten` = `prefetch`, `Neu verknüpfen` = `relink`, `Zustand des Materials` = `MaterialAvailability`.
- **Texte** deutsch in `Frontstage/Resources/Localizable.xcstrings`, Schlüssel englisch mit Präfix `oneDrivePicker.` bzw. vorhandene Präfixe. Hilfetext `help.storage.body` bleibt bei 80 bis 250 Wörtern ohne `@` und `%` (`HelpContentTests`).
- **Datenhygiene:** Tests und Beispiele mit erfundenen Namen (`Vokabeltest 8b.pdf`, `Englisch/Unit 3.pptx`), erfundenen Kennungen (`drive-1`, `item-1`); keine Tenant- oder Client-IDs.
- **Prüfen:**
  - Kern: `powershell -File .\scripts\swift-test.ps1` (`-Filter <Suite>`).
  - App: `powershell -File .\scripts\swift-parse.ps1`, danach den Diff auf Typfehler durchsehen.
  - **Kein CI-Lauf in diesem Teilplan** (Vorgabe der Hauptsitzung). Der gesammelte Lauf kommt später; bis dahin sind App-Tests nur geschrieben, nicht ausgeführt.
- **Nummern (von der Hauptsitzung zugeteilt, parallel arbeiten andere Sitzungen):** AK-100 bis AK-104, Q-60, Q-61, RISK-19, UI-25. Keine anderen neuen Nummern.
- Commit nach jedem Task, Zeile `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Kein Push, kein PR.

## Entscheidungen & Begründung

Die Option ist entschieden (ADR-0022, Andreas, one-way). Alles hier ist two-way und *delegiert* (Auftrag der Hauptsitzung 2026-12-12: two-way selbst entscheiden, Gestaltung nach Apples HIG).

- **Fester Name „OneDrive (direkt)“** *(delegiert)*: Die ADR legt fest, *dass* ein fester Name den Weg kennzeichnet; der Wortlaut steht in jedem direkten Verweis. Lesbar gewählt, weil ältere App-Fassungen ihn unter „Auf diesem Gerät noch nicht freigegeben“ zeigen: Gibt man dort die OneDrive-Wurzel unter diesem Namen frei, lösen die Pfade sogar auf. Verworfen: „OneDrive“ (häufigster Name echter Freigaben, Verwechslung), ein unlesbarer Schlüssel. Umkehrbar: Eine spätere Fassung kann einen zweiten Namen als gleichbedeutend lesen.
- **Pfad ab der OneDrive-Wurzel** *(ADR)*, nachgezogen beim Zugriff *(delegiert)*: Findet Graph die Datei über ihre Kennung unter neuem Namen oder Ort, schreibt die App Pfad und Anzeigenamen an alle Zuordnungen des alten Ortes (wie heute die Kennungen). Grund: `locationKey` hängt am Pfad; ohne Nachziehen zeigte die Stunde einen veralteten Namen.
- **Auswahl: Ordner durchblättern und Suche, keine Liste „zuletzt verwendet“** *(delegiert)*: Eigenes Blatt mit `NavigationStack`, Ordner zuerst, dann Dateien, je alphabetisch; `.searchable` sucht im ganzen OneDrive. Eine Datei tippen wählt sie und schließt das Blatt (wie die Dateiauswahl des Systems im Einzelmodus). Verworfen: „zuletzt verwendet“ über Graph (abgekündigt, liefert seit November 2026 nichts), Mehrfachauswahl (seltener Fall, mehr Bedienung; Revisit if gewünscht). „Mit mir geteilt“ und Teams-Bibliotheken bleiben außen vor (Q-60).
- **Einstieg** *(delegiert)*: Ist die Lehrkraft angemeldet, wird „Material hinzufügen“ zu einem Menü mit „Aus OneDrive“ (zuerst) und „Aus Dateien“. Ohne Anmeldung bleibt der Knopf wie bisher. Grund (HIG „Menus“): zwei gleichwertige Quellen, ein Ort; der häufigere Weg steht oben.
- **Bereithalten über Graph in den Zwischenspeicher** *(ADR, Ausgestaltung delegiert)*: PDFs und Bilder der kommenden Stunden (heute und nächster Unterrichtstag, wie `PrefetchPlanner`) und beim Zuordnen werden über `GET …/content` geladen und mit eTag in `Caches/DirectMaterial/<drive>_<item>.<endung>` abgelegt. Vor dem Öffnen prüft die App online den eTag und lädt bei Änderung neu; offline zeigt sie die gespeicherte Fassung nur, wenn sie aktuell war (`onDevice(isCurrent:)` wie bisher: ein älterer Stand wird nie still gezeigt). Office-Dateien brauchen keine Kopie (Cloud-Dokument). Kosten: iOS darf `Caches` leeren; dann lädt das nächste Bereithalten neu.
- **Öffnen** *(delegiert)*: PDF/Bild → eigene Anzeige aus dem Zwischenspeicher. Präsentation → Anzeige über die Folien-Fassung (FR-6.4, Kennungen vorhanden). Office-Datei mit Office-App → Cloud-Dokument (FR-5.1). Sonst (andere Dateiart oder keine Office-App) → die OneDrive-Webadresse der Datei im System öffnen (OneDrive-App oder Browser). Verworfen: eine heruntergeladene Kopie an eine andere App übergeben; Änderungen dort landeten in der Kopie, nicht in der Ablage (FR-3.4: ein Stand).
- **Stiftnotizen über Graph-Spiegel** *(ADR: über Graph hochladen; Ausgestaltung delegiert)*: Notiz-Ordner und Notiz-PDFs des Dokuments werden je Vorgang in einen temporären Ordner geladen, `PenNoteFileStore` arbeitet unverändert darauf, danach werden nur geänderte Dateien hochgeladen und verschwundene gelöscht. Grund: dieselbe geprüfte Logik (Zusammenführen fremder Seiten, Ausweichnamen, Umbenennen) für alle drei Wege. Kosten: je Speichern einige Graph-Anfragen; gleichzeitiges Schreiben zweier Geräte in dieselbe Stunden-Datei innerhalb weniger Sekunden kann eine Seite des anderen überschreiben (wie bei Dateianbietern ohne Koordination; RISK-19).
- **Zustimmung zu `Files.ReadWrite`** *(delegiert)*: Beim ersten Öffnen der OneDrive-Auswahl fragt die App still; fehlt die Zustimmung, zeigt die Auswahl unten einen Hinweis mit „Erlauben“. Lehnt die Lehrkraft ab, funktioniert alles außer Notizen neben dem Dokument (Ersatz in den App-Daten). Verworfen: bei jeder Notiz interaktiv fragen (Unterbrechung im Unterricht).
- **Abmelden** *(delegiert)*: Zuordnungen bleiben unverändert (Daten gehören der Lehrkraft, nach erneuter Anmeldung wieder erreichbar). Direkt gewähltes Material gilt als „nicht verfügbar“ mit Hinweis auf die Anmeldung; der Zwischenspeicher `Caches/DirectMaterial/` wird geleert (die Dateien gehören zum Konto). Gibt es direkte Zuordnungen, fragt „Abmelden“ vorher nach und sagt das. Verworfen: Zuordnungen löschen (unumkehrbar), Zwischenspeicher behalten (Dateien eines abgemeldeten Kontos blieben lesbar).
- **Lösung (FR-6.3) bei direktem Blatt** *(delegiert)*: Kein automatischer Vorschlag (der bräuchte eine Graph-Abfrage im synchronen Ablauf); die OneDrive-Auswahl öffnet im Ordner des Blatts und zeigt nur PDFs und Bilder. Kosten: ein Tipp mehr als bei Freigaben. Revisit if am Gerät vermisst.
- **Neu verknüpfen bei direktem Verweis** *(delegiert)*: Die OneDrive-Auswahl statt der Dateiauswahl. Notizen mitnehmen geht zwischen zwei direkten Verweisen; zwischen Freigabe und direkt nicht (Meldung „Notizen konnten nicht mitgenommen werden“).
- **UI-25** *(delegiert, am Gerät bestätigen)*: Auswahl-Blatt nach HIG (Listen, Suche, Leerzustände, Fehlermeldungen in einer Zeile mit Ausweg). Steht in `DESIGN.md`.

## Review Focus

1. **Kein neues Feld:** Kodierter direkter Verweis hat genau `folderGrantName, relativePath, displayName, fileKind, oneDriveItemID, oneDriveDriveID` (Task 2, `directReferenceEncodesKnownKeysOnly`).
2. **Spiegel schreibt nie das Original:** Der Abgleich verwirft jeden Pfad außerhalb von `isNotesPath` (Task 2, `mirrorDiffIgnoresForeignPaths`).
3. **Offline nie ein alter Stand still:** Zwischenspeicher mit veraltetem eTag ergibt offline `onDevice(isCurrent: false)` (Task 2, `staleCacheOfflineIsNotCurrent`).
4. **Abgemeldet:** direkte Verweise → `unavailable(.grantMissing)`, Zuordnungen unverändert, Zwischenspeicher leer (Task 2 und Task 5).
5. **Reservierter Name:** keine Freigabe, keine Zeile „fehlt auf diesem Gerät“ (Task 2, Task 7).

---

### Task 1: Dokumente — FR-3.5 ausformulieren, AK, Fragen, Risiko, UI-25, Architektur

**Files:** `docs/PRD.md`, `DESIGN.md`, `docs/ARCHITECTURE.md`, `wiki/Fahrplan.md`, `docs/sessions/2026-12-12.md`

- PRD: FR-3.5 um „Präzisiert 2026-12-12 (Teilplan 22)“ ergänzen (Auswahl, Bereithalten, Notizen, Abmelden in je einem Satz). AK-100 bis AK-104, Q-60, Q-61, RISK-19, Coverage-Zeile FR-3.5 → AK-100 bis AK-104, `## Changes`.
  - AK-100 (FR-3.5): Aufbau: iPad bei Microsoft angemeldet, keine Ordnerfreigabe; in OneDrive `Englisch/Unit 3.pptx` und `Englisch/Vokabeltest 8b.pdf`. Handlung: beide über „Material hinzufügen › Aus OneDrive“ der 2. Stunde 8b zuordnen, in der Tagesansicht öffnen. Ergebnis: Präsentation in der Anzeige oder in PowerPoint, PDF in der Anzeige. Am zweiten Gerät nach der Anmeldung ebenso, ohne Freigabe.
  - AK-101 (FR-3.5, NFR-1): Aufbau: direkt gewähltes PDF für morgen. Handlung: App mit Netz öffnen, dann Flugmodus, PDF öffnen. Ergebnis: öffnet in der Anzeige. Wird die Datei danach in OneDrive geändert und das Gerät ist offline, zeigt die Kachel „älterer Stand“ statt still den alten.
  - AK-102 (FR-3.5, FR-6.1): Handlung: auf ein direkt gewähltes PDF schreiben, Anzeige schließen. Ergebnis: neben der Datei in OneDrive liegen `Vokabeltest 8b.frontstage-notizen/` und `Vokabeltest 8b – Notizen 8b <Datum>.pdf`; das zweite Gerät zeigt die Notizen. Ohne Zustimmung zu `Files.ReadWrite`: Notizen bleiben in der App erhalten (Ersatz).
  - AK-103 (FR-3.5): Handlung: bei Microsoft abmelden (Rückfrage nennt direkt gewähltes Material). Ergebnis: Zuordnungen bleiben, Material „nicht verfügbar“ mit Hinweis auf die Anmeldung, Zwischenspeicher leer. Nach erneuter Anmeldung öffnet es wieder.
  - AK-104 (FR-3.5, FR-3.4): Handlung: `Vokabeltest 8b.pdf` in OneDrive in einen anderen Ordner verschieben und umbenennen. Ergebnis: Die Zuordnung öffnet die Datei weiter und zeigt den neuen Namen; in OneDrive ist keine Kopie entstanden.
  - Q-60: Soll die Auswahl auch „Mit mir geteilt“ und Teams-/SharePoint-Bibliotheken zeigen? Bis zur Antwort: nur das eigene OneDrive.
  - Q-61: Soll ein Mac mit OneDrive-Client direkt gewähltes Material aus dem lokalen OneDrive-Ordner lesen, wenn er freigegeben ist (offline ohne Bereithalten)? Bis zur Antwort: immer Graph und Zwischenspeicher.
  - RISK-19 — Direkt gewähltes Material hängt an Graph und der Zustimmung: Schulkonten können `Files.ReadWrite` per Richtlinie sperren (dann Notizen nur im Ersatz), ohne Netz und ohne Bereithalten öffnet es nicht, iOS darf den Zwischenspeicher leeren, zwei Geräte, die binnen Sekunden in dieselbe Stunden-Datei schreiben, können sich überschreiben. Gegenmaßnahme: Bereithalten beim Zuordnen und beim Öffnen der App, „älterer Stand“ nie still, Ersatz in den App-Daten.
- DESIGN.md: `### UI-25 — OneDrive-Auswahl als Blatt: Ordner blättern, Suche oben, Quelle im Menü „Material hinzufügen“` mit `- category: navigation`, `- Constrained by: ADR-0022, UI-2`, Entscheidung, Kontext, verworfen, Konsequenzen, Revisit if, Vermerk „delegiert, am Gerät bestätigen“; Zeile unter `## Changes`.
- ARCHITECTURE, Area ablage: Abschnitt „Direkt aus OneDrive (ADR-0022)“: Verweis, drei Wege, Bereithalten, Notizen über Spiegel, Abmelden; Tabelle „Öffnen“ um Zeilen für direkte Verweise; `## Changes`.
- Fahrplan Punkt 5: „Teilplan 22 gebaut auf `feature/onedrive-direkt`, CI-Lauf ausstehend“.
- Sitzungsnotiz: Abschnitt „Nachtrag: Teilplan 22 OneDrive direkt“ (Entscheidungen, Verworfenes, Kosten, Weiter).

- [ ] Step 1: Nummern prüfen (`git grep` nach `AK-10[0-4]`, `Q-6[01]`, `RISK-19`, `UI-25` auf diesem Branch und `origin/main`).
- [ ] Step 2: Texte schreiben.
- [ ] Step 3: Commit `docs: OneDrive direkt ausformuliert (FR-3.5, AK-100 bis AK-104, UI-25, RISK-19)`.

### Task 2: Kern — direkter Verweis, Zustand, Öffnen-Weg, Auswahlliste, Spiegelabgleich

**Files:**
- Create `Packages/FrontstageCore/Sources/FrontstageCore/Storage/OneDrive/DirectOneDrive.swift`
- Create `Packages/FrontstageCore/Sources/FrontstageCore/Storage/OneDrive/OneDriveEntry.swift`
- Create `Packages/FrontstageCore/Tests/FrontstageCoreTests/Storage/DirectOneDriveTests.swift`

**Interfaces (Produces):**
```swift
public enum DirectOneDrive {
  public static let grantName: String                       // "OneDrive (direkt)"
  public static func isReservedName(_ name: String) -> Bool // NFC, ohne Groß-/Kleinschreibung, getrimmt
  /// Verweis aus Laufwerk, Element, Name und `parentReference.path` ("/drive/root:/Englisch"); `nil` ohne Name/Kennung.
  public static func reference(driveID: String, itemID: String, name: String, parentPath: String?) -> MaterialReference?
  /// Pfad und Anzeigename nachziehen (Umbenennen/Verschieben); `nil` = unverändert.
  public static func updated(_ reference: MaterialReference, name: String, parentPath: String?) -> MaterialReference?
  /// Ordner des Verweises ab der Wurzel ("" = Wurzel).
  public static func folderPath(of reference: MaterialReference) -> String
  public static func availability(isSignedIn: Bool, isOnline: Bool, needsLocalCopy: Bool, cache: DirectCacheState) -> MaterialAvailability
  public static func route(_ context: OpenContext, isSignedIn: Bool) -> DirectOpenRoute
  public static func mirrorChanges(before: [String: Data], after: [String: Data], documentFileName: String) -> DirectMirrorChanges
}
public enum DirectCacheState: Hashable, Sendable { case none, current, stale }
public enum DirectOpenRoute: Hashable, Sendable { case route(OpenRoute), webAddress }
public struct DirectMirrorChanges: Hashable, Sendable { public var uploads: [String]; public var deletions: [String] }
extension MaterialReference { public var isDirectOneDrive: Bool }

public struct OneDriveEntry: Hashable, Decodable, Sendable { id, name, isFolder, size, eTag, parentDriveID, parentID, parentPath, webUrl }
public struct OneDriveEntryPage: Decodable, Sendable { value: [OneDriveEntry]; nextLink: String? }
public enum OneDriveListing {
  /// Ordner zuerst, dann Dateien, je nach Name (ohne Groß-/Kleinschreibung, Zahlen numerisch); Notiz-Ordner
  /// (`.frontstage-notizen`) ausgeblendet; `kinds` != nil filtert Dateien nach Dateiart.
  public static func sorted(_ entries: [OneDriveEntry], kinds: Set<MaterialFileKind>?) -> [OneDriveEntry]
}
```

Regeln `availability` (erste passende gewinnt): nicht angemeldet → `.unavailable(.grantMissing)`; ohne Kopie nötig → online `.onDevice(isCurrent: true)`, offline `.unavailable(.notDownloadedOffline)`; `current` → `.onDevice(isCurrent: true)`; `stale` → online `.downloading(nil)`, offline `.onDevice(isCurrent: false)`; `none` → online `.downloading(nil)`, offline `.unavailable(.notDownloadedOffline)`.

Regeln `route`: `OpenRouter.route` für Präsentation in der Anzeige, Cloud-Dokument und Dateiarten der Anzeige; sonst (Übergabe) angemeldet und online → `.webAddress`, angemeldet offline → `.route(.unavailable(.notDownloadedOffline))`, abgemeldet → `.route(.unavailable(.grantMissing))`.

- [ ] Step 1: Tests schreiben (rot): `directReferenceFromItem`, `directReferenceAtRoot`, `directReferenceEncodesKnownKeysOnly`, `reservedNameIgnoresCaseAndNFC`, `updatedFollowsRenameAndMove`, `updatedUnchangedIsNil`, `notSignedInIsGrantMissing`, `staleCacheOfflineIsNotCurrent`, `missingCacheOnlineDownloads`, `officeWithoutCopyFollowsNetwork`, `routeOtherKindOpensWebAddress`, `routeSignedOutUnavailable`, `routeViewerKeepsRouter`, `mirrorDiffUploadsChangedAndNew`, `mirrorDiffDeletesRemoved`, `mirrorDiffIgnoresForeignPaths`, `entryPageDecodesGraphJSON`, `listingFoldersFirstAndHidesNotesFolders`, `listingFiltersKinds`.
- [ ] Step 2: `swift-test.ps1 -Filter DirectOneDrive` → rot.
- [ ] Step 3: Umsetzen, grün, ganzer Kern grün.
- [ ] Step 4: Commit `feat(kern): direkter OneDrive-Verweis, Zustand, Öffnen-Weg, Spiegelabgleich (FR-3.5)`.

### Task 3: App — Graph-Client für die direkte Auswahl, Inhalte und Notiz-Dateien

**Files:** Create `Frontstage/Storage/OneDrive/DirectOneDriveClient.swift`; Test `FrontstageTests/Storage/DirectOneDriveClientTests.swift` (mit `StubURLProtocol`).

**Interfaces:**
```swift
protocol DirectOneDriveAccessing: Sendable {
  func children(driveID: String?, folderID: String?) async throws -> [OneDriveEntry]   // nil/nil = Wurzel, alle Seiten
  func children(atRootPath path: String) async throws -> [OneDriveEntry]?             // 404 → nil
  func search(_ query: String) async throws -> [OneDriveEntry]                         // erste Seite genügt
  func entry(driveID: String, itemID: String) async throws -> OneDriveEntry?           // 404 → nil
  func content(driveID: String, itemID: String) async throws -> Data
  func children(driveID: String, folderID: String, path: String) async throws -> [OneDriveEntry]?  // Notiz-Ordner
  func upload(_ data: Data, driveID: String, parentID: String, path: String) async throws
  func delete(driveID: String, itemID: String) async throws
}
struct DirectOneDriveClient: DirectOneDriveAccessing { init(tokens: any AccessTokenProviding, session: URLSession = .shared) }
```

- [ ] Step 1: Tests (Adresse, `$select`, Seitenfolge über `@odata.nextLink`, fremder nextLink wird nicht angefragt, 404 → nil, Upload `PUT …/items/{parent}:/{pfad}:/content` mit `text/plain`, Löschen, Inhalte ohne `Authorization` nach Umleitung).
- [ ] Step 2: Umsetzen, `swift-parse.ps1`.
- [ ] Step 3: Commit `feat(ablage): Graph-Zugang für direkt gewähltes OneDrive-Material (FR-3.5)`.

### Task 4: App — Zwischenspeicher und `DirectMaterialService`

**Files:** Create `Frontstage/Storage/OneDrive/DirectMaterialCache.swift`, `Frontstage/Storage/OneDrive/DirectMaterialService.swift`; Test `FrontstageTests/Storage/DirectMaterialServiceTests.swift`.

**Interfaces:**
```swift
struct DirectMaterialCache: Sendable {          // Caches/DirectMaterial/<drive>_<item>.<endung> + .json (eTag, Zeitpunkt)
  func entry(for ids: OneDriveIdentifiers) -> (url: URL, eTag: String)?
  func save(_ data: Data, eTag: String, fileExtension: String, for ids: OneDriveIdentifiers) throws -> URL
  func removeAll()
}
@MainActor final class DirectMaterialService {
  init(client: any DirectOneDriveAccessing, cache: DirectMaterialCache, isSignedIn: @escaping @MainActor () -> Bool,
       isOnline: @escaping @MainActor () -> Bool)
  func availability(of reference: MaterialReference) -> MaterialAvailability
  /// Aktuelle Fassung im Zwischenspeicher (online: eTag prüfen, ggf. neu laden); liefert auch einen nachgezogenen Verweis.
  func localFile(for reference: MaterialReference) async -> (url: URL, updated: MaterialReference?)?
  func prefetch(_ references: [MaterialReference]) async -> [MaterialReference]   // nachgezogene Verweise
  func webAddress(for reference: MaterialReference) async -> URL?
  func signedOut()                                                                  // Zwischenspeicher leeren
}
```

- [ ] Step 1: Tests mit Attrappe des Clients (Laden beim Bereithalten, eTag gleich → kein zweites Laden, eTag neu → neu laden, offline mit veraltetem eTag → `onDevice(isCurrent: false)`, abgemeldet → `grantMissing` und leer nach `signedOut()`, Office-Dateien werden nicht geladen).
- [ ] Step 2: Umsetzen, `swift-parse.ps1`.
- [ ] Step 3: Commit `feat(ablage): direkt gewähltes Material bereithalten (FR-3.5, NFR-1)`.

### Task 5: App — `StorageService` verzweigt für direkte Verweise

**Files:** Modify `Frontstage/Storage/StorageService.swift`, `Frontstage/Storage/DocumentHandOff.swift` (`openWebAddress(_:)`), `Frontstage/UI/Shared/MaterialStorage.swift`, `Frontstage/App/ScopedAppContent.swift`; Tests `FrontstageTests/Storage/StorageServiceDirectTests.swift`, Attrappen `FrontstageTests/TestSupport/FakeStorage.swift` und der Übergabe-Attrappe in `StorageServiceTests.swift`.

- Zustand, `withFileURL`, `readableFile`, Öffnen (`DirectOneDrive.route`), Bereithalten (`prepareForTeaching`, `didAssign`), `relink(_:to:)` für einen gewählten direkten Verweis, `didSignOutOfMicrosoft()`, `isMicrosoftSignedIn`, `directOneDrive` (Client für die Auswahl), nachgezogene Verweise per `replaceReferences`.
- [ ] Step 1: Tests (direktes PDF → `.showInViewer` aus dem Zwischenspeicher; andere Datei → `openWebAddress`; abgemeldet → `.unavailable(.grantMissing)`; Bereithalten lädt direkte PDFs; Abmelden leert Zustand und Zwischenspeicher; umbenannte Datei → Verweis nachgezogen).
- [ ] Step 2: Umsetzen, `swift-parse.ps1`.
- [ ] Step 3: Commit `feat(ablage): Öffnen und Bereithalten für direkt gewähltes Material (FR-3.5)`.

### Task 6: App — Stiftnotizen über Graph (`GraphPenNoteFiles`)

**Files:** Create `Frontstage/Viewer/PenNotes/GraphPenNoteFiles.swift`; Modify `Frontstage/Viewer/PenNotes/PenNoteFileAccess.swift` (Weiche in `StoragePenNoteFiles`), `Frontstage/App/ScopedAppContent.swift`; Test `FrontstageTests/Viewer/GraphPenNoteFilesTests.swift` (In-Memory-Attrappe des Clients).

- Je Vorgang: Element lesen (Name, Elternordner), Notiz-Ordner und Notiz-PDFs des Dokuments in `FileManager.temporaryDirectory/DirectPenNotes/<UUID>/` laden, `PenNoteFileStore` im `body` ausführen, `DirectOneDrive.mirrorChanges` hochladen/löschen, leeren Notiz-Ordner in OneDrive löschen, temporären Ordner entfernen.
- Fehler: `MicrosoftAccountError.interactionRequired` und HTTP 403 → `.notWritable` (Ersatz); offline/anderes → `.failed` (später erneut). `read` lädt nur den Notiz-Ordner.
- `apply` zwischen zwei direkten Verweisen über zwei Spiegel; zwischen Freigabe und direkt → `.failed`.
- [ ] Step 1: Tests (Schreiben legt Stunden-Datei neu an; zweites Schreiben behält fremde Seite; Notiz-PDF hochladen/entfernen; Umbenennen beim Schieben; ohne Zustimmung → `.notWritable`; Original wird nie hochgeladen).
- [ ] Step 2: Umsetzen, `swift-parse.ps1`.
- [ ] Step 3: Commit `feat(notizen): Stiftnotizen neben direkt gewähltem Material über Graph (FR-3.5, ADR-0011)`.

### Task 7: App — Auswahl-Blatt, Einstiege, Einrichten › Ablage, Hilfe

**Files:** Create `Frontstage/UI/Shared/OneDrivePicker.swift` (Modell + Ansicht); Modify `Frontstage/UI/Shared/LessonActions.swift` (`assign(references:to:)`), `Frontstage/UI/Preparation/LessonDetailView.swift`, `Frontstage/UI/Shared/SolutionPicking.swift`, `Frontstage/UI/DayView/DayView.swift` (Neu verknüpfen), `Frontstage/UI/Setup/StorageSettingsViewModel.swift`, `Frontstage/UI/Setup/StorageSettingsView.swift`, `Frontstage/Storage/FolderGrantStore.swift`, `Frontstage/Resources/Localizable.xcstrings`; Tests `FrontstageTests/UI/OneDrivePickerModelTests.swift`, `FrontstageTests/UI/StorageSettingsViewModelTests.swift`, `FrontstageTests/UI/LessonActionsDirectTests.swift`.

- Design-Takt: **Hauptstufe** (eine neue Oberfläche, Gestaltungsbeschluss UI-25 delegiert; Prüfung mit `apple-design` am Gerät).
- [ ] Step 1: Tests (Modell lädt Wurzel, öffnet Ordner, sucht nach 300 ms Pause, filtert Dateiarten, meldet offline/Anmeldung nötig; `missingOnThisDevice` ohne reservierten Namen; Abmelden mit direkten Zuordnungen braucht Bestätigung; `FolderGrantStore.add` lehnt den reservierten Namen ab; `assign(references:)` legt Zuordnungen an und hält bereit).
- [ ] Step 2: Umsetzen, Texte, Hilfe; `swift-parse.ps1`; Kern-`HelpContentTests` grün.
- [ ] Step 3: Commit `feat(ablage): OneDrive-Auswahl beim Zuordnen, Abmelden mit Rückfrage (FR-3.5, UI-25)`.

### Task 8: Abschluss

- [ ] Ganzer Kern `swift-test.ps1` grün, `swift-parse.ps1` sauber, Diff auf Typfehler durchgesehen.
- [ ] Rückfluss prüfen: PRD, DESIGN, ARCHITECTURE, Fahrplan, Sitzungsnotiz stimmen mit dem Gebauten überein.
- [ ] Commit `docs: Teilplan 22 Stand`.

**Nur am Gerät oder in CI prüfbar:** App-Tests (macOS-CI), AK-100 bis AK-104 am iPad mit Schulkonto und am Mac, Zustimmung zu `Files.ReadWrite` im Schulmandanten, Verhalten der Webadresse (öffnet OneDrive-App oder Browser), Gestaltung UI-25 (`apple-design`).
