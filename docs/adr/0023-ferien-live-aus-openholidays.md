---
status: accepted
date: 2026-12-12
reversibility: one-way
area: stundenplan-quellen
---

# ADR-0023 — Ferien live aus der OpenHolidays API

> Entschieden von Andreas am 2026-12-12, gegen die Empfehlung der Prüfnotiz (`docs/research/ferien-quellen.md`:
> mitgelieferte Daten). Grund des Wunsches: Die Lehrkraft will die Termine nicht jedes Jahr eintippen und keine
> Tippfehler mehr (FR-7.1).

## Context and Problem Statement

Unterrichtsfreie Tage trägt die Lehrkraft bisher von Hand ein (FR-7). Gesetzliche Feiertage rechnet der Kern je
Bundesland selbst (`PublicHolidays`). Für die Schulferien braucht es eine Quelle: Sie werden von den Ländern
beschlossen, meist nur für das laufende und das nächste Schuljahr veröffentlicht und gelegentlich nachträglich
geändert (Prüfnotiz, KMK).

Umkehrkosten: Mit der Wahl hängen Netzabruf, Herkunft der gespeicherten Zeiträume (übernommen oder von Hand) und
die Datenschutzerklärung zusammen. Übernommene Zeiträume tragen ihre Herkunft im Datenformat, und das Format ist nur
additiv erweiterbar (ADR-0020). Deshalb one-way.

## Decision Drivers

- keine Termine jedes Jahr eintippen, keine Tippfehler
- Termine aktuell, auch wenn ein Land sie spät veröffentlicht oder ändert
- Lizenz der Daten belegt
- keine Personendaten an Dritte, keine eigenen Server für Nutzerdaten (NFR-2)
- Ausfall der Quelle darf die App nicht beeinträchtigen

## Considered Options

1. Mitgelieferte Daten: ein Skript erzeugt jährlich aus den Rohdaten von OpenHolidays eine Datei im App-Paket
   (Empfehlung der Prüfnotiz)
2. KMK-Dateien (PDF, `.ics`) abrufen
3. OpenHolidays API live abrufen, je Bundesland und Schuljahr
4. ferien-api.de live abrufen
5. `.ics`-Dateien der 16 Kultusministerien

## Decision Outcome

Chosen option: „3“, weil die Termine damit so aktuell sind wie die gepflegten Daten des Projekts, ohne dass für
jedes neue Schuljahr ein App-Update über die App-Store-Prüfung nötig ist; die Datenlizenz (ODbL-1.0) ist als einzige
ausdrücklich belegt, und die Schnittstelle liefert JSON je Bundesland (Swagger geprüft am 2026-12-12).

Verworfen, jeweils mit Grund:

- **1 Mitgeliefert** — offline und ohne Datenabfluss, aber der Vorlauf ist kurz (die Länder veröffentlichen meist nur
  das nächste Schuljahr), jede Änderung braucht ein App-Update, und das jährliche Erneuern ist Pflegearbeit beim
  Entwickler. Andreas will die Termine ohne diesen Umweg.
- **2 KMK-Dateien** — amtliche Übersicht, aber keine Schnittstelle, Format wechselt (PDF, `.ics` nur für das laufende
  Schuljahr), Nutzungsbedingungen nicht belegt.
- **4 ferien-api.de** — begrenzt Anfragen „aggressiv“ (beim Abruf HTTP 429), eine Datenlizenz wurde nicht gefunden,
  ein einzelner privater Betreiber.
- **5 Länder-ICS** — amtlich, aber 16 Formate und Adressen, Lizenz nicht geprüft; Pflegeaufwand hoch.

Festgelegt:

- Abfrage `GET https://openholidaysapi.org/SchoolHolidays` mit `countryIsoCode=DE`, `subdivisionCode=DE-<Land>`,
  `languageIsoCode=DE`, `validFrom`/`validTo` = 1. August bis 31. Juli des gewählten Schuljahrs. Für Länder mit
  Schularten (heute Mecklenburg-Vorpommern) zusätzlich `GET /Groups` für die Namen.
- Abgerufen wird nur auf Tipp der Lehrkraft, nie im Hintergrund. Was zurückkommt, zeigt eine Vorschau; erst
  „Übernehmen“ ändert die unterrichtsfreien Zeiträume.
- Übernommene Zeiträume tragen die Herkunft `imported` (`originRaw`, fehlend = von Hand, ADR-0020). Erneutes
  Übernehmen ersetzt nur übernommene Zeiträume des gewählten Schuljahrs; von Hand eingetragene bleiben immer
  unberührt. Ändert die Lehrkraft einen übernommenen Zeitraum von Hand, wird er zu einem von Hand eingetragenen.
- Gesetzliche Feiertage kommen weiter aus dem Kern (`PublicHolidays`), nicht aus der Schnittstelle.

### Consequences

- Nutzen: Ein Schuljahr Ferien und Feiertage mit wenigen Tipps, ohne Tippfehler; neue oder geänderte Termine kommen
  beim nächsten Übernehmen mit.
- Kosten (Pflicht):
  - **Netzabruf:** Beim Abruf erfährt der Betreiber (STÜBER SYSTEMS GmbH, Berlin) die IP-Adresse, den Zeitpunkt, das
    Bundesland und das Schuljahr. Personendaten oder Unterrichtsdaten gehen nicht hinaus. Laut seiner
    Datenschutzerklärung protokolliert er IP-Adresse und Zeitpunkt; eine Frist nennt sie nicht (Q-63). Das steht in
    der Datenschutzerklärung und im Hilfetext.
  - **Namensnennung:** Die ODbL verlangt sie. Sie steht im Blatt „Ferien übernehmen“, im Hilfetext „Ferien und
    Feiertage“, im Hilfetext „Wo deine Daten liegen“ und in der Datenschutzerklärung der Startseite. Die App
    gibt keine abgeleitete Datenbank weiter; die übernommenen Zeiträume liegen nur am Datenort der Lehrkraft.
  - **Ausfall:** Fällt der Dienst aus oder ändert er seine Schnittstelle, meldet das Blatt den Fehler, und es bleibt
    die Handeingabe nach FR-7. Bereits übernommene Zeiträume bleiben. Siehe RISK-20.
  - **Verlässlichkeit:** Gemeinschaftsdaten; die Herkunft je Land ist nicht geprüft. Die Vorschau zeigt jeden Termin
    vor dem Übernehmen, und jeder Zeitraum lässt sich entfernen und von Hand eintragen.
  - **Schemaänderung:** neues optionales Feld `originRaw` am unterrichtsfreien Zeitraum, neue Schemaversion.
  - Ohne Netz kein Übernehmen.

### Confirmation

AK-106 bis AK-109 (PRD). Kern-Tests halten das Antwortformat mit einer erfundenen, verkürzten Probe fest
(`OpenHolidaysTests`) und das Ersetzen nur übernommener Zeiträume (`HolidayImportTests`).
