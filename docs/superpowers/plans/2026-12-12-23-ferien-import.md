# Ferien und Feiertage übernehmen — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Die Lehrkraft wählt Bundesland und Schuljahr und übernimmt die Ferien (live aus der OpenHolidays API) und die gesetzlichen Feiertage (aus `PublicHolidays`) als unterrichtsfreie Zeiträume, nach einer Vorschau. Übernommene Zeiträume sind gekennzeichnet; erneutes Übernehmen ersetzt nur sie, von Hand eingetragene bleiben unberührt (FR-7.1). Grund des Wunsches: Termine nicht jedes Jahr eintippen, keine Tippfehler.

**Architecture:**
- Reine Logik im Kern unter `Packages/FrontstageCore/Sources/FrontstageCore/Holidays/`: Anfrage-Adresse bauen, Antwort parsen, Schuljahr als Zeitfenster, Kandidaten zusammenführen (Ferien + Feiertage), Plan „hinzufügen / ersetzen / bleibt / schon von Hand“.
- Der unterrichtsfreie Zeitraum bekommt eine Herkunft: `NonTeachingPeriod.origin` (`NonTeachingPeriodOrigin`: `manual`, `imported`), im Datenformat `originRaw: String?` auf oberster Ebene (fehlend = `manual`, ADR-0020).
- Netz nur in der App, hinter dem Protokoll `SchoolHolidaySource`; Umsetzung `OpenHolidaysClient` über das vorhandene `HTTPTransport`. Tests laufen ohne Netz.
- Oberfläche: Blatt „Ferien übernehmen“ aus „Einrichten › Unterrichtsfrei“, mit Vorschau.
- Schema: neue Version, vorerst V3, in einem eigenen **letzten** Commit (nur Schema, Modellfeld, Record-Codec und Umwandlung Datensatz ↔ Wert). Der Sitzplan-Branch führt parallel ebenfalls eine V3 ein; beim Zusammenführen wird diese hier zu V4.

**Tech Stack:** Swift 6, SwiftUI, SwiftData (`VersionedSchema`, `MigrationStage.lightweight`), Swift Testing, XcodeGen.

**Spec:** Dieser Plan ist die Kurzspezifikation. Task 1 überträgt sie ins PRD (FR-7.1, Glossar, RISK-20, AK-106 bis AK-109, Q-62, Q-63), nach `docs/adr/0023-ferien-live-aus-openholidays.md`, nach `DESIGN.md` (UI-27) und nach `docs/ARCHITECTURE.md`. Bindend daneben: ADR-0002, ADR-0009, ADR-0020, FR-7, NFR-2, Prüfnotiz `docs/research/ferien-quellen.md`.

**Voraussetzung:** Branch `feature/ferien-import` ab `e4d2981` (Feiertage im Kern, Schema V2, Prüfnotiz). Entscheidung zur Quelle (one-way) liegt vor: Andreas, 2026-12-12.

## Global Constraints

- **Schnittstelle (geprüft am 2026-12-12 gegen `https://openholidaysapi.org/swagger/v1/swagger.json` und einen echten Abruf):**
  - `GET https://openholidaysapi.org/SchoolHolidays?countryIsoCode=DE&subdivisionCode=DE-SN&languageIsoCode=DE&validFrom=2026-08-01&validTo=2027-07-31`, `Accept: application/json`. Antwort: JSON-Array von `HolidayResponse`.
  - `HolidayResponse` (Pflicht: `id`, `startDate`, `endDate`, `type`, `name`, `nationwide`): `startDate`/`endDate` als `yyyy-MM-dd` (beide eingeschlossen), `name: [{language, text}]`, `subdivisions: [{code, shortName}]?`, `groups: [{code, shortName}]?`, `tags: [String]?`, `comment: [{language, text}]?`, `regionalScope`, `temporalScope` (`FullDay`/`HalfDay`), `type` (`School`, …).
  - Die Antwort enthält jeden Zeitraum, der das Fenster **überschneidet** (Sommerferien 2026 bei `validFrom=2026-08-01`).
  - Ausnahmen für einzelne Orte tragen `tags: ["Exception"]` und einen `comment` (Beispiel Schleswig-Holstein: Inseln). Sie werden übergangen.
  - Mecklenburg-Vorpommern führt jeden Zeitraum mit `groups` (`DE-MV-ABS` allgemeinbildende, `DE-MV-BBS` berufliche Schulen); es gibt dort keinen Zeitraum ohne Gruppe. Namen der Gruppen: `GET /Groups?countryIsoCode=DE&languageIsoCode=DE` (`code`, `name: [{language, text}]`, `subdivisions`).
  - Fehler: `400`/`500` mit `application/problem+json`. Höchstens drei Jahre je Anfrage (Prüfnotiz); ein Schuljahr ist ein Jahr.
