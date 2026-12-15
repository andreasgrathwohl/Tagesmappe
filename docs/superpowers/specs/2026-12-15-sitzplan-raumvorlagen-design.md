# Sitzplan: Raumvorlagen und echte Tische — Design

Stand 2026-12-15. Wunsch von Andreas: „selbst definierte Sitzplan-Muster … Tische im U … oder einfach frei definiert.
Aktuell gibt es 4 Reihen fest. Das muss definierbar sein.“

## Absicht

Klassenräume sind verschieden aufgebaut. Die Lehrkraft soll den Raumaufbau eines Sitzplans in wenigen Tipps so anlegen,
wie der Raum wirklich steht, und die Sitzregeln („nicht nebeneinander“, „vorne“, „Einzelplatz“) sollen in diesem
Aufbau stimmen. Heute beginnt jeder Sitzplan mit vier Reihen Doppeltischen (`SeatingEditorModel.defaultLayoutText`).
Andere Aufbauten lassen sich nur Zelle für Zelle zeichnen, und „neben“ gilt nur waagerecht: An den Seiten eines U ist
niemand Nachbar, „vorne“ ist nur die erste Reihe.

## Ziele

- **Vorlagen** im Modus „Aufbau“ des Editors, jeweils mit einstellbaren Zahlen:
  - **Reihen:** Anzahl Reihen, Tische je Reihe.
  - **U-Form:** Tische hinten, Tische je Seite.
  - **U mit Tischen im U:** wie U-Form, dazu Reihen innen und Tische je Innenreihe.
  - **Gruppen:** Anzahl Gruppen, Plätze je Gruppe (4 oder 6).
- **Tischart** für den ganzen Aufbau: Einzeltisch oder Doppeltisch (bei Gruppen ohne Bedeutung, die Gruppe ist der Tisch).
- An den Seiten des U stehen die Tische längs (senkrecht im Raster). Sonst wird nichts gedreht.
- Nach dem Übernehmen einer Vorlage lassen sich Plätze wie heute an- und ausschalten („frei definiert“).
- **Tische sind echte Einheiten:** Sie bestimmen „neben“, werden als zusammenhängende Fläche gezeichnet (Editor,
  Blatt in der Stunde, Klassenbildschirm, Sicht der Klasse).
- **iPad und Mac** bearbeiten gleich. Der Editor (`SeatingEditorView`) ist schon plattformübergreifend
  (`#if os(macOS)` für Esc, Inspector); erreichbar über „Einrichten › Klassen“ › Klasse › Sitzplan auf beiden.

## Nicht-Ziele

- Kein freies Ziehen oder Drehen von Tischen, keine schrägen Tische (Andreas: „drehbar muss nicht sein“).
- Kein Raum als eigener Datensatz; der Aufbau bleibt Teil des Sitzplans (FR-22.2).
- Kein Werkzeug „Tische verbinden/trennen“ von Hand. Wer andere Tische braucht, wählt eine Vorlage und schaltet Plätze.
- Keine größeren Raster: 10 Reihen × 14 Spalten bleiben (`SeatingLayout.maxRows/maxColumns`). Grund: Ältere
  App-Versionen lehnen größere Raster in `init?(text:)` ab und verlören den Plan (ADR-0020).
- Klassenliste ins nächste Schuljahr mitnehmen (Rest von FR-22.8) bleibt [Later].

## Anti-Ziele (wäre ein Fehlschlag, auch wenn es technisch läuft)

- Bestehende Sitzpläne ändern ihr Verhalten (andere Nachbarn, anderes „vorne“), ohne dass die Lehrkraft etwas tut.
- Eine ältere App-Version auf dem zweiten Gerät kann einen neuen Plan nicht mehr öffnen.
- Eine Vorlage überschreibt eine bestehende Belegung ohne Rückfrage.
- Namen erscheinen irgendwo außerhalb der bisherigen Orte (FR-22.7, ADR-0021).

## Vorgaben

