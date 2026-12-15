# Teilplan 28 — Sitzplan: Raumvorlagen und echte Tische — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Der Raumaufbau eines Sitzplans entsteht aus Vorlagen (Reihen, U-Form, U mit Tischen im U, Gruppen; Einzel- oder Doppeltische), besteht aus echten Tischen, und „neben“/„vorne“ richten sich nach diesen Tischen — auf iPad und Mac.

**Architecture:** `SeatingLayout` (Kern) bekommt optionale Tischangaben und eine optionale Grenze „vorne“; ohne sie verhält sich alles wie bisher. Vorlagen sind reine Funktionen im Kern. Das Datenformat wächst nur um zwei optionale Felder auf oberster Ebene (Payload, Datensatz, Schema V5). Die Oberfläche bekommt ein Vorlagenblatt im Modus „Aufbau“ und zeichnet Tische als Flächen.

**Tech Stack:** Swift 6, SwiftUI, SwiftData (CloudKit-Spiegelung), XCTest/Swift Testing wie im Repo vorhanden, XcodeGen (`project.yml`).

**Spec:** `docs/superpowers/specs/2026-12-15-sitzplan-raumvorlagen-design.md` (lesen; sie ist die Autorität, inklusive „Festlegungen nach der Bauprüfung“ und „Fundstellen für den Plan“).

## Global Constraints

- Datenformat nur additiv (ADR-0020): `layoutText` bleibt unverändert und wird weiter geschrieben; neue Felder `tablesText: String?` und `frontRows: Int?` nur auf oberster Ebene von `SeatingPlanPayload`; nie umbenennen oder entfernen.
- iCloud-Spiegelung (ADR-0002): kein `@Attribute(.unique)`, alle neuen Eigenschaften optional; neue `VersionedSchema` V5 mit `MigrationStage.lightweight` nach dem Kopfkommentar in `Frontstage/Data/FrontstageSchema.swift`.
- Raster bleibt höchstens 10 Reihen × 14 Spalten (`SeatingLayout.maxRows`, `maxColumns`) — nicht ändern.
- Bestehende Pläne ohne Tischangaben verhalten sich exakt wie vorher (Nachbarn, Tische, vorne, Generator-Ergebnis bei gleichem Startwert).
- Code-Sprache (ADR-0009): Bezeichner englisch, Kommentare/`///` deutsch, Oberflächentexte deutsch nur über `python scripts/add_strings.py <json>`, Schlüssel englisch (`seating.template.*`).
- Glossar zuerst: neue Begriffe im PRD-Glossar (Aufgabe 9), Code-Namen exakt wie hier festgelegt.
- Datenhygiene: keine echten Namen; Beispiele „Max M.“, „Tom B.“, Klassen `8b`, `9c`. Namen nie in Logs.
- Kern (`Packages/FrontstageCore`) lokal testen: `.\scripts\swift-test.ps1` (`-Filter <Test>`). App-Code: `.\scripts\swift-parse.ps1` vor dem CI-Lauf.
- CI kostet Geld: kein CI-Lauf in den Aufgaben 1–9; genau **ein** Lauf in Aufgabe 10.
- Gestaltung: Kein neuer Beschluss `UI-n` wird erfunden. Aussehen folgt UI-24/UI-24.1; offene Gestaltungsfrage als `Q-n` in `DESIGN.md` (Aufgabe 9).
- Commits enden mit `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Unlesbares oder unpassendes `tablesText` (andere Rasterform, Kennung auf leerer Zelle, Platz ohne Tisch) → Rückfall ohne Absturz, Plan bleibt lesbar (Aufgabe 1, Test `testInvalidTablesTextFallsBack`).
2. Ältere App ändert `layoutText` allein → `tablesText` passt nicht mehr → Rückfall statt falscher Nachbarn (Aufgabe 1, gleicher Test, Fall „Platz ausgeschaltet“).
3. Vorlage passt nicht ins Raster (z. B. U mit 8 Doppeltischen je Seite) → `nil`, Oberfläche begrenzt die Zahlenfelder (Aufgabe 3, `testTemplateTooLargeReturnsNil`).
4. Platz an der U-Ecke und an U-Seiten: Generator hält „nicht nebeneinander“ dort ein (Aufgabe 2, `testApartRespectedOnUShapeSide`).
5. Vorlage über bestehende Belegung mit festen Plätzen → Rückfrage nennt Anzahl, Regeln bleiben (Aufgabe 6, `testTemplateImpactCountsLostFixedSeats`).

---

### Task 1: Tische im Raumaufbau (Kern)

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/Seating/SeatingTable.swift`
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/Seating/SeatingLayout.swift`
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/Seating/SeatingTableLayoutTests.swift` (neu); bestehende `SeatingLayoutTests` müssen unverändert grün bleiben.

