# Notenschlüssel — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ein Notenschlüssel-Rechner nach dem Vorbild gängiger Lehrer-Rechner: Höchstpunktzahl und Schema rein, Tabelle „ab X Punkten Note Y“ raus. Der Schlüssel hängt wahlweise an einem Leistungsnachweis des Jahresplans und wandert beim Übernehmen des Vorjahresplans mit. Dazu ein Notenspiegel, der nur Anzahlen je Note kennt, keine Namen, und nie gespeichert wird (FR-21 bis FR-21.4).

**Architecture:**
- Die Rechenlogik liegt im Kern unter `Packages/FrontstageCore/Sources/FrontstageCore/Grading/` (neu) und rechnet ausschließlich mit ganzen Zahlen: Punkte in Viertelpunkten, Grenzen in Hundertstel Prozent. Damit gibt es keine Gleitkomma- und keine `Decimal`-Frage, und die Tests laufen unter Windows.
- Gespeichert wird nur der Schlüssel, als fünf flache optionale Felder an `Assessment` / `AssessmentPayload` / `AssessmentRecord` (ADR-0020). Die Grenzen werden immer ausgerechnet gespeichert, das Schema ist nur ihre Herkunft. Ändert sich später eine Formel, bleiben gespeicherte Schlüssel gleich.
- Das ist die erste neue Schemaversion: `FrontstageSchemaV2` mit leichter Migration. Q-53 wird im selben Zug gelöst, und zwar ohne erneutes Lesen aus dem Netz: Zusatzfelder aus dem Buch werden lokal in den Datensatz übernommen.
- Oberfläche: ein Blatt `GradingKeySheet`, erreichbar aus der Leistungsnachweis-Zeile (speichert den Schlüssel) und aus der Leiste des Jahresplans (rechnet nur).

**Tech Stack:** Swift 6, SwiftUI, SwiftData (`VersionedSchema`, `MigrationStage.lightweight`), Swift Testing, XcodeGen.

**Spec:** Dieser Plan ist die Kurzspezifikation. Task 1 überträgt sie ins PRD (FR-21 bis FR-21.4, Glossar, AK), nach `DESIGN.md` (UI-21) und nach `docs/ARCHITECTURE.md`. Bindend daneben: ADR-0002, ADR-0009, ADR-0020, Q-53, FR-15.2, FR-15.4.

**Voraussetzung:** Seit dem Review vom 2026-12-03 gilt ein Funktionsstopp bis zum ersten TestFlight-Lauf (`docs/sessions/2026-12-03.md`, `wiki/Fahrplan.md`). Dieser Plan ist eine neue Funktion. Vor Task 2 braucht es ein Wort von Andreas: Stopp für Teilplan 20 aufheben oder Teilplan 20 hinter den ersten TestFlight-Lauf legen. Task 1 (nur Dokumente) darf vorher laufen.

## Global Constraints

- **Keine Leistungsdaten zu Personen (Vorgabe von Andreas, 2026-12-08: „Noten der Schüler dürfen nicht abgespeichert werden. Das ist datenschutzrechtlich nicht vereinbar.“):** Keine Note, Punktzahl oder Leistungsangabe darf einer Person zugeordnet gespeichert werden: nicht in SwiftData, im Datenordner, in `UserDefaults`, in Logs, Rückmeldungen oder Exporten, auch nicht vorübergehend auf der Platte. Für diesen Plan heißt das:
  - Der Notenspiegel ist eine reine Anzahl je Note und lebt nur im Speicher des offenen Blatts (kein `@SceneStorage`, kein `@AppStorage`, kein Entwurf auf der Platte).
  - Das Feld „Punkte → Note“ ist ein Rechner ohne Namen und ohne Speichern.
  - Auch aggregierte Notenspiegel werden nicht gespeichert und nicht geteilt.
  - Kein Feld für Namen, Ergebnisse oder Verteilungen an `Assessment`, `AssessmentPayload`, `AssessmentRecord`. Ein Test hält die Feldliste fest (Task 3, Task 5).
- iCloud-Regeln (ADR-0002): kein `@Attribute(.unique)`, jede Eigenschaft optional oder mit Vorgabewert, Beziehungen optional.
- Datenformat (ADR-0020): neue Felder nur optional und nur auf der obersten Ebene des `payload`, kein neuer verschachtelter Codable-Typ. Die fünf Felder heißen überall gleich: `gradingMaxQuarterPoints: Int?`, `gradingSchemeRaw: String?`, `gradingThresholdsText: String?`, `gradingStepRaw: Int?`, `gradingFormatRaw: String?`.
- Einheiten, überall im Kern:
  - Punkte als **Viertelpunkte** (`Int`): 40 Punkte = 160, 37,5 Punkte = 150.
  - Grenzen als **Hundertstel Prozent** (`Int`): 92 % = 9200, 87,5 % = 8750.
  - `gradingThresholdsText` ist die Liste der Grenzen, absteigend, mit `;` getrennt: `"9200;8100;6700;5000;3000"`. Dieses Textformat ändert sich nie; Neues kommt als neues Feld.
- Feste Werte (Grenze = „ab so viel Prozent gibt es diese Note“):
  - `ihk`: 9200, 8100, 6700, 5000, 3000 für die Noten 1 bis 5, darunter 6.
  - `linear` (Note = 6 − 5 × Anteil, auf ganze Noten gerundet): 9000, 7000, 5000, 3000, 1000.
  - `passMark` (mit Bestehensgrenze `p` in ganzen Prozent, Vorgabe 50, erlaubt 1 bis 99): Note 4 ab `p`; die Noten 1 bis 4 teilen `[p, 100]` in vier gleiche Stufen, 5 und 6 teilen `[0, p)` in zwei. In Hundertstel mit `P = p × 100`, `D = 10000 − P`: `P + 3D/4`, `P + D/2`, `P + D/4`, `P`, `P/2`. Für p = 50: 8750, 7500, 6250, 5000, 2500.
  - `upperSecondary` (15 Punkte): 9500, 9000, 8500, 8000, 7500, 7000, 6500, 6000, 5500, 5000, 4500, 4000, 3300, 2700, 2000 für 15 bis 1 Punkt, darunter 0.
  - `custom`: fünf eigene Grenzen, Startwert sind die IHK-Grenzen.
  - Punkteschritt: 1 / 0,5 / 0,25, Vorgabe 0,5. Höchstpunktzahl: mehr als 0, höchstens 1000 Punkte (1 bis 4000 Viertelpunkte), Vielfaches des Schritts.
- Notenformat (Vorgabe von Andreas, 2026-12-08: „Noten sind als wirkliche Kommazahl von 1–6 darstellbar oder mit 1-2, 2+ usw.“), `GradeFormat`, gespeichert als `gradingFormatRaw`; fehlt der Wert oder ist er unbekannt, gilt `whole`. `upperSecondary` übergeht das Format.
  - `whole`: ganze Noten 1 bis 6.
  - `tendencies`: jede Stufe in Dritteln, oben „+“, Mitte ohne Zeichen, unten „-“. Bei Rest bekommt zuerst die Mitte, dann oben einen Schritt mehr. Kein „1+“ (oben und Mitte der 1 heißen „1“), die 6 bleibt ungeteilt.
  - `intermediate`: die Stufe der Note g ab 2 in Hälften. Die obere Hälfte heißt „(g−1)-g“ („1-2“, „2-3“ …) und hat bei ungerader Schrittzahl den kleineren Teil (`n / 2`), die untere heißt „g“. Die 1 bleibt ungeteilt. Reihenfolge: 1, 1-2, 2, 2-3, 3, 3-4, 4, 4-5, 5, 5-6, 6.
  - `decimal`: Kommanote mit einer Nachkommastelle, in Zehnteln gerechnet. Innerhalb der Stufe der Note g wird über die Schritte linear verteilt: der höchste Punktwert ergibt `best` = g − 0,5 (bei Note 1: 1,0), der niedrigste `worst` = g + 0,4 (bei Note 6: 6,0). Für den Schritt `s` einer Stufe von `min` bis `upper` mit `n = upper − min + 1 > 1`: `tenths = best + (2 × (upper − s) × (worst − best) + (n − 1)) / (2 × (n − 1))` (kaufmännisch gerundet). Eine Stufe aus einem einzigen Schritt ergibt genau g,0. Jede Kommanote rundet damit auf die ganze Note ihrer Stufe. Die Tabelle hat eine Zeile je vorkommender Kommanote.
