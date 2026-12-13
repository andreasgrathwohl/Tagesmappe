# Teilplan 26 — Mac: Zweitbildschirm Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ist am Mac ein zweiter Bildschirm angeschlossen oder per AirPlay als erweiterter Bildschirm verbunden, zeigt
er wie am iPad Klassenbildschirm, Material, Tafel, Sitzplan oder Schwarz – bedient aus der Glasspalte der
Stundenbühne, nie mit Bedienelementen auf dem Zweitbildschirm.

**Architecture:** Der Zustand des Zweitbildschirms (`SecondScreenState`) und seine Darstellung (`SecondScreenRootView`)
bauen schon heute für beide Plattformen; Anzeige (`ViewerModel`) und Tafel (`BoardSession`) melden ihr Material bzw.
ihre Stunde auch am Mac bereits dorthin. Es fehlt nur der Mac-Gegenpart zu `ExternalDisplaySceneDelegate` (iOS): ein
AppKit-Fenster auf dem externen Bildschirm. Welcher Bildschirm das ist, entscheidet eine reine Funktion im Kern
(testbar unter Windows). Die Bedienung kommt in die Glasspalte von `LessonStageView` (UI-29.2) und nutzt die
plattformneutral gemachten Bausteine der iPad-Leiste (Vorschau, Knopf-Symbole, `ClassroomControls`).

**Tech Stack:** Swift 6, SwiftUI und AppKit (macOS 26), Swift Testing; FrontstageCore (nur Foundation).

**Spec:** `docs/PRD.md` › FR-11.9 (Mac: Zweitbildschirm), FR-4.2 (geändert 2026-12-13, Q-68), FR-11 bis FR-11.5,
FR-6.2, FR-12, AK-117, Glossar (Zweitbildschirm `SecondScreen`, Bildschirmspiegelung). `DESIGN.md` › UI-29.2
(geändert 2026-12-13: Bedienung oben in der Glasspalte, ohne Bildschirm „Kein Bildschirm verbunden“; keine runde
Leiste am Mac), UI-30.2 (Knöpfe aus Symbol und kurzem Wort), UI-28.1 (Gelb nur für „jetzt“).

**Voraussetzung:** Teilplan 24 (Mac-Oberfläche, `docs/superpowers/plans/2026-12-13-24-mac-oberflaeche.md`) und
Teilplan 25 (iPad, `docs/superpowers/plans/2026-12-13-25-ipad-buehne.md`) sind auf `main` gemergt. Branch für diesen
Plan: `feature/mac-zweitbildschirm` von `main`.

## Decisions & rationale

- **Q-68 mit Ja beantwortet (Andreas, 2026-12-13):** „Soll der Mac im Unterricht auch den Beamer bespielen?“ → „ja“.
  Daraus FR-11.9, AK-117, UI-29.2 geändert. Reihenfolge laut Fahrplan: dieser Teilplan nach 24 und 25, danach
  Teilplan 27 (Stift im Live-Bild der iPad-Regieansicht, Q-69).
- **AppKit-Fenster statt SwiftUI-Szene** (delegiert): SwiftUIs `defaultWindowPlacement` kennt nur
  `context.defaultDisplay` und die vorhandenen Fenster, keine Liste aller Bildschirme (Context7, Apple-Doku
  `WindowPlacementContext`); außerdem stellt die Zustandswiederherstellung ein SwiftUI-Fenster an seine letzte Stelle
  zurück. Ein randloses `NSWindow` mit `NSHostingView` lässt sich genau auf `NSScreen.frame` legen und wieder
  entfernen. Spiegelbild zum iPad, wo `ExternalDisplaySceneDelegate` dasselbe in UIKit tut.
- **Welcher Bildschirm (delegiert):** Bedienbildschirm ist der des Hauptfensters (sonst `NSScreen.main`). Zweitbildschirm
  ist der erste andere Bildschirm, der nicht zu einer Spiegelung gehört; ein externer wird einem eingebauten
  vorgezogen. Ist kein solcher da, gilt „Kein Bildschirm verbunden“. Bei Bildschirmspiegelung zeigt der Mac nur sein
  eigenes Bild (FR-11.9) – macOS führt einen gespiegelten Satz als **einen** Eintrag in `NSScreen.screens`; zusätzlich
  schließt `CGDisplayIsInMirrorSet` jeden Bildschirm einer Spiegelung aus.
