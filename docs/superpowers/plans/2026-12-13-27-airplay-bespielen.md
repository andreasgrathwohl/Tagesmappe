# Teilplan 27 — AirPlay als Zweitbildschirm bespielen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Das Apple TV per AirPlay ist der Zweitbildschirm, und er wird aus der App heraus bespielt: Am iPad öffnen
Material und Tafel bei verbundenem Bildschirm **in** der Regieansicht und werden dort mit dem Stift beschrieben (Q-69);
am Mac erkennt die Stundenbühne eine AirPlay-Spiegelung und führt zu „Als separaten Bildschirm verwenden“.

**Architecture:** AirPlay ist technisch schon angebunden: am iPad über das Szenen-Zubehör
(`Frontstage/SecondScreen/SceneAccessoryRegistrar.swift`, `UISceneAccessory.externalNonInteractive`, iOS 27) und
`ExternalDisplaySceneDelegate`, am Mac nach Teilplan 26 über `MacExternalDisplayController` (`NSScreen`). Dieser Plan
ändert, **wo** Anzeige und Tafel bei verbundenem Bildschirm am iPad erscheinen (eingebettet in `ControlRoomView` statt
`fullScreenCover`), und ergänzt am Mac den Spiegelungs-Hinweis samt „So verbinden“ für den Mac. Anzeige und Tafel
schreiben schon heute live auf den Zweitbildschirm (`ViewerModel` → `SecondScreenState.openMaterial`/`updateDrawing`,
`BoardSession` → `setBoardLesson`); eingebettet ändert sich nur ihr Gastgeber.

**Tech Stack:** Swift 6, SwiftUI, UIKit/AppKit (iPadOS/macOS 26), PencilKit, Swift Testing; FrontstageCore.

**Spec:** `docs/PRD.md` › FR-11.8 (geändert 2026-12-13, Q-69), FR-11.9 (geändert 2026-12-13, AirPlay als Hauptweg),
FR-11.6, Q-28 (die App startet AirPlay nicht selbst), AK-118, AK-119. `DESIGN.md` › UI-30.3 (Stift im Live-Bild),
Q-69 (beantwortet 2026-12-13: Ja), UI-29.2.

**Voraussetzung:** Teilplan 24, 25 (auf `main`) und Teilplan 26 (`docs/superpowers/plans/2026-12-13-26-mac-zweitbildschirm.md`,
gebaut und gemergt). Branch: `feature/airplay-bespielen` von `main`.

## Decisions & rationale

- **Wunsch von Andreas (2026-12-13):** „im Grunde will ich AirPlay als Zweitbildschirm haben und diesen bespielen!“ –
  dazu Q-69 „ja“ (Stift im Live-Bild). AirPlay ist damit der Hauptweg; Kabel bleibt der Weg ohne Schulnetz (FR-11.6).
- **Die App startet AirPlay nicht selbst** (Q-28, FR-11.6): Es gibt keine öffentliche Schnittstelle, die die
  Bildschirmsynchronisierung aus einer App startet (iPad und Mac). `AVRoutePickerView` wählt nur Ziele für Audio und
  Video, nicht für den Bildschirm – verworfen. Die App führt deshalb mit „So verbinden“ hin und erkennt das Ergebnis.
- **iPad: Spiegelung wird zum eigenen Bild.** Mit dem Szenen-Zubehör bekommt die App bei AirPlay-Synchronisierung eine
  eigene, nicht bedienbare Szene (Apple-Doku „Presenting content on a connected display“, Context7: „an external
  display connected by cable or AirPlay“); das iPad zeigt dann die Regieansicht, das Apple TV den Klassenbildschirm.
  Am iPad ist dafür nichts zu bauen – nur zu prüfen (AK-116, AK-118 am Gerät).
- **Mac: Spiegelung erkennen** (delegiert): Ist der Bedienbildschirm Teil einer Spiegelung (`CGDisplayIsInMirrorSet`),
  gibt es keinen Zweitbildschirm (FR-11.9), aber die Stundenbühne sagt „Bildschirm wird gespiegelt“ und führt zu „Als
  separaten Bildschirm verwenden“ (macOS: Kontrollzentrum › Bildschirmsynchronisierung › Apple TV wählen, dann im selben
  Menü „Als separaten Bildschirm verwenden“). Die Entscheidung „gespiegelt / extern / keiner“ liegt im Kern
  (`ExternalDisplayChoice.status`), testbar unter Windows.
