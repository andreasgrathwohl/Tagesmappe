# Schulen gewinnen: Startseite, Hinweiskarte, Flyer – Plan 37

**Ziel:** Wer Frontstage nicht kennt, versteht das Angebot für Schulen und findet zur Anfrage.
**Freigabe:** Andreas, 2027-01-02 („Passt so“): eigener Abschnitt „Für dein ganzes Kollegium“ mit Preis und Knopf, kleine Karte am unteren Rand nach etwa
30 Sekunden und etwas Scrollen statt eines Pop-ups, Flyer für Schulleitungen mit QR-Code zu `/schule/`. Alles Weitere ist delegiert.
**Nummern:** FR-19.5, AK-227 bis AK-229, UI-54. (FR-18.10, ADR-0036, AK-221 bis AK-226, RISK-31 gehören Plan 36.)

## Regeln
- Abschnitt und Karte gibt es nur bei eingeschalteten Anfragen (`<template data-if="requests">`, `index_sections()` in `main.py`, `legal.py`). Ausgeschaltet
  bleibt die Startseite im sichtbaren Inhalt wie heute.
- **Preis:** „ab 4,90 € netto je Lehrkraft und Schuljahr“, Betrag aus der Preisstaffel der Einstellungen wie im Anfrageformular
  (`school_requests/routes.py`), nicht fest im Text; der niedrigste Preis gilt erst ab einer Zahl von Codes, und es gibt einen Mindestbetrag: beides ehrlich dazusagen.
  Nicht lesbar: Abschnitt ohne Preis. Die Startseite muss ohne Datenbank laden.
- Inhalt: Nutzen für das Kollegium, eine Rechnung statt einzelner Käufe, unverbindlich. Ehrlich bleiben: Die Fassung für Schulen ist **in Vorbereitung**;
  Codeverwaltung durch die Schule gibt es noch nicht. Verbote aus `docs/release/werbung.md` („Nie behaupten“) gelten.
- **Karte:** in `landing/assets/site.js` und `site.css`, kein Inline-Code, keine fremden Server. Erst nach 30 Sekunden sichtbarer Seite **und**
  mindestens einer Bildschirmhöhe Scrollen; nicht, solange der Abschnitt selbst, `#testen` oder der Fuß im Bild ist. Nimmt keinen Fokus, verdeckt keinen
  fokussierten Link und am Handy höchstens ein Viertel der Höhe, schließt per Knopf (44 Punkt) und Escape, kommt in diesem Aufruf
  nicht wieder. Speichert nichts, auch nicht `sessionStorage`: Die Datenschutzseite sagt das zu. Ohne JavaScript unsichtbar, `prefers-reduced-motion` beachten.
- **Flyer** A5 für Schulleitungen über `server/tools/build_marketing.py`, im Aussehen der vorhandenen unter `werbung/`, QR-Code zur Adresse von
  `/schule/` wie bei den anderen; keine Preise auf Papier außer „Staffelpreise auf der Website“. Fehlen die Ausgangsbilder, die schon fertigen unter
  `server/landing/assets/bilder/` benutzen. In `docs/release/werbung.md` eintragen: erst verteilen, wenn die Anfragen eingeschaltet sind.
- Gestaltung aus dem Vorhandenen (`DESIGN.md`, `site.css`); der Beschluss zu Abschnitt und Karte steht als UI-54.
- Nach Änderungen an `landing/assets/`: `uv run python tools/build_guide.py`.

## Aufgaben
1. Abschnitt mit Preis, Tests (an, aus, ohne Datenbank, andere Staffel).
2. Karte, im Browser geprüft (Chrome über Playwright: 320, 390, 820, 1440; hell, dunkel; Tastatur; Uhr vorstellen statt warten).
3. Flyer, gerendert angesehen.
4. PRD, DESIGN.md, ARCHITECTURE, Prüfliste Abschnitt 23, `werbung.md` im selben Durchgang.