- **Zeitraum „Schuljahr“** für das Übernehmen: 1. August bis 31. Juli (`SchoolYearWindow(startYear:)`). Angeboten werden das laufende und das nächste Schuljahr (laufend: ab August das Kalenderjahr, sonst das Vorjahr).
- **Herkunft:** `originRaw` fehlend oder unbekannt = `manual`. Ändert die Lehrkraft einen übernommenen Eintrag von Hand, wird er `manual` (Vorgabe Andreas). Heute gibt es für Zeiträume nur Anlegen und Entfernen; die Regel bindet jede künftige Bearbeitung.
- **Ersetzen:** Übernehmen für ein Schuljahr entfernt alle übernommenen Zeiträume, die das Fenster überschneiden und nicht wieder geliefert werden, und fügt neue hinzu; gleiche bleiben stehen (kein unnötiger Abgleich). Von Hand eingetragene werden nie entfernt. Ein Kandidat, den ein von Hand eingetragener Zeitraum ganz abdeckt, wird nicht hinzugefügt („schon eingetragen“).
- **Ohne Ferien kein Übernehmen:** Liefert die Quelle für Land und Schuljahr keine Ferien, ist „Übernehmen“ gesperrt. Sonst entfernte ein leerer Abruf die übernommenen Ferien.
- **Feiertage:** aus `PublicHolidays` für beide Kalenderjahre im Fenster, nur Montag bis Freitag, nicht in übernommenen Ferien, Titel aus `Localizable.xcstrings` (`holiday.<key>`), Herkunft `imported`. Schalter „Gesetzliche Feiertage“, Vorgabe an.
- **Datenformat (ADR-0020):** Neues Feld nur optional und auf oberster Ebene: `NonTeachingPeriodPayload.originRaw: String?`, `NonTeachingPeriodRecord.originRaw: String?`. Kein verschachtelter Typ.
- **iCloud-Regeln (ADR-0002):** kein `@Attribute(.unique)`, alles optional oder mit Vorgabewert.
- **Datenschutz:** Abruf nur auf Tipp der Lehrkraft (Blatt öffnen und Bundesland gewählt). Es gehen nur Land, Bundesland und Zeitraum hinaus (dazu IP-Adresse und Zeit beim Betreiber). Keine Personendaten, kein eigener Server.
- **Namensnennung (ODbL):** „Ferientermine: OpenHolidays API (openholidaysapi.org), Datenbanklizenz ODbL“ im Blatt, im Hilfetext und in der Datenschutzerklärung.
- **Code-Sprache (ADR-0009):** Glossar-Spalte „Im Code“: `GermanState`, `PublicHoliday`, `NonTeachingPeriodOrigin`, `SchoolHoliday`, `HolidayImport`. Kommentare deutsch, nicht offensichtliche Swift-Idiome als `Swift-Hinweis:`.
- **Texte** deutsch in `Frontstage/Resources/Localizable.xcstrings`, Schlüssel englisch mit Präfix `holidays.` bzw. `holiday.`, Wortlaut nach UI-15. Hilfetexte ohne `@` und `%`, 80 bis 250 Wörter (`HelpContentTests`).
- Kostenlos (Kern, FR-13). Kein `PaidGate`.
- Datenhygiene: keine echten Schulen, Namen oder Orte; Testproben sind erfunden und verkürzt.
- Prüfen:
  - Kern: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/swift-test.ps1` (über das Bash-Werkzeug; `-Filter <Suite>`)
  - App: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/swift-parse.ps1`, dann den Diff auf Typfehler durchsehen
  - Kein CI-Lauf, kein Push, kein PR in diesem Durchgang (Auftrag). Der CI-Lauf folgt gemeinsam mit dem Sitzplan nach dem Zusammenführen.