- **Fenster auf dem Zweitbildschirm:** randlos, so groß wie der ganze Bildschirm, über Menüleiste und Dock dieses
  Bildschirms (Ebene über `CGWindowLevelForKey(.mainMenuWindow)`), nimmt keine Maus an (`ignoresMouseEvents`), auf allen
  Spaces, nicht im Fenstermenü, bleibt sichtbar, wenn die App nicht vorn ist. Inhalt: `SecondScreenRootView(state:
  .shared).secondScreenEnvironment()` wie am iPad – damit nie Bedienung (FR-11.9).
- **Bedienung in der Glasspalte** (UI-29.2): oben ein Vorschaubild mit grünem Punkt, darunter Knöpfe Klasse,
  Material, Tafel, Sitzplan (nur mit Klassenliste), Dunkel aus Symbol und kurzem Wort wie in der iPad-Leiste (UI-30.2),
  darunter `ClassroomControls(compact: false, axis: .vertical)` (Timer, Arbeitsform). Ohne Bildschirm nur die Zeile
  „Kein Bildschirm verbunden“ (vorhandener Schlüssel `secondScreen.disconnected`).
- **„Material“ am Mac öffnet das erste Material der Stunde in der Anzeige** (delegiert): Erst die geöffnete Anzeige
  liefert den Dateiinhalt an den Zweitbildschirm (`ViewerModel` → `SecondScreenState.openMaterial`), so wie am iPad.
  Ist schon Material am Zweitbildschirm, wählt der Knopf es nur aus (`select(.material)`). Die Anzeige ist am Mac ein
  Blatt (`DayView`, `.sheet(item: $viewerTarget)`); solange sie offen ist, wird dort geblättert, die Stundenbühne ist
  verdeckt. Schließen der Anzeige nimmt das Material vom Zweitbildschirm (`ViewerModel` › `closeMaterial`), wie am iPad.
  Folge für AK-117: „Material“ zeigen, Anzeige schließen, dann „Dunkel“ – als Ablauf in der Sitzungsnotiz vermerken.
  Verworfen: Material ohne Anzeige auf den Zweitbildschirm legen – bräuchte einen zweiten Ladeweg neben `ViewerModel`.
- **„Tafel“** ruft wie in der Regieansicht `actions.openBoard(row.lesson.key)` (`DayRowActions`), nicht
  `select(.board)`: `.board` ist nur bei offener Tafel wählbar (`SecondScreenSelection.availableModes`).
- **Plattformneutral statt kopiert:** Die Knopf-Hilfen `SecondScreenContent.titleKey/titleResource/shortTitleKey/
  symbolName` stehen heute in `Frontstage/SecondScreen/SmartboardBar.swift` (`#if os(iOS)`); sie wandern in eine eigene
  Datei ohne `#if`. Das Vorschaubild wird eine eigene Ansicht `SecondScreenPreview` für iPad-Leiste, Regieansicht und
  Mac. `ClassroomControls` (`Frontstage/ClassScreen/ClassroomControls.swift`, heute `#if os(iOS)`) wird plattformneutral.
- **Bildschirmfoto ohne echten Bildschirm:** `DebugLaunch.fakeSecondScreen` (`-FrontstageFakeSecondScreen YES`, heute nur
  iOS) wirkt auch am Mac: Zustand „verbunden“ ohne Fenster; der Bildschirm-Beobachter startet dann nicht, damit er den
  Zustand nicht sofort auf „getrennt“ zurücksetzt. Der echte Zweitbildschirm lässt sich nur am Gerät prüfen (AK-117).
- **Vorhanden vs. neu:** vorhanden sind `SecondScreenState` (`displayConnected(aspectRatio:)`,
  `updateAspectRatio(_:)`, `displayDisconnected()`, `select(_:)`, `toggleDark()`, `content`, `material`,
  `boardLessonKey`, `screenAspectRatio`, `state.availableModes`), `SecondScreenRootView`, `secondScreenEnvironment()`,
  `ExternalDisplaySceneDelegate` (iOS), `SmartboardBar` mit privater Vorschau, `ControlRoomView` mit eigenem Live-Bild
  (`liveImage`), `ClassroomControls(compact:axis:)`, `LessonStageView` (Glasspalte `side`, Breite 242),
  `DayRowActions.open/openBoard`, `SeatingPlanButton`, `DebugLaunch.applyOnAppear()`, `scripts/add_strings.py`.
  Neu: `ExternalDisplayChoice` (Kern), `MacExternalDisplayController`, `SecondScreenPreview`, `SecondScreenPanel`,
  Datei `SecondScreenContent+Labels.swift`.