**Interfaces:**
- Produces:
  - `public enum TableKind: String, CaseIterable, Hashable, Sendable { case single, double, group }` (Glossar „Tischart“: Einzeltisch, Doppeltisch, Gruppentisch)
  - `public enum TableOrientation: String, Hashable, Sendable { case horizontal, vertical }`
  - `public struct SeatingTable: Hashable, Sendable { public let seats: [SeatPosition] /* sortiert */; public let orientation: TableOrientation; public let kind: TableKind }`
  - `SeatingLayout.init?(text: String, tablesText: String?, frontRows: Int?)` — `layoutText` muss gültig sein (sonst `nil`); ungültige Tischangaben/`frontRows` werden verworfen, nicht `nil`.
  - `SeatingLayout.init(text:)` bleibt (= ohne Tischangaben).
  - `public var tablesText: String?` (`nil` ohne ausdrückliche Tische), `public var frontRows: Int?`
  - `public var tableList: [SeatingTable]` (ohne Tischangaben: waagerechte Läufe, `.horizontal`, `kind` = `.single` bei Länge 1, sonst `.double`)
  - `tables() -> [[SeatPosition]]` bleibt, = `tableList.map(\.seats)`.
  - `public func isFront(_ seat: SeatPosition) -> Bool` — mit `frontRows`: `seat.row < frontRows`; ohne: `seat.row == frontRow`.
  - `public func withTables(_ tables: [SeatingTable], frontRows: Int?) -> SeatingLayout` (für Vorlagen; Zellen = Vereinigung der Tischplätze, Rastergröße bleibt).

**Textformat `tablesText`** (fest): Tische getrennt durch `;`, je Tisch `<Art><Ausrichtung>:<Plätze>`, Art `s`/`d`/`g`, Ausrichtung `h`/`v`, Plätze `r.c` getrennt durch `,`, in sortierter Reihenfolge, Tische nach erstem Platz sortiert. Beispiel `dh:0.0,0.1;sv:2.0`. Gültig nur, wenn jeder Platz mit `x` in `layoutText` genau einem Tisch angehört, kein Tisch einen leeren oder fremden Platz enthält, und die Plätze eines Tisches zusammenhängen (orthogonal). `frontRows` gültig nur in `1...rowCount`.

**„neben“ mit Tischangaben** (Spec, Abschnitt Entwurf): p, q sind Nachbarn, wenn (a) gleicher Tisch der Art `.group`, oder (b) gleicher Tisch und orthogonal direkt angrenzend, oder (c) verschiedene Tische, orthogonal direkt angrenzend, und die Richtung (waagerecht/senkrecht) entspricht der Ausrichtung mindestens eines der beiden Tische. Ergebnis sortiert (`SeatPosition` `<`). Ohne Tischangaben: Verhalten wie bisher.