- Datenformat nur additiv (ADR-0020): `layoutText` bleibt unverändert gültig und wird weiter geschrieben; neue Angaben
  in **neuen optionalen Feldern auf oberster Ebene** von `SeatingPlanPayload`
  (`Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/SeatingPayloads.swift`) und als optionale Eigenschaften
  von `SeatingPlanRecord` (`Frontstage/Data/Records/SeatingPlanRecord.swift`), neue Schema-Version V5 mit
  `MigrationStage.lightweight` in `Frontstage/Data/FrontstageSchema.swift`; Regeln der iCloud-Spiegelung (ADR-0002).
- Glossar zuerst (ADR-0009): neue Begriffe „Vorlage“, „Tischart“, „Einzeltisch“, „Doppeltisch“, „Gruppentisch“ mit
  Spalte „Im Code“, bevor Code entsteht; „Tisch“, „neben“, „vorne“ bekommen den neuen Wortlaut.
- Neue Texte nur über `python scripts/add_strings.py`.
- Kernlogik in `Packages/FrontstageCore` (lokal testbar mit `scripts/swift-test.ps1`), App-Teil nur Oberfläche.
- Höchstens ein CI-Lauf für den ganzen Teilplan.

## Ansätze

1. **Raster mit Tischen und Vorlagen (gewählt).** Das bestehende Raster bleibt, dazu je Platz die Zugehörigkeit zu
   einem Tisch mit Ausrichtung. Vorlagen erzeugen Raster plus Tische. Sitzregeln, Generator, Klassenbildschirm und
   Sync bleiben in ihrer Form; nur `neighbors`, `tables` und „vorne“ werden aus den Tischen bestimmt.
2. **Freie Platzierung mit Koordinaten.** Tische frei ziehen, „neben“ über Abstand. Verworfen: eigenes Raummodell,
   Zieh-Editor für zwei Plattformen, neue Darstellung am Klassenbildschirm; Drehen wurde ausdrücklich nicht gebraucht.
3. **Nur Vorlagen, die heutige Raster erzeugen, ohne Tischmodell.** Billigster Weg. Verworfen: An den Seiten des U
   gäbe es weiter keine Nachbarn, Sitzregeln wären dort wirkungslos — genau der Fehler, den FR-22.8 benennt.

Andreas hat Ansatz 1 gewählt (2026-12-15), mit Bearbeitung auch am Mac.

## Entwurf

### Kern: Tische im Raumaufbau

- `SeatingLayout` bekommt optional eine Tischbelegung: je Platz die Kennung seines Tisches und je Tisch die Ausrichtung
  (`horizontal` oder `vertical`) und die Art (`single`, `double`, `group`).
- **Ohne Tischangaben** (alle bestehenden Pläne, Pläne von älteren Versionen): Tische sind wie heute die lückenlosen
  waagerechten Läufe, Ausrichtung waagerecht. Verhalten unverändert.
- Neues Textfeld im Payload, z. B. `tablesText: String?`: maschinenlesbar, je Zelle des Rasters eine Tischkennung oder
  `.`, plus Ausrichtung und Art je Tisch. Genaues Format legt der Plan fest; Bedingung: gleiche Rasterform wie
  `layoutText`, unlesbar oder unpassend → wird ignoriert (Rückfall auf „ohne Tischangaben“), nie Absturz oder Planverlust.
- **„neben“** (neuer Wortlaut): Zwei Plätze sind Nachbarn, wenn sie am selben Tisch sitzen und direkt aneinander
  grenzen, an einem Gruppentisch alle Plätze der Gruppe; oder wenn sie an verschiedenen Tischen direkt aneinander
  grenzen (ohne Lücke, waagerecht oder senkrecht) und die Richtung, in der sie aneinander grenzen, der Ausrichtung
  mindestens eines der beiden Tische entspricht. Folgen: In Reihen sind die Sitznachbarn links und rechts Nachbarn,
  vorne und hinten nicht (wie heute). An den Seiten des U sind die Plätze darüber und darunter Nachbarn. In der Ecke des
  U sind der letzte Platz der hinteren Reihe und der erste Platz der Seite Nachbarn.