- **CI:** ein Lauf am Ende (Task 5), nicht früher.

## Global Constraints

- macOS 26 und iPadOS 26 (ADR-0007). Mac-only-Code in `#if os(macOS)`; was in diesem Plan plattformneutral wird, darf
  das iPad-Verhalten nicht ändern (Teilplan 25 bleibt, wie gebaut).
- Code-Sprache ADR-0009: Bezeichner englisch nach Glossar (`SecondScreen`, `ClassScreen`, `Board`), Kommentare und `///`
  deutsch, nicht offensichtliche Idiome mit `// Swift-Hinweis:`. Texte in `Frontstage/Resources/Localizable.xcstrings`,
  neue Schlüssel nur mit `python scripts/add_strings.py`, die Datei nie zeilenweise mergen.
- Keine Modelländerung.
- Auf dem Zweitbildschirm nie Bedienung (FR-11.9, FR-6.2); Bildschirmspiegelung → kein Zweitbildschirm.
- Werte: Glasspalte 242 pt (UI-29.2); Vorschau im Format des Bildschirms (aspect-fit, FR-11.5), grüner Punkt bei
  „verbunden“; Knöpfe aus Symbol und kurzem Wort (UI-30.2); Gelb nur für „jetzt“, nie als Textfarbe (UI-28.1).
- Datenhygiene: nur erfundene Beispiele (`8b`, `9c`, erfundene Materialnamen); keine Namen in Logs.
- Lokal prüfen: Kern mit `.\scripts\swift-test.ps1`, App-Code mit `.\scripts\swift-parse.ps1`. CI nur in Task 5.

## Review Focus

1. **Bildschirmspiegelung:** Ein gespiegelter Bildschirm wird nie Zweitbildschirm; `isConnected` bleibt `false`.
   Test in Task 1.
2. **Nur der eingebaute Bildschirm / Hauptfenster auf dem externen Bildschirm:** Liegt das Hauptfenster auf dem
   externen Bildschirm, wird der eingebaute zum Zweitbildschirm (der andere ist Bedienbildschirm); mit nur einem
   Bildschirm „Kein Bildschirm verbunden“. Test in Task 1.
3. **Abziehen mitten in der Stunde:** Fenster weg, `displayDisconnected()`, die Glasspalte zeigt „Kein Bildschirm
   verbunden“, eine offene Anzeige bleibt offen, kein Absturz. Task 2.
4. **Auflösung/Anordnung ändert sich** (Bildschirm-Einstellungen, AirPlay-Format): Fenster folgt dem neuen Rahmen,
   Vorschau dem neuen Format (`updateAspectRatio`), „Dunkel“ bleibt erhalten (AK-35). Task 2.
5. **Keine Klassenliste / Ausfall:** Sitzplan-Knopf fehlt ohne Klassenliste, „Tafel“ ist bei Ausfall gesperrt wie in der
   Regieansicht. Task 4.

---

### Task 1: Wahl des Zweitbildschirms im Kern

Design-Takt: keiner

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/SecondScreen/ExternalDisplayChoice.swift`
- Create: `Packages/FrontstageCore/Tests/FrontstageCoreTests/SecondScreen/ExternalDisplayChoiceTests.swift`

**Interfaces:**
- Produces:
  - `public struct DisplayCandidate: Equatable, Sendable { public let id: UInt32; public let isBuiltin: Bool; public let
    isMirrored: Bool; public let width: Double; public let height: Double }` mit öffentlichem Initialisierer in dieser
    Reihenfolge; `public var aspectRatio: Double?` (`nil` bei Höhe ≤ 0 oder nicht endlich).
  - `public enum ExternalDisplayChoice { public static func pick(from displays: [DisplayCandidate], controlDisplayID:
    UInt32?) -> DisplayCandidate? }`

- [ ] **Step 1: Tests schreiben** (Swift Testing, `@Suite("SecondScreen ExternalDisplayChoice")`):
  - nur ein Bildschirm (Bedienbildschirm) → `nil`
  - eingebaut (id 1, Bedienung) + extern (id 2) → id 2
  - extern gespiegelt (`isMirrored: true`) → `nil` (Review Focus 1)
  - Hauptfenster auf dem externen (control 2), eingebaut id 1 → id 1 (Review Focus 2)
  - zwei andere: eingebaut id 3 und extern id 4, control 1 → id 4 (extern vor eingebaut); zwei externe id 5, id 6 →
    der erste in Reihenfolge (id 5)
  - `controlDisplayID == nil` → der Bedienbildschirm ist der erste Eintrag; aus `[A(1), B(2)]` wird B
  - `aspectRatio`: 1920 × 1080 → 16/9; Höhe 0 → `nil`
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter ExternalDisplayChoice` → FAIL (Typ fehlt).
- [ ] **Step 3:** Implementieren: Bedienbildschirm = `controlDisplayID` oder, wenn `nil` bzw. nicht in der Liste, der
  erste Eintrag; Kandidaten = alle außer dem Bedienbildschirm und ohne `isMirrored`; zuerst nicht eingebaute in
  Listenreihenfolge, dann eingebaute.