- Ein Commit je Task, testgetrieben; jede Commit-Nachricht endet mit `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Ausgangsstand der Kern-Suite: 744 Tests grün.
- Nummern (vergeben vom Auftraggeber): AK-106 bis AK-109, Q-63, RISK-20, UI-27, ADR-0023. FR-7.1 behält seine Nummer.

## Entscheidungen & Begründung

- **Quelle live aus der OpenHolidays API** (Andreas, 2026-12-12, one-way, ADR-0023). Gegen die Empfehlung der Prüfnotiz („mitgeliefert“). Verworfen: mitgelieferte Daten (Vorlauf kurz, jährliches App-Update), KMK-Dateien (keine Schnittstelle, Lizenz nicht belegt), ferien-api.de (Ratenbegrenzung, Datenlizenz unklar), Länder-ICS (16 Formate).
- **Herkunft am Zeitraum, Ersetzen nur übernommener Einträge** (Andreas, 2026-12-12).
- **Feiertage gleich mit übernehmen, als `imported`** *(delegiert, Empfehlung angenommen)*: ein Schritt für alles, was die Lehrkraft sonst eintippt. Abschaltbar, weil manche Lehrkraft Feiertage nicht in der Liste sehen will. Wochenendtage fehlen (kein Unterricht, nur Unordnung), ebenso Feiertage in übernommenen Ferien.
- **Bundesland gerätelokal in `UserDefaults`** *(delegiert)*: `holidays.stateRaw`, `holidays.groupCode`, `holidays.includePublicHolidays`. Kein neues Modell und keine Schemaänderung dafür; das Ergebnis (die Zeiträume) wird ohnehin abgeglichen. Kosten: Auf dem zweiten Gerät wählt man das Bundesland noch einmal, falls man dort übernimmt. Verworfen: Feld am Datensatz des Schuljahrs (Schemaänderung und Abgleich für eine Einstellung, die selten gebraucht wird), `NSUbiquitousKeyValueStore` (zweiter Abgleichsweg neben dem Datenort).
- **Keine Vorgabe für das Bundesland** *(delegiert)*: Bis zur Wahl ist nichts gewählt und nichts wird abgerufen. Kein Raten aus der Region des Geräts.
- **Übernommene Zeiträume nicht beschneiden** *(delegiert)*: Sommerferien, die über den 1. August reichen, bleiben ein Zeitraum. Ersetzt wird, was das Fenster überschneidet. Verworfen: am Fenster abschneiden (zerlegt die Sommerferien in zwei Einträge aus zwei Übernahmen).
- **Ausnahmen übergehen, Schulart wählbar** *(delegiert)*: Einträge mit Tag `Exception` gelten nur für einzelne Orte und fehlen. Hat das Land Gruppen (heute nur Mecklenburg-Vorpommern), zeigt das Blatt eine Auswahl „Schulart“; vorgewählt ist die erste Gruppe nach Kennung (`DE-MV-ABS`, allgemeinbildende Schulen).
- **Doppelte Termine:** gleiche Ferien (gleiches Von und Bis) nur einmal; ein Feiertag an einem Tag, der schon in übernommenen Ferien liegt, fehlt.
- **UI-27** *(delegiert)*: Blatt mit `Form` nach dem Muster der vorhandenen Blätter; Platzierung, Auswahl, Vorschau und Fehlermeldung siehe Task 1. Am Gerät bestätigen.
- **Bereich der ADR:** `stundenplan-quellen` (Fremdsystem liefert Daten, die mit Herkunft gespeichert und beim nächsten Import ersetzt werden, wie Abweichungen aus der Quelle). Ein Bereich `kalender` gibt es nicht; ein neuer Bereich für einen Abschnitt lohnt nicht.
- **Feldname `originRaw` statt `origin`** *(delegiert)*: Der Auftrag nennt „etwa `origin`“. Im Datenformat heißen Rohwerte von Aufzählungen überall `…Raw` (`originRaw` an Abweichung und Stundenplan-Eintrag, `kindRaw`, `gradingSchemeRaw`); im Kern-Wert heißt die Eigenschaft `origin`.
- **`manual` wird als fehlendes Feld gespeichert** *(delegiert)*: `originRaw` ist `nil` bei `manual` und `"imported"` bei übernommenen. Sonst bekäme jeder vorhandene Zeitraum nach dem Update ein neues Feld, seine Prüfsumme änderte sich, und jedes Gerät schriebe alle Zeiträume neu in den Datenordner.
- **Beim Entfernen eines übernommenen Zeitraums** *(delegiert)*: Er ist weg, bis die Lehrkraft erneut übernimmt; dann kommt er wieder. Steht im Hilfetext. Verworfen: Merkliste „nicht wieder übernehmen“ (neues Modell, Schemaänderung, für einen seltenen Fall).
- **Weitere one-way-Fragen:** Taucht beim Bau eine auf, wird angehalten und mit Empfehlung gemeldet (Auftrag).

## UI-27 im Einzelnen (Inhalt für `DESIGN.md`, delegiert)

- **Einstieg:** „Einrichten › Unterrichtsfrei“ (vorhanden: `NonTeachingPeriodsView`) bekommt in der Leiste neben „+“ (vorhanden, `setup.nonTeaching.add`) den Knopf „Ferien übernehmen“ (neu, Symbol `square.and.arrow.down`, `ToolbarItem(placement: .secondaryAction)` am iPad in der Leiste sichtbar). Ist die Liste leer, steht unter dem Leertext zusätzlich der Knopf „Ferien übernehmen“ (UI-13: der leere Zustand sagt, was zu tun ist).
- **Blatt** (`NavigationStack` + `Form`, wie `AddPeriodSheet`): Titel „Ferien übernehmen“, links „Abbrechen“, rechts „Übernehmen“ (gesperrt, bis eine Vorschau mit Änderungen da ist).
  1. Abschnitt Auswahl: „Bundesland“ (Menü-Picker, 16 Länder, anfangs „Wählen“), bei Gruppen „Schulart“ (Menü), „Schuljahr“ (Segment: laufendes, nächstes), Schalter „Gesetzliche Feiertage“.
  2. Abschnitt Vorschau: während des Ladens `ProgressView` mit „Ferien werden geladen …“; danach je Zeitraum eine Zeile (Bezeichnung, darunter Datum wie in der Liste), Kopf „Kommt dazu (N)“; „Bleibt (N)“ eingeklappt; „Wird ersetzt (N)“ mit den alten Einträgen; „Schon von Hand eingetragen (N)“ mit Fußnote „Bleibt, wie du es eingetragen hast.“ Fußzeile: „Von Hand eingetragene Zeiträume bleiben unberührt.“
  3. Fehler: `ContentUnavailableView`-artige Zeile im Abschnitt mit Symbol `wifi.exclamationmark`, Text „Die Ferien ließen sich nicht laden. Prüfe die Internetverbindung.“ (bei Serverfehler „Der Ferienkalender antwortet gerade nicht.“) und Knopf „Erneut versuchen“; darunter „Du kannst Ferien auch von Hand eintragen.“ Keine Ferien: „Für dieses Schuljahr gibt es noch keine Ferientermine.“
  4. Fußzeile des Formulars: „Ferientermine: OpenHolidays API (openholidaysapi.org), Datenbanklizenz ODbL. Abgefragt werden nur Bundesland und Schuljahr.“
- **Liste:** Übernommene Zeiträume tragen unter dem Datum die Fußnote „Übernommen“. Sonst bleibt die Liste, wie sie ist.
- **Verworfen:** Übernehmen im Assistenten des Schuljahrs (Einrichten › Schuljahre) — Ferien gehören zu „Unterrichtsfrei“, und das Schuljahr des Jahresplans ist ein anderer Zeitraum (erster bis letzter Schultag); automatisch ohne Vorschau — die Lehrkraft sähe nicht, was ersetzt wird; eigene Seite statt Blatt — ein seltener Vorgang braucht keinen Platz in der Navigation.

## Review Focus

1. **Erneutes Übernehmen mit einem von Hand eingetragenen Studientag im selben Schuljahr:** Er bleibt, übernommene werden ersetzt (Task 3 `planKeepsManualAndReplacesImported`, Task 4 `reimportKeepsManualPeriods`).
2. **Leerer Abruf:** „Übernehmen“ gesperrt, nichts wird entfernt (Task 4 `emptyResponseBlocksApply`).
3. **Sommerferien über den 1. August:** bleiben ein Zeitraum, beim erneuten Übernehmen weder doppelt noch verloren (Task 3 `overlappingSummerStaysOnePeriod`).
4. **Mecklenburg-Vorpommern und Schleswig-Holstein:** Gruppe gefiltert, Ausnahme übergangen (Task 2 `parsesGroupsTagsAndComments`, Task 3 `groupAndExceptionFilter`).
5. **Datenformat:** Datensatz ohne `originRaw` liest sich als `manual`, ein älteres Gerät behält das Feld beim Zurückschreiben (Task 3 `payloadWithoutOriginDecodesAsManual`, vorhandene Ketten-Tests zu Zusatzfeldern).

---

### Task 1: Dokumente — ADR-0023, FR-7.1, Glossar, RISK-20, AK, UI-27, Architektur

**Files:**
- Create `docs/adr/0023-ferien-live-aus-openholidays.md` (MADR, `status: accepted`, `date: 2026-12-12`, `reversibility: one-way`, `area: stundenplan-quellen`): Kontext, Treiber, Optionen (mitgeliefert, KMK, OpenHolidays live, ferien-api.de, Länder-ICS), Ergebnis „OpenHolidays live“ mit Zitat der Entscheidung, Folgen (Netzabruf verrät IP und Bundesland, keine Personendaten; ODbL-Namensnennung; Ausfall → Handeingabe nach FR-7; Herkunft am Zeitraum), Confirmation.
- Modify `docs/adr/README.md`: Absatz „Ergänzt 2026-12-12: ADR-0023 …“.
- Modify `docs/PRD.md`:
  - FR-7.1: Überschrift `[Later]` → `[MVP]`; Text um Quelle (ADR-0023), Herkunft, Ersetzen, Vorschau, Schuljahr, Bundesland, Ausfall ergänzt; der alte Absatz bleibt.
  - Glossar: Zeile „übernommener Zeitraum“ — unterrichtsfreier Zeitraum aus dem Ferienkalender, beim nächsten Übernehmen ersetzbar — nicht zu verwechseln mit „von Hand eingetragen“ — `NonTeachingPeriodOrigin.imported`; Zeile „Ferienkalender“ — Schulferien je Bundesland aus der OpenHolidays API — `SchoolHoliday`, Übernehmen `HolidayImport`.
  - NFR-2: Satz „Geändert 2026-12-12 (ADR-0023): …“ — der Ferienabruf sendet Land, Bundesland und Zeitraum an einen fremden Dienst, keine Nutzerdaten.
  - `### RISK-20 — Ferien hängen an einem fremden Dienst`
  - AK-106 bis AK-109, Abdeckung FR-7.1, Lieferstufen (FR-7.1 nach MVP, Zahl 83 → 84), Q-62 durchgestrichen mit Antwort, `- Q-63:` (Aufbewahrung der Serverprotokolle bei OpenHolidays), `## Changes`.