- Rundung: Die Mindestpunktzahl einer Note ist die kleinste Punktzahl im Schrittraster, die die Grenze erreicht (aufrunden, Grenze inklusiv). Ganzzahlig: `minSteps = (threshold × steps + 9999) / 10000` mit `steps = maxQuarterPoints / quarterPointsPerStep`.
- Code-Sprache (ADR-0009): Glossar-Spalte „Im Code“: `GradingKey`, `GradingScheme`, `GradeBand`, `GradeDistribution`. Kommentare deutsch, nicht offensichtliche Swift-Idiome als `Swift-Hinweis:`.
- Texte deutsch in `Frontstage/Resources/Localizable.xcstrings`, Schlüssel mit Präfix `grading.`, Wortlaut nach UI-15. Der Kern enthält keine deutschen Oberflächentexte.
- Hilfetexte: `HelpContentTests` (Kern, liest die echte `Localizable.xcstrings`) verlangt Titel höchstens 30 Zeichen, Kurzfassung ein Satz, 3 bis 8 Stichwörter, Text 80 bis 250 Wörter, und verbietet die Zeichen `@` und `%`. Im Hilfetext also „Prozent“ ausschreiben.
- Kostenlos, Teil des Kerns wie der Jahresplan (Q-35). Kein `PaidGate`.
- Prüfen:
  - Kern: `.\scripts\swift-test.ps1` (`-Filter <Suite>`; Ausgabe in eine Datei umleiten, PowerShell meldet sonst stderr als Fehler)
  - App: `.\scripts\swift-parse.ps1`
  - **Genau ein** CI-Lauf am Ende (Task 7), nach Möglichkeit gemeinsam mit Teilplan 21.
- Branch `feature/notenschluessel` in einem eigenen Worktree (im Haupt-Checkout laufen andere Sitzungen). Merge per PR selbst nach grünem CI.
- Nummern vor der Vergabe auf `origin/main` und den offenen Branches prüfen. Stand 2026-12-08: frei sind FR-21, AK-84, UI-21, Q-54, RISK-18, ADR-0021. Dieser Plan belegt AK-84 bis AK-86; Teilplan 21 beginnt danach bei AK-87. Parallel läuft `andreasgrathwohl/praesentation-uebernehmen-absichern`.

## Entscheidungen & Begründung

Alle two-way und delegiert (Andreas, 2026-12-08: „gib mir einen guten Plan“), bis auf die erste.

- **Keine Leistungsdaten zu Personen:** Vorgabe von Andreas, nicht delegiert. Folge: FR-21.5 („Notenspiegel je Klasse speichern [Later]“) aus dem Entwurf entfällt und wird im PRD als verworfen begründet. Auch der aggregierte Notenspiegel wird nicht gespeichert, damit gar keine Leistungsdaten auf die Platte kommen.
- **Teilen nur für die Schlüsseltabelle** *(delegiert)*: `ShareLink` gibt die Tabelle „ab X Punkten Note Y“ als Text weiter. Der Notenspiegel ist nicht Teil davon. Über „Teilen › In Dateien sichern“ wäre er sonst ein Export von Leistungsdaten.
- **Ganze Zahlen statt `Decimal`** *(delegiert)*: Viertelpunkte und Hundertstel Prozent decken alle Schritte und alle Grenzen exakt ab. Verworfen: `Decimal` in Kern und Payload (Entwurf). Foundation unter Windows weicht in Einzelheiten ab, und `Decimal` in JSON läuft über Gleitkomma.
- **Grenzen immer ausgerechnet speichern** *(delegiert)*: Ein eigenes Feld für die Bestehensgrenze entfällt; bei `passMark` ist sie die vierte Grenze. Fünf Felder statt sechs.
- **Zwei lineare Schemata** *(delegiert)*: „linear“ heißt je nach Quelle „Note = 6 − 5 × Anteil“ oder „mit Bestehensgrenze (Knick)“. Der Entwurf kannte nur die zweite Lesart unter dem Namen `linear`. Beide sind hier getrennt (`linear`, `passMark`). Welche das Vorbild meint, ließ sich nicht prüfen (die Seite liefert ohne Browser keinen Inhalt). Deshalb Q-54 und ein Abgleich von Hand in Task 7.
- **Schlüssel hängt am Leistungsnachweis, nicht an der Klasse** *(delegiert)*: Ein Leistungsnachweis gilt für alle Klassen eines Jahrgangs (Glossar). Verworfen: eigener Datensatz „Notenschlüssel“ mit Verweis (zusätzliche Abgleichs- und Zusammenführungslogik ohne Nutzen).
- **Flache Felder statt verschachteltem Typ** *(delegiert)*: Verschachtelte Typen lassen sich nach ADR-0020 nie erweitern.
- **Notenformat statt Schalter „Tendenzen“:** Dass es Kommanoten, Zwischennoten und Tendenzen gibt, ist Vorgabe von Andreas (2026-12-08). Die Einzelregeln sind *(delegiert)*:
  - Tendenzen: Bei Rest bekommt zuerst die Mitte einen Schritt mehr; so gibt es bei einer Stufe aus einem einzigen Schritt die glatte Note und nicht nur „+“ (Fehler im Entwurf).
  - Zwischennoten: „1-2“ liegt am oberen Rand der 2, passend zur Kommanote 1,5. Im Notenspiegel zählt sie deshalb als 2.
  - Kommanoten: linear innerhalb der Stufe, damit die Grenzen des Schemas (etwa IHK) gelten und jede Kommanote auf ihre ganze Note rundet. Verworfen: eine einzige Formel über alle Punkte (Note = 6 − 5 × Anteil); sie widerspräche bei IHK und Bestehensgrenze den gewählten Grenzen.
  - Stufe aus einem Schritt ergibt g,0: Es gibt nur einen Punktwert, also weder oberen noch unteren Rand; die glatte Note ist die einzige Angabe, die keine Tendenz behauptet, und sie stimmt mit `whole`, `tendencies` und `intermediate` überein.
  - Kosten: Bei wenigen Schritten je Stufe kommen nicht alle Kommanoten vor (IHK, 40 Punkte, Schritt 0,5: 1,9 fehlt), und in breiten Stufen teilen sich mehrere Punktwerte eine Kommanote.
  - Der Notenspiegel zählt in jedem Format nach ganzer Note.
- **Zusammenführen** *(delegiert)*: Der fachliche Schlüssel eines Leistungsnachweises bleibt ohne Notenschlüssel. Bei Duplikaten bleibt wie bisher der älteste. Hat er keinen Schlüssel und ein aufgegebenes Duplikat hat einen, wird dessen Schlüssel übernommen. Haben beide einen, gilt der des Behaltenen.
- **Q-53 durch lokales Übernehmen** *(delegiert)*: Die Zwischenantwort in Q-53 sagt „neu lesen“. Das klappt nicht ohne Weiteres: `IncomingResolver` übernimmt eine Datei nur, wenn sie neuer ist als der Buchstand, und bei einer ausstehenden lokalen Änderung gar nicht. Die Zusatzfelder im Buch sind aber genau der zuletzt gelesene Dateistand. Also werden sie beim ersten Durchgang nach dem Versionswechsel lokal mit dem Datensatz gemischt, neu dekodiert und übernommen. Das geht ohne Netz und auch bei ausstehender Änderung. Lokale Werte gewinnen (wie beim Schreiben).
- **Letztes Schema als Vorgabe** *(delegiert)*: Schema und Schritt des zuletzt gespeicherten Schlüssels liegen gerätelokal in `UserDefaults` (`grading.lastSchemeRaw`, `grading.lastStepRaw`). Keine Personendaten, kein Abgleich.
- **UI-21 als delegierter Beschluss** *(delegiert, wie UI-18)*: Aufbau des Blatts nach dem Muster des vorhandenen `PlanWeekSheet`. Am Gerät bestätigen; offene Kategorien werden gemeldet, nicht still entschieden.

## Review Focus

1. **Kleine Höchstpunktzahl (4 Punkte, Schritt 1):** Mehrere Noten fallen auf dieselbe Mindestpunktzahl. Leere Stufen haben keine Punkte, und jede Punktzahl trifft genau eine Stufe (Task 2, `smallMaximumCollapsesBands`).
2. **Eigene Grenzen nicht absteigend oder außerhalb des Bereichs:** nicht speicherbar, die fehlerhafte Stelle wird genannt (Task 2, `customThresholdsMustDescend`).
3. **Gerät ohne V2 hat einen Schlüssel als Zusatzfeld im Buch und wird aktualisiert:** Der Schlüssel landet im Datensatz, Unbekanntes bleibt Zusatzfeld, eine ausstehende lokale Änderung bleibt ausstehend (Task 4, `extrasReachPayloadAfterSchemaBump`, `recordAbsorbedKeepsPendingChange`).
4. **Viertelschritte bei 37,5 Punkten:** Grenzen ohne Rest (Task 2, `quarterStepsExact`).
5. **Vorjahresplan übernehmen und Duplikate zusammenführen:** Der Schlüssel kommt mit, der fachliche Schlüssel bleibt gleich, beim Zusammenführen geht kein Schlüssel verloren (Task 3, `copierCarriesGradingKey`, `mergerTransfersGradingKey`).

