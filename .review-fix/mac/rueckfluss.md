# Rückfluss Fix-Bereich „mac“ (Mac-Übersicht, Mac-Vorbereiten)

## Verhaltensänderungen → nachzuziehende Dokumentstellen

- **FR-4.1 / UI-29.1 („Noch offen“):** Jede offene Stunde in „Noch offen“ ist anklickbar und öffnet ihre
  **Stundenbühne** (wie die Zeilen in „Heute“); der Knopf „In der Woche öffnen“ bleibt und wechselt nach Vorbereiten.
  FR-4.1 sagt „ein Klick auf eine offene Stunde öffnet sie in Vorbereiten“ – das ist so **noch nicht** erfüllt (siehe
  Vorlage unten). Entweder FR-4.1 auf „öffnet sie als Stundenbühne“ ändern oder den Sprung nach Vorbereiten bauen.
- **UI-29.1 (Arbeitszeit · diese Woche):** Die Summe zählt jetzt Montag bis Sonntag (wie Widget, Snapshot und Bereich
  Arbeitszeit). Balken: Montag bis Freitag, dazu Samstag/Sonntag, wenn der Stundenplan dort Unterricht hat oder an dem
  Tag Zeit erfasst ist. Text in UI-29.1 („Balken Mo–Fr“) nachziehen.
- **UI-29.1 / UI-29.2 / UI-12 („Am Smartboard“):** Übersicht („Jetzt“-Materialien) und Stundenbühne (Material, Tafel)
  markieren jetzt, was am Klassenbildschirm steht – wie die iPad-Tagesansicht (`SecondScreenState.shownMaterialLinkID`,
  `isBoardShown` + `boardLessonKey`). Paritätstabelle „Markierung Am Smartboard: Mac nein“ → ja.
- **UI-29.2 / FR-11.1 (Bühne):** Das Feld `toPrepare` heißt auf der Mac-Bühne „Bereitlegen“ (Schlüssel
  `lesson.toPrepare` wiederverwendet). Der Schlüssel `stage.hint` („Hinweis“) wird im Code nicht mehr benutzt – die
  Integration kann ihn aus dem Katalog entfernen. UI-29.2/FR-4.2 sagen noch „Hinweis“ → „Bereitlegen“.
- **UI-29.2 (Zeitstrahl):** Überschneiden sich Stunden (Ausfall + Vertretung), behält jede Spur die volle Blockhöhe
  (44 pt); der Zeitstrahl wird dafür höher statt die Spuren zu stauchen. Ausgefallene Blöcke tragen zusätzlich das
  Symbol der Aussage „fällt aus“ (`xmark.circle`, Signalfarbe nur im Symbol, UI-11). Gilt auch am iPad (Teilplan 25).
- **UI-29.1 / UI-29.3 / UI-11 (Ausfall, „läuft jetzt“):** Übersicht „Heute“ und Karten des Wochenrasters zeigen bei
  Ausfall das Symbol „fällt aus“; VoiceOver sagt „fällt aus“ bzw. „läuft jetzt“ (vorhandene Schlüssel
  `macOverview.timeline.cancelled.accessibility`, `dayView.now.accessibility`).
- **UI-29.3 / FR-3.6 (Karte im Wochenraster):** Die Karte zeigt das Thema, sonst das geplante Thema aus dem Jahresplan;
  ohne Material steht unter „Material fehlt“ einzeilig das Thema. Klasse · Fach als Tooltip.
- **UI-26.1 / Q-65 (⌘←/⌘→ im Vorbereiten):** Solange eine Stunde geöffnet ist, veröffentlicht das Wochenraster das
  Blättern nicht mehr; „Woche zurück/vor/Diese Woche“ sind dann im Menü ausgegraut. Damit schließt ⌘← in einem Feld
  der Stunde die Stunde nicht mehr. Q-65 selbst (Kürzel-Konflikt in der Wochenansicht ohne offene Stunde) bleibt offen.
  UI-26.1 um diesen Satz ergänzen.
- **FR-8 / UI-29.3 (Kontextmenü Wochenraster):** „Ausfall aufheben“ erscheint nur noch für eigene (manuelle) Ausfälle,
  wie in Tagesansicht und Bühne. Das iPad-Gegenstück `PreparationView.swift:261` (fremder Bereich) prüft die Herkunft
  noch nicht – dort gleich nachziehen.
- **UI-29.3 / FR-4.3 / FR-3.6 (Materialregal):** Ordnerfreigaben zeigen Unterordner; ein Klick öffnet sie, „‹ Name“
  führt zurück, der Pfad oben zeigt „Freigabe › Ordner › Unterordner“ (wie OneDrive). Neu: Kontextmenü „Zuordnen …“
  an jeder Datei (Ordner und OneDrive) mit den stattfindenden Stunden der angezeigten Woche – Zuordnen ohne Ziehen.
  Dateinamen als Tooltip. Hilfetext `help.preparation.body` (Mac) kann das Kontextmenü nennen.
- **ARCHITECTURE (Bereich Mac-Oberfläche / Ablage):** `MaterialShelfListing` (neu, `Frontstage/UI/MacPreparation`)
  liest eine Ebene einer Freigabe selbst (Bookmark mit `.withSecurityScope` auflösen, Zugriff nur während des
  Auflistens), weil `StorageService.files(in:)` nur die oberste Ebene liefert. Erneuern eines veralteten Bookmarks
  bleibt bei `FolderGrantStore`. Sinnvoller Nachzug im Bereich Storage: `StorageService.files(in:subpath:)` anbieten
  und `MaterialShelfListing` dann darauf umstellen.

## Delegierte Entscheidungen (two-way)