- Modify `DESIGN.md`: `### UI-27 — Ferien übernehmen: Blatt aus „Unterrichtsfrei“ mit Auswahl oben und Vorschau darunter`, `- category: 1`, `- Constrained by: UI-13, UI-15, FR-7.1, ADR-0023`; Inhalt aus „UI-27 im Einzelnen“ oben, Vermerk „delegiert, am Gerät bestätigen“; Changes-Zeile.
- Modify `docs/ARCHITECTURE.md`: Area stundenplan-quellen, Abschnitt „Ferienkalender (ADR-0023)“; Area daten, Tabelle: unterrichtsfreier Zeitraum trägt Herkunft; Changes.

- [ ] **Step 1:** Texte schreiben.
- [ ] **Step 2:** Commit `docs: Ferien live aus OpenHolidays (ADR-0023, FR-7.1 MVP, UI-27, RISK-20)`.

### Task 2: Kern — Antwort der OpenHolidays API parsen, Schuljahr als Fenster

**Files:**
- Create `Packages/FrontstageCore/Sources/FrontstageCore/Holidays/SchoolHoliday.swift`, `Holidays/OpenHolidays.swift`, `Holidays/SchoolYearWindow.swift`
- Test `Packages/FrontstageCore/Tests/FrontstageCoreTests/Holidays/OpenHolidaysTests.swift`, `Holidays/SchoolYearWindowTests.swift`