- [ ] **Step 1: Failing tests schreiben** in `SeatingTableLayoutTests`:
  - `testRoundTripTablesText`: Layout `"xx.x/..../x..."` mit Tischen `dh:0.0,0.1;sh:0.3;sv:2.0` → `tablesText` gibt exakt denselben Text zurück, `tableList.count == 3`.
  - `testWithoutTablesBehavesAsBefore`: `SeatingLayout(text: "xx.xx/xx.xx")` → `tablesText == nil`, `neighbors(of: (0,0)) == [(0,1)]`, `tables().count == 4`, `isFront((0,3)) == true`, `isFront((1,0)) == false`.
  - `testInvalidTablesTextFallsBack`: (1) Kennung auf leerer Zelle, (2) Platz ohne Tisch (Fall „ältere App hat Platz eingeschaltet“), (3) Text `"kaputt"`, (4) `frontRows: 0` und `frontRows: 11` → jeweils `layout != nil`, `tablesText == nil` bzw. `frontRows == nil`.
  - `testNeighborsOnUSideAndCorner`: U aus Hinterreihe Reihe 3 Spalten 0–3 (zwei `dh`-Tische), linke Seite Spalte 0 Reihen 1–2 (`dv`), rechte Seite Spalte 3 Reihen 1–2 (`dv`) → `neighbors((1,0))` enthält `(2,0)`; `neighbors((2,0))` enthält `(1,0)` und `(3,0)` (Ecke); `neighbors((3,1))` enthält `(3,0)` und `(3,2)`, nicht `(2,1)`.
  - `testRowsFrontBackAreNotNeighbors`: zwei Reihen `dh`-Tische direkt hintereinander → `(0,0)` und `(1,0)` keine Nachbarn.
  - `testAdjacentSingleTablesAreNeighbors`: `sh:0.0;sh:0.1` → Nachbarn.
  - `testGroupAllNeighbors`: Gruppe 2×2 `gh:0.0,0.1,1.0,1.1` → `neighbors((0,0)) == [(0,1),(1,0),(1,1)]`.
  - `testToggleKeepsTables`: Platz in Doppeltisch ausschalten → zwei Plätze werden ein `.single`; leeren Platz einschalten → neuer `.single`-Tisch `.horizontal`; zerfällt ein Tisch, behalten Teile mit ≥ 2 Plätzen Art und Ausrichtung, einzelne Plätze werden `.single`.
  - `testRotatedRotatesTablesAndFront`: `rotated()` dreht Tischplätze mit; `frontRows` wird im gedrehten Layout auf `nil` gesetzt (gedrehte Sicht ist reine Darstellung, Spec).
  - `testIsFrontWithFrontRows`: `frontRows: 2` → Reihe 1 vorne, Reihe 2 nicht.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter SeatingTableLayoutTests` → FAIL (Typen fehlen).
- [ ] **Step 3:** Implementieren wie in Interfaces. Speicherung intern frei (z. B. `[[Int?]]` Tischindex je Zelle + `[SeatingTable]`); `Hashable` schließt Tische und `frontRows` ein.
- [ ] **Step 4:** `.\scripts\swift-test.ps1` (ganzes Kernpaket) → alle grün, auch `SeatingLayoutTests`.
- [ ] **Step 5:** Commit `feat(sitzplan): Tische und „vorne bis Reihe“ im Raumaufbau (FR-22.10)`.

### Task 2: Generator, Vorabcheck, Wünsche nutzen Tische (Kern)

**Files:**
- Modify: `.../Seating/SeatingGenerator.swift`, `.../Seating/SeatingPrecheck.swift`, `.../Seating/SeatingWishes.swift`
- Test: `.../Tests/FrontstageCoreTests/Seating/SeatingGeneratorTests.swift`, `SeatingPrecheckTests.swift` (ergänzen)

**Interfaces:**
- Consumes: `SeatingLayout.isFront(_:)`, `neighbors(of:)`, `tableList` (Aufgabe 1).
- Produces: keine neuen öffentlichen Namen.

- [ ] **Step 1: Failing tests:**
  - `testApartRespectedOnUShapeSide` (Generator): U-Layout aus Aufgabe-1-Test, 6 Personen, Regel `apart(A, B)`, `fixedSeat(A, (1,0))` → in 20 Startwerten (`seed` 1…20) sitzt B nie auf `(2,0)`.
  - `testFrontUsesFrontRows` (Generator + Precheck): Layout mit `frontRows: 2`, Regel `front(A)` → A sitzt in Reihe 0 oder 1; Precheck zählt Plätze vorne = Plätze in Reihen 0–1.
  - `testAloneCapacityUpperBound` (Precheck): Gruppe 2×2 allein → Kapazität „Einzelplatz“ = 1 (zwei `alone`-Regeln → unerfüllbar gemeldet); Reihe aus 4 Plätzen ohne Tischangaben → 2 (wie bisher).
  - Bestehende Tests unverändert grün (gleiches Ergebnis bei gleichem Startwert für Layouts ohne Tischangaben).
- [ ] **Step 2:** Tests → FAIL.
- [ ] **Step 3:** Alle Vergleiche `row == layout.frontRow` / `!= layout.frontRow` durch `layout.isFront(_)` ersetzen. „Möglichst vorne“ wertet weiter den Abstand `seat.row - (layout.frontRow ?? 0)`. Kapazität „Einzelplatz“ im Precheck: je Zusammenhangskomponente des Nachbargraphen: vollständiger Graph → 1; alle Grade ≤ 2 → `(n + 1) / 2`; sonst `n` (obere Schranke, Spec).
- [ ] **Step 4:** `.\scripts\swift-test.ps1` → grün.
- [ ] **Step 5:** Commit `feat(sitzplan): Regeln und Wünsche richten sich nach Tischen`.

### Task 3: Vorlagen (Kern)

**Files:**
- Create: `.../Seating/SeatingTemplate.swift`
- Test: `.../Tests/FrontstageCoreTests/Seating/SeatingTemplateTests.swift`

**Interfaces:**
- Consumes: `SeatingLayout.withTables(_:frontRows:)`, `SeatingTable`, `TableKind` (Aufgabe 1).
- Produces:
  ```swift
  public enum SeatingTemplate: Hashable, Sendable {
    case rows(rowCount: Int, tablesPerRow: Int)
    case uShape(backTables: Int, sideTables: Int)
    case uShapeWithInner(backTables: Int, sideTables: Int, innerRows: Int, innerTablesPerRow: Int)
    case groups(groupCount: Int, seatsPerGroup: Int) // 4 oder 6
    /// `nil`, wenn das Ergebnis nicht in 10 × 14 passt oder eine Zahl < 1 ist (bei Gruppen: seatsPerGroup ∉ {4, 6}).
    public func layout(kind: TableKind) -> SeatingLayout?
    public var seatCount: Int? // Plätze von layout(kind:) — Aufrufer gibt kind mit: stattdessen
  }
  public extension SeatingTemplate { func seatCount(kind: TableKind) -> Int? }
  ```
  (Nur `seatCount(kind:)` anlegen, kein `seatCount`-Property.)

**Geometrie (fest):** Tafel vorne = Reihe 0. Plätze je Tisch: `.single` 1, `.double` 2; bei `.groups` wird `kind` ignoriert.
- `rows`: Reihen 0…rowCount−1 lückenlos; je Reihe Tische von links, `.horizontal`. Doppeltische: Gangspalte zwischen je zwei Tischen. Einzeltische: Gangspalte nach jedem zweiten Tisch. `frontRows = nil`. Kontrolle: `.rows(4, 4)` mit `.double` ergibt `layoutText == "xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx"` (heutiger Startwert).
- `uShape`: Breite = backTables × Plätze je Tisch (lückenlos). Seitenlänge in Reihen `s = sideTables × Plätze je Tisch`; Hinterreihe = Reihe `s` (Tische `.horizontal`, lückenlos); Seiten in Spalte 0 und Spalte Breite−1, Reihen 0…s−1, Tische `.vertical` (Doppeltisch = 2 Reihen). Breite ≥ 3 nötig, sonst `nil`. `frontRows = (s + 1) / 2`.
- `uShapeWithInner`: wie `uShape`; Innenreihen in Reihen 0…innerRows−1, in den Spalten 2…Breite−3, nach `rows`-Regeln (Gänge), mittig verteilt (linker Rand = 2 + (verfügbare Breite − benötigte Breite) / 2). Nötig: innerRows ≤ s − 1 (eine freie Reihe vor der Hinterreihe) und benötigte Breite ≤ Breite − 4, sonst `nil`. `frontRows = (s + 1) / 2`.
- `groups`: 4 Plätze = 2 Reihen × 2 Spalten, 6 Plätze = 2 Reihen × 3 Spalten, ein `SeatingTable` `.group`/`.horizontal`. Gruppen zeilenweise von links, je eine Gangspalte und Gangreihe dazwischen; Gruppen je Zeile so viele wie in 14 Spalten passen (4er: 5, 6er: 3). Raster genau so breit/hoch wie nötig. `frontRows = nil`.

- [ ] **Step 1: Failing tests:** `testRowsDefaultMatchesLegacyText` (Kontrolle oben); `testRowsSingleTablesGapEveryTwo` (`.rows(1, 4)`, `.single` → `"xx.xx"`, 4 Tische); `testUShapeDouble` (`.uShape(backTables: 3, sideTables: 2)`, `.double` → 6 Spalten, 5 Reihen, 4 + 4 + 6 = 14 Plätze, `frontRows == 2`, Seitentische `.vertical`); `testUShapeWithInnerFits` (`.uShapeWithInner(backTables: 5, sideTables: 3, innerRows: 2, innerTablesPerRow: 2)`, `.double` → nicht `nil`, Innenplätze 8); `testGroupsSix` (`.groups(groupCount: 5, seatsPerGroup: 6)` → 30 Plätze, 5 Tische `.group`, 2 Gruppenzeilen); `testTemplateTooLargeReturnsNil` (`.uShape(backTables: 8, sideTables: 1)` `.double` → `nil` (16 Spalten); `.uShape(backTables: 3, sideTables: 5)` `.double` → `nil` (11 Reihen); `.groups(groupCount: 4, seatsPerGroup: 5)` → `nil`; `.rows(rowCount: 0, tablesPerRow: 3)` → `nil`); `testSeatCountMatchesLayout`.
- [ ] **Step 2:** FAIL. **Step 3:** implementieren. **Step 4:** `.\scripts\swift-test.ps1` grün.
- [ ] **Step 5:** Commit `feat(sitzplan): Vorlagen Reihen, U-Form, U mit Innentischen, Gruppen`.

### Task 4: Datenformat im Kern

**Files:**
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/SeatingPayloads.swift` (`SeatingPlanPayload`)
- Test: `.../Tests/FrontstageCoreTests/DataFolder/SeatingRecordFormatTests.swift`

