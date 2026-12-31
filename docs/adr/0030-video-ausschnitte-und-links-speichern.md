---
status: accepted
date: 2026-12-30
reversibility: one-way
area: daten
---

# ADR-0030 — Ausschnitte an der Zuordnung, Links als eigene Datensatzart

- Amends: ADR-0003

> Entscheidung von Andreas vom 2026-12-30: „Passt so implementieren“ zum Entwurf
> `docs/superpowers/specs/2026-12-30-video-websites-zeigen-design.md`. Einzelregeln sind delegiert.

## Context and Problem Statement

Zu Videos gehören Ausschnitte (FR-25.1), später stehen auch Links an der Stunde (FR-26, FR-27). Beides muss auf alle Geräte. Ältere
App-Versionen lesen und schreiben denselben Datenbestand.

`one-way`, weil ein einmal ausgeliefertes Datenformat und Felder im CloudKit-Schema in Production nicht zurückgenommen werden (ADR-0020).

## Decision Drivers

- Ältere Versionen dürfen keinen Datensatz verlieren oder als kaputt zeigen
- Kein Schreiben in die Videodatei und keine zusätzliche Datei im Materialordner
- Möglichst nur eine weitere Übertragung nach CloudKit-Production

## Considered Options

1. **Ausschnitte als optionales Feld an der Zuordnung, Links als eigene Datensatzart.**
2. Link als Zuordnung ohne Datei.
3. Ausschnitte in einer Datei neben dem Video.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Ausschnitte** liegen als neues optionales Feld auf oberster Ebene der Zuordnung, zusammen als eine Liste. Bei
  widersprüchlichen Änderungen gewinnt die ganze Liste des neueren Stands.
- **E2 – Die Dateiart „Video“ wird nicht gespeichert.** Im Datenformat steht weiter `other`; beim Lesen entscheidet die Dateiendung.
  Unbekannte Arten liest die App als „Sonstiges“ (Q-75).
- **E3 – Links** werden eine eigene Datensatzart, die ältere Versionen übergehen. Sie entsteht mit FR-26.
- **E4 – Eine Schemaversion V6** trägt beides. Sie bleibt offen, bis eine Fassung mit ihr zu Testern geht; erscheint FR-25 vor FR-26,
  bekommen die Links eine eigene Version.

### Consequences

- Gut: Eine ältere Version zeigt ein Video wie bisher als Datei für eine andere App und gibt die Ausschnitte beim Zurückschreiben in
  den Datenordner unverändert weiter.
- Schlecht: Bearbeiten zwei Geräte ohne Netz die Ausschnitte desselben Videos, geht eine Fassung verloren.
- Schlecht: Vor dem ersten Release mit V6 muss das CloudKit-Schema einmal nach Production übertragen werden.

### Confirmation

- Tests: `VideoClipTests`, `VideoMaterialTests` (Kern); `RecordSchemaTests` mit der Migration V5 → V6 (App)

## Pros and Cons of the Options

### Link als Zuordnung ohne Datei

- Gut: keine neue Datensatzart.
- Schlecht: Ältere Versionen zeigten eine Datei, die es nicht gibt.

### Ausschnitte in einer Datei neben dem Video

- Gut: kein neues Feld.
- Schlecht: schreibt in den Materialordner und geht beim Verschieben des Videos verloren.
