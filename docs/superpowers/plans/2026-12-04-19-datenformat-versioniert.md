# Datenformat versioniert erweitern — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ADR-0020 (Option 1) umsetzen, bevor der erste TestFlight-Lauf das CloudKit-Schema in die Production-Umgebung bringt:
- SwiftData mit `VersionedSchema` und `SchemaMigrationPlan`
- Datenordner erhält unbekannte Felder beim Zurückschreiben
- Zeitstempel aus der Zukunft werden beim Abgleich gekappt
- Regel „nur additive, optionale Felder“ steht in den Dokumenten

**Architecture:**
- Die Format-Logik liegt im Kern (`Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/`) und ist unter Windows testbar:
  - Unbekannte Felder werden beim Dekodieren als JSON abgelegt, im Buch (`LedgerEntry`) gespeichert und beim Planen ausgehender Hüllen wieder angehängt.
  - Beim Kodieren werden sie zurückgemischt.
- In der App ändert sich nur die Container-Fabrik.

**Tech Stack:** Swift 6, SwiftData, Foundation (`JSONSerialization`), Swift Testing.

**Spec:** `docs/adr/0020-datenformat-versioniert-erweitern.md` (bindend, Option 1, angenommen von Andreas am 2026-12-04). Dazu PRD RISK-16 und `docs/sessions/2026-12-04.md`.

## Global Constraints

- Regeln der iCloud-Spiegelung (ADR-0002) unverändert:
  - kein `@Attribute(.unique)`
  - alle Eigenschaften optional oder mit Vorgabewert
  - alle Beziehungen optional
- Code-Sprache nach ADR-0009, `Swift-Hinweis:` für nicht offensichtliche Idiome.
- Das Dateiformat des Datenordners bleibt `formatVersion` 1. Zusätzliche Felder erhöhen die Version **nicht**. Nur eine nicht additive Änderung würde sie erhöhen, und die verbietet ADR-0020.
- Toleranz für Zeitstempel aus der Zukunft: **24 Stunden** (ADR-0020, Confirmation).
- Prüfen:
  - Kern: `.\scripts\swift-test.ps1` (Ausgabe in eine Datei umleiten; PowerShell meldet sonst stderr als Fehler)
  - App: `.\scripts\swift-parse.ps1`
  - **Ein** CI-Lauf am Ende (Task 5), mit dem Merge erst nach grünem Lauf
- Branch `feature/datenformat-versioniert`, Merge per PR selbst nach grünem CI.

## Entscheidungen und Begründung

- **ADR-0020, Option 1:** von Andreas angenommen (2026-12-04, „ja“). Die Option ist one-way, deshalb nicht delegiert.
- **Unbekannte Felder generisch, ohne Feldlisten je Modell** *(delegiert)*:
  - Unbekannt ist, was in der rohen `payload`-JSON steht, aber nach Dekodieren und erneutem Kodieren fehlt.
  - Damit braucht kein Payload-Typ eine eigene Liste, und ein neues Feld in einem Typ ist automatisch geschützt.
- **Gespeichert im Buch** (`LedgerEntry.extraPayloadFields: Data?`) *(delegiert)*:
  - Das Buch ist je Gerät und nur lokal, also genau der Ort für „was dieses Gerät nicht versteht“.
  - Das Feld ist optional, ein vorhandenes Buch liest sich weiter.
  - Verworfen: ein eigenes Feld in den SwiftData-Modellen. Es wäre selbst eine Schemaänderung und würde mitgespiegelt.
- **Kappen:** Liegt `updatedAt` einer gelesenen Hülle mehr als 24 h nach `now`, gilt sie als `now`. Der gekappte Wert geht ins Buch, damit die nächste lokale Änderung gewinnt *(delegiert)*.
- **Versionsplan:**
  - `FrontstageSchemaV1` enthält die heutigen Modelltypen.
  - `FrontstageMigrationPlan` hat `stages = []`.
  - Künftige Felder: neue Version `V2` mit `MigrationStage.lightweight`.
  - Verworfen: `custom`-Stufen. CloudKit-Spiegelung erlaubt nur leichte Migration.

