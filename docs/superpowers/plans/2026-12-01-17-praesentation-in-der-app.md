# Präsentation in der App — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** PPTX aus OneDrive in der Anzeige mit Stift zeigen (immer aktueller Stand), Stiftnotizen an der Folie verankern, Striche auf Wunsch als PowerPoint-Freihand in die Präsentation übernehmen, Sprechernotizen nur für die Lehrkraft (FR-6.4 bis FR-6.7, UI-20).

**Architecture:** Gemäß ADR-0019. Die Anzeige zeigt die PDF-Fassung, die Microsoft Graph aus der PPTX erzeugt (`content?format=pdf`), zwischengespeichert mit dem eTag der Datei. Die Struktur (Folien-Kennungen, ausgeblendet, Größe, Sprechernotizen) liest der Kern aus der lokalen PPTX mit einem eigenen ZIP/OPC-Leser (Inflate in Swift). Übernehmen fügt per Kern InkML-Freihand mit Ersatzbild in die Folie ein und lädt die Datei über eine Graph-Upload-Sitzung mit `If-Match` hoch. Alles Formatwissen liegt im Kern (`Packages/FrontstageCore/Sources/FrontstageCore/Presentation/`) und ist unter Windows testbar.

**Tech Stack:** Swift 6, SwiftUI, PDFKit, PencilKit, Microsoft Graph (vorhandener `GraphClient`/`MicrosoftAccount`), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-01-praesentation-in-der-app-design.md` (bindend). Dazu PRD FR-3.4 (Präzisierung 2026-12-01), FR-6.4 bis FR-6.8, AK-80 bis AK-83, RISK-14; ADR-0019; ARCHITECTURE.md „Präsentationen in der Anzeige“; DESIGN.md UI-20 (und UI-17 für die Spalte); Prüfnotiz `docs/research/2026-12-01-pptx-freihand-und-graph-pdf.md` (Markup-Beispiele, Einheiten).

## Global Constraints

- Code-Sprache ADR-0009 (Bezeichner englisch nach Glossar: `Slide`/`slideID`, `PresentationRendition`, `SpeakerNote`, `InkCommit`; Kommentare deutsch, `Swift-Hinweis:` für nicht offensichtliche Idiome). Texte in `Frontstage/Resources/Localizable.xcstrings` (Python, Format erhalten: CRLF, Einrückung, Reihenfolge; nur hinzufügen/ändern), Wortlaut UI-15.
- Datenhygiene: Testdateien nur synthetisch (Folientexte wie „Folie 1“, Klassen `8b`), keine echten Präsentationen.
- Bewiesene Formatwerte (Test 2026-12-01, PowerPoint für das Web): InkML-Einheit `cm` mit `resolution="1000" units="1/cm"` (1 Einheit = 0,01 mm = 360 EMU); Kanäle X, Y (integer), F (Druck, `max="32767"`); `p14:xfrm` = Begrenzungsbox der Spuren in EMU; Beziehungstyp `http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml`, Ziel `../ink/inkN.xml`; Override `application/inkml+xml`; `mc:AlternateContent` (xmlns:mc lokal) → `mc:Choice` (xmlns:p14 lokal, `Requires="p14"`) → `p:contentPart p14:bwMode="auto" r:id` mit `p14:nvContentPartPr`(`p14:cNvPr id name="Ink n"`, `p14:cNvContentPartPr`, `p14:nvPr`) und `p14:xfrm`; `mc:Fallback` → `p:pic` mit PNG (`/ppt/media/…png`, Beziehung `…/relationships/image`, `Default Extension="png"` falls fehlend); Formkennung = höchste `cNvPr id` der Folie + 1; Block ans Ende von `p:spTree`. Testmuster: Rechteck 3–13 cm × 4–9 cm → `off` 1080000/1440000, `ext` 3600000/1800000.
- ZIP: unveränderte Einträge byte-genau (gepackte Daten, Kopf neu geschrieben), geänderte und neue Einträge ungepackt (Methode 0); kein ZIP64 (Datei > 4 GB oder > 65535 Einträge → Fehler `zip64Unsupported`).
- Rückfall bei jedem Fehler der Fassung: bisheriges Öffnen (`OpenRoute.officeCloud`/`.handOff`).
- Kern lokal `.\scripts\swift-test.ps1` (Aufruf siehe Kontextdatei), App nur `.\scripts\swift-parse.ps1 -Paths …`. **Genau ein** CI-Lauf am Ende (Task 7).
- Branch `feature/praesentation-in-der-app`; Merge per PR selbst nach grünem CI.

## Entscheidungen & Begründung (Andreas 2026-11-30/12-01; Einzelheiten delegiert)

- Darstellung über die Fassung von Microsoft (wie PowerPoint), kein eigener Darsteller/Editor, kein PowerPoint-Web eingebettet (vorerst), kein Fremdbaustein, kein Export durch die Lehrkraft. → ADR-0019.
- Striche standardmäßig je Stunde (FR-6.1), „Übernehmen“ dauerhaft (Andreas: „beides“). Übernommene Striche verlassen die Stundennotiz.
- Mit Ersatzbild schreiben (wie PowerPoint selbst; ohne lief im Web auch, Mac/iPad ungeprüft).
- Nur OneDrive-Präsentationen (`.pptx`, `.ppsx`); `.ppt`, `.key`, andere Ablagen wie bisher.
- Eigener ZIP-/Inflate-Code im Kern statt Fremdpaket: keine neue Abhängigkeit, unter Windows testbar; Foundation hat auf iOS kein öffentliches Entpacken.

## Review Focus

1. **Präsentation am Mac weiter bearbeitet, während am iPad übernommen wird** → keine Änderung geht verloren (412 → neu laden, erneut anfügen; Task 5 Test `commitRetriesOnConflictWithFreshFile`).
2. **Folien eingefügt/gelöscht/umsortiert** → Notizen bleiben an der Folie, verwaiste werden gezählt, nicht gelöscht (Task 2 `anchoringFollowsSlideID`, Task 4 Modelltest).
3. **Ausgeblendete Folien im PDF oder nicht / Seitenzahl passt zu nichts** → Zuordnung nach Regel, unsichere Zuordnung fällt auf Seitenzahl zurück (Task 2 `mappingRules`).
4. **Kaputte oder ungewöhnliche PPTX** (gepackt mit Data Descriptor, Folie ohne `p:spTree`-Formen, schon vorhandene Freihand) → kein Absturz, Übernehmen meldet Fehler, Datei unverändert (Task 1/3 Tests).
5. **Offline / Umwandlung scheitert / kein Konto** → Rückfall PowerPoint oder letzte Fassung mit „Stand von …“ (Task 4 Tests über Fake-Graph).

---

### Task 1: Kern – ZIP/OPC lesen und schreiben, Inflate

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/Presentation/Inflate.swift`, `…/Presentation/OPCPackage.swift`
- Create: `Packages/FrontstageCore/Tests/FrontstageCoreTests/Presentation/InflateTests.swift`, `OPCPackageTests.swift`, Ressource `Packages/FrontstageCore/Tests/FrontstageCoreTests/Resources/Praesentation-Test.pptx` (Kopie von `C:\Dev\pptx-freihand-test\Freihand-Test 0 ohne Striche.pptx`: 3 Folien, Folie 2 ausgeblendet, mit python-pptx erzeugt, gepackt) geladen über `#filePath` wie in `Tests/FrontstageCoreTests/Help/HelpContentTests.swift` (kein Eingriff in `Package.swift`).