**Interfaces:**
- Produces: `SeatingPlanPayload.tablesText: String?`, `SeatingPlanPayload.frontRows: Int?`; `init(...)` bekommt beide als letzte Parameter mit Vorgabe `nil` (bestehende Aufrufe bleiben gültig); `plan(id:)` nutzt `SeatingLayout(text:tablesText:frontRows:)`. Ein Hilfs-Init/Factory, das aus einem `SeatingPlan` alle Felder befüllt, falls es so etwas schon gibt, mit erweitern.

- [ ] **Step 1: Failing tests:** `testPayloadWithoutNewFieldsDecodes` (JSON ohne die Felder → beide `nil`, Plan wie bisher); `testPayloadRoundTripsTables` (Encode/Decode mit `tablesText`, `frontRows` → gleicher Plan, `layout.tablesText` gleich); `testEncodedJSONOmitsNilFields` (ohne Tische enthält das JSON die Schlüssel nicht — byte-gleich zum bisherigen Format).
- [ ] **Step 2–4:** FAIL → implementieren → `.\scripts\swift-test.ps1` grün.
- [ ] **Step 5:** Commit `feat(sitzplan): Tischangaben im Datenformat (ADR-0020, additiv)`.

### Task 5: Datensatz, Schema V5, Codec (App)