## Review Focus

1. **Neues Gerät schreibt ein Feld `colorHint`, altes Gerät ändert denselben Datensatz:** `colorHint` steht nach dem Zurückschreiben noch in der Datei (Task 2, `extraFieldsSurviveRoundTrip`).
2. **Altes Gerät löscht den Datensatz:** Die Löschmarke trägt keine Zusatzfelder, und das Buch vergisst sie (Task 2, `tombstoneDropsExtras`).
3. **Gerät mit Uhr ein Jahr in der Zukunft schreibt:** Die nächste lokale Änderung gewinnt trotzdem (Task 3, `futureTimestampIsCapped`).
4. **Ein vorhandenes Buch ohne das neue Feld:** Es dekodiert fehlerfrei (Task 2, `ledgerWithoutExtrasDecodes`).
5. **Speicher der Version 1 aus Teilplan 18:** Er öffnet sich mit Versionsplan (Task 4, `containerOpensWithMigrationPlan`, App-Test im CI).

---

### Task 1: ADR angenommen, Regel in die Dokumente

**Files:**
- Modify: `docs/adr/0020-datenformat-versioniert-erweitern.md`
  - `status: accepted`
  - Hinweisblock „Von Andreas zu entscheiden“ ersetzen durch „Angenommen von Andreas am 2026-12-04 (Option 1).“
  - Unter „Decision Outcome“: **Entscheidung: Option 1.**
- Modify: `docs/adr/README.md`: Die Ergänzungszeile vom 2026-12-04 auf `accepted` ändern und den Satz „Bis zur Annahme …“ ersetzen durch „Die Freigabe oben gilt wieder: keine `one-way`-ADR ist `proposed`.“
- Modify: `CLAUDE.md`, Zeile „Regeln der iCloud-Spiegelung (ADR-0002)“. Anhängen: „Das Datenformat wird nur additiv erweitert (ADR-0020): neue Felder optional, nie umbenennen oder entfernen; jede Modelländerung bekommt eine neue `VersionedSchema`-Version mit `MigrationStage.lightweight` in `Frontstage/Data/FrontstageSchema.swift`.“
- Modify: `docs/ARCHITECTURE.md`, Bereich Daten: ein Absatz „Datenformat erweitern (ADR-0020)“ mit den drei Mechanismen aus „Entscheidungen“.
- Modify: `docs/PRD.md`
  - RISK-16 Umgang: „Umgesetzt mit Teilplan 19 (ADR-0020).“
  - Changes-Zeile: `- 2026-12-04: RISK-16 changed — Umgang umgesetzt (ADR-0020 accepted, Teilplan 19)`

- [ ] **Step 1:** Die Änderungen schreiben.
- [ ] **Step 2: Commit** `docs: ADR-0020 angenommen, Regel für das Datenformat`.

### Task 2: Kern — unbekannte Felder erhalten