**Interfaces (Produces):**
```swift
enum Inflate {   // internal
  /// Rohes Deflate (RFC 1951, ohne zlib-Kopf): gespeicherte, feste und dynamische Huffman-Blöcke.
  static func decompress(_ data: Data, expectedSize: Int?) throws -> Data
}
public enum OPCError: Error, Equatable { case notAZip, corrupt(String), unsupportedCompression(UInt16), zip64Unsupported, partMissing(String) }
public struct OPCPackage: Sendable {
  public init(data: Data) throws
  public var partNames: [String] { get }          // ohne führenden „/“, in Dateireihenfolge
  public func data(of part: String) throws -> Data?   // entpackt; nil, wenn es den Teil nicht gibt
  public mutating func set(_ data: Data, for part: String)   // ersetzt oder hängt an (wird ungepackt geschrieben)
  public func serialized() throws -> Data          // unveränderte Einträge byte-genau, geänderte/neue Methode 0, CRC-32 neu
}
```
- [ ] **Step 1: Tests:** `inflateStoredFixedDynamic` (drei Vektoren, mit Python `zlib.compressobj(level, zlib.DEFLATED, -15)` erzeugt und als Base64 im Test: Stufe 0 → gespeicherter Block, kurzer Text → feste Huffman-Codes, 4 KB wiederholter deutscher Text → dynamisch; Ergebnis = Original); `inflateRejectsGarbage` (wirft, kein Absturz); `readsFixturePresentation` (Teile enthalten `ppt/presentation.xml`, `ppt/slides/slide2.xml`, `[Content_Types].xml`; `data(of: "ppt/presentation.xml")` beginnt mit `<?xml`); `roundTripUnchangedKeepsEntriesByteExact` (serialisieren ohne Änderung → wieder lesbar, jeder Teil gleich); `setAddsAndReplaces` (neuer Teil `ppt/ink/ink1.xml` und geänderte Folie lesbar, andere Teile gleich); `crcMatches` (eigene CRC-32 gegen bekannte Werte, z. B. „123456789“ → `0xCBF43926`); `rejectsNonZip`.
- [ ] **Step 2:** RED (`-Filter Inflate`, `-Filter OPCPackage`). **Step 3:** Implementieren: Zentralverzeichnis vom Ende lesen (End-of-Central-Directory suchen), Methode 0 und 8; Data Descriptor erlaubt (Größen aus dem Zentralverzeichnis). **Step 4:** grün, volle Suite grün. **Step 5:** Commit `feat(kern): ZIP/OPC lesen und schreiben für Präsentationen (FR-6.4)`.