- **Einbetten statt Vollbild (UI-30.3, Q-69):** Bei `detailMode == .controlRoom` öffnet `viewerTarget` die Anzeige und
  `boardTarget` die Tafel in der linken Fläche der Regieansicht an der Stelle des Live-Bilds; rechts bleibt die Spalte
  (Restzeit, Timer, Arbeitsform, Sitzplan, Danach). „Fertig“ schließt und zeigt wieder das Live-Bild. Bei
  `detailMode == .stage` bleibt alles wie heute (`fullScreenCover` bzw. `boardPresentation`).
- **Form friert ein, solange Anzeige oder Tafel offen sind** (delegiert): Wird der Bildschirm getrennt, während
  eingebettet geschrieben wird, bleibt die Regieansicht stehen, bis „Fertig“; erst dann gilt die neue Form. Grund: Ein
  Wechsel des Gastgebers würde `ViewerView` neu aufbauen und nicht übernommene Striche gefährden. Umgekehrt (Verbinden,
  während die Anzeige als Vollbild offen ist) bleibt das Vollbild, bis „Fertig“.
- **Schließen über die Umgebung statt `dismiss`:** `ViewerView.closeAndDismiss()` (`Frontstage/Viewer/ViewerView.swift:662`),
  `PaidBoardCover` (`Frontstage/Board/PaidBoardCover.swift:18`) und `BoardScreen` (`Frontstage/Board/BoardScreen.swift:438`,
  `:445`) schließen heute mit `@Environment(\.dismiss)`; eingebettet gibt es nichts zu schließen. Neu ein
  Umgebungswert `@Entry var closePresentation: (() -> Void)?`; ist er gesetzt, rufen diese Stellen ihn statt `dismiss()`.
- **Mac-Anzeige bleibt ein Blatt** (UI-29.2): Q-69 gilt für die iPad-Regieansicht; am Mac wird nicht mit dem Stift
  geschrieben (`ViewerModel.canDraw` ist am Mac `false`).
- **Vorhanden vs. neu:** vorhanden `SceneAccessoryRegistrar`, `ExternalDisplaySceneDelegate`, `ConnectHowToView` (iOS,
  Texte `secondScreen.howTo.*`), `ControlRoomView` (Live-Bild `liveImage`, Tipp → `onOpenShownMaterial`),
  `DayView.viewerTarget`/`boardTarget`/`detailMode` (`Frontstage/UI/DayView/DayView.swift:134`, `:136`, `:558`),
  `ViewerView(linkID:)`, `PaidBoardCover(lessonKey:mirror:)`, `BoardTarget`; aus Teilplan 26 `ExternalDisplayChoice`,
  `DisplayCandidate`, `MacExternalDisplayController`, `SecondScreenPanel`. Neu: `ExternalDisplayStatus`,
  `SecondScreenState.isMirroring` + `setMirroring(_:)`, `closePresentation`, `MacConnectHowToView`.
- **CI:** ein Lauf am Ende (Task 5).

## Global Constraints

- iPadOS/macOS 26 (ADR-0007). iPad-Verhalten ohne Zweitbildschirm unverändert (Teilplan 25); Mac-Anzeige unverändert.
- Code-Sprache ADR-0009; Texte nur mit `python scripts/add_strings.py`; `Localizable.xcstrings` nie zeilenweise mergen.
- Keine Modelländerung. Neue Eigenschaft in `SecondScreenState` ist flüchtig (kein Datenformat).
- Auf dem Zweitbildschirm nie Bedienung (FR-6.2); Stiftstriche erscheinen dort sofort (FR-11.8).
- Datenhygiene: nur erfundene Beispiele (`9c`, `Vokabeln Unit 3.pdf`).
- Lokal prüfen: `.\scripts\swift-test.ps1`, `.\scripts\swift-parse.ps1`. CI nur in Task 5.

## Review Focus

1. **Trennen während eingebettet geschrieben wird:** Regieansicht bleibt bis „Fertig“, Striche gehen nicht verloren
   (`model.close()` läuft wie heute), danach Bühne. Task 3.
2. **Verbinden während die Anzeige als Vollbild offen ist:** Vollbild bleibt bis „Fertig“, danach Regieansicht. Task 3.
3. **Mac: Spiegelung mit eingebautem Bildschirm und Apple TV:** „Bildschirm wird gespiegelt“, kein Fenster, keine
   Bedienung; nach „separat“ Fenster auf dem Apple TV. Test der Entscheidung in Task 1, Anzeige in Task 4.
