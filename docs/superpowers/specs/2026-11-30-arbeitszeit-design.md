# Arbeitszeit erfassen und auswerten — Design

Stand 2026-11-30. Wunsch von Andreas am 2026-11-30: „Zeiterfassung für Lehrer … mit Start/Stop oder im Nachgang
Arbeitszeiten erfassen … im Tablet oder in der Mac-App … Start und Stop auf beiden Geräten … Übersichtsseite mit
Auswertungen, think out of the box“. Alle Einzelentscheidungen sind delegiert (keine Rückfragen, Vorgabe vom
2026-11-15) und hier als solche gekennzeichnet.

## Absicht

Lehrkräfte arbeiten weit über die Unterrichtsstunden hinaus – Vorbereitung, Korrektur, Konferenzen, Elterngespräche,
Fahrten –, verteilt über Abende, Wochenenden und Ferien. Ohne Aufzeichnung bleibt das ein Gefühl. Die Arbeitszeit soll
mit einem Tipp laufen (Start/Stopp, an iPad oder Mac, das jeweils andere Gerät sieht und stoppt dieselbe laufende
Erfassung) oder nachträglich eingetragen werden. Die Übersicht macht sichtbar, **wie viel, wofür, wann und für wen**
gearbeitet wurde – und ob das übers Schuljahr zum Soll passt, obwohl Ferien und Schulwochen ganz verschieden aussehen.

- **Ziele:** (1) Start/Stopp an jedem Gerät, abgeglichen; (2) Nachtragen und Korrigieren; (3) Unterricht zählt
  automatisch aus dem Stundenplan mit – die Lehrkraft erfasst nur, was der Stundenplan nicht weiß; (4) eine
  Übersicht mit Wochen-, Monats- und Schuljahressicht, Jahreskonto mit Ferienausgleich, Verteilung nach Tätigkeit,
  Arbeitszeit nach Uhrzeit (Abende, Wochenende) und Zeit je Klasse; (5) Ausfuhr als CSV.
- **Nicht-Ziele:** Abgabe an die Schule oder Dienststelle (kein Formular, keine Unterschrift); Zeiterfassung
  mehrerer Personen; Stempeluhr nach Arbeitsrecht mit Revisionssicherheit; Erinnerungen und Benachrichtigungen;
  Widget, Live-Aktivität und Kurzbefehle (→ [Later]).
- **Anti-Ziele:** (a) Die Daten verlassen den Datenort der Lehrkraft (NFR-2) – die Schule sieht nichts, was die
  Lehrkraft nicht selbst ausführt. (b) Unterricht wird doppelt gezählt. (c) Zwei Geräte zeigen dauerhaft
  unterschiedliche laufende Erfassungen.

## Ansätze

- **Gewählt: Arbeitszeit-Einträge als abgeglichene Datensätze im Datenort; die laufende Erfassung ist ein Eintrag ohne
  Ende.** Start legt einen Eintrag mit Beginn an, Stopp setzt das Ende. Beide Geräte sehen ihn über den vorhandenen
  Abgleich (iCloud-Spiegelung bzw. Datenordner, ADR-0012), jedes Gerät rechnet die laufende Dauer selbst aus der Uhr.
  Kein neuer Transportweg, funktioniert offline, Stopp am anderen Gerät ist ein gewöhnliches Ändern.
- Verworfen: **Laufender Zustand nur lokal je Gerät, abgeglichen wird erst der fertige Eintrag.** Einfacher, erfüllt
  aber „Start am iPad, Stopp am Mac“ nicht.
- Verworfen: **Live-Kanal zwischen den Geräten** (Bonjour/MultipeerConnectivity oder ein Server). Sofortiger, aber
  beide Geräte müssten gleichzeitig wach und im selben Netz sein; ein Server widerspricht NFR-2.
- Verworfen: **Unterricht ebenfalls von Hand erfassen.** Doppelte Arbeit und fehleranfällig; der Stundenplan kennt
  ihn schon (FR-1, Zeitraster FR-1.2, Ausfälle FR-8, Vertretungen FR-9).

## Verhalten

### Begriffe (Glossar-Vorschlag)

| Begriff | Bedeutung | Im Code |
|---|---|---|
| Arbeitszeit | Bereich der App: erfassen und auswerten | `WorkTime` |
| Arbeitszeit-Eintrag | eine Zeitspanne mit Tätigkeit, optional Klasse, Fach und Notiz; ohne Ende = läuft | `WorkTimeEntry` |
| Tätigkeit | wofür gearbeitet wurde (feste Liste) | `WorkActivity` |
| laufende Erfassung | der Arbeitszeit-Eintrag ohne Ende; höchstens einer | `runningEntry` |
| Unterrichtszeit | aus dem Stundenplan berechnete Zeit der gehaltenen Unterrichtsstunden; nie gespeichert | `TeachingTime` |
| Wochensoll | vereinbarte Wochenarbeitszeit (z. B. 41 h; Teilzeit entsprechend) | `weeklyTargetMinutes` |
| Jahreskonto | Ist minus anteiliges Soll im Schuljahr; zeigt, ob Schul- und Ferienwochen sich ausgleichen | `WorkTimeBalance` |
| Auswertung | Übersicht über einen Zeitraum (Woche, Monat, Schuljahr) | `WorkTimeReport` |