**Interfaces (Produces):**
```swift
public struct SchoolYearWindow: Hashable, Sendable {
  public let startYear: Int
  public init(startYear: Int)
  public var from: CalendarDay            // 1. August startYear
  public var to: CalendarDay              // 31. Juli startYear + 1
  public var title: String                // "2026/27"
  public func overlaps(_ from: CalendarDay, _ to: CalendarDay) -> Bool
  public static func current(today: CalendarDay) -> SchoolYearWindow   // ab August dieses, sonst voriges Jahr
}
public struct SchoolHoliday: Hashable, Sendable {
  public var from: CalendarDay
  public var to: CalendarDay
  public var name: String                 // deutscher Name, sonst der erste
  public var subdivisionCodes: [String]   // "DE-SN"
  public var groupCodes: [String]         // "DE-MV-ABS"
  public var isException: Bool            // tags enthält "Exception"
}
public struct HolidayGroup: Hashable, Sendable { public var code: String; public var name: String; public var subdivisionCodes: [String] }
public enum OpenHolidaysError: Error, Equatable { case unexpectedResponse }
public enum OpenHolidays {
  public static func schoolHolidaysURL(state: GermanState, window: SchoolYearWindow) -> URL
  public static func groupsURL() -> URL
  public static func subdivisionCode(_ state: GermanState) -> String   // "DE-" + rawValue
  public static func parseSchoolHolidays(_ data: Data) throws(OpenHolidaysError) -> [SchoolHoliday]
  public static func parseGroups(_ data: Data) throws(OpenHolidaysError) -> [HolidayGroup]
}
```

- [ ] **Step 1: Tests**
  - `SchoolYearWindowTests`: 2026 → 2026-08-01 bis 2027-07-31, Titel „2026/27“; `current` am 2026-12-12 → 2026, am 2027-07-31 → 2026, am 2027-08-01 → 2027; `overlaps` für 2026-07-04…2026-08-14 wahr, für 2026-07-04…2026-07-31 falsch.
  - `OpenHolidaysTests`:
    - `schoolHolidaysURL`: genau `https://openholidaysapi.org/SchoolHolidays?countryIsoCode=DE&subdivisionCode=DE-SN&languageIsoCode=DE&validFrom=2026-08-01&validTo=2027-07-31`.
    - `parsesResponseFormat`: erfundene, verkürzte Probe im Format der Schnittstelle (drei Einträge, einer über den 1. August, einer eintägig, Namen in DE und EN) → drei `SchoolHoliday` mit den Tagen und deutschen Namen; unbekannte Felder (`regionalScope`, `temporalScope`, `nationwide`, `id`, `type`) stören nicht.
    - `parsesGroupsTagsAndComments`: Eintrag mit `groups` und einer mit `tags: ["Exception"]` → `groupCodes`, `isException`.
    - `rejectsUnexpectedResponse`: kein Array, fehlendes `startDate`, Datum `2026-13-01` → `.unexpectedResponse`.
    - `parsesGroups`: Probe von `/Groups` → Kennung, deutscher Name, Länder.
- [ ] **Step 2:** `-Filter "OpenHolidaysTests|SchoolYearWindowTests"`. Erwartet: FAIL (Typen fehlen).
- [ ] **Step 3:** Implementieren (`JSONDecoder` mit privaten `Decodable`-Hilfstypen, Tage über `CalendarDay(storageText:)`).
- [ ] **Step 4:** Kern-Suite. Erwartet: PASS.
- [ ] **Step 5:** Commit `feat(kern): Ferien der OpenHolidays API lesen (FR-7.1, ADR-0023)`.

### Task 3: Kern — Herkunft am Zeitraum, Kandidaten und Plan

**Files:**
- Modify `Packages/FrontstageCore/Sources/FrontstageCore/Timetable/NonTeachingPeriod.swift`: `public var origin: NonTeachingPeriodOrigin`, `init(from:to:title:origin: = .manual)`; `Codable` mit `decodeIfPresent` (fehlt → `manual`). `origin` gehört zum Wert (`Hashable`): Ein übernommener und ein von Hand eingetragener Zeitraum mit gleichen Tagen sind zwei Einträge; das Zusammenführen gleicher Werte (`SyncMerger`) legt sie deshalb nicht zusammen, und kein von Hand eingetragener wird zum übernommenen.
- Create `Timetable/NonTeachingPeriodOrigin.swift`: `public enum NonTeachingPeriodOrigin: String, Codable, Sendable { case manual, imported; public init(raw: String?) }`.
- Modify `DataFolder/RecordPayload.swift`: `NonTeachingPeriodPayload.originRaw: String?`, im `init` letzter Parameter mit Vorgabe `nil`.
- Create `Holidays/HolidayImport.swift`.
- Test: `Holidays/HolidayImportTests.swift`; `DataFolder/RecordFormatTests.swift` erweitern.