- [ ] **Step 4:** `.\scripts\swift-test.ps1` → alle Kern-Tests grün.
- [ ] **Step 5:** Commit `feat(kern): Wahl des Zweitbildschirms am Mac`.

### Task 2: Fenster auf dem Zweitbildschirm (macOS)

Design-Takt: keiner

**Files:**
- Create: `Frontstage/SecondScreen/MacExternalDisplayController.swift` (ganz in `#if os(macOS)`)
- Modify: `Frontstage/App/FrontstageApp.swift` (Start des Beobachters am Mac), `Frontstage/App/DebugLaunch.swift`
  (`fakeSecondScreen` auch am Mac)

**Interfaces:**
- Consumes: `ExternalDisplayChoice.pick(from:controlDisplayID:)`, `DisplayCandidate` (Task 1);
  `SecondScreenState.shared.displayConnected(aspectRatio:)`, `.updateAspectRatio(_:)`, `.displayDisconnected()`,
  `.isConnected`; `SecondScreenRootView(state:)`, `View.secondScreenEnvironment()`.
- Produces: `@MainActor final class MacExternalDisplayController { static let shared; func start() }`.

- [ ] **Step 1:** `MacExternalDisplayController` anlegen:
  - `start()` (mehrfacher Aufruf ohne Wirkung) beobachtet `NSApplication.didChangeScreenParametersNotification` und
    `NSWindow.didChangeScreenNotification` (Hauptfenster wandert auf einen anderen Bildschirm) und ruft `update()`; einmal
    sofort.
  - `update()`: `NSScreen.screens` → `DisplayCandidate` (id aus `deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]`
    als `CGDirectDisplayID`, `CGDisplayIsBuiltin(id) != 0`, `CGDisplayIsInMirrorSet(id) != 0`, Breite/Höhe aus `frame`);
    Bedienbildschirm-ID aus `NSApp.mainWindow?.screen ?? NSScreen.main`. Gewählt → Fenster anlegen oder auf
    `screen.frame` setzen; erstmals `displayConnected(aspectRatio:)`, danach bei geändertem Format
    `updateAspectRatio(_:)` (hebt „Dunkel“ nicht auf, AK-35). Keiner → Fenster schließen und `displayDisconnected()`
    (nur wenn vorher verbunden).
  - Fenster: `NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)`,
    `contentView = NSHostingView(rootView: SecondScreenRootView(state: .shared).secondScreenEnvironment())`,
    `level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)`, `ignoresMouseEvents = true`,
    `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]`,
    `isExcludedFromWindowsMenu = true`, `hidesOnDeactivate = false`, `isReleasedWhenClosed = false`,
    `backgroundColor = .black`, `orderFrontRegardless()`; `setFrame(screen.frame, display: true)` bei Änderung.
  - Kein Log mit Namen; ein `Logger`-Eintrag „verbunden/getrennt“ mit Format ist erlaubt.
- [ ] **Step 2:** `FrontstageApp.body`, `WindowGroup(id: Self.mainWindowID)`: im vorhandenen `#if os(macOS)`-Block
  nach `.secondScreenEnvironment()` (dort steht heute `.frame(minWidth:minHeight:)`) ein
  `.onAppear { MacExternalDisplayController.shared.start() }` – `DebugLaunch` gibt es nur im Debug-Bau, deshalb
  `#if DEBUG` → nur starten, wenn `!DebugLaunch.fakeSecondScreen`; `#else` → immer starten. (`start()` ist
  idempotent, ein zweites Fenster ruft es erneut auf.)