Dazu als feste Absicherung der Vorgabe: Die Feldliste des Leistungsnachweises enthält nichts außer den bekannten Feldern (Task 3, `assessmentPayloadHasNoResultFields`; Task 5, `assessmentRecordHasNoResultFields`).

---

### Task 1: Dokumente — FR-21, Out of Scope, Glossar, UI-21, Architektur

**Files:**
- Modify `docs/PRD.md`:
  - **Out of Scope**, neue Zeile: „Speichern von Noten oder Leistungen einzelner Schülerinnen und Schüler — datenschutzrechtlich ausgeschlossen (Andreas, 2026-12-08). Auch Notenspiegel werden nicht gespeichert.“ Die Zeile gilt unabhängig vom Sitzplan.
  - Glossarzeilen:
    - Notenschlüssel — Zuordnung von Punktzahlen zu Noten für einen Leistungsnachweis — nicht zu verwechseln mit Notenspiegel — `GradingKey`
    - Schema (des Notenschlüssels) — Herkunft der Grenzen — `GradingScheme` (`ihk`, `linear`, `passMark`, `custom`, `upperSecondary`)
    - Notenformat — wie die Noten des Schlüssels erscheinen: ganze Noten, Tendenzen („2+“), Zwischennoten („1-2“) oder Kommanoten („2,3“) — `GradeFormat` (`whole`, `tendencies`, `intermediate`, `decimal`)
    - Notenstufe — eine Zeile des Schlüssels: Note im gewählten Notenformat und Punktbereich — `GradeBand`
    - Notenspiegel — Anzahl je Note für eine Arbeit, ohne Namen, nie gespeichert — nicht zu verwechseln mit Notenverwaltung (Out of Scope) — `GradeDistribution`
  - Anforderungen, je eigene Überschrift:
    - `### FR-21 — Notenschlüssel [MVP]`
    - `### FR-21.1 — Schemata, Punkteschritt und Rundung [MVP]` (Werte wörtlich aus den Global Constraints)
    - `### FR-21.2 — Schlüssel am Leistungsnachweis [MVP]` (wandert mit FR-15.4 mit)
    - `### FR-21.3 — Notenformat: ganze Noten, Tendenzen, Zwischennoten, Kommanoten [MVP]`
    - `### FR-21.4 — Notenspiegel ohne Namen, nicht gespeichert [MVP]` (mit dem verworfenen „Notenspiegel je Klasse speichern“ und dem Grund)
  - FR-13: Satz „Geändert JJJJ-MM-TT: Der Notenschlüssel (FR-21 bis FR-21.4) gehört zum kostenlosen Kern.“
  - Lieferstufen: fünf MVP-Einträge anhängen, geprüfte Zahl von 77 auf 82.
  - Abnahmekriterien:
    - AK-84 (FR-21, FR-21.1): IHK, 40 Punkte, Schritt 0,5 → Note 1 ab 37, 2 ab 32,5, 3 ab 27, 4 ab 20, 5 ab 12, 6 darunter. Schritt 1 → 2 ab 33.
    - AK-85 (FR-21.4): Notenspiegel 3 / 5 / 8 / 5 / 3 / 0 → 24 Arbeiten, Durchschnitt 3,00, Anteil 5 und 6: 12,5 Prozent. Blatt schließen und öffnen → der Notenspiegel ist leer.
    - AK-86 (FR-21.3): IHK, 40 Punkte, Schritt 0,5. Notenformat „Kommanoten“ → 40 Punkte: 1,0; 37: 1,4; 36,5: 1,5; 32,5: 2,4; 20: 4,4; 0: 6,0. „Zwischennoten“ → 35 bis 36,5 Punkte: 1-2; 32,5 bis 34,5: 2. „Tendenzen“ → 35,5 bis 36,5 Punkte: 2+.
  - Anhang A (Abdeckung): Zeilen für FR-21 bis FR-21.4.
  - Open Questions:
    - `~~Q-53~~` durchstreichen mit Antwort: „answered JJJJ-MM-TT: Zusatzfelder werden beim ersten Abgleich nach dem Versionswechsel lokal in den Datensatz übernommen, lokale Werte gewinnen (Teilplan 20, Task 4)“.
    - `- Q-54:` Entsprechen `linear` und `passMark` dem, was Andreas vom Vorbild erwartet? Bis zur Antwort: beide Schemata, Vorgabe IHK.
    - `- Q-55:` Lädt ein Gerät am Datenort iCloud nach dem Update Werte nach, die ein neueres Gerät vorher in Felder geschrieben hat, die es noch nicht kannte? Nicht belegt. Bis zur Antwort: Prüfung mit zwei Geräten vor dem ersten Release, das V2 an Geräte mit V1 verteilt.
  - `## Changes`: je eine Zeile für FR-21 bis FR-21.4 new, Out of Scope changed, Q-53 answered, Q-54 und Q-55 new, AK-84 bis AK-86 new.
- Modify `DESIGN.md`:
  - `### UI-21 — Notenschlüssel als Blatt: Eingaben oben, Tabelle darunter, Notenspiegel eingeklappt` mit `- category: 1`, `- Constrained by: UI-4, UI-6, UI-13, UI-15, FR-21`, Entscheidung, Kontext (Ist: `PlanWeekSheet`), verworfen (eigene Seite im Jahresplan; Inspector), Konsequenzen, Revisit if. Vermerk „delegiert, am Gerät bestätigen“.
  - Changes-Zeile.
- Modify `docs/ARCHITECTURE.md`:
  - Area daten, Tabelle Datenmodell, Zeile Leistungsnachweis: „Notenschlüssel (fünf optionale Felder, FR-21.2)“.
  - Abschnitt „Datenformat erweitern (ADR-0020)“: Punkt „Zusatzfelder nach einem App-Update“ ersetzen durch den umgesetzten Weg (Task 4), dazu ein Satz zur ersten Version V2 und zum Einfrieren von V1.

- [ ] **Step 1:** Nummern prüfen: `git fetch`, dann `git grep -ohE "\b(FR|AK|Q|UI|RISK)-[0-9]+" origin/main -- docs DESIGN.md | sort -u -V | tail` und dasselbe für `origin/andreasgrathwohl/praesentation-uebernehmen-absichern`. Ist eine Nummer vergeben, die nächste freie nehmen und im ganzen Plan ersetzen.
- [ ] **Step 2:** Texte schreiben.
- [ ] **Step 3:** Commit `docs: Notenschlüssel (FR-21, UI-21), keine Leistungsdaten zu Personen`.

### Task 2: Kern — Schemata, Schlüssel, Tendenzen, Notenspiegel

**Files:**
- Create in `Packages/FrontstageCore/Sources/FrontstageCore/Grading/`: `GradingScheme.swift`, `GradingKey.swift`, `GradeDistribution.swift`, `PointsText.swift`
- Test in `Packages/FrontstageCore/Tests/FrontstageCoreTests/Grading/`: `GradingKeyTests.swift`, `GradeDistributionTests.swift`, `PointsTextTests.swift`

