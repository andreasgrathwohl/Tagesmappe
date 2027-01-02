# Plan 41: Dateien aus dem Finder wie aus dem Regal, Vorbereitung verschieben

**Ziel:** (1) Eine Datei aus dem Finder, die im eigenen OneDrive liegt, wird genauso verknüpft wie aus dem Regal. (2) Die Vorbereitung einer Stunde
lässt sich auf eine andere Stunde ziehen.

**Anlass:** Rückmeldungen BPKXSJ9R (Problem) und 7HJN6A6Z (Idee) zu 0.1.15.

**Rahmen:** Branch `feature/rueckmeldungen-0116`, aufgesetzt auf `feature/video-ton`. Keine Änderung am Datenformat oder an der Schemaversion. Kein
CI-Lauf aus diesem Plan heraus.

**Design-Takt:** Hauptstufe. Bausteine aus dem Bestand (Karte, Kontextmenü, Blatt wie `AssignLessonSheet`, Hinweis `WorkTimeUndoBanner`); Beschluss UI-57.

## Ursache zu BPKXSJ9R

`LessonActions.assign(fileURLs:to:)` fragt nur `MaterialStorage.reference(forPickedFile:)`, also `MaterialResolver` mit den Ordnerfreigaben. Ergebnis ist
ein Verweis über die Freigabe ohne OneDrive-Kennung oder, ohne passende Freigabe, der Hinweis „außerhalb freigegebener Ordner“. Das Regal nimmt für
OneDrive dagegen `OneDriveEntry.directReference` (ADR-0022) mit Kennung und Laufwerk.

## Entschieden (umkehrbar, delegiert)

Finder (FR-3.9):

- Der Pfad hinter `Library/CloudStorage/OneDrive-…` nennt Ordner und Namen ab der OneDrive-Wurzel. Die App liest diesen Ordner über Graph und nimmt die
  Datei nur, wenn Name (NFC, dann ohne Groß-/Kleinschreibung), Art des Kontos (privat oder Schule) und Größe oder Änderungszeit passen. Die Änderungszeit
  zählt mit, weil SharePoint Office-Dateien beim Hochladen verändert und die Größe dann abweicht.
- Passt etwas nicht, ist niemand angemeldet, fehlt das Netz oder dauert es länger als 10 s: der bisherige Weg über die Freigabe. Verworfen: Suche nach dem
  Namen in ganz OneDrive (kann die falsche Datei treffen).
- Liegt die Datei in OneDrive **und** in einer Freigabe, gewinnt OneDrive: Das wollte die Rückmeldung, und der Verweis gilt auf jedem Gerät. Steht dieselbe
  Datei schon über die Freigabe an der Stunde, bleibt es bei dieser Zuordnung.
- Gilt auch für die Dateiauswahl und die Lösung. Neu verknüpfen bleibt zuerst auf dem bisherigen Weg, weil Notizen nicht zwischen Freigabe und OneDrive
  wandern. Vorhandene Zuordnungen werden nicht umgestellt.

Verschieben (FR-8.1):

- Mit wandern: Dateien und Links in gemeinsamer Reihenfolge, Lösungen, Ausschnitte, Stiftnotizen, Stundenangaben, Tafelseiten. Es bleiben: Stundenplan,
  Ausfall, Jahresplan.
- Zielstunde schon vorbereitet: beide Vorbereitungen **tauschen**. Verworfen: zusammenlegen (Themen und Tafelbilder liefen ineinander und ließen sich
  nicht mehr trennen), überschreiben (Verlust), ablehnen (dann hilft Ziehen gerade beim Umplanen nicht).
- Andere Klasse oder anderes Fach ist erlaubt; der Hinweis nennt beide Stunden. Ausgefallene oder nicht mehr vorhandene Zielstunde: abgelehnt.
- Keine Rückfrage, weil alles umkehrbar ist: Hinweis mit „Rückgängig“ und am Mac ⌘Z. Was nach dem Verschieben geändert wurde, bleibt beim Rückgängigmachen
  stehen.
- Ohne Ziehen: „Vorbereitung verschieben …“ im Kontextmenü (Mac und iPad), in den Einzelheiten der Stunde und als VoiceOver-Aktion der Karte.
- Ziehen nur am Mac. Am iPad gibt es kein Wochenraster; in der Liste lägen Ziehen und die Auswahl der Zeile auf derselben Geste. Dort der Weg über das Menü.

## Dateien

| Teil | Neu | Geändert |
|---|---|---|
| Kern | `Storage/OneDrive/PickedOneDriveFile.swift`, `Lessons/PreparationMoveRule.swift`, Tests dazu | `OneDriveEntry.swift` (Kontoart, Änderungszeit) |
| Ablage | `Storage/StorageService+PickedFile.swift` | `DirectOneDriveClient.select`, `MaterialStorage`, `LessonActions.assign/relink`, `SolutionPicking`, `DayView.relink`, `MaterialShelfView.usageText` |
| Daten | `Data/DataStore+PreparationMove.swift` | `DataStore+LessonData.swift` (Schreiben ohne Speichern), `PreparationStore` |
| Oberfläche | `UI/Preparation/PreparationMoveModel.swift`, `UI/Preparation/PreparationMoveSheet.swift` | `MaterialDrop`, `WeekGridView`, `PreparationView`, `LessonDetailView`, `PreparationViewModel` |

## Schritte

- [x] Kern: Tests, dann Abgleich und Regeln
- [x] Ablage: Finder-Datei zu OneDrive-Verweis, alle Annahmestellen darauf umstellen, Tests
- [x] Daten: Verschieben, Tauschen, Rückgängig in je einem Speichervorgang; Test mit Datei und Link
- [x] Oberfläche und Texte; Vorladetext „Keine Dateien zugeordnet“
- [x] Dokumente: PRD, Architektur, DESIGN, Prüfliste, Sitzungsnotiz, Wiki, Hilfe
- [x] Kern-Tests, Syntaxprüfung, Diff auf Typ- und Isolationsfehler lesen
- [ ] Ein CI-Lauf auf macOS (gemeinsam mit den übrigen Branches)
