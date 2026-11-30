---
status: accepted
date: 2026-11-30
reversibility: one-way
area: daten
---

# ADR-0017 — Arbeitszeit als abgeglichene Einträge; die laufende Erfassung ist ein Eintrag ohne Ende

## Context and Problem Statement

Andreas wünscht am 2026-11-30 eine Zeiterfassung (FR-20): Start und Stopp an iPad und Mac, „Start und Stop soll auf
beiden Geräten gehen. Ein Sync muss daher stattfinden“, dazu Nachtragen und eine Auswertung. Zu entscheiden ist, wie
eine laufende Erfassung zwischen den Geräten geteilt wird und wie Arbeitszeit gespeichert wird. Die Umkehrkosten sind
hoch: Die Form der Einträge steckt im Dateiformat des Datenordners (ADR-0012), in der iCloud-Spiegelung und in allen
Auswertungen; ein Wechsel hieße, die Arbeitszeit aller Jahre umzuschreiben.

## Decision Drivers

- Stopp und Wechsel müssen am jeweils anderen Gerät gehen, auch wenn das startende Gerät aus ist
- Kein Server, keine Daten außerhalb des Datenorts (NFR-2); offline nutzbar (RISK-3)
- Abgleich ohne Eindeutigkeitsregeln, zuletzt geschriebener Stand je Datensatz (ADR-0012, ADR-0002)
- Unterricht nicht doppelt erfassen; der Stundenplan kennt ihn schon

## Considered Options

- Eintrag mit Beginn und optionalem Ende im Datenort; „läuft“ = Ende fehlt
- Laufender Zustand nur auf dem Gerät, abgeglichen wird erst der fertige Eintrag
- Live-Kanal zwischen den Geräten (Bonjour/MultipeerConnectivity) oder über einen Server
- Ereignisprotokoll (Start-, Stopp-, Wechsel-Ereignisse) statt Zeitspannen

## Decision Outcome

Chosen option: "Eintrag mit Beginn und optionalem Ende im Datenort", because er den vorhandenen Abgleich unverändert
nutzt, offline funktioniert und Stopp am anderen Gerät zu einem gewöhnlichen Ändern eines Datensatzes macht.
Entscheidung delegiert (Vorgabe von Andreas vom 2026-11-15), getroffen am 2026-11-30.

Festgelegt:

- **Arbeitszeit-Eintrag** (`WorkTimeEntry`): Beginn (Zeitpunkt), Ende (Zeitpunkt oder leer), Tätigkeit (Rohtext aus
  fester Liste, unbekannt → Sonstiges), Klasse und Fach (Text wie eingegeben, optional), Notiz, Herkunft (`timer`
  oder `manual`), Anlage- und Änderungszeit. Ein Datensatz je Eintrag; Datenordner `WorkTimeEntry/`.
- **Höchstens eine laufende Erfassung.** Starten beendet eine laufende beim Startzeitpunkt. Nach jedem Abgleich gilt:
  Laufen mehrere, läuft die mit dem spätesten Beginn weiter (bei Gleichstand: spätere Anlage, dann Kennung), jede
  andere endet beim Beginn der nächstjüngeren. Die Regel liegt als reine Logik im Kern; jedes Gerät kommt zum selben
  Ergebnis, sodass sich die Geräte nicht gegenseitig überschreiben.
- **Die laufende Dauer rechnet jedes Gerät selbst** aus Beginn und eigener Uhr; abgeglichen wird nur der Beginn.
- **Unterrichtszeit wird berechnet, nicht gespeichert** – aus denselben Quellen wie die Unterrichtsstunden
  (ADR-0005). Grenze: frühere Wochen folgen dem heutigen Stundenplan (RISK-13).
- **Einstellungen der Arbeitszeit** (Wochensoll, freie Arbeitstage, Unterricht zählen) als ein Datensatz für alle
  Geräte (`WorkTimeSettings`, Datenordner `WorkTimeSettings/`); doppelte werden wie das Erscheinungsbild
  zusammengeführt (der älteste bleibt, Inhalt des zuletzt geänderten).
- Ein Gerät mit älterer App-Version kennt die neuen Ordner nicht und lässt sie unberührt.

### Consequences

- Good, because kein neuer Transportweg, keine neue Berechtigung, kein Server.
- Good, because Nachtragen, Korrigieren und Stoppen sind dieselbe Operation (Eintrag ändern).
- Bad, because das andere Gerät sieht Start und Stopp erst nach dem Abgleich – bei iCloud meist Sekunden, bei OneDrive
  bis zu 60 Sekunden im Vordergrund (Architektur, Datenort). Hinnehmbar: Die Zeit stimmt trotzdem, weil der Beginn
  gespeichert ist, nicht die Dauer.
- Bad, because ein offline gestoppter Eintrag kann vom anderen Gerät noch kurz als laufend gezeigt und dort erneut
  gestoppt werden; es gilt der zuletzt geschriebene Stand – die Abweichung beträgt höchstens die Zeit zwischen beiden
  Stopps und ist sichtbar korrigierbar.

### Confirmation

Kern-Tests für die Regel der laufenden Erfassung und die Zeitrechnung; App-Tests für Abgleich im Datenordner und
Zusammenführen; AK-70 und AK-71 am echten Gerätepaar.

## Pros and Cons of the Options

### Laufender Zustand nur auf dem Gerät

- Good, because einfach, nie im Konflikt.
- Bad, because Stopp am anderen Gerät ist unmöglich – verfehlt die Anforderung.

### Live-Kanal oder Server

- Good, because sofort sichtbar.
- Bad, because beide Geräte müssten gleichzeitig erreichbar sein; ein Server widerspricht NFR-2.

### Ereignisprotokoll

- Good, because nichts geht verloren, jede Änderung ist nachvollziehbar.
- Bad, because Auswerten, Korrigieren und Zusammenführen werden deutlich schwerer; für eine persönliche Übersicht
  ohne Revisionspflicht unnötig.

## More Information

PRD FR-20 bis FR-20.7, AK-70 bis AK-76, RISK-13; Design `docs/superpowers/specs/2026-11-30-arbeitszeit-design.md`;
Architektur Area daten, „Arbeitszeit“.
