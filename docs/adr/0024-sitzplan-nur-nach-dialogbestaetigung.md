---
status: accepted
date: 2026-12-16
reversibility: two-way
area: daten
---

# ADR-0024 — Sitzplan mit Namen nur nach Bestätigung im Dialog auf dem Klassenbildschirm

- Amends: ADR-0021

> Vorgabe von Andreas vom 2026-12-16 zu E4 aus ADR-0021, wörtlich: „ja. aber nur auf dem klassenbildschirm nach
> dialogbestätigung!“

## Context and Problem Statement

ADR-0021, E4 erlaubt den Sitzplan mit Namen auf dem Zweitbildschirm „nur auf ausdrücklichen Tipp“. Gebaut war ein
einzelner Tipp ohne Rückfrage, an vier Stellen: „Am Smartboard zeigen“ im Blatt „Sitzplan“ (iPad), der Knopf
„Sitzplan“ in der Regieansicht (iPad), in der runden Leiste mit ihrem Menü (iPad) und in der Bedienung des
Zweitbildschirms der Stundenbühne (Mac). Ein Fehltipp bringt so die Namen einer Klasse vor die Klasse.

## Decision Drivers

- Namen Minderjähriger erscheinen nie aus Versehen vor der Klasse (RISK-18).
- Ein späterer Einstieg darf den Dialog nicht vergessen können.
- Nur auf dem Klassenbildschirm, also dem verbundenen Zweitbildschirm.

## Considered Options

1. **Ein Dialog vor jedem Zeigen, durchgesetzt im gemeinsamen Zustand des Zweitbildschirms.**
2. Ein Dialog je Aufrufstelle in der Oberfläche.
3. Einmal bestätigen und die Zustimmung speichern (je Klasse oder je Gerät).

## Decision Outcome

**Entscheidung: Option 1.**

- Den Sitzplan zeigen ist eine **Anfrage**: Der Zustand (`SecondScreenSelection` im Kern, `SecondScreenState` in der
  App) merkt sie sich und schaltet nichts um. Erst „Zeigen“ im Dialog bringt den Sitzplan an den Bildschirm,
  „Abbrechen“ lässt ihn, wie er ist. Einen Weg, der ohne Anfrage zeigt, gibt es nicht mehr.
- **Jedes Zeigen fragt neu**, auch das erneute Wählen eines schon einmal gezeigten Sitzplans. Gespeichert wird keine
  Zustimmung. Der Rückweg aus „Dunkel“ fragt nicht: Der Sitzplan war bestätigt und nur abgedunkelt.
- **Nur mit verbundenem Zweitbildschirm.** Ohne Verbindung entsteht keine Anfrage; Abstecken während des Dialogs lässt
  sie verfallen.
- Der Dialog nennt Klasse und Sitzplan und sagt, dass die Klasse die Namen sieht. Jede anfragende Ansicht zeigt ihn
  selbst (`seatingPlanConfirmation(host:)`), damit er in der obersten Darstellung steht, etwa im Blatt „Sitzplan“.
  Fehlt er an einer Stelle, erscheint dort nichts – der Sitzplan bleibt aus, statt ungefragt zu kommen.
- Unverändert aus ADR-0021: nur Anzeigenamen an Plätzen, nie Regeln oder Geschlecht.

### Consequences

- Gut, weil ein Fehltipp keine Namen mehr zeigt und neue Einstiege die Rückfrage erben.
- Gut, weil die Regel im Kern liegt und ohne Oberfläche getestet wird.
- Schlecht, weil jedes Zeigen einen Tipp mehr kostet, auch in derselben Stunde.
- Offen: Spiegelt das iPad seinen Bildschirm, sieht die Klasse das Blatt „Sitzplan“ selbst, ohne Dialog (Q-72).

### Verworfen

- **Option 2:** Vier Stellen müssten dieselbe Rückfrage pflegen; ein fünfter Einstieg könnte sie vergessen.
- **Option 3:** Widerspricht der Vorgabe („nach Dialogbestätigung“) für jedes Zeigen; eine gespeicherte Zustimmung
  gälte auch in einer anderen Klasse vor anderem Publikum.