**Interfaces (Produces):**
```swift
public enum GradingScheme: String, CaseIterable, Sendable {
  case ihk, linear, passMark, custom, upperSecondary
  public var thresholdCount: Int { get }                       // 5, bei upperSecondary 15
  /// Grenzen in Hundertstel Prozent; `passPercent` zählt nur bei passMark. nil bei passPercent außerhalb 1...99.
  /// custom liefert die IHK-Grenzen als Startwert.
  public func standardThresholds(passPercent: Int = 50) -> [Int]?
}
public enum PointStep: Int, CaseIterable, Sendable {             // Rohwert = Schritte je Punkt
  case whole = 1, half = 2, quarter = 4
  public var quarterPoints: Int { get }                          // 4, 2, 1
}
public enum GradeFormat: String, CaseIterable, Sendable {
  case whole, tendencies, intermediate, decimal
  public init(raw: String?)                                      // nil oder unbekannt → .whole
}
/// Zusatz zur ganzen Note einer Stufe.
public enum GradeMark: Hashable, Sendable {
  case plain                    // „2“
  case plus, minus              // „2+“, „2-“ (tendencies)
  case between                  // obere Hälfte der Stufe: „1-2“ bei grade 2 (intermediate)
  case decimal(tenths: Int)     // 23 = „2,3“ (decimal)
}

public struct GradingKey: Hashable, Sendable {
  public var maxQuarterPoints: Int
  public var scheme: GradingScheme
  public var thresholds: [Int]                                   // Hundertstel Prozent, absteigend
  public var step: PointStep
  public var format: GradeFormat
  public init(maxQuarterPoints: Int, scheme: GradingScheme, thresholds: [Int], step: PointStep, format: GradeFormat)
  /// Schritt .half, Format .whole; nil bei ungültigem passPercent.
  public static func standard(maxQuarterPoints: Int, scheme: GradingScheme = .ihk, passPercent: Int = 50) -> GradingKey?
  public var passPercent: Int? { get }                           // nur passMark: thresholds[3] / 100
  public func validate() -> GradingKeyIssue?
  public func bands() -> [GradeBand]                             // beste Note zuerst; [] bei validate() != nil
  public func band(forQuarterPoints: Int) -> GradeBand?          // nil außerhalb 0...maxQuarterPoints oder neben dem Schrittraster
  // Speicherform (Task 3):
  public var thresholdsText: String { get }                      // "9200;8100;6700;5000;3000"
  /// nil, wenn maxQuarterPoints, schemeRaw oder thresholdsText fehlen, unlesbar sind oder validate() scheitert.
  /// stepRaw nil oder unbekannt → .half; formatRaw nil oder unbekannt → .whole.
  public init?(maxQuarterPoints: Int?, schemeRaw: String?, thresholdsText: String?, stepRaw: Int?, formatRaw: String?)
}
public enum GradingKeyIssue: Equatable, Sendable {
  case maxPointsOutOfRange            // nicht 1...4000
  case maxPointsNotOnStep
  case thresholdCountMismatch
  case thresholdOutOfRange(index: Int)       // nicht 1...10000
  case thresholdsNotDescending(index: Int)   // thresholds[index] >= thresholds[index - 1]
}
public struct GradeBand: Hashable, Sendable {
  public let grade: Int                      // ganze Note der Stufe: 1...6 bzw. 15...0; danach zählt der Notenspiegel
  public let mark: GradeMark
  public let minQuarterPoints: Int?          // nil = Stufe leer (nur bei .plain)
  public let maxQuarterPoints: Int?
  public func label(decimalSeparator: String = ",") -> String   // "2", "2+", "2-", "1-2", "2,3", "13"
}
public struct GradeDistribution: Hashable, Sendable {
  public var counts: [Int: Int]              // Note → Anzahl; negative Werte zählen als 0
  public init(counts: [Int: Int] = [:])
  public var total: Int { get }
  public var averageHundredths: Int? { get } // kaufmännisch gerundet; nil bei total 0
  /// Anteil der Noten 5 und 6 in Zehntel Prozent; nil bei total 0 und bei upperSecondary.
  public func failingTenthsOfPercent(scheme: GradingScheme) -> Int?
}
public enum PointsText {
  /// "37,5", "37.5", "40", "25,25" → 150, 150, 160, 101. nil bei leer, negativ, Buchstaben oder anderen Nachkommastellen.
  public static func quarterPoints(from text: String) -> Int?
  public static func text(quarterPoints: Int, decimalSeparator: String = ",") -> String   // 150 → "37,5"
  public static func text(hundredths: Int, decimalSeparator: String = ",") -> String      // 300 → "3,00"
  public static func text(tenths: Int, decimalSeparator: String = ",") -> String          // 125 → "12,5"
}
```