- **„vorne“** (neuer Wortlaut): eine neue Angabe „vorne bis Reihe n“ im Plan (optionales Feld, z. B. `frontRows`).
  Ohne Angabe gilt wie heute die erste Reihe mit Platz. Vorlagen setzen sie: Reihen und Gruppen → vorderste Reihe mit
  Plätzen; U-Formen → vordere Hälfte der Seiten (und bei „U mit Tischen im U“ die vorderste Innenreihe). Alle Stellen,
  die heute `seat.row == layout.frontRow` prüfen (`SeatingGenerator`, `SeatingPrecheck`, `SeatingWishes`), fragen
  künftig `layout.isFront(seat)`. „Möglichst vorne“ wertet weiter den Abstand zur Tafel nach Reihen.
- **„Einzelplatz“** im Vorabcheck (`SeatingPrecheck`, heute `(tisch.count + 1) / 2` je Tisch) rechnet mit den neuen
  Tischen und Nachbarn.
- Platz an-/ausschalten: Ein neu eingeschalteter Platz wird ein Einzeltisch (Ausrichtung waagerecht). Ein
  ausgeschalteter Platz verlässt seinen Tisch; zerfällt ein Tisch dadurch in zwei Teile, werden es zwei Tische.
- Drehen um 180 Grad (Sicht der Klasse) dreht Tische mit.
- Vorlagen sind reine Funktionen im Kern: Vorlage + Zahlen + Tischart → Raumaufbau mit Tischen und „vorne“. Passt das
  Ergebnis nicht in 10 × 14, sagt die Vorlage das vorher („Passt nicht in den Raum: höchstens … Tische je Seite.“);
  die Zahlenfelder sind auf passende Werte begrenzt. Gänge zwischen Tischen gehören zur Vorlage (Reihen: Gang zwischen
  Tischen; U: Gang zwischen Seite und Innentischen; Gruppen: Gang zwischen Gruppen).

### Oberfläche

- Im Modus „Aufbau“ ein Knopf „Vorlage …“. Er öffnet ein Blatt (iPad und Mac gleich): Anordnung (vier Optionen),
  Tischart (Einzel/Doppel, bei Gruppen ausgeblendet), passende Zahlenfelder, eine Vorschau des Rasters und die Zahl
  der Plätze im Vergleich zur Klassenliste („32 Plätze für 28 Personen“). „Übernehmen“ ersetzt den Aufbau.
- Hat der Plan schon eine Belegung, fragt „Übernehmen“ vorher: Die Belegung wird geleert, der Plan lässt sich danach
  neu erzeugen.
- `SeatingGridView` zeichnet Tische als zusammenhängende Flächen (Doppeltisch = eine Fläche über zwei Plätze, senkrecht
  an den Seiten des U), im Editor, im Blatt der Stunde (`SeatingPlanSheet`) und am Klassenbildschirm
  (`SeatingPlanScreenView`). Plätze bleiben mindestens 44 pt.
- Neuer Sitzplan: Startwert bleibt der heutige (vier Reihen Doppeltische), jetzt als Vorlage „Reihen“ erzeugt.
- Aussehen von Vorlagenblatt und Tischflächen ist eine Gestaltungsfrage ohne Beschluss: Vorschlag als neuer
  Gestaltungsbeschluss `UI-31`, im Rahmen von UI-24 (Editor) und UI-24.1 (Blatt, Klassenbildschirm); bei Bedarf als
  Runde über `/design:design-runde`.

### Dokumente (Rückfluss im selben Durchgang)