**Files:**
- Modify: `Frontstage/Data/Records/SeatingPlanRecord.swift`, `Frontstage/Data/FrontstageSchema.swift`, `Frontstage/Data/Folder/RecordCodec.swift`
- Create: `Frontstage/Data/FrontstageSchemaV4.swift` (V4 eingefroren, nach Muster `FrontstageSchemaV3.swift`)
- Test: `FrontstageTests/Data/RecordSchemaTests.swift`, `FrontstageTests/Data/Folder/RecordCodecTests.swift`, `FrontstageTests/Data/SeatingStoreTests.swift` (ergänzen)

**Interfaces:**
- Produces: `SeatingPlanRecord.tablesText: String?`, `SeatingPlanRecord.frontRows: Int?`; Umwandlung Record ↔ `SeatingPlan` schreibt/liest beide über `SeatingLayout`.

- [ ] **Step 1: Tests:** `testSchemaVersionIs5` (oder Anpassung des bestehenden Versionstests); `testSeatingPlanRecordRoundTripsTables` (Store: Plan mit U-Layout speichern und lesen → `layout == original`); Codec-Export/Import mit beiden Feldern; Import eines Payloads ohne die Felder → Record-Felder `nil`.
- [ ] **Step 2:** Schritte 1–4 der Anleitung im Kopfkommentar von `FrontstageSchema.swift` exakt befolgen; Kopfkommentar „Stand: Version 5 …“ nachziehen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 4:** Commit `feat(sitzplan): Schema V5 mit Tischangaben am Sitzplan`.

### Task 6: Vorlage im Editor (App, iPad und Mac)

**Files:**
- Create: `Frontstage/UI/Seating/SeatingTemplateSheet.swift`
- Modify: `Frontstage/UI/Seating/SeatingEditorModel.swift`, `Frontstage/UI/Seating/SeatingRulesView.swift`, `Frontstage/Resources/Localizable.xcstrings` (nur über `scripts/add_strings.py`)
- Test: `FrontstageTests/UI/SeatingEditorModelTests.swift`

**Interfaces:**
- Consumes: `SeatingTemplate`, `TableKind` (Aufgabe 3).
- Produces (in `SeatingEditorModel`):
  - `struct TemplateImpact: Equatable { let clearsAssignments: Bool; let fixedSeatsWithoutSeat: Int }`
  - `func templateImpact(of layout: SeatingLayout) -> TemplateImpact` — `clearsAssignments` = Plan hat mindestens eine belegte Position; `fixedSeatsWithoutSeat` = aktive `fixedSeat`-Regeln, deren Platz in `layout` fehlt.
  - `func applyTemplate(_ layout: SeatingLayout)` — setzt `plan.layout`, leert die Belegung, behält Regeln, speichert wie `toggleSeat`.
  - Neuer Plan: Startaufbau = `SeatingTemplate.rows(rowCount: 4, tablesPerRow: 4).layout(kind: .double)!` (ersetzt `defaultLayoutText` als Quelle; Konstante darf als Rückfall bleiben).

