# Übergabe: Sitzplan nur nach Bestätigungsdialog auf dem Klassenbildschirm

Stand 2026-12-16. Geschrieben am Ende einer Sitzung, in der nichts am Code geändert wurde.

## Auftrag

Vorgabe von Andreas vom 2026-12-16 zu E4 aus ADR-0021, wörtlich: „ja. aber nur auf dem klassenbildschirm nach
dialogbestätigung!“

Gemeint ist: Der Sitzplan mit Namen erscheint nur auf dem Klassenbildschirm (Zweitbildschirm) und erst, nachdem ein
Dialog das bestätigt hat. Bisher genügt ein einzelner Tipp, eine Rückfrage gibt es nicht.

## Was schon feststeht, nicht neu verhandeln

- Der Funktionsstopp ist seit 2026-12-12 aufgehoben (TestFlight v0.1.0 ist draußen), siehe `docs/sessions/2026-12-12.md`.
- ADR-0021 ist angenommen (2026-12-12): Option 1, E1 bis E4 jeweils „ja“. Es gibt keine Noten, kein Notizfeld und
  keinen Freitext je Person.
- Notenschlüssel (FR-21) und Sitzplan (FR-22) sind gebaut und auf `main`.

## Wo der Sitzplan heute ohne Rückfrage auf den Klassenbildschirm geht

| Stelle | Gerät |
|---|---|
| `Frontstage/UI/Seating/SeatingPlanSheet.swift:219`, Knopf „Am Smartboard zeigen“ (`showSeatingPlan`) | iPad |
| `Frontstage/UI/MacOverview/SecondScreenPanel.swift:145`, `select(.seatingPlan)` | Mac |
| `Frontstage/UI/DayView/ControlRoomView.swift:278`, `select(.seatingPlan)` | iPad |
| `Frontstage/SecondScreen/SmartboardBar.swift`, Knopf und Menü mit `.seatingPlan` (Zeilen 152 bis 155 und 258 bis 261) | iPad |

Die Zeilennummern gelten für `origin/main` am 2026-12-16.

## Vorschlag zur Umsetzung

- Den Dialog an einer Stelle durchsetzen statt an vier, also in `SecondScreenState.showSeatingPlan` und
  `select(.seatingPlan)` (`Frontstage/SecondScreen/SecondScreenState.swift`). Dann kann ein späterer Einstieg den
  Dialog nicht vergessen. Ein Weg dafür: Der Zustand merkt sich die Anfrage, und ein gemeinsamer
  `confirmationDialog` zeigt sie an. Erst „Zeigen“ schaltet den Inhalt um.
- Die Bestätigung gilt nur für das eine Mal und wird nicht gespeichert. Jedes erneute Zeigen fragt wieder.
- Der Dialog nennt den Sitzplan und sagt, dass die Klasse die Namen sieht. Die Texte kommen nach
  `Localizable.xcstrings`, mit englischen Schlüsseln.
- Die bestehende Regel bleibt: Am Klassenbildschirm stehen nur Anzeigenamen an Plätzen, nie Regeln oder Geschlecht.
- Tests: Ohne Bestätigung schaltet die Anfrage nicht auf `.seatingPlan` um, mit Bestätigung schon. Die Logik, wo es
  geht, so legen, dass sie ohne Oberfläche testbar ist.

## Dokumente im selben Durchgang

- ADR-0021 nicht umschreiben. Stattdessen eine neue ADR-0024 mit `- Amends: ADR-0021` (die höchste vorhandene
  Nummer ist 0023; vor dem Vergeben `main` prüfen).
- PRD: FR-22.6 ergänzen, eine Zeile unter `## Changes` und ein neues AK. Die nächste freie AK-Nummer auf `main`
  suchen.
- Hilfeartikel zum Sitzplan bzw. „Datenschutz“ prüfen, ob der Ablauf dort beschrieben ist.
- Eine Sitzungsnotiz unter `docs/sessions/`.

## Offene Frage

Spiegelt das iPad seinen Bildschirm, statt einen zweiten Bildschirm zu nutzen, sieht die Klasse das Sitzplan-Blatt
selbst, und das ohne Dialog. Ob das Blatt bei Spiegelung warnt oder die Namen ausblendet, ist eine Entscheidung für
Andreas und kommt als offene Frage (`Q-n`) in die Dokumente.

## Git und CI

- Der Haupt-Checkout `C:\Dev\Tagesmappe` steht auf `fix/mac-vorbereiten-absturz` mit zwei Commits, die noch nicht auf
  `main` sind. Dort nicht den Branch wechseln. Einen eigenen Worktree von `origin/main` nehmen, etwa mit dem Branch
  `feature/sitzplan-dialog`.
- Die Änderung berührt App-Code. Vorher `.\scripts\swift-parse.ps1` laufen lassen, danach höchstens einen
  `ci.yml`-Lauf am Ende.