### Task 2: Kern – Struktur, Seiten-Folien-Zuordnung, Notiz-Anker

**Files:**
- Create: `…/Presentation/PresentationStructure.swift`, `…/Presentation/PresentationPageMap.swift`
- Modify: `…/PenNotes/PenNoteFile.swift` (`PenNotePage.slideID: Int?`, Codable optional, Init mit Vorgabe `nil`; vorhandene Aufrufer unverändert gültig)
- Create: `…/PenNotes/PenNoteAnchoring.swift`
- Test: `…/Presentation/PresentationStructureTests.swift`, `PresentationPageMapTests.swift`, `…/PenNotes/PenNoteAnchoringTests.swift`; bestehende `PenNoteFile`-Tests bleiben grün

**Interfaces (Produces):**
```swift
public struct SlideSize: Hashable, Sendable { public let width: Int; public let height: Int }   // EMU
public struct PresentationSlide: Hashable, Sendable {
  public let slideID: Int; public let partName: String   // z. B. "ppt/slides/slide2.xml"
  public let isHidden: Bool; public let speakerNote: String?   // Absätze mit "\n", leer → nil
}
public struct PresentationStructure: Hashable, Sendable {
  public let slides: [PresentationSlide]; public let slideSize: SlideSize
  public static func read(_ package: OPCPackage) throws -> PresentationStructure
}
public struct PresentationPageMap: Hashable, Sendable {
  public enum Basis: Sendable { case allSlides, visibleSlides, pageIndex }
  public let basis: Basis; public let pageCount: Int
  public init(pageCount: Int, structure: PresentationStructure)
  public var isReliable: Bool { basis != .pageIndex }
  public func slide(forPage page: Int) -> PresentationSlide?   // nil bei .pageIndex oder außerhalb
  public func page(forSlideID id: Int) -> Int?
}
public enum PenNoteAnchoring {
  /// Seite → Notizseite; Notizen mit slideID über die Karte, ohne slideID (oder Karte unsicher) über index.
  /// orphans: Notizen, deren Folie es nicht mehr gibt.
  public static func resolve(_ pages: [PenNotePage], map: PresentationPageMap?) -> (byPage: [Int: PenNotePage], orphans: [PenNotePage])
}
```
Struktur lesen: `ppt/presentation.xml` → `p:sldIdLst/p:sldId` (`id`, `r:id`) in Reihenfolge, `p:sldSz` (`cx`, `cy`); `ppt/_rels/presentation.xml.rels` → Ziel je `r:id`; Folie `show="0"` → ausgeblendet; Folien-Rels mit Typ `…/notesSlide` → Notizfolie, deren Text = alle `a:t` in `p:sp` mit `p:ph type="body"` (Absätze `a:p` mit "\n"). XML mit `XMLParser` (Foundation, auch unter Windows) – kein String-Regex für das Lesen.
- [ ] **Step 1: Tests:** `readsFixtureStructure` (3 Folien, Kennungen aufsteigend ≥ 256, Folie 2 `isHidden`, `slideSize` = 12192240 × 6858000 ± Rundung des Fixtures – den echten Wert aus der Datei übernehmen), `speakerNotesParsed` (synthetische Folie mit Notizfolie über `OPCPackage.set` gebaut → „Frage nach dem Wochenende“), `mappingRules` (3 Seiten → allSlides; 2 Seiten → visibleSlides mit Seite 1 = Folie 3; 5 Seiten → pageIndex, `slide(forPage:) == nil`), `anchoringFollowsSlideID` (Notiz mit slideID der Folie 3 landet nach „Einfügen“ — neue Struktur mit Folie davor — auf der neuen Seite; Notiz ohne slideID bleibt bei index; Notiz mit unbekannter slideID → orphans), `penNotePageDecodesWithoutSlideID` (altes JSON ohne Feld → nil; Rundreise mit Feld).
- [ ] **Step 2–4:** RED, implementieren, grün (gefiltert + voll). **Step 5:** Commit `feat(kern): Folienstruktur, Seitenzuordnung und Notiz-Anker (FR-6.5)`.