4. **Tafel bei Ausfall / Tafel einer anderen Stunde:** wie in der Regieansicht gesperrt bzw. nicht gewählt. Task 3.
5. **Schließen ohne Modell (Anzeige konnte nicht laden):** `closePresentation` wird auch auf diesem Weg gerufen
   (`guard let model else { … }`), kein Hängenbleiben in der eingebetteten Fläche. Task 2.

---

### Task 1: Spiegelung im Kern erkennen

Design-Takt: keiner

**Files:**
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/SecondScreen/ExternalDisplayChoice.swift` (Teilplan 26)
- Modify: `Packages/FrontstageCore/Tests/FrontstageCoreTests/SecondScreen/ExternalDisplayChoiceTests.swift`

**Interfaces:**
- Produces: `public enum ExternalDisplayStatus: Equatable, Sendable { case external(DisplayCandidate); case mirroring;
  case none }` und `ExternalDisplayChoice.status(of displays: [DisplayCandidate], controlDisplayID: UInt32?) ->
  ExternalDisplayStatus`. `pick(from:controlDisplayID:)` bleibt und liefert dasselbe wie `.external`.

- [ ] **Step 1: Tests:** gewählter externer → `.external(id 2)`; nur Bedienbildschirm mit `isMirrored: true` →
  `.mirroring`; Bedienbildschirm gespiegelt **und** ein weiterer nicht gespiegelter → `.external` (der eigene Bildschirm
  schlägt die Spiegelung); nur ein nicht gespiegelter → `.none`.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter ExternalDisplayChoice` → FAIL.
- [ ] **Step 3:** Implementieren: erst `pick`; ohne Treffer `.mirroring`, wenn irgendein Eintrag `isMirrored` ist, sonst
  `.none`.
- [ ] **Step 4:** `.\scripts\swift-test.ps1` → grün. Commit `feat(kern): Spiegelung am Mac erkennen`.

### Task 2: Schließen über die Umgebung

Design-Takt: keiner

**Files:**
- Create: `Frontstage/UI/Shared/ClosePresentation.swift` (`@Entry var closePresentation: (@MainActor () -> Void)?` in
  `extension EnvironmentValues`, ohne `#if`)
- Modify: `Frontstage/Viewer/ViewerView.swift` (`closeAndDismiss()`), `Frontstage/Board/PaidBoardCover.swift`,
  `Frontstage/Board/BoardScreen.swift`

**Interfaces:**
- Produces: `EnvironmentValues.closePresentation`. Ist er gesetzt, ersetzt er **jeden** `dismiss()`-Aufruf der drei
  Dateien (beide Zweige in `closeAndDismiss()`, „Fertig“ der Tafel, `BoardScreen` `:438`/`:445`).

- [ ] **Step 1:** Umsetzen; als kleine private Hilfe je Datei `private func finish() { if let closePresentation {
  closePresentation() } else { dismiss() } }`.
- [ ] **Step 2:** `.\scripts\swift-parse.ps1` → 0 Fehler. Ohne gesetzten Wert keine Verhaltensänderung (Diff lesen).
- [ ] **Step 3:** Commit `refactor: Anzeige und Tafel schließen über die Umgebung`.

### Task 3: Anzeige und Tafel in der Regieansicht (iPad)

Design-Takt: Hauptstufe

**Files:**
- Modify: `Frontstage/UI/DayView/DayView.swift`, `Frontstage/UI/DayView/ControlRoomView.swift`

**Interfaces:**
- Consumes: `closePresentation` (Task 2), `ViewerView(linkID:)`, `PaidBoardCover(lessonKey:mirror:)`, `BoardTarget`,
  `LessonDetailMode`.
- Produces: `ControlRoomView` bekommt `embedded: ControlRoomEmbedded?` mit `enum ControlRoomEmbedded { case
  viewer(UUID); case board(BoardTarget) }` und `onCloseEmbedded: () -> Void`.

- [ ] **Step 1: Form einfrieren.** In `DayView` eine `@State private var frozenMode: LessonDetailMode?`: beim Öffnen von
  Anzeige oder Tafel den aktuellen `detailMode` merken, beim Schließen auf `nil`; die wirksame Form ist
  `frozenMode ?? detailMode` (Review Focus 1, 2).
- [ ] **Step 2: Gastgeber wählen.** Wirksame Form `.controlRoom` → `fullScreenCover(item: $viewerTarget)` und
  `boardPresentation($boardTarget)` bekommen keine Ziele (Bindung, die bei dieser Form `nil` liefert), stattdessen reicht
  `DayView` `embedded` an `ControlRoomView`. Wirksame Form `.stage` → wie heute.
