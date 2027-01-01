---
status: accepted
date: 2027-01-01
reversibility: one-way
area: kauf
---

# ADR-0035 — Jahresabo und Monatsabo neben dem Einmalkauf

> Auftrag von Andreas vom 2027-01-01: „lehrkräfte auch abo. schule jahreslizenz finde ich gut und staffelung“; Angebote und Preise am selben
> Tag mit „ja passt“ angenommen. Die Regeln E3 bis E5 sind delegiert.

## Context and Problem Statement

Bisher gab es für Lehrkräfte nur den Einmalkauf; ein Abo war ausgeschlossen (Q-9). Damit entstehen Einnahmen nur durch neue Käufer, während
Pflege, Prüfung und Dienst jedes Jahr Arbeit machen. Wie verkauft das Produkt die bezahlten Funktionen (FR-13)?

One-way: Produktkennungen lassen sich im App Store weder ändern noch neu vergeben, und wer ein Abo oder den Einmalkauf hat, behält seinen
Anspruch.

## Decision Drivers

- Laufende Einnahmen, ohne jemanden zum Abo zu zwingen
- Lehrkräfte zahlen privat: niedriger Einstieg, klare Obergrenze
- Kein eigener Server und kein Konto (NFR-2)
- Der Unterricht wird nie durch einen Kaufstand unterbrochen

## Considered Options

1. **Jahresabo, Monatsabo und Einmalkauf nebeneinander**, gleicher Umfang.
2. Nur der Einmalkauf, wie bisher.
3. Nur Abo.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Angebote:** Jahresabo 11,99 € (hervorgehoben), Monatsabo 1,99 €, Einmalkauf 29,99 €. Alle drei schalten dasselbe frei. Was kostenlos
  ist, bleibt kostenlos.
- **E2 – Kennungen:** `frontstage.plus.yearly` und `frontstage.plus.monthly` in einer Abogruppe, `frontstage.classroom` für den Einmalkauf.
- **E3 – Quelle:** allein StoreKit auf dem Gerät. Kein Server, keine Spiegelung, kein gespeicherter Kaufstand.
- **E4 – Ablauf:** Danach sind die bezahlten Funktionen gesperrt, die Daten bleiben (Tafelbilder, Wahl des Erscheinungsbilds). Ein Ablauf
  oder Widerruf sperrt nie, solange ein Zweitbildschirm verbunden oder die Tafel offen ist, höchstens aber zwölf Stunden länger. Das gilt für
  jede Quelle der Freischaltung, auch für eine Schullizenz.
- **E5 – Gescheiterte Abbuchung:** Apples Kulanzzeitraum (16 Tage) statt einer eigenen Nachfrist.

### Consequences

- Gut: wiederkehrende Einnahmen; wer kein Abo will, hat eine Wahl.
- Schlecht: Werbung mit „kein Abo“ entfällt, und der Einmalkauf kostet doppelt so viel wie geplant (Q-30: 14,99–19,99 €).
- Schlecht: Drei Angebote brauchen eine Entscheidung mehr als eines. Das hervorgehobene Jahresabo nimmt sie den meisten ab.
- Schlecht: Abo und Einmalkauf können zugleich bestehen; Apple beendet das Abo nicht von selbst. Die App weist vor und nach dem Kauf darauf hin.
- Grenze: Im Flugmodus kennt das Gerät eine Verlängerung erst wieder mit Netz. Bis dahin kann ein verlängertes Abo als abgelaufen gelten.

### Confirmation

- Kern-Tests `UnlockRulesTests`: Kennungen, Widerruf, Aufschub und dessen Ende, Ersparnis.
- App-Tests `UnlockTests`: Abo schaltet frei, Ablauf sperrt, Aufschub beim Zeigen.
- Sandbox am Gerät: Prüfliste, Abschnitt „Erscheinungsbild und Kauf“.

## Pros and Cons of the Options

### Nur der Einmalkauf

- Gut: einfachste Botschaft, wenig Code.
- Schlecht: keine laufenden Einnahmen.

### Nur Abo

- Gut: planbarste Einnahmen.
- Schlecht: Lehrkräfte zahlen privat; ohne Ausweg lehnen viele ein Abo ab.

## More Information

- Schulen kaufen per Jahreslizenz mit Staffelpreis außerhalb des App Stores: ADR-0034, FR-18.8.
- Verworfen: 9,99 € im Jahr neben 14,99 € einmalig. Der Einmalkauf wäre nach anderthalb Jahren günstiger, das Abo hätte kaum jemand gewählt.
- Apple, App Review Guidelines 3.1.2 (Abos); StoreKit `Transaction.currentEntitlements`; gelesen 2027-01-01.