### Task 3: Kern – Freihand in die Folie schreiben

**Files:**
- Create: `…/Presentation/InkStroke.swift`, `…/Presentation/PresentationInkWriter.swift`
- Test: `…/Presentation/PresentationInkWriterTests.swift`

**Interfaces:**
```swift
public struct InkPoint: Hashable, Sendable { public var x: Double; public var y: Double; public var pressure: Double }  // x,y in cm auf der Folie, Druck 0…1
public struct InkStroke: Hashable, Sendable { public var points: [InkPoint]; public var colorHex: String; public var widthCM: Double; public var isHighlighter: Bool }
public enum PresentationInkError: Error, Equatable { case slideNotFound(Int), noStrokes, malformedSlide(String) }
public enum PresentationInkWriter {
  /// InkML-Dokument (UTF-8), Werte gerundet auf ganze 0,01 mm; Textmarker: transparency 128.
  public static func inkML(_ strokes: [InkStroke]) -> Data
  /// Begrenzungsbox in EMU (off/ext) aus allen Punkten.
  public static func boundingBoxEMU(_ strokes: [InkStroke]) -> (x: Int, y: Int, width: Int, height: Int)
  /// Fügt einen Freihand-Teil mit Ersatzbild an die Folie an (neue Teilnamen ohne Kollision: nächste freie Nummer).
  public static func add(_ strokes: [InkStroke], toSlideID slideID: Int, fallbackPNG: Data, in package: inout OPCPackage) throws
}
```
- [ ] **Step 1: Tests:** `boundingBoxMatchesVerifiedPattern` (Rechteck 3–13 × 4–9 cm → 1080000/1440000/3600000/1800000), `inkMLHasVerifiedHeaderAndTraces` (enthält `units="cm"`, `value="1000" units="1/cm"`, `brushProperty name="color" value="#E8112D"`, je Strich ein `inkml:trace` mit `contextRef="#ctx0" brushRef="#brN"`, Punkte „x y f“ mit f = Druck × 32767 gerundet), `addWritesPartsRelsContentTypesAndSlideBlock` (nach `add` auf das Fixture für Folie 1: Teil `ppt/ink/ink1.xml`, PNG unter `ppt/media/`, Rels mit customXml- und image-Beziehung, Content-Types-Override, Folie endet mit `mc:AlternateContent…</p:spTree>`, `cNvPr id` = höchste + 1 und in Choice und Fallback gleich, Paket serialisiert und neu gelesen gültig, alle anderen Teile byte-gleich), `secondAddUsesNextNumbers` (zweimal anfügen → ink2, neue rId, neue id), `hiddenSlideStillWritable`, `unknownSlideThrows`, `emptyStrokesThrows`, `slideWithoutSpTreeThrowsAndLeavesPackageUnchanged`.
- [ ] **Step 2–4:** RED, implementieren (Einfügen per Textoperation an genau einem `</p:spTree>`; mehrere/keins → `malformedSlide`), grün. **Step 5:** Commit `feat(kern): Striche als PowerPoint-Freihand in Folien schreiben (FR-6.6)`.

