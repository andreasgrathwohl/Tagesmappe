---
status: proposed
date: 2027-01-01
reversibility: one-way
area: dienst
---

# ADR-0033 — Schulversion als eigene App mit Schullizenz

- Amends: ADR-0015

> Weg 1 gewählt und Entwurf abgenommen von Andreas am 2027-01-01, mit der Ergänzung „Funktionen freigeben“.
> `proposed`, bis Apple antwortet (Q-114). Lehnt Apple ab, wird der Weg in die App neu entschieden.

## Context and Problem Statement

Schulen sollen Frontstage für ihr Kollegium kaufen: Die Schule bestellt beim Betreiber, zahlt per Rechnung und verteilt Zugangscodes, die
sie selbst sperren kann (FR-13.2). Der Einmalkauf (FR-13) lässt sich nicht sammelweise kaufen (RISK-7). Zu entscheiden ist, in welcher App
eine Lehrkraft den Code einlöst und wie die App ohne Netz weiß, was freigeschaltet ist.

`one-way`, weil ausgelieferte Apps, verkaufte Lizenzen und verteilte Codes sich nicht zurückholen lassen.

## Decision Drivers

- Apples Richtlinien: 3.1.1 verbietet eigene Lizenzschlüssel zum Freischalten; 3.1.3(c) erlaubt den Zugang zu vorab Gekauftem, wenn die App
  nur direkt an Organisationen für ihre Beschäftigten verkauft wird; 4.3(a) spricht gegen mehrere Kennungen derselben App
- Der Einzelverkauf darf nicht gefährdet werden
- Im Unterricht fällt keine bezahlte Funktion aus, weil Netz oder Dienst fehlen
- Weder Schule noch Betreiber sehen Unterrichtsdaten oder wann jemand die App benutzt (NFR-2)
- Eine Lehrkraft verliert beim Sperren oder beim Lizenzende keine Daten

## Considered Options

1. **Eigene App „Frontstage Schule“ mit Zugangscode.**
2. Codefeld in der heutigen App.
3. Bezahlte Fassung über Apple School Manager (bisheriges FR-13.2).

## Decision Outcome

**Entscheidung: Option 1**, vorbehaltlich der Antwort von Apple.

- **E1 – Eigene App, gleicher Quellcode.** Eigene Kennung, eigener Name, unterscheidbares Symbol. Kein Kauf, kein Kaufangebot und kein Hinweis
  auf andere Kaufwege. Was bezahlt ist, bleibt gleich geregelt (FR-13); nur die Quelle der Freischaltung ist eine andere.
- **E2 – Ein Zugangscode je Lehrkraft,** für bis zu fünf Geräte. Die Schule erzeugt, sperrt und ersetzt ihn im Schulportal (FR-13.3).
  Ersetzen setzt alle Geräte zurück; ein einzelnes meldet die Lehrkraft in der App ab. Auch ein gesperrter oder abgelaufener Code öffnet die App,
  nur mit dem kostenlosen Kern und ohne Geräteplatz, damit nach einer Neuinstallation niemand um seine Daten kommt.
- **E3 – Signierte Bestätigung.** Der Dienst stellt sie aus, sie gilt 30 Tage. Die App erneuert sie höchstens einmal am Tag und prüft sie ohne
  Netz. Eine Sperre wirkt beim nächsten Kontakt, spätestens nach 30 Tagen. Sperre und Ablauf der Bestätigung wirken nie, während etwas am
  Zweitbildschirm gezeigt wird, sondern erst nach dem Beenden.
- **E4 – Lizenzende.** Die bezahlten Funktionen bleiben 30 Tage mit Hinweis an. Keine Bestätigung gilt länger als bis zum Ende dieses
  Nachlaufs. Danach läuft der kostenlose Kern weiter, alle Daten bleiben. Sperrt der Betreiber die Schule, gibt es
  keinen Nachlauf, und das Schulportal ist nur noch lesbar.
- **E5 – Funktionsfreigabe.** Die Schule schaltet im Schulportal Funktionen wie die Klassenliste für alle ihre Codes frei (FR-13.4). Die Freigabe
  steht in der signierten Bestätigung; nach Sperre oder Lizenzende gilt die zuletzt bekannte weiter. Unbekannte Funktionen übergeht die App.
- **E6 – Übertragen wird nur** der Code, eine zufällige Gerätekennung und die Geräteart. Dazu speichert der Dienst das Datum der letzten
  Erneuerung, um alte Geräteplätze freizugeben; in keiner Oberfläche ist es zu sehen.
- **E7 – Signierschlüssel** ist ein eigenes Geheimnis mit Kennung. Die App trägt nur öffentliche Schlüssel, darunter einen Ersatz.

Offen bleibt der Vertrieb am Mac (Q-115).

### Consequences

- Gut: Eine Ablehnung durch Apple träfe den Einzelverkauf nicht.
- Gut: Die Schule verwaltet ihre Codes selbst, der Unterricht hängt nicht am Dienst.
- Schlecht: zweiter Store-Eintrag, zweite Prüfung, längerer Release.
- Schlecht: Eine Sperre wirkt ohne Kontakt erst nach bis zu 30 Tagen.
- Schlecht: Der Dienst hält jetzt Lizenz- und Kontaktdaten der Schulen (NFR-2, RISK-12); voraussichtlich ist ein Vertrag zur
  Auftragsverarbeitung nötig (Q-117).
- Schlecht: Ist der Dienst länger als 30 Tage gestört, enden die bezahlten Funktionen in der Schul-App.
- Grenze: Die Funktionsfreigabe gilt nicht in der privaten App derselben Person.

### Revisit if

- Apple lehnt ab oder verlangt einen anderen Aufbau. Nächste Möglichkeit ist eine Custom App über Apple School Manager; sie setzt voraus, dass
  die Schule diesen benutzt.

### Confirmation

- Vor dem Bau: Antwort von Apple, eingetragen in `docs/release/apple-anfrage-schulversion.md`.
- Die Abnahmekriterien zu FR-13.3 bis FR-13.5 entstehen mit ihrem Plan.

## Pros and Cons of the Options

### Codefeld in der heutigen App

- Gut: ein Eintrag, ein Bau.
- Schlecht: widerspricht 3.1.1 dem Wortlaut nach und gefährdet die bestehende App.

### Bezahlte Fassung über Apple School Manager

- Gut: Apple rechnet ab.
- Schlecht: keine eigene Rechnung, kein Deaktivieren durch die Schule.

## More Information

- Entwurf: `docs/superpowers/specs/2027-01-01-schulmodus-design.md`, Teil 3 und 4
- Anfrage an Apple: `docs/release/apple-anfrage-schulversion.md` (abgeschickt am 2027-01-01, noch keine Antwort); Wortlaut der Richtlinien dort geprüft
- Anforderungen: FR-13.2 bis FR-13.5, FR-18.5, RISK-7, RISK-27