**Oberfläche:** Im Inspector im Modus „Aufbau“ neben dem Menü `seating.editor.copyLayout` ein Knopf „Vorlage …“ (`seating.template.open`, Symbol `square.grid.3x3`). Blatt `SeatingTemplateSheet` (gleich auf iPad und Mac, `Form`): Picker Anordnung (`seating.template.rows` „Reihen“, `.uShape` „U-Form“, `.uShapeInner` „U-Form mit Tischen im U“, `.groups` „Gruppen“); Segment Tischart (`seating.template.kind.single` „Einzeltische“, `.double` „Doppeltische“; bei Gruppen ausgeblendet); `Stepper` je Zahl der gewählten Vorlage (Texte z. B. „Reihen: 4“, „Tische je Reihe: 4“, „Tische hinten: 4“, „Tische je Seite: 3“, „Reihen innen: 2“, „Tische je Innenreihe: 2“, „Gruppen: 6“, Segment „Plätze je Gruppe 4 | 6“); ein Stepper erhöht nur, wenn das Ergebnis passt (`layout(kind:) != nil`), sonst ist „+“ deaktiviert. Vorschau: `SeatingGridView` mit dem erzeugten Layout, ohne Namen. Zeile „32 Plätze für 28 Personen“ (`seating.template.seatCount`, Zahlen als Argumente). Knöpfe „Abbrechen“ / „Übernehmen“ (`seating.template.apply`). Ist `templateImpact` nicht leer: vor dem Übernehmen eine Bestätigung (`confirmationDialog`) mit Text „Die Belegung wird geleert.“ und, falls > 0, „2 feste Plätze gibt es im neuen Aufbau nicht.“; Aktion „Übernehmen“.

- [ ] **Step 1: Failing tests:** `testApplyTemplateClearsAssignmentsKeepsRules`; `testTemplateImpactCountsLostFixedSeats` (Plan mit `fixedSeat` auf `(0,0)` und `(3,10)`, Vorlage `.uShape(backTables: 3, sideTables: 1)` → `fixedSeatsWithoutSeat == 1` bzw. passend zum Layout berechnet); `testNewPlanStartsWithRowsTemplate` (`plan.layout.text == "xx.xx.xx.xx/…"` und `tablesText != nil`).
- [ ] **Step 2:** Modell implementieren, Texte per `add_strings.py`, Blatt und Knopf bauen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 4:** Commit `feat(sitzplan): Vorlagenblatt im Editor (iPad und Mac)`.

### Task 7: Tische als Flächen zeichnen (App)

**Files:**
- Modify: `Frontstage/UI/Seating/SeatingGridView.swift` (nur hier; Editor, `SeatingPlanSheet` und `SeatingPlanScreenView` nutzen die Ansicht schon)
- Test: `FrontstageTests/SecondScreen/SecondScreenRenderingTests.swift` falls dort Raster gerendert wird (ein Fall mit U-Layout darf nicht abstürzen)

**Interfaces:**
- Consumes: `SeatingLayout.tableList` (Aufgabe 1); für `boardAtTop` das bereits gedrehte Layout (`rotated()` dreht Tische mit).

Je Tisch eine gemeinsame Fläche (abgerundetes Rechteck in der bisherigen Tischfarbe/-art von UI-24) hinter seinen Plätzen: Doppeltisch waagerecht über zwei Zellen, an den U-Seiten senkrecht; Gruppe über 2×2 bzw. 2×3; Einzeltisch eine Zelle. Zwischen zwei angrenzenden Tischen ist eine sichtbare Trennung (kleiner Abstand). Plätze bleiben ≥ 44 pt, Raster-Metriken (`Metrics`) unverändert. Umsetzung z. B. über `overlay`/`background` mit Geometrie aus Zeilen/Spalten, oder Wechsel auf ein `Grid` — dem Bauenden überlassen, solange alle drei Verwender gleich aussehen. Layouts ohne Tischangaben zeigen ihre waagerechten Läufe als Tische (wie gehabt nebeneinander).

- [ ] **Step 1:** Implementieren. **Step 2:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 3:** Commit `feat(sitzplan): Tische als zusammenhängende Flächen`.

### Task 8: UI-Rauchtests (App, neues Testziel)

**Files:**
- Modify: `project.yml` (neues Ziel `FrontstageUITests`, `type: bundle.ui-testing`, Plattform iOS, `TEST_TARGET_NAME: Frontstage-iOS`; im Schema `Frontstage-iOS` unter `test.targets` eintragen), Startcode für eine Testumgebung (bestehende Startargumente siehe `DebugLaunch` — `grep -rn "DebugLaunch" Frontstage`)
- Create: `FrontstageUITests/SmokeTests.swift`