### Task 4: App – Folien-Fassung, Öffnen, Anzeige mit Notiz-Anker, Bereithalten

**Files:**
- Modify: `Frontstage/Storage/OneDrive/GraphClient.swift` (+ `itemETag(driveID:itemID:)`, `pdfRendition(driveID:itemID:) async throws -> Data`: 302 folgen **ohne** `Authorization` auf dem Ziel – eigener `URLSessionTaskDelegate`, der beim Umleiten den Kopf entfernt; Zeitlimit 60 s), `Packages/FrontstageCore/Sources/FrontstageCore/Storage/OpenRouter.swift` (`OpenContext.presentationInApp: Bool`; neue Route `.presentationViewer` vor `.officeCloud`, wenn gesetzt; Tests in `OpenRouterTests`), `Frontstage/UI/Shared/MaterialOpenAction.swift` (Kontext füllen, Route ausführen, Kontextmenü „In PowerPoint öffnen“ behalten), `Frontstage/Viewer/ViewerModel.swift` und `MaterialDocumentLoader.swift` (Dokument aus der Fassung; Seitenkarte; Notizseiten über `PenNoteAnchoring`, beim Schreiben `slideID` setzen; Hinweise „Stand von …“ und verwaiste Notizen), `Frontstage/Storage/Prefetcher.swift` (Fassung für Präsentationen der kommenden Stunden), Kachel-Fuß „Präsentation · in der App“ (`Frontstage/UI/DayView/MaterialTile.swift`)
- Create: `Frontstage/Presentation/PresentationRenditionStore.swift` (Zwischenspeicher `Caches/Presentations/`, `<driveID>_<itemID>.pdf` + `.json` mit eTag und Zeitpunkt), `Frontstage/Presentation/PresentationRenditionService.swift` (`func rendition(for reference: MaterialReference) async -> RenditionResult` mit `.fresh(URL)`, `.stale(URL, fetchedAt: Date)`, `.unavailable(reason)`), `Frontstage/Presentation/PresentationStructureLoader.swift` (lokale PPTX über den vorhandenen Lesezugriff → `PresentationStructure`)
- Test: `FrontstageTests/Presentation/PresentationRenditionServiceTests.swift` (Fake-Graph: unverändert → Zwischenspeicher, geändert → neu, offline mit Fassung → stale, offline ohne → unavailable, Fehler → unavailable), `FrontstageTests/Viewer/…` für Anker (Notiz auf Folie 3 bleibt nach Einfügen auf Folie 3)

**Interfaces:** Consumes Task 1–2. Produces `PresentationRenditionService`, `RenditionResult`, `ViewerModel.presentation: (structure: PresentationStructure, map: PresentationPageMap)?`, `ViewerModel.currentSlide: PresentationSlide?`.
- [ ] **Step 1:** Tests schreiben. **Step 2:** Implementieren; vorhandene Muster lesen: `OneDriveService.item(for:)`, `GraphClient.get`, `ScopedFileReader`, `PenNoteFileService`, `Prefetcher`, `OpenRouterTests`. **Step 3:** `swift-parse.ps1 -Paths Frontstage,FrontstageTests` sauber, Kern grün. **Step 4:** Commit `feat(anzeige): Präsentationen über die Folien-Fassung zeigen (FR-6.4, FR-6.5)`.