### Tätigkeiten (delegiert)

Feste Liste, angelehnt an die Kategorien der Arbeitszeitstudien für Lehrkräfte: Unterricht (`teaching`, nur von Hand,
wenn das automatische Zählen aus ist), Vor- und Nachbereitung (`preparation`), Korrektur (`grading`), Konferenzen und
Besprechungen (`meetings`), Gespräche mit Eltern und Schülern (`conversations`), Aufsicht und Vertretung (`supervision`),
Fortbildung (`training`), Organisation und Verwaltung (`administration`), Fahrten und Veranstaltungen (`events`),
Sonstiges (`other`). Unbekannter Rohwert (neuere App-Version) → Sonstiges. Keine eigenen Tätigkeiten im ersten Schritt:
die Auswertung bleibt über Jahre und Geräte vergleichbar; Freitext steht in der Notiz.

### Erfassen mit Start und Stopp

- Neuer fünfter Bereich **„Arbeitszeit“** in der Tab- bzw. Seitenleiste (iPad und Mac), Symbol `clock`.
- Oben die **Uhr-Karte**: läuft nichts, stehen die Tätigkeiten als Knöpfe da („Korrektur starten“); ein Tipp startet.
  Optional vorher Klasse und Fach aus dem Stundenplan wählen (Menü „Für Klasse …“).
- Läuft etwas: Tätigkeit, Klasse/Fach, Beginn und laufende Dauer (sekundengenau, `TimelineView`), Knopf **„Stoppen“**
  und die übrigen Tätigkeiten als **„Wechseln zu …“** – Wechseln beendet den laufenden Eintrag jetzt und startet den
  neuen mit demselben Zeitpunkt (keine Lücke, keine Überlappung).
- Start legt sofort einen Eintrag an (Beginn = jetzt, Ende leer) und speichert. Das andere Gerät zeigt ihn nach dem
  Abgleich als laufend und kann ihn stoppen oder wechseln.
- **Höchstens eine laufende Erfassung** (Regel im Kern): Starten beendet eine laufende zum Startzeitpunkt. Haben zwei
  Geräte offline je eine gestartet, gilt nach dem Abgleich: die zuletzt begonnene läuft weiter, jede ältere endet beim
  Beginn der nächstjüngeren (deterministisch, beide Geräte kommen zum selben Ergebnis).
- **Vergessen zu stoppen:** Läuft eine Erfassung länger als 10 Stunden, sagt die Karte „Läuft seit 11 h 20 min –
  vergessen?“ mit **„Ende festlegen …“** (Datum und Uhrzeit wählen). Nichts wird automatisch beendet.
- Ein Eintrag mit Ende vor dem Beginn ist ungültig und wird nicht gespeichert.

### Nachtragen und Korrigieren

- „Nachtragen“ (Plus in der Leiste) öffnet ein Blatt: Tätigkeit, Datum, Beginn, Ende **oder** Dauer (Umschalter;
  bei Dauer: Beginn + Dauer = Ende), Klasse und Fach (optional, Vorschläge aus dem Stundenplan), Notiz.
- „Einträge“ zeigt alle Einträge rückwärts nach Tagen gruppiert, mit Tagessumme; Tippen öffnet dasselbe Blatt zum
  Ändern, Wischen bzw. Kontextmenü löscht. Die laufende Erfassung lässt sich dort ebenfalls bearbeiten (Beginn
  korrigieren); ihr Ende bleibt leer, bis gestoppt wird.
- **Überlappung** mit einem anderen Eintrag ist erlaubt (Doppelarbeit kommt vor), das Blatt weist aber darauf hin;
  die Auswertung zählt, was eingetragen ist – Überlappendes also doppelt (einfach und erklärbar).
- Einträge über Mitternacht werden in der Auswertung auf die Tage aufgeteilt.

### Unterricht zählt automatisch (delegiert)

- Schalter „Unterricht aus dem Stundenplan zählen“ (Vorgabe an). Gezählt werden alle berechneten Unterrichtsstunden
  (FR-1) ohne Ausfall, mit Vertretungsstunden, an Tagen bis heute; Dauer aus dem Zeitraster (FR-1.2), ohne Zeit
  45 Minuten. Gespeichert wird nichts davon.
- Ist der Schalter an, bietet die Uhr-Karte die Tätigkeit Unterricht nicht an (keine Doppelzählung); Einträge mit
  Tätigkeit Unterricht aus der Zeit davor bleiben und zählen.
- Grenze: Es zählt der heutige Stundenplan auch für vergangene Wochen. Ändert sich der Stundenplan im Schuljahr,
  stimmen frühere Wochen nicht mehr genau (RISK-13).

### Soll und Jahreskonto (delegiert)