**Inhalt:** Startargument `-FrontstageUITestSeed` (neu, nur in DEBUG ausgewertet, nach dem Muster der vorhandenen `DebugLaunch`-Argumente): Speicher nur im Arbeitsspeicher, ein eingerichtetes Schuljahr, ein Stundenplan mit einer Stunde heute in Klasse `8b`, Klassenliste `8b` mit drei erfundenen Namen („Max M.“, „Tom B.“, „Lea K.“). Kein Zugriff auf iCloud/Netz. Tests (`XCUIApplication`, Timeout je Warten 10 s — ein Hänger schlägt so fehl):
- `testOpenTodayAndLesson`: App starten → Tab/Knopf „Heute“ → Stunde `8b` öffnen → Stundenbühne sichtbar.
- `testSeatingTemplateApply`: „Einrichten“ › „Klassen“ › `8b` › neuer Sitzplan → Modus „Aufbau“ → „Vorlage …“ → „U-Form“ → „Übernehmen“ → Raster sichtbar, kein Absturz.
Barrierefreiheits-Kennungen (`accessibilityIdentifier`) nur dort ergänzen, wo Texte nicht eindeutig sind.

- [ ] **Step 1:** Ziel, Startargument, Tests anlegen. **Step 2:** `.\scripts\swift-parse.ps1 -Paths FrontstageUITests,Frontstage` → keine Fehler.
- [ ] **Step 3:** Commit `test(ui): Rauchtests für Heute, Stunde und Sitzplan-Vorlage`.

### Task 9: Sitzplan drucken (App, iPad und Mac)

Wunsch von Andreas (2026-12-15, „implementiere noch ausdrucken“). Delegierte Auslegung: Gedruckt wird der Sitzplan (nicht andere Ansichten).

**Files:**
- Create: `Frontstage/UI/Seating/SeatingPrintout.swift` (Druckansicht + Erzeugen des PDF), `Frontstage/UI/Seating/SeatingPrintButton.swift` (Knopf, der auf iPad `UIPrintInteractionController`, auf dem Mac `NSPrintOperation` über `PDFDocument.printOperation(for:scalingMode:autoRotate:)` mit dem PDF öffnet)
- Modify: `Frontstage/UI/Seating/SeatingEditorView.swift` (Toolbar-Knopf „Drucken …“), `Frontstage/UI/Seating/SeatingPlanSheet.swift` (Knopf „Drucken …“), Texte über `scripts/add_strings.py` (`seating.print.*`)
- Test: `FrontstageTests/UI/SeatingPrintoutTests.swift` (PDF hat genau 1 Seite, Seitengröße A4 quer 842 × 595 pt, nicht leer)

**Interfaces:**
- Consumes: `SeatingGridView` (nach Task 7 mit Tischflächen), `SeatingLayout.rotated()`.
- Produces: `struct SeatingPrintout { static func pdfData(title: String, subtitle: String, layout: SeatingLayout, names: [SeatPosition: String], classView: Bool) -> Data }` (`@MainActor`, rendert mit `ImageRenderer` eine Druckansicht in eine PDF-Seite A4 quer).

**Inhalt der Seite:** Titel = Klasse und Planname („8b – Sitzplan“), Untertitel = Raumname (falls vorhanden) und Datum; darunter das Raster mit Tischflächen und Anzeigenamen in Schwarz auf Weiß (unabhängig vom Erscheinungsbild der App), unten „Tafel“ (Lehrersicht) bzw. oben „Tafel“ und gedrehtes Raster (Sicht der Klasse, `classView`). Auf eine Seite skaliert. Im Editor druckt der Knopf die Lehrersicht; im Blatt der Stunde die gerade gezeigte Sicht. Erzeugen des PDF läuft vor dem Öffnen des Druckdialogs; während es läuft ist der Knopf deaktiviert mit `ProgressView` (kein eingefrorener Bildschirm). Keine Sitzregeln, kein Geschlecht auf dem Ausdruck (FR-22.5/FR-22.7). Namen nie loggen.

- [ ] **Step 1:** Test `testPrintoutIsOneA4LandscapePage` schreiben (PDFKit: `PDFDocument(data:)!.pageCount == 1`, `bounds(for: .mediaBox)` = 842 × 595).
- [ ] **Step 2:** Implementieren, Texte per `add_strings.py`.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 4:** Commit `feat(sitzplan): Sitzplan drucken (iPad und Mac)`.

### Task 10: Dokumente (Rückfluss)

