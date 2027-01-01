---
status: accepted
date: 2027-01-01
reversibility: one-way
area: dienst
---

# ADR-0034 — Rechnungen im eigenen Dienst

- Amends: ADR-0015

> Entscheidung von Andreas vom 2027-01-01: Rechnungen vollständig in der eigenen Verwaltung. Die Einzelregeln stehen im abgenommenen Entwurf.

## Context and Problem Statement

Schulen zahlen per Rechnung (FR-13.2). Zu entscheiden ist, ob der Betreiber Angebot, Rechnung, Zahlung, Erinnerung und Storno in der eigenen
Verwaltung führt oder in einem Rechnungsprogramm.

`one-way`, weil gestellte Rechnungen unverändert acht Jahre aufzubewahren sind (§ 14b UStG) und Nummernkreis und Archiv deshalb im Dienst bleiben,
auch wenn später ein anderes Programm übernimmt.

## Decision Drivers

- Der Betreiber will Schulen, Lizenzen und Rechnungen an einem Ort erledigen
- Eine gestellte Rechnung darf sich nicht ändern lassen und nicht verloren gehen
- Öffentliche Auftraggeber können eine XRechnung mit Leitweg-ID verlangen
- Der Dienst bleibt ein Prozess mit SQLite (ADR-0015)

## Considered Options

1. **Vollständig in der eigenen Verwaltung.**
2. Rechnungsprogramm, in der Verwaltung nur der Status.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Ausstellen friert ein.** Ein Entwurf ist frei änderbar und hat keine Nummer. Ausstellen vergibt in einer Transaktion die nächste Nummer
  (`RE-JJJJ-NNNN`), friert Inhalt, Absender, Empfänger und Steuerart ein und erzeugt die Dateien mit Prüfsumme. Danach verhindert auch die
  Datenbank Ändern und Löschen; einzige Ausnahme ist das Löschen nach Ablauf der Aufbewahrung, mit Protokoll.
- **E2 – Korrigieren heißt stornieren,** mit eigener Stornorechnung (`ST-JJJJ-NNNN`) und Bezug. Ein Storno ändert keine Lizenz.
- **E3 – Steuerart** „Kleinunternehmer § 19“ oder „Regelbesteuerung 19 %“ mit Gültig-ab-Datum. Umstellen kann sie nur der Betreiber, nie der Dienst;
  offene Angebote listet die Verwaltung dabei auf.
- **E4 – Formate:** PDF mit eingebetteten Daten (ZUGFeRD, Profil EN 16931), auf Wunsch XRechnung. Tests prüfen beide gegen den offiziellen
  Validator.
- **E5 – Aufbewahrung** acht Jahre ab Jahresende, ausgenommen vom Löschlauf der Rückmeldungen (FR-18.2).
- **E6 – Protokoll,** das nur wächst: Ausstellen, Versand, Zahlung, Storno, Einstellungen.
- **E7 – Sicherung ist Voraussetzung** für die erste echte Rechnung: täglich verschlüsselt an einen zweiten Ort, mit nachgewiesener Rücksicherung.
- **E8 – Absenderdaten** liegen nur in der Laufzeitdatenbank, nie im Repository.

Nicht enthalten: Ausgaben, EÜR, Steuererklärung, Bankanbindung und Online-Bezahlung. Für den Steuerberater gibt es eine Ausfuhr.

### Consequences

- Gut: ein Ort für alles, keine doppelte Eingabe.
- Schlecht: Unveränderbarkeit, Archiv, Sicherung und Verfahrensbeschreibung liegen beim Betreiber (RISK-28).
- Schlecht: Ändern sich Steuerrecht oder Rechnungsformate, muss der Dienst nachziehen.
- Schlecht: Der Dienst hat im Stack bisher keinen Weg nach außen; E-Mail-Versand und Sicherung brauchen eine bewusste Änderung am Netz.

### Confirmation

- Vor der ersten echten Rechnung: Gewerbe und Steuerart geklärt (Q-116), Muster vom Steuerberater gesehen, Rücksicherung nachgewiesen.
- Die Abnahmekriterien zu FR-18.8 entstehen mit ihrem Plan.

## Pros and Cons of the Options

### Rechnungsprogramm, in der Verwaltung nur der Status

- Gut: Ein fremdes Programm trägt Format und Archiv.
- Schlecht: zweites Programm, doppelte Eingabe.

## More Information

- Entwurf: `docs/superpowers/specs/2027-01-01-schulmodus-design.md`, Teil 2; Gesetzestexte dort gelesen am 2027-01-01, keine Steuerberatung
- Anforderungen: FR-18.8, NFR-2, RISK-28, Q-116