- PRD: neue Anforderung `FR-22.10 — Raumvorlagen und Tische [MVP]` (FR-22.9 ist mit PR #78 vergeben); `FR-22.2` und
  `FR-22.3` geänderter Wortlaut für Tisch, „neben“, „vorne“; `FR-22.8` behält nur das Mitnehmen der Klassenliste;
  je eine Zeile unter `## Changes`; neues Abnahmekriterium `AK-121` (AK-120 ist mit PR #78 vergeben); Glossar.
- `DESIGN.md`: `UI-31`. `docs/ARCHITECTURE.md` Abschnitt Sitzplan: Tischfeld, V5. Wiki/README, Prüfliste
  (`docs/release/pruefliste.md`, Abschnitt Sitzplan) um die Vorlagen ergänzen. Sitzungsnotiz `docs/sessions/2026-12-15.md`.
- Vor der Nummernvergabe den Hauptstand erneut prüfen.

## Festlegungen nach der Bauprüfung (delegiert, Claude, 2026-12-15)

- **Feste Plätze beim Übernehmen einer Vorlage:** Sitzregeln bleiben unverändert (sie gelten für die Klasse, FR-22.3).
  Die Rückfrage vor „Übernehmen“ nennt, wie viele feste Plätze im neuen Aufbau keinen Platz mehr haben; der Vorabcheck
  meldet sie wie heute („ein fester Platz, den es im Aufbau nicht gibt“).
- **Gültigkeit der Tischangaben:** `tablesText` gilt nur, wenn die Zellen mit Tischkennung genau den `x` in
  `layoutText` entsprechen; `frontRows` nur, wenn es zwischen 1 und der Reihenzahl liegt. Sonst Rückfall auf „ohne
  Tischangaben“ bzw. erste Reihe mit Platz. Grund: Eine ältere App-Version dekodiert den Payload in ihre Struktur und
  schreibt ihn ohne die neuen Felder zurück, oder ändert `layoutText` allein.
- **Öffnung des U** zeigt zur Tafel (Reihe 0); die hintere Tischreihe ist die letzte Reihe des U.
- **„vorne“ in U-Formen:** `frontRows` = aufgerundete Hälfte der Seitenlänge in Reihen; alle Plätze in diesen Reihen
  zählen als vorne, auch Innentische dort.
- **Vorabcheck „Einzelplatz“:** rechnet mit einer oberen Schranke der möglichen Einzelplätze (nie falsch „geht nicht“);
  ob es wirklich aufgeht, entscheidet wie heute die vollständige Suche des Generators.
- **Einzeltische (Andreas, 2026-12-15):** Zwei Einzeltische, die ohne Gang aneinander stehen, sind Nachbarn (die
  Nachbarregel oben gilt unverändert). Die Vorlage stellt Einzeltische lückenlos wie Doppeltische, gezeichnet als
  getrennte Flächen; Gänge liegen an denselben Stellen wie bei Doppeltischen. Wer Abstand braucht, schaltet Plätze aus.
  Verworfen: Einzeltische immer mit Abstand (kostet die Hälfte der Breite) und ein Schalter in der Vorlage (mehr
  Bedienung ohne genannten Bedarf).
- **Gruppen:** 4 Plätze als 2 × 2, 6 Plätze als 2 Reihen × 3 Spalten.
- **Sicht der Klasse (gedreht):** reine Darstellung; „vorne“ und „neben“ werden immer am ungedrehten Aufbau bestimmt.

## Fundstellen für den Plan (Cold-Start-Check, 2026-12-15)

Alles hier ist **bestehend**, außer es steht „neu“ dabei.

- Kern: `Packages/FrontstageCore/Sources/FrontstageCore/Seating/SeatingLayout.swift` (`SeatingLayout`, `neighbors(of:)`,
  `tables()`, `frontRow`, `toggled(at:)`, `rotated()`); Nutzer von `frontRow`/`neighbors`/`tables`:
  `SeatingGenerator.swift` (Zeilen um `seat.row != layout.frontRow`, `isFront = seats.map { $0.row == layout.frontRow }`),
  `SeatingPrecheck.swift` (`frontRow`, `aloneAvailable = layout.tables().reduce…`), `SeatingWishes.swift`.
  Tests: `Packages/FrontstageCore/Tests/FrontstageCoreTests/Seating/*`, `DataFolder/SeatingRecordFormatTests.swift`.
- Payload: `SeatingPlanPayload` in `Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/SeatingPayloads.swift`
  (`plan(id:)` baut den `SeatingPlan`). Ältere Versionen merken sich unbekannte Felder (`LedgerEntry.extraPayloadFields`,
  Q-53) und übernehmen sie nach einem Update (`DataFolderSync.absorbKnownExtras`).
- Datensatz: `Frontstage/Data/Records/SeatingPlanRecord.swift` (`layoutText`, Umwandlung von/zu `SeatingPlan`);
  Codec: `Frontstage/Data/Folder/RecordCodec.swift` (`export(_ record: SeatingPlanRecord)`, Import bei
  `record.layoutText = value.layoutText`). Schema V5 nach der Anleitung im Kopfkommentar von
  `Frontstage/Data/FrontstageSchema.swift` (V4 einfrieren als `FrontstageSchemaV4.swift`, neu).
- CloudKit: Neue Felder brauchen vor dem nächsten Release das Schema-Deploy (`scripts/cloudkit_schema.py`,
  Workflow `cloudkit-schema.yml`, `docs/release/README.md` Abschnitt 7) — als Hinweis im PR, nicht Teil dieses Laufs.
- Editor: `Frontstage/UI/Seating/SeatingEditorModel.swift` (`defaultLayoutText`, `toggleSeat(at:)`,
  `copyLayout(from:)`, `restrictArrangement()`), `SeatingEditorView.swift` (Toolbar, Modus-Picker),
  `SeatingRulesView.swift` (Inspector; im Modus „Aufbau“ steht dort das Menü `seating.editor.copyLayout` — der neue
  Knopf „Vorlage …“ kommt daneben), `SeatingGridView.swift` (Raster, `Metrics`), `SeatingPlanSheet.swift`,
  `Frontstage/SecondScreen/SeatingPlanScreenView.swift`.
- Texte: `python scripts/add_strings.py <json>`; Syntaxprüfung `.\scripts\swift-parse.ps1`, Kern `.\scripts\swift-test.ps1`.

## Ablauf (aus dem Gespräch)

- Umsetzen ohne Zwischenhalt (Andreas: „schreib den Plan und setz ihn um“). Höchstens **ein** CI-Lauf am Ende des
  Teilplans; danach PR, Merge bei Grün ohne Rückfrage.
- Im selben Teilplan zusätzlich ein UI-Test-Ziel (XCUITest, neu in `project.yml`) mit Rauchtests: App starten,
  „Heute“ öffnen, eine Stunde öffnen, Sitzplan-Editor öffnen und eine Vorlage übernehmen — auf iOS-Simulator im
  bestehenden CI-Schritt. Grund: Die Fehler von v0.1.2 (Absturz, Hänger) hätte so ein Test gefunden; Andreas' Mac von
  2018 kann Xcode 27/macOS 26 nicht ausführen, also laufen UI-Tests nur in CI.

## Dem Bauenden überlassen

- Genaues Textformat von `tablesText` und Name der Felder (Bedingungen oben).
- Konkrete Gänge und Abstände je Vorlage, Grenzen der Zahlenfelder.
- Aufteilung in Aufgaben, Testfälle (Pflicht: alte Pläne ohne Tischangaben verhalten sich byte-gleich wie bisher;
  Nachbarn an U-Seite und U-Ecke; Gruppe 2×2 und 2×3; „vorne“ in U-Form; unpassendes `tablesText` wird ignoriert;
  Drehen mit Tischen; Generator hält „nicht nebeneinander“ an der U-Seite ein).

## Nachtrag: Drucken (Andreas, 2026-12-15)

„Implementiere noch ausdrucken“. Delegierte Auslegung (two-way): Der Sitzplan lässt sich aus dem Editor und aus dem
Blatt in der Stunde drucken, auf iPad und Mac über den Druckdialog des Systems, eine Seite A4 quer, Schwarz auf Weiß,
mit Klasse, Planname, Raum, Datum, Tafel, Tischflächen und Anzeigenamen; Lehrersicht oder Sicht der Klasse. Ohne
Sitzregeln und Geschlecht. Verworfen: nur „Teilen als PDF“ (ein Umweg zum Drucker), Druck mehrerer Pläne auf einmal
(kein genannter Bedarf).