**Interfaces (Produces):**
```swift
public struct HolidayImportPlan: Hashable, Sendable {
  public var additions: [NonTeachingPeriod]       // origin .imported, sortiert
  public var removals: [NonTeachingPeriod]        // vorhandene übernommene, die nicht mehr kommen
  public var unchanged: [NonTeachingPeriod]       // vorhandene übernommene, die gleich wieder kommen
  public var coveredByManual: [NonTeachingPeriod] // Kandidaten, die ein von Hand eingetragener Zeitraum abdeckt
  public var isEmpty: Bool { get }                // nichts hinzuzufügen und nichts zu entfernen
}
public enum HolidayImport {
  /// Gruppen der Ferien dieses Landes, nach Kennung sortiert; leer, wenn das Land keine kennt.
  public static func groupCodes(in holidays: [SchoolHoliday], state: GermanState) -> [String]
  /// Ferien des Landes im Fenster: Ausnahmen übergangen, Gruppe gefiltert (Einträge ohne Gruppe gelten immer),
  /// gleiche Tage nur einmal, nach Beginn sortiert. groupCode nil bei Gruppen → erste Gruppe.
  public static func schoolHolidays(_ holidays: [SchoolHoliday], state: GermanState, groupCode: String?, window: SchoolYearWindow) -> [SchoolHoliday]
  /// Ferien plus (optional) Feiertage Mo–Fr im Fenster, die nicht in den Ferien liegen; alle .imported.
  public static func candidates(schoolHolidays: [SchoolHoliday], state: GermanState, window: SchoolYearWindow, includePublicHolidays: Bool, publicHolidayTitle: (PublicHolidayKey) -> String) -> [NonTeachingPeriod]
  public static func plan(candidates: [NonTeachingPeriod], existing: [NonTeachingPeriod], window: SchoolYearWindow) -> HolidayImportPlan
}
```

- [ ] **Step 1: Tests**
  - `RecordFormatTests`: `payloadWithoutOriginDecodesAsManual` (heutiges JSON ohne `originRaw` → `nil`, erneut kodiert byte-gleich), `payloadWithOriginRoundTrips` (`imported`).
  - `HolidayImportTests`:
    - `originFromRaw`: `nil`, `"manual"`, `"robot"` → `.manual`; `"imported"` → `.imported`.
    - `periodDecodesWithoutOrigin`: JSON eines `NonTeachingPeriod` ohne `origin` → `.manual`.
    - `groupAndExceptionFilter`: Probe mit Gruppen ABS/BBS und einer Ausnahme → mit `nil` nur ABS-Einträge plus Einträge ohne Gruppe; mit `DE-MV-BBS` die BBS-Einträge; die Ausnahme nie.
    - `candidatesWithPublicHolidays`: Sachsen 2026/27, Ferien Herbst 2026-10-12…24, Weihnachten 2026-12-23…2027-01-02 → Kandidaten enthalten Buß- und Bettag 2026-11-18, nicht 3.10.2026 (Samstag), nicht 1.1.2027 (in den Ferien), nicht Ostersonntag; mit `includePublicHolidays: false` nur Ferien.
    - `planKeepsManualAndReplacesImported`: vorhanden: manuell „Studientag“ 2026-11-09, übernommen „Herbstferien“ 2026-10-05…17 (alt), übernommen „Winterferien“ 2027-02-08…19 (gleich) → `removals == [Herbst alt]`, `unchanged == [Winter]`, Studientag in keiner Liste, `additions` enthält Herbst neu.
    - `planSkipsCoveredByManual`: manuell 2026-10-12…24 → Kandidat Herbstferien 2026-10-12…24 in `coveredByManual`, nicht in `additions`.
    - `overlappingSummerStaysOnePeriod`: übernommen Sommerferien 2026-07-04…2026-08-14; Plan für 2026/27 mit demselben Kandidaten → `unchanged`, nichts entfernt, nichts hinzugefügt.
    - `importedOutsideWindowUntouched`: übernommen Herbstferien 2027-10-… → bei 2026/27 weder entfernt noch unverändert gezählt.
- [ ] **Step 2:** `-Filter "HolidayImportTests|RecordFormatTests"`. Erwartet: FAIL.
- [ ] **Step 3:** Implementieren.
- [ ] **Step 4:** Kern-Suite. Erwartet: PASS.
- [ ] **Step 5:** Commit `feat(kern): Herkunft am unterrichtsfreien Zeitraum, Ferien zusammenführen und ersetzen (FR-7.1)`.

### Task 4: App — Netzbaustein, Übernehmen im Store, Blatt, Texte, Hilfe

Design-Takt: **Hauptstufe** (UI-27). Stößt der Bau an eine Kategorie ohne Beschluss, wird das in einer Zeile gemeldet und notiert.

**Files:**
Vorhanden und genutzt: `HTTPTransport` / `URLSessionTransport` (`Frontstage/TimetableSources/HTTPTransport.swift`), `AppEnvironment.today` und `AppEnvironment.store`, `NonTeachingPeriodsViewModel.reload()`, Testhilfen `makeStore()` (`FrontstageTests/Data/Fixtures.swift`) und `Fixtures.environment(store:storage:today:)` (`FrontstageTests/TestSupport/UIFixtures.swift`), `FakeStorage`. Der `FakeTransport` in `SchulmanagerTimetableSourceTests` ist `private`; die neuen Tests bekommen eigene Fakes. Neue Ordner `Frontstage/Holidays/` und `FrontstageTests/Holidays/` liegen unter den Quellpfaden aus `project.yml` (`path: Frontstage`, `FrontstageTests`), XcodeGen nimmt sie ohne Änderung auf.

