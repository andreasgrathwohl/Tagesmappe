# Frontstage – Wiki

Einstieg in das Projekt. **Dieses Wiki entscheidet nichts** – es fasst zusammen und verweist. Weicht
etwas hier von `docs/` oder `DESIGN.md` ab, gilt das Dokument; das Wiki wird im selben Zug korrigiert.

## Seiten

- [Überblick](Ueberblick.md) – die Idee in einer Seite, mit Ablauf
- [Fahrplan](Fahrplan.md) – was in die erste Version gehört und was später kommt
- [Arbeitsweise](Arbeitsweise.md) – wie in diesem Projekt entschieden und dokumentiert wird

## Schnellzugriff in die Dokumente

| Frage | Wo |
|---|---|
| Was bedeutet „Unterrichtsstunde“, „Zuordnung“, „Ablage“? | [Glossar im PRD](../docs/PRD.md#glossar--bindend) |
| Was muss das Produkt können? | [Anforderungen](../docs/PRD.md#anforderungen) |
| Was ist noch offen? | [Open Questions](../docs/PRD.md#open-questions) |
| Woran erkennt man, dass es fertig ist? | [Abnahmekriterien](../docs/PRD.md#abnahmekriterien) |
| Welche Risiken gibt es? | [Risiken](../docs/PRD.md#risiken) |
| Warum native App, warum iCloud, warum Dateien-App? | [docs/adr/](../docs/adr/) |
| Wie ist es gebaut (Datenmodell, Abgleich, Öffnen)? | [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) |

## Stand

| Ebene | Status |
|---|---|
| PRD | ready (2026-11-13) |
| ADRs | ready (2026-11-13) – ADR-0001 bis ADR-0032 und ADR-0034 beschlossen, ADR-0033 vorgeschlagen (wartet auf Apple, Q-114); ADR-0002 abgelöst durch ADR-0010 (seine iCloud-Regeln gelten weiter), diese durch ADR-0012; ADR-0006 abgelöst durch ADR-0011 |
| Architecture Doc | ready (2026-11-13) – alle sechs Bereiche ausgearbeitet (plattform, daten, ablage, stundenplan-quellen, dienst, anzeige); am Gerät zu prüfen: Q-18, Q-22 |
| UI Spec (`DESIGN.md`) | draft – Beschlüsse UI-1 bis UI-30, offene Fragen unter Open Questions |
| Umsetzung | Teilpläne 01–28 umgesetzt; Build 0.1.0 (11) seit 2026-12-12 in TestFlight |
| Mockups | [mockup/](../mockup/LIESMICH.md) – Veranschaulichung von Tagesansicht, Vorbereiten und Einrichten, kein Gestaltungsbeschluss |
