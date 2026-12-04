---
status: proposed
date: 2026-12-04
reversibility: one-way
area: daten
---

# ADR-0020 — Datenformat versioniert und nur additiv erweitern

- Amends: ADR-0002, ADR-0012

> **Von Andreas zu entscheiden.** Seit 2026-12-04 werden One-way-Entscheidungen nicht mehr delegiert, sondern mit
> Empfehlung vorgelegt. Umgesetzt wird diese ADR erst nach der Annahme, in einem eigenen Teilplan 19.

## Context and Problem Statement

Das Review vom 2026-12-03 (`docs/sessions/2026-12-03.md`, RISK-16) hat gezeigt, dass Frontstage keinen Plan dafür hat,
wie sich das gespeicherte Datenformat ändern darf:

- **SwiftData und CloudKit (iCloud, ADR-0002):** `Frontstage/Data/ModelContainerFactory.swift` baut ein einfaches
  `Schema(modelTypes)`, ohne `VersionedSchema` und ohne `SchemaMigrationPlan`. Nach dem ersten Deploy des
  CloudKit-Schemas in die Production-Umgebung lässt sich dieses nur noch erweitern: Felder und Typen können nicht
  umbenannt oder gelöscht werden.
- **Datenordner (OneDrive, ADR-0012):** `RecordEnvelope.currentFormatVersion = 1`. Keine Regel legt fest, wie ein
  älteres Gerät einen Datensatz behandelt, den ein neueres Gerät mit zusätzlichen Feldern geschrieben hat. Schreibt
  das ältere Gerät ihn zurück, können die unbekannten Felder verloren gehen.
- **Konflikte:** Sie werden nach `updatedAt` des schreibenden Geräts entschieden
  (`Packages/FrontstageCore/Sources/FrontstageCore/DataFolder/IncomingResolver.swift`). Ein Gerät mit falsch
  gehender Uhr gewinnt oder verliert dauerhaft, und niemand merkt es.

Der erste TestFlight-Lauf deployt das Schema in die Production-Umgebung. Danach lassen sich Fehler in dieser Frage
nur noch durch Umgehungen korrigieren. Deshalb ist die Entscheidung one-way.

## Decision Drivers

- Keine Daten der Lehrkraft gehen bei einem App-Update verloren, auf keinem der beiden Datenorte.
- Ein älteres Gerät (z. B. das iPad ohne Update) arbeitet weiter, während das Mac schon die neue Version hat.
- Wenig Aufwand für ein Ein-Personen-Projekt, prüfbar mit Tests unter Windows (Kern-Paket).

## Considered Options

1. **Versioniert und additiv:** `VersionedSchema` plus `SchemaMigrationPlan` für SwiftData, festgeschrieben als Regel
   „nur additive, optionale Felder“. Im Datenordner werden unbekannte Felder beim Zurückschreiben erhalten. Zeitstempel
   aus der Zukunft werden beim Abgleich gekappt.
2. **Nur die Regel, ohne Code:** „nur additive Felder“ als Projektregel, Schema und Datenordner bleiben wie heute.
3. **Versionsnummer je Datensatz:** Ein Zähler je Datensatz ersetzt `updatedAt` als Schiedsrichter bei Konflikten,
   dazu Option 1.

## Decision Outcome

**Empfehlung: Option 1.** Sie schließt beide Verlustwege (Schema und Datenordner) mit wenig Code. Den größten Teil
davon kann der Kern testen: Die Felder erhalten bleiben und das Kappen der Zeitstempel liegen in `RecordCodec`,
`RecordPayload` und `IncomingResolver`. Option 3 löst das Problem der Uhren gründlicher, verändert aber die
Konfliktregel beider Wege und wäre selbst eine neue One-way-Entscheidung. Sie bleibt offen, bis der Pilot zeigt, dass
falsch gehende Uhren tatsächlich vorkommen.

### Consequences

- Gut, weil ein Update nie ein Feld löscht und ein älteres Gerät nichts verliert, was es nicht kennt.
- Gut, weil der Versionsplan eine spätere echte Migration (Option für SwiftData) erst möglich macht.
- Schlecht, weil umbenannte oder überflüssige Felder als Altlast im Modell bleiben (Kosten: Lesbarkeit, Speicher).
- Schlecht, weil `VersionedSchema` jede Modelländerung um einen Schritt verlängert (neue Schemaversion anlegen).

### Confirmation

- Kern-Test „alte Version liest neuen Datensatz und schreibt ihn ohne Verlust zurück“.
- Kern-Test „Zeitstempel weiter als 24 Stunden in der Zukunft wird gekappt“.
- App-Test: Der Container öffnet mit dem `SchemaMigrationPlan` einen Speicher der Version 1.

## Pros and Cons of the Options

### Nur die Regel, ohne Code

- Gut, weil kein Aufwand anfällt.
- Schlecht, weil der Datenordner auch bei rein additiven Feldern verliert: Ein älteres Gerät kennt das neue Feld
  nicht und schreibt den Datensatz ohne es zurück.

### Versionsnummer je Datensatz

- Gut, weil Konflikte unabhängig von den Uhren entschieden werden.
- Schlecht, weil beide Abgleichwege umgebaut werden müssten und der iCloud-Weg (CloudKit-Spiegelung) die Regel nicht
  selbst anwendet.