- Create `Frontstage/Holidays/OpenHolidaysClient.swift`:
  ```swift
  protocol SchoolHolidaySource: Sendable {
    func schoolHolidays(state: GermanState, window: SchoolYearWindow) async throws -> [SchoolHoliday]
    func groups() async throws -> [HolidayGroup]
  }
  struct OpenHolidaysClient: SchoolHolidaySource { init(transport: any HTTPTransport = URLSessionTransport()) }
  ```
  `Accept: application/json`, Zeitlimit 20 s, Status ≠ 200 → `HolidayFetchError.server(status:)`, `URLError` → `.network`, Parsefehler → `.unexpectedResponse`.
- Modify `Frontstage/Data/DataStore.swift`: `func applyHolidayImport(_ plan: HolidayImportPlan) throws` — Datensätze entfernen, deren `makePeriod()` in `removals` liegt und `origin == .imported` ist; `additions` einfügen; einmal speichern. `addNonTeachingPeriod` bleibt (Herkunft `manual`).
- Create `Frontstage/UI/Setup/HolidayImportModel.swift`:
  ```swift
  @MainActor @Observable final class HolidayImportModel {
    init(environment: AppEnvironment, source: any SchoolHolidaySource = OpenHolidaysClient(), defaults: UserDefaults = .standard, today: CalendarDay = …)
    var state: GermanState?             // gemerkt in holidays.stateRaw
    var groupCode: String?              // gemerkt in holidays.groupCode
    var window: SchoolYearWindow        // laufendes Schuljahr
    let windows: [SchoolYearWindow]     // laufendes und nächstes
    var includePublicHolidays: Bool     // gemerkt, Vorgabe true
    private(set) var phase: Phase       // .idle (kein Land), .loading, .loaded, .failed(HolidayFetchError)
    private(set) var groups: [HolidayGroup]   // nur bei Ländern mit Gruppen
    private(set) var plan: HolidayImportPlan?
    var canApply: Bool { get }          // geladen, Ferien vorhanden, plan nicht leer
    var hasNoSchoolHolidays: Bool { get }
    func load() async
    func apply() -> Bool                // false bei Speicherfehler
  }
  ```
- Create `Frontstage/UI/Setup/HolidayImportSheet.swift` (Aufbau nach UI-27).
- Modify `Frontstage/UI/Setup/NonTeachingPeriodsView.swift`: Leistenknopf „Ferien übernehmen“ (`square.and.arrow.down`), im leeren Zustand zusätzlich als Knopf; je Zeile bei `origin == .imported` die Fußnote „Übernommen“.
- Modify `Frontstage/Resources/Localizable.xcstrings`: `holidays.*`, `holiday.<PublicHolidayKey>` (20), `holidays.state.<BW…>` (16), `help.nonTeachingDays.body` (Abschnitt „Ferien übernehmen“ mit Namensnennung), `help.privacy.body` (Satz zum Ferienabruf und zur Namensnennung).
- Test (CI): `FrontstageTests/UI/HolidayImportModelTests.swift`, `FrontstageTests/Holidays/OpenHolidaysClientTests.swift`.

- [ ] **Step 1: Tests (CI)**
  - `OpenHolidaysClientTests`: Anfrage-Adresse und `Accept`; 500 → `.server(status: 500)`; `URLError(.notConnectedToInternet)` → `.network`; kaputtes JSON → `.unexpectedResponse`.
  - `HolidayImportModelTests` (mit `FakeHolidaySource`, eigener `UserDefaults`-Suite):
    - `noStateNoRequest`: ohne Land `phase == .idle`, die Quelle wurde nicht gefragt.
    - `loadBuildsPlan`: Sachsen → `plan.additions` enthält Herbstferien und Buß- und Bettag mit deutschem Titel.
    - `applyAddsImported`: nach `apply()` liefert der Store die Zeiträume mit `origin == .imported` (grün erst mit Task 6).
    - `reimportKeepsManualPeriods`: von Hand „Studientag“, Übernehmen Sachsen, dann Thüringen → Studientag bleibt, Sachsens Ferien sind weg (grün erst mit Task 6).
    - `emptyResponseBlocksApply`: leere Liste → `hasNoSchoolHolidays`, `canApply == false`.
    - `networkErrorKeepsData`: Fehler → `.failed(.network)`, Store unverändert.
    - `stateIsRemembered`: Land, Gruppe und Schalter überleben ein neues Modell mit derselben Suite.
    - `groupsOfferedForStateWithGroups`: Probe mit MV-Gruppen → `groups.count == 2`, vorgewählt `DE-MV-ABS`.
- [ ] **Step 2:** Implementieren.
- [ ] **Step 3:** `swift-parse` → 0 Fehler; `python -I -c "import json,sys;json.load(open(sys.argv[1],encoding='utf-8'))" Frontstage/Resources/Localizable.xcstrings`; Kern-Suite grün (darin `HelpContentTests`).
- [ ] **Step 4:** Commit `feat(oberflaeche): Ferien und Feiertage übernehmen (FR-7.1, UI-27)`.