- [ ] **Step 3:** `DebugLaunch.applyOnAppear()`: `fakeSecondScreen` auch unter macOS → `SecondScreenState.shared
  .displayConnected(aspectRatio: 16.0 / 9.0)`; Kopfkommentar „iPad tut so …“ → „iPad und Mac tun so …“.
- [ ] **Step 4:** `.\scripts\swift-parse.ps1` → 0 Fehler; Diff auf AppKit-Signaturen lesen (bei Zweifel Context7:
  `NSScreen`, `NSWindow.Level`, `CGDisplayIsInMirrorSet`).
- [ ] **Step 5:** Commit `feat(mac): Zweitbildschirm als eigenes Fenster`.

### Task 3: Bausteine der Leiste plattformneutral

Design-Takt: keiner

**Files:**
- Create: `Frontstage/SecondScreen/SecondScreenContent+Labels.swift` (ohne `#if`)
- Create: `Frontstage/SecondScreen/SecondScreenPreview.swift` (ohne `#if`)
- Modify: `Frontstage/SecondScreen/SmartboardBar.swift` (Hilfen und Vorschau heraus), `Frontstage/UI/DayView/ControlRoomView.swift`
  (Live-Bild nutzt `SecondScreenPreview`), `Frontstage/ClassScreen/ClassroomControls.swift` (`#if os(iOS)` entfernen)

**Interfaces:**
- Produces:
  - `extension SecondScreenContent { var titleKey: LocalizedStringKey; var titleResource: LocalizedStringResource;
    var shortTitleKey: LocalizedStringKey; var symbolName: String }` – unverändert aus `SmartboardBar.swift` verschoben.
  - `struct SecondScreenPreview: View { init(state: SecondScreenState) }` – rendert `SecondScreenRootView(state:)` auf
    einer virtuellen Breite und skaliert es aspect-fit in die angebotene Fläche (Format `state.screenAspectRatio`), Rand
    in der Hintergrundfarbe des Systems (iOS `secondarySystemBackground`, macOS `windowBackgroundColor`), Haarlinie.
    Ohne Punkt und ohne Form: Form, Punkt und Größe setzt der Aufrufer.
  - `ClassroomControls(compact:axis:)` auf beiden Plattformen.

- [ ] **Step 1:** Verschieben und `SecondScreenPreview` aus der Vorschau von `SmartboardBar` (aspect-fit, Teilplan 25)
  ableiten; `SmartboardBar.preview` und `ControlRoomView.liveImage` nutzen sie (Form, Punkt, Tipp-Aktion und
  VoiceOver-Texte bleiben beim Aufrufer). Das Live-Bild behält sein äußeres Erscheinungsbild (Teilplan 25, FR-11.5).
- [ ] **Step 2:** `ClassroomControls`: `#if os(iOS)`/`#endif` entfernen; jede iOS-only-API darin hinter `#if os(iOS)`
  (per Grep prüfen: `UIKit`, `UI[A-Z]`-Typen, `.topBarTrailing` u. Ä.). `HelpButton` (`Frontstage/Help/HelpButton.swift`)
  baut bereits für beide.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → 0 Fehler. iPad-Verhalten unverändert (Diff lesen: gleiche Werte, gleiche
  Modifier).
- [ ] **Step 4:** Commit `refactor: Vorschau und Knopf-Bausteine des Zweitbildschirms für beide Plattformen`.

### Task 4: Bedienung in der Glasspalte der Mac-Bühne

Design-Takt: Hauptstufe

**Files:**
- Create: `Frontstage/UI/MacOverview/SecondScreenPanel.swift` (`#if os(macOS)`)
- Modify: `Frontstage/UI/MacOverview/LessonStageView.swift` (Panel oben in `side`)

**Interfaces:**
- Consumes: Task 3 (`SecondScreenPreview`, Labels, `ClassroomControls`); `SecondScreenState`; `LessonRow`,
  `DayRowActions.open(_:_:)` und `.openBoard(_:)`; `SeatingPlanButton`.
- Produces: `struct SecondScreenPanel: View { init(row: LessonRow, actions: DayRowActions, showsSeatingPlan:
  Binding<Bool>) }`.