- Einstellungen (Zahnrad in der Arbeitszeit): **Wochensoll** (Vorgabe 41 h, in halben Stunden) und **freie Arbeitstage
  im Jahr** – Urlaub und Feiertage, die auf Mo–Fr fallen (Vorgabe 40). Gilt für alle Geräte (ein Datensatz, wie das
  Erscheinungsbild).
- Bilanzjahr = Schuljahr (FR-15.1) vom ersten Schultag bis zum Tag vor dem ersten Schultag in einem Jahr.
  **Jahressoll** = Wochensoll / 5 × (Werktage Mo–Fr im Bilanzjahr − freie Arbeitstage).
  **Anteiliges Soll** bis zu einem Tag = Jahressoll × (vergangene Werktage / alle Werktage).
  **Jahreskonto** = Ist im Bilanzjahr bis heute − anteiliges Soll.
- **Ferienausgleich:** Jahressoll / Zahl der Unterrichtswochen (FR-15.1, ADR-0013) = „In Schulwochen entspricht dein
  Soll 47,5 h je Woche“ – die Zahl, mit der Lehrkräfte ihre Schulwochen ehrlich vergleichen können.
- **Hochrechnung:** Ist bis heute / vergangene Werktage × alle Werktage → „Bei diesem Tempo: 1.920 h im Schuljahr“.
- Ohne Schuljahr: Woche und Monat funktionieren; Jahreskonto und Ferienausgleich zeigen den Hinweis „Lege das
  Schuljahr an, dann rechnet die App dein Jahreskonto“ mit Sprung nach Einrichten.

### Übersicht (Auswertung)

Zeitraum oben wählbar: **Woche · Monat · Schuljahr**, mit Vor/Zurück. Inhalt von oben nach unten:

1. **Kennzahlen** (vier Kacheln): Ist im Zeitraum · Soll im Zeitraum (anteilig) und Abweichung · Jahreskonto
   (immer Schuljahr) · Ø je Arbeitstag.
2. **Verlauf:** Woche → Balken je Tag; Monat und Schuljahr → Balken je Kalenderwoche; gestapelt nach Tätigkeit, mit
   Linie für das Wochen- bzw. Tagessoll. Ferienwochen sind hinterlegt (Schuljahr).
3. **Wofür:** Tätigkeiten als waagerechte Balken mit Stunden und Anteil.
4. **Wann:** Raster Wochentag × Stunde (6–23 Uhr), Farbstärke = Minuten; darunter **Anteil abends** (nach 18 Uhr,
   Mo–Fr) und **Anteil am Wochenende**.
5. **Für wen:** Zeit je Klasse (Unterricht aus dem Stundenplan + Einträge mit dieser Klasse), Rangfolge.
   Kennzahl **Vor- und Nachbereitung je Unterrichtsstunde** (Vorbereitung + Korrektur ÷ Zahl der Stunden).
6. **Auffälliges** (bis zu drei Sätze, nur wenn zutreffend): längster Tag, Tage ohne Pause über 10 h,
   Korrekturspitze in Wochen mit Leistungsnachweisen (FR-15.2), Ferienwochen mit Arbeit.
7. **Ausführen:** „Als CSV teilen“ (Semikolon, Dezimalkomma, UTF-8 mit BOM – öffnet in deutschem Excel und Numbers
   direkt) mit allen Einträgen des Zeitraums, Unterricht aus dem Stundenplan als eigene Zeilen.

### Kosten

Kostenlos (FR-13: Kern kostenlos). Begründung (delegiert): Die Funktion lebt von täglicher Nutzung; eine Sperre
würde genau die Lehrkräfte abschrecken, die sie am meisten brauchen.

## Technik (für die Planung)

- Kern (`Packages/FrontstageCore/Sources/FrontstageCore/WorkTime/`, unter Windows testbar): Werttypen, Regel für die
  laufende Erfassung, Aufteilen über Tage, Unterrichtszeit aus `TimetableCalculator.lessons`, Soll/Jahreskonto,
  Auswertung, CSV. Datenordner: `WorkTimeEntryPayload`, `WorkTimeSettingsPayload`, `SyncModel.workTimeEntry`
  („WorkTimeEntry“), `.workTimeSettings` („WorkTimeSettings“), angehängt an `allCases`.
- App: `WorkTimeEntryRecord`, `WorkTimeSettingsRecord` (iCloud-Regeln: alles optional/vorbelegt), `RecordCodec`,
  `ModelContainerFactory`, `DataStore+WorkTime`, Zusammenführen (laufende Erfassungen, doppelte Einstellungen wie
  `ThemeMerger`). Oberfläche mit Swift Charts.
- Ein Gerät mit älterer App-Version kennt die neuen Ordner nicht und lässt sie unberührt (wie RISK-10).

## Was der Planung überlassen bleibt

Aufteilung in Dateien, genaue Kachelgrößen, Formatierung der Dauer (Systemformat `Duration.formatted` bzw.
„7 h 30 min“), Farbzuordnung der Tätigkeiten nach dem `dataviz`-Vorgehen.