### Task 5: App – Übernehmen und Sprechernotizen

**Files:**
- Create: `Frontstage/Presentation/InkCommitService.swift` (`func commit(slideIDs: [Int], from lessonNotes: …, reference: MaterialReference) async -> InkCommitResult`: `Files.ReadWrite` über `MicrosoftAccount.requestScopes`/`accessToken(scopes:)`, aktuelle PPTX und eTag über Graph laden, `PresentationInkWriter.add` je Folie, PNG-Ersatzbild aus `PKDrawing.image(from:scale:)` des Strich-Ausschnitts, Upload-Sitzung `POST …/createUploadSession` mit `If-Match`, Inhalt per `PUT` in Teilen ≤ 10 MiB (Vielfache von 320 KiB); 412 → einmal neu laden und erneut anfügen; Erfolg → Striche dieser Folien aus der Notiz-Datei der Stunde entfernen, Fassung neu holen), `Frontstage/Presentation/InkStrokeConversion.swift` (PencilKit-Strich → `InkStroke`: Punkte über `stroke.path` interpoliert mit `stroke.transform`, Seitenpunkte → cm mit Foliengröße/Seitengröße, `PKInk.color` → sRGB-Hex, Breite aus `PKStrokePoint.size` gemittelt → cm, `.marker` → Textmarker), `Frontstage/Viewer/SpeakerNotesPane.swift` (wie `SolutionPane`, gleiche Sichtbarkeitsregel `SolutionVisibility`, nie im Zweitbildschirm)
- Modify: `Frontstage/Viewer/ViewerView.swift` (Menü „Notizen“ und Knopf „Sprechernotizen“ nach UI-20, Bestätigungsdialog vor dem Übernehmen, Meldung „Übernommen“), `GraphClient.swift` (Upload-Sitzung), `Localizable.xcstrings` (Texte), `help.openingMaterial.body`/`help.penNotes.body` um Präsentationen ergänzen (HelpContentTests-Grenzen: ≤ 250 Wörter, 3–8 Stichwörter)
- Test: `FrontstageTests/Presentation/InkCommitServiceTests.swift` (Fake-Graph: Erfolg entfernt Striche nur dieser Folien; `commitRetriesOnConflictWithFreshFile` – 412, zweiter Versuch mit neuer Datei enthält deren Änderung und die Freihand; zweimal 412 → Fehler, Notizen unverändert; offline → Fehler), `InkStrokeConversionTests` (Seitenpunkt (0,0)/(Seitenbreite, Seitenhöhe) → (0,0)/(Folienbreite, -höhe) in cm)
- [ ] Steps wie Task 4; Commit `feat(anzeige): Striche übernehmen und Sprechernotizen (FR-6.6, FR-6.7)`.

### Task 6: Gesamtprüfung und Fix-Runde

- [ ] Gesamtreview (fremder Reviewer, stärkstes Modell) und HIG-Gutachten `apple-design` (Anzeige, Menü „Notizen“, Spalte, Hinweise); eine Fix-Runde.

### Task 7: CI, Rückfluss, PR

- [ ] Ein CI-Lauf (`gh workflow run ci.yml --ref feature/praesentation-in-der-app`); den Screenshot-Schritt dabei korrigieren: App mit Startargument `-FrontstageInitialSection workTime` statt `simctl openurl` öffnen (Startargument in `RootView` auswerten, nur Debug-Builds), siehe Sitzungsnotiz 2026-11-30.
- [ ] README, `wiki/Ueberblick.md`, `wiki/Fahrplan.md`, Sitzungsnotiz `docs/sessions/2026-12-01.md` (Entscheidungen, Verworfenes, Kosten, Weiter: Mac/iPad-Prüfung der zurückgeschriebenen Dateien, Größengrenze an echter Präsentation, Testordner in OneDrive löschen).
- [ ] PR, nach grünem CI selbst mergen.