### Task 5: Rückfluss — Datenschutzerklärung, Fahrplan, Sitzungsnotiz

**Files:**
- Modify `server/landing/datenschutz/index.html`: Absatz unter „Die App“: Ferienabruf bei OpenHolidays, was hinausgeht, Betreiber, Namensnennung. `uv run pytest` in `server/`.
- Modify `wiki/Fahrplan.md` (Punkt 6), `README.md` falls Funktionsliste Ferien nennt.
- Modify/Create `docs/sessions/2026-12-12.md`: Abschnitt „Ferien übernehmen (Teilplan 23)“ mit der verworfenen Empfehlung „mitgeliefert“ und dem Grund der Wahl, den delegierten Entscheidungen, Kosten, offen Q-63.
- [ ] **Step 1:** Texte schreiben, Server-Tests grün.
- [ ] **Step 2:** Commit `docs: Ferien übernehmen in Datenschutz, Fahrplan und Sitzungsnotiz`.

### Task 6 (letzter Commit): Schema V3 — Herkunft am Datensatz

Nur Schema, Modellfeld, Record-Codec und Umwandlung Datensatz ↔ Wert, dazu ihre Tests.

**Files:**
- Create `Frontstage/Data/FrontstageSchemaV2.swift`: alle 15 Typen als eingefrorene Kopien in `extension FrontstageSchemaV2` (Stand V2: wie V1, `AssessmentRecord` mit den fünf Notenschlüssel-Feldern).
- Modify `Frontstage/Data/FrontstageSchema.swift`: `FrontstageSchemaV2.models` auf die Kopien; neu `FrontstageSchemaV3` (`Schema.Version(3, 0, 0)`, `ModelContainerFactory.modelTypes`); Plan `[V1, V2, V3]`, Stufen V1→V2, V2→V3 leichtgewichtig; `currentVersionNumber = 3`.
- Modify `Frontstage/Data/ModelContainerFactory.swift`: `schema` nutzt V3.
- Modify `Frontstage/Data/Records/NonTeachingPeriodRecord.swift`: `var originRaw: String?`.
- Modify `Frontstage/Data/RecordConversion.swift` (vorhanden, `extension NonTeachingPeriodRecord`): `makePeriod()` liest `NonTeachingPeriodOrigin(raw: originRaw)`, `apply(_:)` schreibt `nil` bei `manual`, `"imported"` bei übernommen.
- Modify `Frontstage/Data/Folder/RecordCodec.swift` (vorhanden): `export(_ record: NonTeachingPeriodRecord)` und der Zweig `.nonTeachingPeriod` in `upsert` führen `originRaw`.
- Commit-Text nennt die Umnummerierung beim Zusammenführen mit `feature/sitzplan`: `FrontstageSchemaV3` → `FrontstageSchemaV4` (`Schema.Version(4, 0, 0)`), die Sitzplan-V3 als eingefrorene Kopie `FrontstageSchemaV3.swift` anlegen (dann `NonTeachingPeriodRecord` dort ohne `originRaw`), die V2-Kopie hier gegen die der Sitzplan-Seite abgleichen, Plan `[V1, V2, V3, V4]` mit Stufe V3→V4, `currentVersionNumber = 4`, `ModelContainerFactory.schema` auf V4, Testnamen `storeOfVersion2MigratesToVersion3` → `…Version3MigratesToVersion4` und Erwartung `schemas.count == 4`.
- Test (CI): `FrontstageTests/Data/RecordSchemaTests.swift` (drei Versionen, `storeOfVersion2MigratesToVersion3`), `FrontstageTests/Data/Folder/RecordCodecTests.swift` (`nonTeachingPeriodOriginRoundTrips`).
- [ ] **Step 1:** Tests und Umsetzung; `swift-parse`; `grep -rn "FrontstageSchemaV2" Frontstage FrontstageTests`.
- [ ] **Step 2:** Commit `feat(daten): Schemaversion 3 mit Herkunft am unterrichtsfreien Zeitraum (ADR-0020, FR-7.1)` mit Anleitung zur Umnummerierung (V3 → V4) im Text.

---

## Selbstprüfung

- **Anforderung → Task:** Quelle, Bundesland, Schuljahr, Vorschau, Fehler → Task 2 und 4. Herkunft, Ersetzen, Handeinträge → Task 3, 4, 6. Feiertage → Task 3. Namensnennung → Task 1, 4, 5. Schema → Task 6.
- **Namen:** `originRaw` in Payload, Record, Codec und Tests gleich; `NonTeachingPeriodOrigin` in Kern und App; `HolidayImportPlan` in Task 3 und 4.
- **Nachgerechnet:** Buß- und Bettag 2026 = Mittwoch 18.11.; 3.10.2026 = Samstag; 1.1.2027 = Freitag (in den Weihnachtsferien bis 2.1.); 25./26.12.2026 = Fr/Sa.
- **Commit-Reihenfolge:** Vor Task 6 speichert die App die Herkunft noch nicht (alles liest sich als `manual`); jeder Commit übersetzt für sich. Die zwei Store-Tests aus Task 4, die die Herkunft brauchen, sind erst mit Task 6 grün; geprüft wird ohnehin erst im gemeinsamen CI-Lauf.