**Files:** `docs/PRD.md`, `DESIGN.md`, `docs/ARCHITECTURE.md`, `docs/release/pruefliste.md` (falls auf `main` vorhanden; sonst Hinweis in der Sitzungsnotiz, dass PR #78 sie bringt), `wiki/` (Seiten mit Sitzplan: `grep -rln "Sitzplan" wiki README.md`), `docs/sessions/2026-12-15.md` (anlegen oder ergänzen).

- [ ] **Step 1:** Vorher Hauptstand prüfen (`git fetch; git grep -n "FR-22.9\|AK-120\|AK-121\|Q-71" origin/main -- docs DESIGN.md`) — FR-22.9 und AK-120 belegt PR #78; nimm `FR-22.10`, `AK-121`, nächste freie `Q-n` (Stand heute `Q-71`), außer der Hauptstand hat sie inzwischen vergeben.
- [ ] **Step 2:** PRD: `### FR-22.10 — Raumvorlagen und Tische [MVP]` (Inhalt aus der Spec: Vorlagen, Tischart, „neben“, „vorne“, Mac und iPad, Rückfrage beim Übernehmen); `FR-22.2` und `FR-22.3` Wortlaut für Tisch/„neben“/„vorne“ nachziehen; `FR-22.8` behält nur „Klassenliste ins nächste Schuljahr mitnehmen“ (Titel bleibt, Text ergänzt um „Gruppentische und U-Form: FR-22.10“); Lieferstufen-Liste; `### AK-121`-Eintrag im Stil der vorhandenen AKs (U-Form mit Doppeltischen übernehmen, „nicht nebeneinander“ an der U-Seite eingehalten, alter Plan unverändert); Glossar: Vorlage → `SeatingTemplate`, Tischart → `TableKind`, Einzeltisch/Doppeltisch/Gruppentisch → `TableKind.single/.double/.group`, Tisch → `SeatingTable`/`SeatingLayout.tableList`, neben/vorne neuer Wortlaut, `isFront(_:)`; `## Changes`-Zeilen `- 2026-12-15: FR-22.10 new — …`, `FR-22.2 changed`, `FR-22.3 changed`, `FR-22.8 changed`, `AK-121 new`.
- [ ] **Step 3:** `DESIGN.md`: unter `## Open Questions` `- Q-71: Aussehen des Vorlagenblatts und der Tischflächen im Sitzplan (FR-22.10) – umgesetzt nach UI-24/UI-24.1, Runde über /design:design-runde offen.` und `## Changes`-Zeile. `docs/ARCHITECTURE.md` Abschnitt Sitzplan: Tischangaben, Schema V5, Vorlagen im Kern. Wiki/README nachziehen. Prüfliste Abschnitt Sitzplan: Punkte „[beide] Einrichten › Klassen › 8b › Sitzplan › Aufbau › Vorlage … › U-Form › Übernehmen › U mit Doppeltischen, Seiten senkrecht“ und „Erzeugen mit Regel nicht nebeneinander › an der U-Seite eingehalten“. Sitzungsnotiz: Entscheidungen (Ansatz A, Mac bearbeitbar, Einzeltische Nachbarn, delegierte Festlegungen), verworfene Alternativen, Kosten (Schema V5, CloudKit-Deploy vor Release).
- [ ] **Step 4:** Commit `docs(sitzplan): FR-22.10, AK-121, Glossar, Q-71, Prüfliste`.

Zusätzlich (Wunsch „ausdrucken“, 2026-12-15): `### FR-22.11 — Sitzplan drucken [MVP]` und `AK-122` (nach Hauptstand-Prüfung), Glossar „Drucken“ → `SeatingPrintout`, Prüflisten-Punkt „[beide] Sitzplan › Drucken › Vorschau mit Tafel, Namen, Tischen; Sicht der Klasse umschaltbar“, Changes-Zeilen.

### Task 11: Prüfen, ein CI-Lauf, PR, Merge

- [ ] **Step 1:** `.\scripts\swift-test.ps1` (alles grün) und `.\scripts\swift-parse.ps1` (keine Fehler); Diff `git diff origin/main --stat` und App-Dateien auf Compilerfehler durchsehen (Typnamen aus Aufgaben 1–6 konsistent, `#if os(iOS)`-Zweige, fehlende `import FrontstageCore`).
- [ ] **Step 2:** PR öffnen (Titel `feat(sitzplan): Raumvorlagen und echte Tische (FR-22.10)`, Body mit Hinweis „CloudKit-Schema-Deploy vor dem nächsten Release nötig (Schema V5)“ und Prüfliste-Punkten; Body endet mit `🤖 Generated with [Claude Code](https://claude.com/claude-code)`).
- [ ] **Step 3:** Genau ein Lauf: `gh workflow run ci.yml --ref feature/sitzplan-raumvorlagen`; abwarten.
- [ ] **Step 4:** Grün → `gh pr merge --merge`. Rot → Log und `TestResults.xcresult` lesen, Ursache beheben, Diff prüfen, **ein** neuer Lauf.