- [ ] **Step 1:** `SecondScreenPanel`:
  - `isConnected == false` → eine Zeile `secondScreen.disconnected` mit Symbol `tv.slash`, sonst nichts.
  - verbunden → Überschrift (vorhandener Schlüssel `controlRoom.classSees`, „Das sieht die Klasse“) mit grünem Punkt;
    `SecondScreenPreview` in voller Spaltenbreite, Radius 10, im Format des Bildschirms; darunter die Knöpfe Klasse
    (`select(.classScreen)`), Material (ist `content == .material` → `select(.material)`, sonst erstes Material der
    Stunde über `actions.open(row.materials[0], anchor)`; ohne Material gesperrt; `anchor` wie in
    `Frontstage/UI/DayView/MaterialTile.swift:24` und `:93`: `@State private var anchor = HandOffAnchor()` plus
    `.background(HandOffAnchorReader { resolved, _ in anchor = resolved })` am Knopf),
    Tafel (`actions.openBoard(row.lesson.key)`, bei Ausfall gesperrt, gewählt nur bei `content == .board &&
    boardLessonKey == row.lesson.key`), Sitzplan (nur wenn `state.availableModes` ihn enthält, sonst über den
    vorhandenen `SeatingPlanButton` wie bisher), Dunkel (`toggleDark()`, VoiceOver `.isToggle`); Symbol + kurzes Wort,
    VoiceOver liest den langen Titel; gewählt deckend wie in der Regieansicht. Bei knapper Breite (242 pt) zwei Reihen
    statt Abschneiden (`ViewThatFits` oder `LazyVGrid` mit fester Spaltenzahl).
  - darunter `ClassroomControls(compact: false, axis: .vertical)`.
  - Mac: `.help(...)` je Knopf mit dem langen Titel; Tastenkürzel keine (YAGNI).
- [ ] **Step 2:** `LessonStageView.side`: `SecondScreenPanel(row:actions:showsSeatingPlan: $showsSeatingPlan)` ganz
  oben, danach wie bisher Aktionen, Sitzplan, Leistungsnachweise.
- [ ] **Step 3:** Neue Texte (falls nötig) mit `python scripts/add_strings.py`; `.\scripts\swift-parse.ps1` → 0 Fehler.
- [ ] **Step 4:** Commit `feat(mac): Bedienung des Zweitbildschirms in der Stundenbühne (UI-29.2, FR-11.9)`.

### Task 5: Bildschirmfoto, Doku, ein CI-Lauf

Design-Takt: keiner

**Files:**
- Modify: `.github/workflows/ci.yml` (Schritt „Screenshots (macOS)“), `DESIGN.md` (`## Changes`),
  `docs/sessions/<Datum>.md`, `wiki/Fahrplan.md`

- [ ] **Step 1:** ci.yml: in der Mac-Schleife ein weiterer Eintrag `stageScreen` wie `stage` (Teilplan 24), zusätzlich
  `-FrontstageFakeSecondScreen YES` → Fotos `mac-light-stageScreen`, `mac-dark-stageScreen`. YAML laden und prüfen.
- [ ] **Step 2:** `DESIGN.md` › Changes: „UI-29.2 umgesetzt (Teilplan 26): …“ mit den gebauten Werten und den
  delegierten Entscheidungen (Fenster über Menüleiste, Wahl des Bildschirms, „Material“ öffnet die Anzeige).
  Sitzungsnotiz und Fahrplan nachziehen (Teilplan 26 gebaut, weiter mit Teilplan 27).
- [ ] **Step 3:** Abschluss-Review des Branches (Fokus Compilerfehler beider Plattformen, Review Focus oben); jede
  gemeldete Stelle selbst prüfen.
- [ ] **Step 4:** Ein CI-Lauf `gh workflow run ci.yml --ref feature/mac-zweitbildschirm`; bei Fehler erst Log und
  `TestResults.xcresult` lesen, beheben, dann ein neuer Lauf.
- [ ] **Step 5:** Fotos `mac-*-stage`, `mac-*-stageScreen`, `ipad-*-dayView`, `ipad-*-controlRoom` (unverändert?) Andreas
  zeigen; AK-117 bleibt Prüfung am Gerät (Mac mit Kabel-Bildschirm). PR und Merge nach Grün.
