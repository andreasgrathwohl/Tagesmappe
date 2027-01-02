# Links an der Stunde, Videolinks und Streams Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ein eingefügter Link steht wie Material an der Stunde; führt er auf ein Video oder einen Stream, spielt Frontstage ihn samt
Ausschnitten, das Smartboard zeigt nur das Bild.

**Architecture:** Links sind eine eigene Datensatzart (`WebLinkRecord`, ADR-0030 E3, Schema V8). In der Oberfläche reisen sie als
`MaterialLinkItem` mit gesetztem `webLink`; so gelten Reihenfolge, Zähler, Weiterreichen und Übernehmen ohne zweiten Weg. Abgespielt
wird mit dem vorhandenen `VideoPlaybackModel`, das statt einer Datei auch eine Adresse nimmt.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, AVFoundation; Kern nur Foundation; Tests mit Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-30-video-websites-zeigen-design.md`, Teil 2 (angenommen 2026-12-30), ohne den YouTube-Player.

## Global Constraints

- iPad und Mac ab Version 26; nicht am iPhone (ADR-0025). Bezeichner englisch, Kommentare und Oberfläche deutsch (ADR-0009).
- Datenformat nur additiv (ADR-0020); alle Felder mit Vorgabewert oder optional (ADR-0002); V7 wird eingefroren.
- NFR-2: Nichts läuft über unseren Server. Adressen und Titel nie in Logs. Kein Herunterladen.
- Nur `https`; `http` wird beim Einfügen gehoben.
- Höchstens ein CI-Lauf, am Ende; vorher `scripts/swift-parse.ps1` und Durchsicht.

## Entscheidungen und Gründe

- **YouTube-Player nicht in diesem Plan.** Q-108 ist geprüft (`docs/research/2027-01-02-youtube-regeln.md`): Die Abfrage „für Kinder“
  gilt für jede App und braucht ein Google-Projekt. Das entscheidet Andreas. Bis dahin öffnet ein YouTube-Link außerhalb der App.
- **Websites** öffnen bis Plan 39 im Browser. So ist der Link schon heute Material.
- **Art nicht gespeichert,** sondern aus der Adresse bestimmt, wie bei „Video“ (ADR-0030 E2): Neue Arten brauchen kein neues Feld.
- **Gemeinsame Reihenfolge** von Dateien und Links über `position`. Verworfen: Links immer hinten, weil die Lehrkraft die Reihenfolge
  der Stunde plant.
- **Was als Video gilt:** Endung `mp4`, `m4v`, `mov`, `m3u8`. Verworfen: jede Adresse vorab abfragen – das schickte beim Einfügen
  ungefragt Daten an fremde Server.
- **Live-Streams** haben kein Ende und damit keine Ausschnitte; die App sagt, dass sie nicht gehen.
- **Kein Zusammenführen doppelter Links:** Derselbe Link auf zwei Geräten bleibt doppelt stehen und lässt sich entfernen. Automatisches
  Löschen könnte Ausschnitte verlieren.

## Review Focus

1. Kein Netz: „nicht erreichbar“ statt „Format unbekannt“, und es öffnet sich keine andere App.
2. Stunde mit Dateien und Links: Umordnen, Weiterreichen und Übernehmen behalten die gemeinsame Reihenfolge.
3. Stunde nur mit Link fällt aus dem Stundenplan: Der Link erscheint unter „Material ohne Stunde“.
4. Link ohne `https://` oder mit Leerraum aus der Zwischenablage: wird angenommen. `javascript:` und `file:` nicht.
5. Ältere App-Version am selben Datenort: sieht den Link nicht und löscht ihn nicht.

---

### Task 1: Kern – Link erkennen, Datensatz im Datenordner

**Files:** Create `Packages/FrontstageCore/Sources/FrontstageCore/Web/WebLink.swift`, `DataFolder/WebLinkPayload.swift`; Modify
`DataFolder/SyncModel.swift`, `DataFolder/RecordPayload.swift`; Test `WebLinkTests.swift`, `DataFolder/WebLinkRecordFormatTests.swift`.

**Interfaces – Produces:** `enum WebLinkKind { video, youTube, website }`; `struct WebLink { url: URL; title: String; kind; displayName }`;
`enum WebAddress { static func url(from: String) -> URL?; static func kind(of: URL) -> WebLinkKind; static func youTubeVideoID(_: URL) -> String? }`;
`WebLinkPayload`; `SyncModel.webLink = "WebLink"` (hinten angehängt).

- [ ] Tests, rot, umsetzen, grün, Commit.

### Task 2: Daten – Schema V8, Speicher, Datenordner

**Files:** Create `Frontstage/Data/FrontstageSchemaV7.swift`, `Records/WebLinkRecord.swift`, `DataStore+WebLinks.swift`; Modify
`FrontstageSchema.swift`, `ModelContainerFactory.swift`, `Sealing/*`, `Folder/RecordCodec.swift`, `DataStore+MaterialLinks.swift`;
Test `RecordSchemaTests`, `RecordCodecTests`, neu `DataStoreWebLinkTests`.

**Interfaces – Produces:** `DataStore.addWebLink(_ link: WebLink, to: LessonKey) throws -> WebLinkRecord`, `updateWebLink(_:id:)`,
`webLink(id:)`, `webLinks(for:)`.

- [ ] Tests: V7 → V8 behält Zuordnungen; gemeinsame Reihenfolge; Übernehmen, Weiterreichen; Hin- und Rückweg im Datenordner.

### Task 3: Oberfläche – Link einfügen, Kachel, Öffnen

**Files:** Create `Frontstage/UI/Shared/WebLinkSheet.swift`; Modify `PreparationStore.swift`, `LessonActions.swift`, `MaterialAdding.swift`,
`MaterialTile.swift`, `LessonDetailView.swift`, `DayViewModel.swift`, `DayView.swift`, `MaterialOpenAction.swift` (neu `.browse(URL)`).

### Task 4: Abspielen aus dem Netz

**Files:** Create `Frontstage/Video/VideoSource.swift`; Modify `VideoPlaybackModel.swift`, `VideoViewer.swift`, `VideoClipsEditor.swift`,
`ViewerView.swift`; Test `VideoPlaybackModelTests.swift`.

### Task 5: Dokumente, ein CI-Lauf, PR
