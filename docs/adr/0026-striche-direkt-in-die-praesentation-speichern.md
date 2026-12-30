---
status: accepted
date: 2026-12-29
reversibility: one-way
area: anzeige
---

# ADR-0026 — Neue Striche beim Schließen direkt in die Präsentation speichern

- Amends: ADR-0019

> Auftrag von Andreas vom 2026-12-29: „Stiftzeichnungen auf pptx direkt speichern und nicht erst auf Button anweisung“.
> Damit entfällt die Bedingung aus ADR-0019 und FR-3.4, das Original nur auf ausdrücklichen Tipp zu ändern. Die
> Einzelregeln E1 bis E7 sind delegiert.

## Context and Problem Statement

ADR-0019 schreibt Striche nur auf Tipp und nach einer Bestätigung in die Präsentation. Im Unterricht wird das vergessen;
am Schreibtisch fehlen die Striche dann in PowerPoint. Zu entscheiden ist, wann die App von selbst schreibt, was sie dabei
mitnimmt und wie sie verhindert, dass Striche verloren gehen oder doppelt erscheinen.

## Decision Drivers

- Kein Handgriff im Unterricht, und nichts dort wartet auf das Netz (NFR-1)
- Kein Strich geht verloren, keiner steht doppelt
- Die Datei gehört der Lehrkraft: Sie weiß vorher, dass die App sie ändert (Anti-Ziel a)

## Considered Options

1. **Beim Schließen der Anzeige speichern, nach einer einmaligen Zustimmung je Gerät.**
2. Nach jedem Strich oder Folienwechsel speichern.
3. Ohne Frage für alle einschalten.
4. Beim Knopf bleiben und am Ende der Stunde daran erinnern.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Zeitpunkt.** Gespeichert wird im Hintergrund, sobald die Anzeige geschlossen ist. Bleibt sie offen und die App
  länger als fünf Sekunden im Hintergrund (iPad gesperrt), speichert sie ebenfalls.
- **E2 – Einmal fragen.** Beim ersten „Fertig“ nach neuen Strichen fragt die App je Gerät: „Striche immer direkt
  speichern?“, mit den Folgen (jede Klasse sieht sie, löschen danach in PowerPoint, Datei am Mac vorher schließen). Die
  Wahl steht im Menü „Notizen“ und unter Einrichten › Ablage. Wer ablehnt, behält den bisherigen Weg.
- **E3 – Nur Neues.** Gespeichert werden die Folien, auf denen seit dem Öffnen geschrieben wurde. Andere Notizen der
  Stunde bleiben, wo sie sind. Auf einer beschriebenen Folie gehen auch ältere Striche dieser Stunde mit.
- **E4 – Die Notiz-Datei bleibt die Sicherung.** Ein Strich verlässt die Stunde erst, wenn OneDrive den Upload bestätigt
  hat. Aufträge überstehen das Beenden der App und werden beim Aktivwerden und mit neuem Netz nachgeholt.
- **E5 – Wiederholen verdoppelt nichts.** Vor dem Anfügen prüft die App, ob genau diese Freihand schon an der Folie hängt.
  Grenze: Sind inzwischen neue Striche auf derselben Folie, ist es eine andere Freihand (RISK-14).
- **E6 – Öffnen hat Vorrang.** Wird dieselbe Stunde während des Speicherns wieder geöffnet, wartet sie höchstens acht
  Sekunden; dann bricht das Speichern ab, und der Auftrag bleibt.
- **E7 – Nie raten.** Passen Folien und Seiten nicht sicher zusammen, bleibt alles in der Stunde, mit Hinweis.

### Consequences

- Gut: Die Striche stehen ohne Handgriff in PowerPoint; „Fertig“ schließt sofort.
- Schlecht: Schreibt die Lehrkraft in der 8b in eine Präsentation, die auch der 9c gehört, sieht die 9c die Striche. Mit
  dem Knopf war das eine bewusste Wahl je Folie.
- Schlecht: In der App lassen sich gespeicherte Striche nicht mehr radieren, nur in PowerPoint.
- Schlecht: Eine am Mac offene Präsentation wird häufiger getroffen (RISK-14). Gewarnt wird nur noch einmal, nicht mehr
  jedes Mal.
- Schlecht: Ein zweites Gerät, das dieselbe Stunde offen hat, kann gespeicherte Striche in die Stunde zurücktragen
  (RISK-14).

### Confirmation

- Tests: `InkAutoSaverTests`, `InkCommitServiceTests.repeatedCommitDoesNotDuplicate`, `PresentationInkWriterTests`
- Am Gerät: AK-140 bis AK-142

## Pros and Cons of the Options

### Nach jedem Strich oder Folienwechsel speichern

- Gut: kürzester Abstand zwischen Strich und Datei.
- Schlecht: Jedes Mal werden mehrere MB geladen und hochgeladen, die Fassung wird neu umgewandelt, und Radieren wäre schon
  nach Sekunden nicht mehr möglich.

### Ohne Frage für alle einschalten

- Gut: kein Dialog.
- Schlecht: Die App änderte Dateien anderer Lehrkräfte, ohne dass sie davon wissen.

### Beim Knopf bleiben und erinnern

- Gut: jede Änderung bleibt eine bewusste Handlung.
- Schlecht: Genau den Handgriff will Andreas nicht.

## More Information

- Revisit if: PowerPoint oder Graph erlauben, einzelne Freihand-Objekte sicher zu entfernen (dann Radieren in der App)
- Revisit if: Konfliktkopien häufen sich
- ADR-0011 (Notiz-Datei), ADR-0018 (Schreiben nur im App-Prozess), ADR-0022 (direkt gewähltes Material)
