---
status: accepted
date: 2026-11-30
reversibility: two-way
area: daten
---

# ADR-0018 — Arbeitszeit außerhalb der App: schreiben nur über App Intents im App-Prozess, lesen aus einem Schnappschuss

- Amends: ADR-0017

## Context and Problem Statement

Andreas wünscht am 2026-11-30 Widget, Live-Aktivität und Kurzbefehle für die Arbeitszeit (FR-20.7). Widget und
Live-Aktivität leben in einer App-Erweiterung, also in einem eigenen Prozess ohne Zugriff auf die Speicherdatei der App,
die je nach Datenort in die private iCloud-Datenbank gespiegelt oder über den OneDrive-Abgleich mit einem Buch je Gerät
abgeglichen wird (ADR-0012). Zu entscheiden ist, wie Knöpfe in Widget und Live-Aktivität Start und Stopp auslösen und
woher sie ihre Anzeige bekommen.

## Decision Drivers

- Ein Stopp aus dem Widget muss das andere Gerät erreichen wie ein Stopp in der App (ADR-0017)
- Kein zweiter Schreiber an der Speicherdatei bzw. am Buch des Abgleichs
- Keine Verlegung bestehender Daten, kein Server (NFR-2)

## Considered Options

- App Intents mit `LiveActivityIntent` (Ausführung im App-Prozess) + Schnappschuss in der App-Gruppe
- Speicherdatei in die App-Gruppe verlegen; Erweiterung liest und schreibt SwiftData selbst
- Befehls-Eingang in der App-Gruppe, den die App beim nächsten Start abarbeitet

## Decision Outcome

Chosen option: "App Intents mit `LiveActivityIntent` + Schnappschuss", because jede Änderung so im selben Prozess und mit
demselben `DataStore` geschieht wie in der App und sofort in den Abgleich geht. Laut Apple führt das System Intents mit
`LiveActivityIntent` im Prozess der App aus, auch wenn sie aus einem Widget oder einer Live-Aktivität kommen; Kurzbefehle
und Siri laufen ohnehin im App-Prozess. Die Erweiterung liest nur einen kleinen Schnappschuss (JSON in den
`UserDefaults` der App-Gruppe), den die App nach jeder Änderung schreibt. Entscheidung delegiert, getroffen 2026-11-30.

### Consequences

- Good, because Speicherdatei, Abgleich und Zusammenführen bleiben unverändert; ein Knopf im Widget ist ein Tipp in der App.
- Good, because rückgängig zu machen: Erweiterung und Intents entfernen, nichts an den Daten ändert sich.
- Bad, because die App muss für jeden Knopf im Hintergrund starten (kurze Verzögerung) und die App-Gruppe braucht eine
  Kennung im Entwicklerkonto (Platzhalter `group.com.example.frontstage`, Build-Einstellung `APP_GROUP_ID`).
- Bad, because der Schnappschuss kann veralten, wenn das andere Gerät stoppt und dieses Gerät den Abgleich nicht im
  Hintergrund erhält; die laufende Dauer zählt dann weiter, bis die App aktiv wird. Sichtbar, nicht datenverändernd.
- Bad, because am Mac (macOS 26 ohne `LiveActivityIntent`) ein Intent im Prozess der Erweiterung liefe, die nicht
  schreibt. Die Widget-Knöpfe sind dort deshalb Links (`frontstage://worktime/start/<tätigkeit>`, `…/stop`), die die
  App ausführt – sie holen Frontstage nach vorn. Das kleine Mac-Widget hat keine Knöpfe: Läuft eine Erfassung, stoppt
  ein Tipp auf die ganze Fläche (`widgetURL`), sonst öffnet er den Bereich. Die Kopien der Intents in der Erweiterung
  sind für Kurzbefehle, Siri und Spotlight unsichtbar (`isDiscoverable = false`), damit dort keine wirkungslose zweite
  Aktion erscheint.
- Good, because ein Intent aus Widget oder Live-Aktivität wartet, bis ActivityKit das Beenden bzw. Aktualisieren
  angenommen hat, bevor `perform()` zurückkehrt; hält das System die App danach an, bleibt keine Live-Aktivität stehen.

### Confirmation

Kern-Tests für den Schnappschuss; App-Tests für Intents über die Brücke; AK-77 am Gerätepaar.

## More Information

Apple: „Adding interactivity to widgets and Live Activities“ (Ausführung von `LiveActivityIntent` im App-Prozess).
Design `docs/superpowers/specs/2026-11-30-arbeitszeit-ausbau-design.md`; PRD FR-20.7 bis FR-20.9; UI-19.