- **„Noch offen“ öffnet die Stundenbühne** (delegiert, Vorgabe des Auftrags: vorhandene Navigation nutzen). Verworfen:
  Sprung nach Vorbereiten mit Woche und geöffneter Stunde – braucht eine neue Übergabe über `RootView` (fremder
  Bereich) und Änderungen an `PreparationViewModel`; ohne Mac-Build nicht sicher. Kosten: Auf der Bühne lässt sich kein
  Material hinzufügen; dafür bleibt der Knopf „In der Woche öffnen“.
- **Wochensumme Mo–So statt „Tage des Stundenplans“** (delegiert). Der Auftrag nannte „die Tage, die der Stundenplan
  hat“; gewählt ist die ganze Woche, weil Widget, Snapshot und Bereich Arbeitszeit Mo–So zählen und Arbeit am
  Wochenende (Korrektur am Samstag) auch ohne Samstagsunterricht zählt. Die Balken folgen dem Stundenplan plus Tagen
  mit erfasster Zeit, damit kein gezählter Wert ohne Balken bleibt. Verworfen: Summe nur über Stundenplan-Tage
  (wiche weiter vom Widget ab).
- **Zeitstrahl: volle Blockhöhe je Spur** (delegiert). Verworfen: Mindesthöhe 28 pt je Spur am Mac (wäre am iPad unter
  44 pt und bräuchte eine Plattformweiche).
- **Ausfall-Symbol `xmark.circle` mit `style.cancellationSymbol`** (delegiert): vorhandener Baustein der Aussage
  „fällt aus“ (`LessonStatement.cancellation`, UI-11), keine neue Farbe.
- **Menü-Blättern im Vorbereiten bei offener Stunde ausgegraut** (delegiert). Verworfen: Blättern zulassen und die
  Stunde offen lassen (das Detail gehörte dann nicht mehr zur angezeigten Woche); Blättern in den Closures still
  verschlucken (Menü fängt ⌘← dann weiter ab).
- **Zuordnen ohne Ziehen als Kontextmenü mit Untermenü der Wochenstunden** (delegiert). Verworfen: `AssignLessonSheet`
  (erwartet eine vorhandene Zuordnung `MaterialLinkItem`, nicht eine neue Datei). Kosten: Mit reiner Tastatur (ohne
  VoiceOver) sind die Regalzeilen weiterhin nicht fokussierbar – siehe Vorlage.
- **Regal-Unterordner in eigener Datei statt Änderung an `StorageService`** (Vorgabe des Auftrags).

## Vorlagen (nicht gebaut)

- **Sprung „offene Stunde → Vorbereiten“ (FR-4.1):** Umgebungswert `openInPreparation: (LessonKey) -> Void` neben
  `showPreparation` (definiert in `OverviewView.swift`), gesetzt in `RootView` (wechselt Bereich und legt eine
  Anfrage ab), `WeekGridView` übernimmt sie beim Erscheinen: `model.showWeek(containing:)` und `path = [key]`.
- **Übersicht scrollt nicht bei kleiner Fensterhöhe (HIG-Mac 19):** Ein `ScrollView` um den `GeometryReader` ändert
  die Höhenvorgabe (Kacheln mit `maxHeight: .infinity` bekämen ihre Wunschhöhe statt die Fläche zu füllen) – das ist
  ein Umbau des Layouts. Vorschlag: `ViewThatFits(in: .vertical)` mit der jetzigen Ansicht und einer scrollenden
  Variante mit fester Mindesthöhe der Kacheln; am Gerät bei 560 pt prüfen.
- **Kontrast der Deckkraft-Grautöne (HIG-Mac 11):** `MaterialShelfView` (Tipp 0,7, Pfad 0,7, Verwendung 0,6, Hinweis
  0,8), `WeekGridView` Kopf „Leistungsnachweise“ 0,7, `OverviewView` Kopfzeilen 0,7. Das sind Rangmittel ohne
  Zustandsbedeutung (Kopfzeilen tragen zusätzlich Großschrift, halbfett, Header-Merkmal; die Verwendung steht als
  zweite Zeile). Der Kontrast (4,45:1 bzw. 4,20:1 im hellen Modus) ist eine Gestaltungsfrage → `/design:design-runde`
  (UI-28.7 „kein Grau als Rangmittel“).
- **Glas auf Inhalt (HIG-Mac 12), Fachton Petrol = Akzent (HIG-Mac 22):** Gestaltungsbeschluss UI-29.2/29.3 →
  Runde.
- **Wochenraster bei Mindestfenstergröße zu schmal (Mac-Parität 6, HIG-Mac 3):** Mindestgröße liegt in
  `FrontstageApp.swift` (fremder Bereich); Regal ausblendbar machen oder waagerecht scrollen ist ein Umbau. Hier nur
  Tooltip an den Karten ergänzt.
- **Stunde als Inspector statt geschobener Seite (HIG-Mac 14), Hover-Rückmeldung an Karten/Zeilen (HIG-Mac 20):**
  Struktur- bzw. flächendeckende Änderung.
- **Regalzeilen für Full Keyboard Access fokussierbar machen** (ergänzt HIG-Mac 4): z. B. `List` mit Auswahl und
  `contextMenu(forSelectionType:)`.

## Geprüft ohne Änderung

- **`SecondScreenPanel` Sitzplan-Knopf (Auftrag Punkt 11):** `availableModes` enthält `.seatingPlan`, sobald ein
  Sitzplan bestätigt gezeigt wurde (`showSeatingPlanConfirmed`), bis er geschlossen wird (Kern-Tests
  `SecondScreenSelectionTests`). Schaltet der andere Worker den Sitzplan-Knopf im Blatt frei, erscheint der Modus im
  Panel stimmig. Kein eigener Fehler.