- [ ] **Step 1: Tests schreiben** (Swift Testing; Punkte unten in Punkten notiert, im Test als Viertelpunkte, also × 4)
  - `GradingKeyTests`
    - `standardThresholds`: `ihk` → `[9200, 8100, 6700, 5000, 3000]`; `linear` → `[9000, 7000, 5000, 3000, 1000]`; `passMark` mit 50 → `[8750, 7500, 6250, 5000, 2500]`, mit 60 → `[9000, 8000, 7000, 6000, 3000]`, mit 55 → `[8875, 7750, 6625, 5500, 2750]`, mit 0 und mit 100 → `nil`; `upperSecondary` hat 15 Werte, erster 9500, letzter 2000.
    - `ihkFortyPointsHalfSteps`: 40 Punkte, Schritt 0,5. Mindestpunkte `[37, 32.5, 27, 20, 12, 0]`, Höchstpunkte `[40, 36.5, 32, 26.5, 19.5, 11.5]`.
    - `ihkFortyPointsWholeSteps`: Mindestpunkte `[37, 33, 27, 20, 12, 0]`, Höchstpunkte `[40, 36, 32, 26, 19, 11]`.
    - `linearTwentyPoints`: Schritt 1. Mindestpunkte `[18, 14, 10, 6, 2, 0]`.
    - `passMarkFifty`: 20 Punkte, Schritt 1. Mindestpunkte `[18, 15, 13, 10, 5, 0]` (87,5 % von 20 sind 17,5, aufgerundet 18).
    - `passMarkSixty`: 20 Punkte, Schritt 1. Mindestpunkte `[18, 16, 14, 12, 6, 0]`; `passPercent == 60`.
    - `upperSecondarySixtyPoints`: Schritt 1, 16 Stufen. Mindestpunkte von 15 bis 0 Punkten: `[57, 54, 51, 48, 45, 42, 39, 36, 33, 30, 27, 24, 20, 17, 12, 0]`. Mit jedem der vier Formate dasselbe Ergebnis, alle `mark == .plain`.
    - `customThresholdsMustDescend`: `[9200, 8100, 8500, 5000, 3000]` → `.thresholdsNotDescending(index: 2)`; `[10100, 8100, 6700, 5000, 3000]` → `.thresholdOutOfRange(index: 0)`; vier Werte → `.thresholdCountMismatch`.
    - `maxPointsValidation`: 0 und 4001 Viertelpunkte → `.maxPointsOutOfRange`; 37,5 Punkte mit Schritt 1 → `.maxPointsNotOnStep`.
    - `smallMaximumCollapsesBands`: 4 Punkte, Schritt 1, IHK. Mindestpunkte `[4, nil, 3, 2, nil, 0]`, Höchstpunkte `[4, nil, 3, 2, nil, 1]`. `band(forQuarterPoints:)` liefert für 0, 1, 2, 3, 4 Punkte die Noten 6, 6, 4, 3, 1.
    - `quarterStepsExact`: 37,5 Punkte, Schritt 0,25, IHK. Mindestpunkte `[34.5, 30.5, 25.25, 18.75, 11.25, 0]`, Höchstpunkte `[37.5, 34.25, 30.25, 25, 18.5, 11]`.
    - `tendenciesThirds`: 40 Punkte, Schritt 0,5, IHK, Format `tendencies`. 15 Stufen mit den Bezeichnungen `1, 1-, 2+, 2, 2-, 3+, 3, 3-, 4+, 4, 4-, 5+, 5, 5-, 6`. Bereiche: `1` 38–40, `1-` 37–37,5, `2+` 35,5–36,5, `2` 34–35, `2-` 32,5–33,5, `3+` 30,5–32, `3` 28,5–30, `3-` 27–28, `4+` 24,5–26,5, `4` 22–24, `4-` 20–21,5, `5+` 17,5–19,5, `5` 14,5–17, `5-` 12–14, `6` 0–11,5.
    - `tendencySingleStepIsPlainGrade`: 4 Punkte, Schritt 1, IHK, Format `tendencies`. Die Stufe der 3 (genau 3 Punkte) heißt `3`, es gibt weder `3+` noch `3-`.
    - `intermediateHalves`: 40 Punkte, Schritt 0,5, IHK, Format `intermediate`. Elf Stufen `1, 1-2, 2, 2-3, 3, 3-4, 4, 4-5, 5, 5-6, 6` mit den Bereichen: `1` 37–40, `1-2` 35–36,5, `2` 32,5–34,5, `2-3` 30–32, `3` 27–29,5, `3-4` 23,5–26,5, `4` 20–23, `4-5` 16–19,5, `5` 12–15,5, `5-6` 6–11,5, `6` 0–5,5. Die Stufe `1-2` hat `grade == 2`.
    - `intermediateSingleStepIsPlainGrade`: 4 Punkte, Schritt 1, IHK, Format `intermediate`. Bezeichnungen `1, 3, 4, 5-6, 6` (die 6 reicht von 0 bis 1 Punkt: 1 Punkt ist `5-6`, 0 Punkte `6`); die Noten 2 und 5 kommen nicht vor.
    - `decimalInterpolation`: 40 Punkte, Schritt 0,5, IHK, Format `decimal`. 50 Stufen. Stichproben über `band(forQuarterPoints:)`: 40 → 1,0; 39,5 und 39 → 1,1; 37 → 1,4; 36,5 → 1,5; 35 → 1,8; 34,5 → 2,0 (1,9 kommt nicht vor); 32,5 → 2,4; 32 → 2,5; 27 → 3,4; 26,5 → 3,5; 20 → 4,4; 19,5 → 4,5; 12 → 5,4; 11,5 und 10,5 → 5,5; 1 und 0 → 6,0. Die Stufe 5,5 reicht von 10,5 bis 11,5, die Stufe 6,0 von 0 bis 1. Für jede Stufe gilt: Die Kommanote, kaufmännisch auf eine ganze Zahl gerundet, ist `grade`. Die Stufen sind lückenlos und absteigend.
    - `decimalSingleStepBand`: 4 Punkte, Schritt 1, IHK, Format `decimal`. Fünf Stufen: 4 Punkte → 1,0; 3 → 3,0; 2 → 4,0; 1 → 5,5; 0 → 6,0.
    - `labels`: `.plain` bei Note 2 → `"2"`; `.plus` → `"2+"`; `.minus` → `"2-"`; `.between` → `"1-2"`; `.decimal(tenths: 23)` → `"2,3"`, mit `decimalSeparator: "."` → `"2.3"`.
    - `bandLookup`: 40 Punkte, Schritt 0,5, IHK: 32,5 Punkte → Note 2; 32 → Note 3; 40,5 → `nil`; 32,25 → `nil`.
    - `storageRoundTrip`: Schlüssel → `thresholdsText` → `init?(…)` ergibt denselben Schlüssel. `schemeRaw: "bavarian"` → `nil`; `thresholdsText: "92;x"` → `nil`; `stepRaw: nil` → Schritt `.half`; `formatRaw: nil` und `formatRaw: "stars"` → Format `.whole`; `formatRaw: "decimal"` → `.decimal`.
  - `GradeDistributionTests`
    - `averageAndFailingShare`: `[1: 3, 2: 5, 3: 8, 4: 5, 5: 3, 6: 0]` → `total == 24`, `averageHundredths == 300`, `failingTenthsOfPercent(scheme: .ihk) == 125`.
    - `averageRoundsHalfUp`: `[1: 1, 2: 2]` → `averageHundredths == 167`.
    - `emptyAndUpperSecondary`: leer → `averageHundredths == nil`, Anteil `nil`; `[12: 2, 8: 2]` mit `.upperSecondary` → `averageHundredths == 1000`, Anteil `nil`.
  - `PointsTextTests`
    - `parse`: `"37,5"` → 150; `"37.5"` → 150; `"40"` → 160; `"25,25"` → 101; `" 12 "` → 48; `""`, `"-3"`, `"12,3"`, `"abc"` → `nil`.
    - `format`: `text(quarterPoints: 150)` → `"37,5"`; 101 → `"25,25"`; 160 → `"40"`; mit `decimalSeparator: "."` → `"37.5"`; `text(hundredths: 300)` → `"3,00"`; `text(tenths: 125)` → `"12,5"`.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter "GradingKeyTests|GradeDistributionTests|PointsTextTests"`. Erwartet: FAIL (Typen fehlen).
- [ ] **Step 3: Implementieren**
  - Stufen von der besten Note abwärts: `upper` beginnt bei `steps`. Je Grenze `min = (threshold × steps + 9999) / 10000`; die letzte Stufe hat `min = 0`. Ist `min <= upper`, reicht die Stufe von `min` bis `upper`, sonst ist sie leer. Danach `upper = Swift.min(upper, min - 1)`.
  - `tendencies`, für eine nicht leere Stufe mit `n = upper - min + 1` Schritten: `base = n / 3`, `rest = n % 3`; unten `base`, Mitte `base + (rest >= 1 ? 1 : 0)`, oben `base + (rest == 2 ? 1 : 0)`. Teile mit 0 Schritten entfallen. Bei Note 1 verschmelzen oben und Mitte zur `1`. Note 6 bleibt ungeteilt.
  - `intermediate`: ab Note 2 die oberen `n / 2` Schritte als `.between`, der Rest als `.plain`; ein Teil mit 0 Schritten entfällt.
  - `decimal`: je Schritt die Zehntel nach der Formel aus den Global Constraints; aufeinanderfolgende Schritte mit gleichen Zehnteln bilden eine Stufe.
  - Leere Stufen erscheinen nur bei `whole` (als `.plain` ohne Punkte); die anderen Formate lassen sie aus. `upperSecondary` rechnet immer wie `whole`.
  - Durchschnitt: `(2 × Σ(Note × Anzahl) × 100 + total) / (2 × total)`. Anteil: `(2 × (n5 + n6) × 1000 + total) / (2 × total)`.
  - `PointsText` parst von Hand (Ziffern, ein Trennzeichen `,` oder `.`, Nachkommateil nur `0`, `5`, `25`, `50`, `75`), ohne `NumberFormatter` und ohne `Locale`.
- [ ] **Step 4:** Ganze Kern-Suite. Erwartet: PASS.
- [ ] **Step 5:** Commit `feat(kern): Notenschlüssel und Notenspiegel (FR-21)`.

### Task 3: Kern — Leistungsnachweis trägt den Schlüssel

**Files (alle vorhanden, unter `Packages/FrontstageCore/Sources/FrontstageCore/`):**
- Modify `CoursePlan/CoursePlanValues.swift`: `Assessment` bekommt `public var gradingKey: GradingKey?`; der `init` bekommt als letzten Parameter `gradingKey: GradingKey? = nil`, damit alle vorhandenen Aufrufer unverändert bleiben.
- Modify `DataFolder/CoursePlanPayloads.swift`: `AssessmentPayload` bekommt die fünf Felder aus den Global Constraints, im `init` als letzte Parameter mit Vorgabe `nil`. Dazu `public var gradingKey: GradingKey? { get }` (über `GradingKey.init?(maxQuarterPoints:schemeRaw:…)`) und `public mutating func setGradingKey(_ key: GradingKey?)` (setzt alle fünf oder leert alle fünf).
- Modify `CoursePlan/CoursePlanMerger.swift`:
  - `CoursePlanMergeSnapshot.Item` bekommt `public var hasGradingKey: Bool`, im `init` als letzter Parameter mit Vorgabe `false`.
  - `CoursePlanMergePlan` bekommt `public var gradingKeySources: [UUID: UUID] = [:]` (behaltener Leistungsnachweis → Leistungsnachweis, dessen Schlüssel gilt); `isEmpty` berücksichtigt es.
  - Der private `AssessmentKey` bleibt unverändert, mit Kommentar warum.
- `CoursePlan/CoursePlanCopier.swift` und `CoursePlan/PlanLayouter.swift` bleiben unverändert: `var copy = assessment` und `var result = assessment` nehmen den Schlüssel mit. Nur ein Test sichert das.
- Test (vorhanden, erweitern): `Packages/FrontstageCore/Tests/FrontstageCoreTests/DataFolder/RecordFormatTests.swift`, `…/CoursePlan/CoursePlanCopierTests.swift`, `…/CoursePlan/CoursePlanMergerTests.swift`

- [ ] **Step 1: Tests**
  - `assessmentPayloadWithKeyRoundTrips`: Hülle mit Schlüssel (40 Punkte, IHK, Schritt 0,5, Format `decimal`) kodieren und dekodieren → gleicher Inhalt, `payload.gradingKey` gleich dem Schlüssel, `extraPayloadFields == nil`.
  - `assessmentPayloadDecodesWithoutGradingFields`: JSON im heutigen Format → alle fünf Felder `nil`, `gradingKey == nil`; erneut kodiert ist es byte-gleich.
  - `assessmentPayloadHasNoResultFields`: Ein Payload mit gesetztem Schlüssel, Tag und Montag wird kodiert. Die Menge der JSON-Schlüssel ist genau `createdAt, coursePlanID, mondayText, dayText, kindRaw, title, updatedAt, gradingMaxQuarterPoints, gradingSchemeRaw, gradingThresholdsText, gradingStepRaw, gradingFormatRaw`. Kommentar am Test: Wer hier ein Feld ergänzt, prüft zuerst die Vorgabe „keine Leistungsdaten“.
  - `copierCarriesGradingKey`: Quell-Leistungsnachweis mit Schlüssel → die Kopie hat denselben Schlüssel und eine neue `id`. Ein Ziel-Leistungsnachweis mit gleichem Montag, Tag, Art und Titel, aber ohne Schlüssel, verhindert die Kopie weiterhin.
  - `mergerTransfersGradingKey`: zwei Duplikate, das ältere ohne Schlüssel, das jüngere mit → `deletions` enthält das jüngere, `gradingKeySources == [älteres: jüngeres]`.
  - `mergerKeepsKeeperKey`: beide mit Schlüssel → `gradingKeySources` leer. Drei Duplikate, das älteste ohne, die beiden anderen mit → Quelle ist das mit dem kleineren `(createdAt, id.uuidString)`.
- [ ] **Step 2:** `-Filter "RecordFormatTests|CoursePlanCopierTests|CoursePlanMergerTests"`. Erwartet: FAIL.
- [ ] **Step 3:** Implementieren.
- [ ] **Step 4:** Kern-Suite. Erwartet: PASS.
- [ ] **Step 5:** Commit `feat(kern): Leistungsnachweis trägt den Notenschlüssel (FR-21.2)`.

### Task 4: Kern — Zusatzfelder nach dem Versionswechsel übernehmen (Q-53)

**Files (vorhanden, unter `…/FrontstageCore/DataFolder/`):**
- Modify `DataFolderCoding.swift`: neu
  `public static func absorbExtras(into payload: RecordPayload, extras: Data) throws -> (payload: RecordPayload, remaining: Data?)`.
  Umsetzung über das Vorhandene: Hülle aus `payload` und `extras` bauen, `encode`, `decode`; Ergebnis ist `payload` und `extraPayloadFields` der gelesenen Hülle. Damit gilt dieselbe Regel wie beim Schreiben: bekannte Felder mit Wert gewinnen.
- Modify `SyncLedger.swift`:
  - `SyncLedger` bekommt `public var schemaVersion: Int?` (fehlt in vorhandenen Büchern → `nil`, gilt als 1; neue Bücher starten mit `nil`).
  - `public func idsNeedingAbsorb(currentSchemaVersion: Int) -> [UUID]`: leer, wenn `(schemaVersion ?? 1) >= currentSchemaVersion`; sonst alle nicht gelöschten Einträge mit `extraPayloadFields != nil`, sortiert nach `uuidString`.
  - `public mutating func recordAbsorbed(id: UUID, payloadHash: String, remaining: Data?)`: setzt `extraPayloadFields = remaining`. Ist der Eintrag sauber (`dirtySince == nil`), wird `payloadHash` ersetzt, damit der Datensatz nicht als lokal geändert gilt. Ist er ausstehend, bleibt `payloadHash`.
- Test: `…/Tests/FrontstageCoreTests/DataFolder/RecordFormatTests.swift`, `ExtraFieldsChainTests.swift`, neu `SyncLedgerTests.swift`

- [ ] **Step 1: Tests**
  - `absorbMovesKnownExtrasIntoPayload` (RecordFormatTests): `AssessmentPayload` ohne Schlüssel, Zusatzfelder `{"colorHint":"petrol","gradingMaxQuarterPoints":160,"gradingSchemeRaw":"ihk","gradingThresholdsText":"9200;8100;6700;5000;3000"}` → `gradingMaxQuarterPoints == 160`, `gradingKey != nil`, `remaining` ist genau `{"colorHint":"petrol"}`.
  - `absorbKeepsLocalValue`: Payload mit `gradingMaxQuarterPoints == 80`, Zusatzfeld 160 → bleibt 80, `remaining == nil`.
  - `absorbWithoutKnownKeysIsIdentity`: nur `colorHint` → Payload unverändert, `remaining` gleich der Eingabe.
  - `ledgerWithoutSchemaVersionDecodes` (SyncLedgerTests): JSON eines Buchs ohne `schemaVersion` dekodiert; `idsNeedingAbsorb(currentSchemaVersion: 2)` nennt den einen Eintrag mit Zusatzfeldern, nicht den ohne und nicht die Löschmarke.
  - `noAbsorbWhenVersionCurrent`: `schemaVersion = 2` → leer.
  - `recordAbsorbedKeepsPendingChange`: Eintrag mit `dirtySince` → `payloadHash` und `dirtySince` unverändert, `extraPayloadFields` ersetzt. Sauberer Eintrag → `payloadHash` ersetzt, `dirtySince == nil`.
  - `extrasReachPayloadAfterSchemaBump` (ExtraFieldsChainTests, im Stil der vorhandenen Kettentests): Datei mit einem Feld `futureNote`, das kein Modell kennt, und den fünf Schlüsselfeldern wird von einem Stand gelesen, der die Schlüsselfelder nur als Zusatzfelder führt (im Test: die Felder aus dem Payload nehmen und ins Buch legen). Danach `idsNeedingAbsorb`, `absorbExtras`, `recordAbsorbed`. Erwartet: Payload trägt den Schlüssel, das Buch nur noch `futureNote`, und `DataFolderPlanner.markLocalChanges` mit dem neuen Payload-Hash markiert nichts als ausstehend.
- [ ] **Step 2:** `-Filter "RecordFormatTests|SyncLedgerTests|ExtraFieldsChainTests"`. Erwartet: FAIL.
- [ ] **Step 3:** Implementieren.
- [ ] **Step 4:** Kern-Suite. Erwartet: PASS.
- [ ] **Step 5:** Commit `feat(kern): Zusatzfelder nach Versionswechsel lokal übernehmen (ADR-0020, Q-53)`.

### Task 5: App-Daten — Schemaversion 2, Datensatz, Codec, Abgleich

App-Code wird lokal nicht typgeprüft. Den Diff Name für Name gegen die Tasks 2 bis 4 abgleichen.

- [ ] **Step 1: SwiftData-Frage per Context7 klären, bevor eine Zeile entsteht.** Zu `VersionedSchema`, `SchemaMigrationPlan` und `MigrationStage.lightweight`:
  1. Dürfen unveränderte Modelltypen in V1 und V2 dieselbe Klasse sein, oder braucht V1 für jeden Typ eine eingefrorene Kopie?
  2. Wie heißen eingefrorene Typen (verschachtelt in der Schema-Enum, gleicher Klassenname), damit die leichte Migration die Entität wiedererkennt?

  Befund mit Quelle in den Kopfkommentar von `FrontstageSchema.swift`. Ohne eindeutigen Beleg gilt der sichere Weg: **alle 15 Typen in V1 einfrieren**. In jedem Fall eingefroren werden `AssessmentRecord`, `CoursePlanRecord` und `PlanWeekRecord`: Sie hängen über Beziehungen zusammen, und V1 darf nicht auf die neue `AssessmentRecord` zeigen. Sonst sind V1 und V2 gleich, und der Plan hat zwei Versionen mit derselben Prüfsumme.

**Files:**
- Create `Frontstage/Data/FrontstageSchemaV1.swift`: `extension FrontstageSchemaV1 { @Model final class AssessmentRecord { … } … }` mit den eingefrorenen Kopien im Stand von `main` (ohne die neuen Felder; Beziehungen zeigen auf die eingefrorenen Typen).
- Modify `Frontstage/Data/FrontstageSchema.swift`:
  - `FrontstageSchemaV1.models` nennt die eingefrorenen Typen.
  - neu `enum FrontstageSchemaV2: VersionedSchema` mit `Schema.Version(2, 0, 0)` und `models { ModelContainerFactory.modelTypes }`.
  - `FrontstageMigrationPlan.schemas = [V1, V2]`, `stages = [.lightweight(fromVersion: FrontstageSchemaV1.self, toVersion: FrontstageSchemaV2.self)]`.
  - neu `enum FrontstageSchema { static let currentVersionNumber = 2 }`; Kopfkommentar: Schritt 4 der Anleitung ist erledigt, bei jeder weiteren Version nur diese Zahl erhöhen.
- Modify `Frontstage/Data/ModelContainerFactory.swift`: `schema` nutzt `FrontstageSchemaV2`.
- Modify `Frontstage/Data/Records/AssessmentRecord.swift`: fünf optionale Eigenschaften mit den Namen aus den Global Constraints.
- Modify `Frontstage/Data/CoursePlanRecordConversion.swift`: `makeAssessment()` reicht `gradingKey` durch (`GradingKey.init?(maxQuarterPoints:schemeRaw:…)`); `apply(_:)` schreibt alle fünf Felder oder leert sie.
- Modify `Frontstage/Data/Folder/RecordCodec.swift`: `export(_ record: AssessmentRecord)` und der Zweig `.assessment` in `upsert` führen die fünf Felder.
- Modify `Frontstage/Data/DataStore+Merge.swift`:
  - Beim Bau von `CoursePlanMergeSnapshot.Item`: `hasGradingKey: $0.gradingKey != nil`.
  - Im Schritt „6. Jahrespläne“, vor den Löschungen: für jedes Paar in `coursePlan.gradingKeySources` die fünf Felder vom Quell- auf den behaltenen Datensatz kopieren und `updatedAt = .now` setzen.
- Modify `Frontstage/Data/Folder/DataFolderSync.swift`: neue private Methode `absorbKnownExtras(_ ledger: inout SyncLedger) throws`, aufgerufen in `execute(writeOnly:quiet:)` direkt nach `currentLedger()`, in jedem Durchgang (auch `writeOnly`):
  1. `ids = ledger.idsNeedingAbsorb(currentSchemaVersion: FrontstageSchema.currentVersionNumber)`.
  2. Für jeden Datensatz aus `RecordCodec.exportAll(from:)` mit Kennung in `ids`: `DataFolderCoding.absorbExtras`, dann `RecordCodec.upsert(_:id:attachmentData:into:)` mit dem neuen Inhalt, dann `ledger.recordAbsorbed(id:payloadHash:remaining:)` mit `DataFolderCoding.payloadHash`.
  3. Kontext speichern, `ledger.schemaVersion = FrontstageSchema.currentVersionNumber`, `persist(ledger)`.

  Ein Fehler bei einem Datensatz überspringt nur diesen (Logeintrag ohne Inhalt). Die Version wird trotzdem gesetzt, damit der Abgleich nicht hängt.
- Test (CI):
  - `FrontstageTests/Data/RecordSchemaTests.swift`:
    - `containerOpensWithMigrationPlan`: Erwartung auf `schemas.count == 2`.
    - `versionedSchemaListsAllModels`: gegen `FrontstageSchemaV2`.
    - `unversionedStoreOpensWithMigrationPlan`: den alten Speicher mit `Schema(FrontstageSchemaV1.models)` anlegen.
    - neu `storeOfVersion1MigratesToVersion2`: Speicher mit `Schema(versionedSchema: FrontstageSchemaV1.self)` in einer Datei anlegen, einen eingefrorenen `AssessmentRecord` mit Titel „KA 1“ sichern, Container freigeben; `ModelContainerFactory.makeOneDriveContainer(url:)` öffnet ihn, der Datensatz ist da, `title == "KA 1"`, `gradingSchemeRaw == nil`.
    - neu `assessmentRecordHasNoResultFields`: in `Schema([AssessmentRecord.self, CoursePlanRecord.self, PlanWeekRecord.self]).entities` die Entität mit `name == "AssessmentRecord"`; die Menge der Namen ihrer `attributes` ist genau `id, createdAt, mondayText, dayText, kindRaw, title, updatedAt` plus die fünf Schlüsselfelder.
  - `FrontstageTests/Data/Folder/RecordCodecTests.swift`: `assessmentWithGradingKeyRoundTrips` (Export → `upsert` in einen zweiten Container → gleicher Schlüssel).
  - `FrontstageTests/Data/Folder/DataFolderSyncTests.swift` (mit dem vorhandenen `InMemoryRemoteDataFolder`): `absorbsExtrasOnFirstCycleAfterSchemaBump`: Buch ohne `schemaVersion` mit einem Leistungsnachweis, dessen Schlüsselfelder als Zusatzfelder im Buch liegen → nach einem `runCycle()` trägt der `AssessmentRecord` den Schlüssel, das Buch hat `schemaVersion == 2`, und der Durchgang hat die Datei nicht neu geschrieben.
  - `FrontstageTests/Data/CoursePlanMergeTests.swift`: `mergeTransfersGradingKey` (zwei Duplikate, der behaltene hat danach den Schlüssel).
  - `FrontstageTests/Data/CoursePlanStoreTests.swift`: `saveAssessmentKeepsGradingKey`.

- [ ] **Step 2:** Tests schreiben, dann umsetzen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → 0 Fehler. `grep -rn "FrontstageSchemaV1" Frontstage FrontstageTests` zeigt nur `FrontstageSchema.swift`, `FrontstageSchemaV1.swift` und die Tests.
- [ ] **Step 4:** Commit `feat(daten): Schemaversion 2 mit Notenschlüssel, Zusatzfelder übernehmen (ADR-0020, Q-53)`.

### Task 6: Oberfläche — Blatt „Notenschlüssel“ und Hilfe

Design-Takt: **Hauptstufe**. Gebaut wird nach UI-21 (Task 1) im Rahmen UI-4 bis UI-15. Stößt der Bau an eine Kategorie ohne Beschluss, wird das in einer Zeile gemeldet und als `- Q-n:` in `DESIGN.md` notiert, nicht still entschieden.

**Files:**
- Create `Frontstage/UI/CoursePlan/GradingKeyModel.swift`, `Frontstage/UI/CoursePlan/GradingKeySheet.swift`
- Modify `Frontstage/UI/CoursePlan/PlanWeekSheet.swift`: Die vorhandene private `AssessmentRow` bekommt einen Knopf „Notenschlüssel“ (mit Schlüssel: „Notenschlüssel · 40 P.“), der `GradingKeySheet` als Blatt öffnet. „Fertig“ setzt `draft.gradingKey`, „Schlüssel entfernen“ setzt `nil`; ein weiteres `.onChange(of: draft.gradingKey) { onCommit(draft) }` schreibt zurück. `PlanWeekEditor.updateAssessment(_:)` bleibt unverändert (es speichert den ganzen `Assessment`).
- Modify `Frontstage/UI/CoursePlan/CoursePlanView.swift`: in der `.toolbar` der Liste (dort, wo `HelpButton(topic: .coursePlan)` steht) ein Knopf „Notenschlüssel-Rechner“, der das Blatt ohne Leistungsnachweis öffnet.
- Modify `Packages/FrontstageCore/Sources/FrontstageCore/Help/HelpTopic.swift`: Fall `gradingKey` direkt nach `coursePlan`; Gruppe `.planning`; `relatedTable`: `.gradingKey: [.coursePlan]`.
- Modify `Packages/FrontstageCore/Tests/FrontstageCoreTests/Help/HelpTopicTests.swift`: 22 → 23 Themen, 21 → 22 angezeigte.
- Modify `Frontstage/Resources/Localizable.xcstrings`: `grading.*`, `help.gradingKey.title|summary|keywords|body`.
- Test (CI): `FrontstageTests/UI/GradingKeyModelTests.swift`

**Interfaces:**
```swift
@MainActor @Observable final class GradingKeyModel {
  /// key nil → Schema und Schritt aus defaults, sonst IHK und 0,5; Höchstpunktzahl 40.
  init(key: GradingKey?, defaults: UserDefaults = .standard, decimalSeparator: String = Locale.current.decimalSeparator ?? ",")
  var maxPointsText: String                 // Eingabe; ungültig → inputIssue
  var scheme: GradingScheme                 // Wechsel setzt die Grenzen des Schemas
  var passPercent: Int                      // nur passMark
  var customPercentTexts: [String]          // nur custom, fünf Felder in Prozent
  var step: PointStep
  var format: GradeFormat                   // bei upperSecondary ohne Wirkung, der Picker ist dort ausgeblendet
  private(set) var key: GradingKey?         // nil, solange die Eingabe ungültig ist
  private(set) var bands: [GradeBand]
  private(set) var issue: GradingKeyIssue?
  private(set) var hasInvalidInput: Bool    // Text nicht lesbar
  var lookupText: String                    // „Punkte → Note“
  var lookupBand: GradeBand? { get }        // im gewählten Format, bei decimal also die Kommanote
  var distributionCounts: [Int: Int]        // ganze Note → Anzahl, in jedem Format; nur im Speicher
  var distribution: GradeDistribution { get }
  func label(_ band: GradeBand) -> String       // mit dem Trennzeichen des Geräts
  func rangeText(_ band: GradeBand) -> String   // „32,5 – 36,5“, leere Stufe „–“
  func commit() -> GradingKey?              // nil bei ungültiger Eingabe; merkt Schema und Schritt in defaults
  func tableText() -> String                // nur die Schlüsseltabelle, für ShareLink
}
```

- [ ] **Step 1: Tests**
  - `defaultsToLastUsedScheme`: nach `commit()` mit `linear` und Schritt 1 startet ein neues Modell (gleiche `UserDefaults`-Suite) mit `linear` und Schritt 1.
  - `invalidMaxPointsBlocksCommit`: `maxPointsText = "abc"` → `hasInvalidInput`, `commit() == nil`, `bands` leer; `"37,5"` mit Schritt 1 → `issue == .maxPointsNotOnStep`.
  - `lookupFindsBand`: 40 Punkte IHK, `lookupText = "32,5"` → `lookupBand?.grade == 2`; `"41"` → `nil`.
  - `schemeChangeResetsThresholds`: von `custom` mit eigenen Werten auf `ihk` → `key?.thresholds == [9200, 8100, 6700, 5000, 3000]`.
  - `formatChangesTable`: 40 Punkte IHK; `whole` → 6 Zeilen, `tendencies` → 15, `intermediate` → 11, `decimal` → 50; `lookupText = "36,5"` zeigt je Format `2`, `2+`, `1-2`, `1,5`.
  - `formatIgnoredForUpperSecondary`: Schema `upperSecondary`, Format `decimal` → 16 Zeilen.
  - `tableTextHasNoDistribution`: mit gesetztem Notenspiegel enthält `tableText()` „ab 37“ und weder „Durchschnitt“ noch eine der Anzahlen als eigene Zeile.
  - `distributionIsNotPersisted`: Notenspiegel setzen, `commit()`, neues Modell mit dem gespeicherten Schlüssel → `distribution.total == 0`; die `UserDefaults`-Suite enthält nur `grading.lastSchemeRaw` und `grading.lastStepRaw`.
- [ ] **Step 2: Implementieren**
  - `Form` in `NavigationStack`, Abschnitte von oben: Eingaben (Höchstpunktzahl, Schema, bei `passMark` Bestehensgrenze, bei `custom` fünf Prozentfelder, Schritt, Picker „Notenformat“ mit den vier Formaten, ausgeblendet bei `upperSecondary`), Tabelle (`Grid`, Note und Bereich, `.monospacedDigit()`), „Punkte → Note“, `DisclosureGroup` „Notenspiegel“ (ein `Stepper` je Note, darunter Anzahl, Durchschnitt, Anteil 5 und 6; Fußzeile „Wird nicht gespeichert.“).
  - Leiste: `ShareLink(item: model.tableText())`, `HelpButton(topic: .gradingKey)`, am Leistungsnachweis „Fertig“ und „Schlüssel entfernen“.
  - Kein `@SceneStorage`, kein `@AppStorage` im Blatt.
  - Die Tabelle scrollt im Blatt; bei Kommanoten hat sie bis zu 51 Zeilen.
  - Hilfetext: was der Schlüssel ist, die fünf Schemata in je einem Satz, die vier Notenformate in einem Satz, dass der Notenspiegel nur zählt und nichts gespeichert wird. Kein `%`, kein `@`.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → 0 Fehler. `python -c "import json,sys;json.load(open(sys.argv[1],encoding='utf-8'))" Frontstage/Resources/Localizable.xcstrings` läuft ohne Fehler. Kern-Suite grün, darin `HelpContentTests` und `HelpTopicTests`.
- [ ] **Step 4:** Commit `feat(oberflaeche): Notenschlüssel-Blatt und Hilfe (FR-21, UI-21)`.

### Task 7: Prüfen, CI, Rückfluss, PR

- [ ] **Step 1:** Kern-Suite ganz grün, `swift-parse` ohne Fehler, Diff gegen `main` auf Compilerfehler durchsehen.
- [ ] **Step 2:** Prüfung der Vorgabe „keine Leistungsdaten“: `grep -rniE "distribution|notenspiegel" Frontstage/Data Packages/FrontstageCore/Sources/FrontstageCore/DataFolder` → keine Treffer. `grep -rn "AppStorage\|SceneStorage" Frontstage/UI/CoursePlan/GradingKey*.swift` → keine Treffer.
- [ ] **Step 3:** Abschluss-Review des ganzen Branch durch einen frischen Reviewer (`superpowers:requesting-code-review`, Review Focus oben) und Prüfung der Oberfläche mit dem projektlokalen Skill `apple-design` (Prüf-Takt: 2 neue UI-Dateien, ein Prüfer). Befunde der Stufen Critical und Important in einem Durchgang beheben.
- [ ] **Step 4:** Genau **ein** CI-Lauf. Ist Teilplan 21 zu diesem Zeitpunkt fertig (sein Branch baut auf diesem auf), läuft der eine Lauf auf `feature/sitzplan` und prüft beide: `gh workflow run ci.yml --ref feature/sitzplan`. Sonst `gh workflow run ci.yml --ref feature/notenschluessel`. Schlägt er fehl: erst `TestResults.xcresult` und Log lesen, Ursache beheben, Diff prüfen, dann ein neuer Lauf.
- [ ] **Step 5 (Andreas, am Mac):** CloudKit-Schema nach `docs/release/README.md`, Abschnitt 7: Debug-Bau gegen iCloud starten, damit die fünf neuen Felder im Entwicklungsschema entstehen, dann vor dem nächsten Tag `vX.Y.Z` nach Production übertragen. Dabei Q-54 beantworten: drei Beispiele (20, 40 und 37,5 Punkte) mit dem Vorbild vergleichen.
- [ ] **Step 6: Rückfluss**
  - `README.md` (Funktionsliste, Stand), `wiki/Ueberblick.md`, `wiki/Fahrplan.md` (Teilplan 20).
  - Sitzungsnotiz `docs/sessions/JJJJ-MM-TT.md`: Entscheidungen von oben, Verworfenes (Notenspiegel speichern, auch aggregiert; eigener Datensatz; `Decimal`; „neu lesen“ für Q-53), Kosten (erste Schemaversion, V1 eingefroren), offen Q-54 und Q-55.
- [ ] **Step 7:** PR erstellen (Body endet mit der Attributionszeile), nach grünem CI selbst mergen.

---

## Selbstprüfung (beim Schreiben des Plans erledigt)

- **Anforderung → Task:** Höchstpunktzahl, Schemata, Schritt, Rundung, Notenformate → Task 2. Tabelle und Rechner → Task 6. Schlüssel am Leistungsnachweis, Vorjahresplan, Zusammenführen → Task 3 und 5. V2 und Q-53 → Task 4 und 5. Keine Leistungsdaten → Global Constraints, Task 1 (Out of Scope), Task 3 und 5 (Feldlisten-Tests), Task 6 (`distributionIsNotPersisted`), Task 7 Step 2.
- **Namen:** die fünf Feldnamen sind in Payload, Record, Codec und Tests gleich; `gradingKeySources` in Kern (Task 3) und `DataStore+Merge` (Task 5); `idsNeedingAbsorb` / `recordAbsorbed` / `absorbExtras` in Task 4 und 5; `FrontstageSchema.currentVersionNumber` in Task 5 (Teilplan 21 erhöht ihn auf 3).
- **Review Focus:** jeder der fünf Punkte nennt Task und Testnamen, die oben vorkommen.
- **Zahlen, nachgerechnet:**
  - IHK 40 P., Schritt 0,5: 80 Schritte; 73,6 → 74 (37), 64,8 → 65 (32,5), 53,6 → 54 (27), 40 (20), 24 (12).
  - 37,5 P., Schritt 0,25: 150 Schritte; 138 (34,5), 121,5 → 122 (30,5), 100,5 → 101 (25,25), 75 (18,75), 45 (11,25).
  - 4 P.: 3,68 → 4, 3,24 → 4, 2,68 → 3, 2, 1,2 → 2; Noten 2 und 5 leer.
  - Oberstufe 60 P.: 33 % → 19,8 → 20, 27 % → 16,2 → 17, 20 % → 12.
  - Notenspiegel 3/5/8/5/3/0: Summe 72 bei 24 Arbeiten = 3,00; 3 von 24 = 12,5 %.
  - Zwischennoten, IHK 40 P.: Stufe der 2 hat 9 Schritte (65 bis 73), obere Hälfte 4 (70 bis 73 = 35–36,5); Stufe der 6 hat 24 Schritte, obere Hälfte 12 (12 bis 23 = 6–11,5).
  - Kommanoten, IHK 40 P.: Stufe der 2 von Schritt 65 bis 73, 1,5 bis 2,4 über 8 Abstände; Schritt 69 (34,5 P.) liegt bei 4,5 Zehnteln über 1,5 und rundet auf 2,0, deshalb fehlt 1,9. Insgesamt 50 verschiedene Kommanoten.
  - Der Entwurf hatte 3/5/8/6/2/0 mit 3,00 und 0,08; richtig wären 71/24 = 2,96 und 8,3 %. Ersetzt.
