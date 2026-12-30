---
status: accepted
date: 2026-12-30
reversibility: two-way
area: daten
---

# ADR-0028 — Pause der Arbeitszeit: zwei Einträge und eine Kennzeichnung statt eines neuen Felds

- Amends: ADR-0017

> Wunsch von Andreas vom 2026-12-30: „die Möglichkeit haben zu pausieren. Funktioniert wie ein stop aber dass eben
> fortgesetzt werden kann und es ersichtlich ist.“ Der Weg dorthin ist delegiert.

## Context and Problem Statement

Nach ADR-0017 ist eine Erfassung ein Eintrag mit Beginn und Ende; ohne Ende läuft sie. Eine Pause passt nicht hinein. Zu
entscheiden ist, wie sie gespeichert wird, damit jedes Gerät sie sieht und keine Auswertung Pausen als Arbeit zählt.

## Decision Drivers

- Wirkt wie ein Stopp: Pausenzeit zählt nirgends mit
- Datenformat nur additiv (ADR-0020); Geräte mit älterer App-Version dürfen nichts Falsches zeigen
- Auf allen Geräten in Sekunden sichtbar (ADR-0027)

## Considered Options

1. **Die Pause beendet den Eintrag und kennzeichnet ihn über die Herkunft; Fortsetzen beginnt einen neuen.**
2. Neues Feld am Eintrag, das die Teile einer Erfassung verbindet.
3. Ein Eintrag mit einer Liste von Pausen.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Pausieren** setzt das Ende und die Herkunft `timerPaused`.
- **E2 – Fortsetzen** legt einen neuen Eintrag mit derselben Tätigkeit, Klasse und demselben Fach an.
- **E3 – Stoppen in der Pause** setzt die Herkunft auf `timer` zurück. Zeiten ändern sich nicht.
- **E4 – Zusammenhang wird gelesen, nicht gespeichert** (`WorkTimePause`): Zwei Einträge gehören zusammen, wenn der frühere
  pausiert wurde, der nächste mit der Uhr erfasste dasselbe betrifft und weniger als acht Stunden dazwischenliegen.
- **E5 – Verfall:** Nach acht Stunden lässt sich eine Pause nicht mehr fortsetzen. Es wird dabei nichts geschrieben.
- **E6 –** Nachgetragene Einträge beenden eine Pause nicht, der Start einer anderen Tätigkeit schon.

### Consequences

- Gut: Kein neues Feld, keine neue Schemaversion, nichts nach CloudKit-Production zu übertragen.
- Gut: Summen, Soll, Jahreskonto und CSV stimmen ohne Änderung, weil die Pause schlicht zwischen zwei Einträgen liegt.
- Gut: Eine ältere App-Version liest die unbekannte Herkunft als „nachgetragen“ und zeigt einen gewöhnlichen, beendeten Eintrag.
- Schlecht: Eine Erfassung mit Pause steht als zwei Zeilen in „Einträge“ und in der CSV.
- Schlecht: Wer nach der Pause von Hand dieselbe Tätigkeit für dieselbe Klasse startet, statt fortzusetzen, bekommt dieselbe
  Darstellung. Das ist inhaltlich dasselbe.
- Schlecht: Wer Klasse oder Tätigkeit nur eines Teils ändert, trennt die Teile. Die Zeiten bleiben richtig.

### Confirmation

- Tests: `WorkTimePauseTests`, `WorkTimeStoreTests.pauseResumeStop`, `WorkTimeIntentBridgeTests.bridgePauseAndResume`
- Am Gerät: AK-156, AK-157

## Pros and Cons of the Options

### Neues Feld am Eintrag

- Gut: der Zusammenhang ist ausdrücklich.
- Schlecht: neue Schemaversion und eine weitere, nicht umkehrbare Übertragung nach CloudKit-Production.

### Ein Eintrag mit Pausenliste

- Gut: eine Zeile je Erfassung.
- Schlecht: Jede Auswertung müsste Pausen abziehen; eine ältere App-Version zählte die Pausen als Arbeitszeit.

## More Information

- Revisit if: Lehrkräfte wollen eine Erfassung mit Pausen als eine Zeile sehen oder ausführen
- ADR-0017 (Einträge), ADR-0018 (Widget), ADR-0020 (Datenformat), ADR-0027 (sofort auf allen Geräten)