**Files:**
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/RecordEnvelope.swift`
  - Neue Eigenschaft `public var extraPayloadFields: Data?`
  - Sie ist **nicht** in `CodingKeys`.
  - Sie zählt bei `==` und `hash(into:)` mit. Die synthetisierte Konformität bleibt, weil `Data?` `Hashable` ist; so unterscheiden sich zwei Hüllen, die verschiedene Zusatzfelder tragen.
  - `init(...)` bekommt einen Parameter `extraPayloadFields: Data? = nil`.
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/DataFolderCoding.swift`
  - `decode(_:)`: nach dem Dekodieren `envelope.extraPayloadFields = try unknownPayloadFields(raw: data, envelope: envelope)`.
  - `encode(_:)`: ist `extraPayloadFields` gesetzt und die Hülle keine Löschmarke, die Zusatzfelder in `payload` mischen.
    - Nur Schlüssel, die im kodierten `payload` **fehlen**; bekannte Felder gewinnen immer.
    - Mit `JSONSerialization`, danach mit `[.sortedKeys, .prettyPrinted]` wieder ausgeben, damit das Dateiformat gleich bleibt.
  - Neu `static func unknownPayloadFields(raw: Data, envelope: RecordEnvelope) throws -> Data?`:
    - rohe `payload`-Schlüssel minus Schlüssel von `encodePayload(envelope.payload)`
    - ergibt ein JSON-Objekt nur mit diesen Feldern, `nil` bei keinen
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/SyncLedger.swift`
  - `LedgerEntry` bekommt `public var extraPayloadFields: Data?`, optional, mit Vorgabe `nil` im `init`.
  - `recordApplied` setzt das Feld aus `envelope.extraPayloadFields`, bei `envelope.deleted` auf `nil`.
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/DataFolderPlanner.swift`, `outgoing(...)`:
  - Nicht gelöschte Hüllen bekommen `extraPayloadFields: entry.extraPayloadFields`.
  - Löschmarken bekommen sie nicht.
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/DataFolder/RecordFormatTests.swift` und `DataFolderPlannerTests.swift`

- [ ] **Step 1: Failing tests**
  - `extraFieldsSurviveRoundTrip` (RecordFormatTests):
    - Eine gültige Hülle eines vorhandenen Modells kodieren.
    - Im JSON unter `payload` das Feld `"colorHint": "petrol"` ergänzen.
    - `decode` liefert `extraPayloadFields` mit genau `colorHint`.
    - `encode` derselben Hülle mit geänderter bekannter Eigenschaft enthält `colorHint == "petrol"` **und** den neuen Wert.
  - `knownFieldsWinOverExtras`: Steht in den Extras ein Schlüssel, den der Payload selbst kodiert, gilt der Wert des Payloads.
  - `noExtrasForCurrentFormat`: Eine unveränderte Hülle ergibt beim Dekodieren `extraPayloadFields == nil`, und `encode(decode(x))` ist byte-gleich `x`.
  - `ledgerWithoutExtrasDecodes`: JSON eines `LedgerEntry` ohne das Feld dekodiert und ergibt `extraPayloadFields == nil`.
  - `tombstoneDropsExtras`: `recordApplied` mit Löschmarke setzt `extraPayloadFields = nil`; eine ausgehende Löschmarke trägt keine.
  - `outgoingCarriesLedgerExtras` (DataFolderPlannerTests): Ein Eintrag mit Extras und `dirtySince` ergibt eine ausgehende Hülle mit denselben Extras.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter "RecordFormatTests|DataFolderPlannerTests"` → FAIL (fehlende Eigenschaften).
- [ ] **Step 3:** Umsetzen wie oben.
- [ ] **Step 4:** Alle Kern-Tests → PASS.
- [ ] **Step 5:** `.\scripts\swift-parse.ps1`: Die App konstruiert `LedgerEntry` und `RecordEnvelope` nur über Kern-Initialisierer mit Vorgabewerten. Prüfen mit `grep -rn "LedgerEntry(\|RecordEnvelope(" Frontstage FrontstageTests`.
- [ ] **Step 6: Commit** `feat(core): Datenordner erhält unbekannte Felder beim Zurückschreiben (ADR-0020)`.

### Task 3: Kern — Zeitstempel aus der Zukunft kappen

**Files:**
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/IncomingResolver.swift`
  - Neu `public static let futureTolerance: TimeInterval = 24 * 60 * 60`.
  - Am Anfang von `resolve(read:ledger:now:)` jede `.decoded`-Hülle mit `updatedAt > now + futureTolerance` auf `updatedAt = now` setzen.
  - Alle Vergleiche (`isNewer`, `> dirtySince`) und das spätere `recordApplied` sehen damit den gekappten Wert.
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/DataFolder/IncomingResolverTests.swift`