- [ ] **Step 3: Einbetten.** `ControlRoomView` zeigt bei `embedded != nil` an der Stelle von `liveImage` die Anzeige
  bzw. Tafel in der Fläche (gleicher Radius, gleiche Größe), mit `.environment(\.closePresentation) { onCloseEmbedded() }`;
  Überschrift „Das sieht die Klasse“ bleibt mit grünem Punkt. Die dunkle Fläche gilt nicht für die eingebettete Ansicht
  (sie behält ihr Erscheinungsbild, wie das Live-Bild in Teilplan 25). Der Hinweis `controlRoom.tapToWrite` passt jetzt
  wörtlich.
- [ ] **Step 4:** `.\scripts\swift-parse.ps1` → 0 Fehler. Commit `feat(ipad): Material und Tafel in der Regieansicht (UI-30.3, Q-69)`.

### Task 4: Mac – Spiegelung melden und „So verbinden“

Design-Takt: Hauptstufe

**Files:**
- Modify: `Frontstage/SecondScreen/SecondScreenState.swift` (`private(set) var isMirroring = false`,
  `func setMirroring(_ mirroring: Bool)`), `Frontstage/SecondScreen/MacExternalDisplayController.swift` (nutzt
  `ExternalDisplayChoice.status`, setzt `setMirroring`), `Frontstage/UI/MacOverview/SecondScreenPanel.swift`
- Create: `Frontstage/SecondScreen/MacConnectHowToView.swift` (`#if os(macOS)`)

**Interfaces:**
- Consumes: `ExternalDisplayChoice.status(of:controlDisplayID:)` (Task 1).
- Produces: `MacConnectHowToView` (Popover-Inhalt).

- [ ] **Step 1:** Controller: `.external` wie Teilplan 26; `.mirroring` → kein Fenster, `displayDisconnected()` falls
  verbunden, `setMirroring(true)`; `.none` → `setMirroring(false)` und getrennt.
- [ ] **Step 2:** `SecondScreenPanel` ohne Verbindung: bei `isMirroring` die Zeile „Bildschirm wird gespiegelt“ (Symbol
  `rectangle.on.rectangle`), sonst wie bisher `secondScreen.disconnected`; darunter ein Knopf `secondScreen.howTo`
  („So verbinden“), der `MacConnectHowToView` als Popover zeigt.
- [ ] **Step 3:** `MacConnectHowToView`: Überschrift `secondScreen.howTo.title`; Abschnitt „Per AirPlay“
  (`secondScreen.howTo.airplay`) mit drei neuen Schritten für den Mac: „Im Kontrollzentrum oben rechts
  „Bildschirmsynchronisierung“ wählen.“, „Das Apple TV des Raums wählen.“, „Im selben Menü „Als separaten Bildschirm
  verwenden“ wählen.“; Abschnitt „Per Kabel“ (`secondScreen.howTo.cable`) mit eigenem Mac-Text „Adapter (USB-C auf
  HDMI) anstecken – fertig. Das geht auch, wenn das Schulnetz ausfällt.“; Schluss `secondScreen.howTo.autoDetect`.
  Neue Schlüssel `secondScreen.mirroring`, `secondScreen.howTo.mac.step1` … `step3`, `secondScreen.howTo.mac.cableText`
  mit `python scripts/add_strings.py`.
- [ ] **Step 4:** `.\scripts\swift-parse.ps1` → 0 Fehler. Commit `feat(mac): AirPlay-Spiegelung erkennen und zum separaten Bildschirm führen`.

### Task 5: Doku, Abschluss-Review, ein CI-Lauf

Design-Takt: keiner

**Files:**
- Modify: `DESIGN.md` (`## Changes`: UI-30.3 umgesetzt – Material und Tafel in der Regieansicht, Form friert ein;
  UI-29.2 – Spiegelungs-Hinweis und „So verbinden“ am Mac), `docs/sessions/<Datum>.md`, `wiki/Fahrplan.md`

- [ ] **Step 1:** Doku nachziehen (Rückfluss, CLAUDE.md).
- [ ] **Step 2:** Abschluss-Review des Branches (Compiler beider Plattformen, Review Focus); jede Stelle selbst prüfen.
- [ ] **Step 3:** Ein CI-Lauf `gh workflow run ci.yml --ref feature/airplay-bespielen`; bei Fehler erst Log und
  `TestResults.xcresult`, dann ein neuer Lauf.
- [ ] **Step 4:** Fotos zeigen; AK-118 (iPad mit Apple TV) und AK-119 (Mac mit Apple TV) sind Prüfungen am Gerät –
  das Apple TV lässt sich im CI nicht nachbilden. PR und Merge nach Grün.