- [ ] **Step 1: Failing tests** (Stil der vorhandenen Tests):
  - `futureTimestampIsCapped`: Eine gelesene Hülle mit `updatedAt = now + 365 Tage` landet in `apply` mit `updatedAt == now`.
  - `slightlyFutureTimestampIsKept`: Bei `now + 1 h` bleibt der Wert unverändert.
- [ ] **Step 2:** `-Filter IncomingResolverTests` → FAIL.
- [ ] **Step 3:** Umsetzen.
- [ ] **Step 4:** Alle Kern-Tests → PASS.
- [ ] **Step 5: Commit** `feat(core): Zeitstempel weiter als 24 h in der Zukunft werden beim Abgleich gekappt`.

### Task 4: App — Versionsplan für SwiftData

**Files:**
- Create: `Frontstage/Data/FrontstageSchema.swift`
  - `enum FrontstageSchemaV1: VersionedSchema` mit `static let versionIdentifier = Schema.Version(1, 0, 0)` und `static var models: [any PersistentModel.Type] { ModelContainerFactory.modelTypes }`.
  - `enum FrontstageMigrationPlan: SchemaMigrationPlan` mit `schemas = [FrontstageSchemaV1.self]` und `stages: [MigrationStage] = []`.
  - Kommentar mit Anleitung für V2: Typ kopieren, Feld optional ergänzen, `MigrationStage.lightweight(fromVersion:toVersion:)`.
  - `versionIdentifier` als berechnete `static var`, falls Swift 6 `static let` mit nicht-`Sendable` `Schema.Version` ablehnt. `Schema.Version` ist `Sendable`; bei einem Compilerfehler im CI ist das die erste Änderung.
- Modify: alle drei `ModelContainer(for: schema, configurations: …)`:
  - `Frontstage/Data/ModelContainerFactory.swift` (`makeCloudContainer`, `makeInMemoryContainer`)
  - `Frontstage/Data/ModelContainerFactory+DataLocation.swift:17` (OneDrive-Speicher)

  Sie werden zu `ModelContainer(for: Schema(versionedSchema: FrontstageSchemaV1.self), migrationPlan: FrontstageMigrationPlan.self, configurations: [...])`. Am besten über eine neue `static var schema: Schema` in `ModelContainerFactory`, die alle drei nutzen.
- Test: `FrontstageTests/Data/RecordSchemaTests.swift`
  - `containerOpensWithMigrationPlan`: `makeInMemoryContainer()` öffnet, und `FrontstageMigrationPlan.schemas.count == 1`.
  - `versionedSchemaListsAllModels`: `Set(FrontstageSchemaV1.models.map { ObjectIdentifier($0) })` gleich derselben Menge aus `ModelContainerFactory.modelTypes`.

- [ ] **Step 1:** Tests schreiben. Sie laufen nur im CI.
- [ ] **Step 2:** Umsetzen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → 0 Fehler.
- [ ] **Step 4: Commit** `feat: SwiftData mit Versionsplan (ADR-0020)`.

### Task 5: Abschluss

- [ ] **Step 1:** Alle Kern-Tests, `swift-parse`, Diff gegen `main` auf Compilerfehler durchsehen.
- [ ] **Step 2:** Abschlussprüfung durch einen frischen Reviewer über den ganzen Branch (Review Focus oben). Befunde der Stufen Critical und Important in **einem** Durchgang beheben.
- [ ] **Step 3:** Sitzungsnotiz ergänzen: Abschnitt „Teilplan 19“ in `docs/sessions/2026-12-04.md`. Dazu `wiki/Fahrplan.md` „Als Nächstes“ und `README.md` „Stand“, falls dort ADR-0020 als offen steht.
- [ ] **Step 4:** Push, PR, **ein** Lauf `gh workflow run ci.yml --ref feature/datenformat-versioniert`. Merge erst nach grünem Lauf.
