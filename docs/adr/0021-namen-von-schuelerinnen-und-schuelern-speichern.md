---
status: accepted
date: 2026-12-12
reversibility: one-way
area: daten
---

# ADR-0021 — Namen von Schülerinnen und Schülern für den Sitzplan speichern

> Angenommen, entschieden von Andreas am 2026-12-12: Option 1, E1, E2, E3 und E4 jeweils „ja“.

## Context and Problem Statement

Die App speichert bisher keine Schülerinnen und Schüler (Out of Scope: „Schüler-, Eltern- und
Verwaltungsfunktionen“). Ein Sitzplan (FR-22) braucht Namen: Wer sitzt wo, wer darf nicht neben wem sitzen, wer muss
nach vorne. Das sind personenbezogene Daten Minderjähriger, auf einem oft privaten Gerät und am Datenort der
Lehrkraft (iCloud oder OneDrive, ADR-0012), siehe RISK-15.

Die Entscheidung ist one-way: Nach dem ersten Release liegen die Namen bei den Lehrkräften, und Zusagen in der
Datenschutzerklärung der Startseite (FR-19.1) und im Hilfeartikel „Datenschutz“ hängen daran. Ein späteres „doch
nicht“ müsste vorhandene Daten auf fremden Geräten und Datenorten löschen lassen.

Dazu gilt die Vorgabe von Andreas vom 2026-12-08: „Noten der Schüler dürfen nicht abgespeichert werden. Das ist
datenschutzrechtlich nicht vereinbar.“ (Out of Scope, FR-21.)

## Decision Drivers

- So wenig Personendaten wie möglich: nur, was der Sitzplan wirklich braucht.
- Der Sitzplan muss in der Vertretung und beim Neusetzen ohne Zettel brauchbar sein.
- Derselbe Sitzplan am Mac und am iPad, ohne einen zweiten Speicher neben dem Abgleich.
- Nichts, über das Noten, Einschätzungen oder Gesundheitsangaben unbemerkt in die App gelangen.
- Die Klasse sieht nie, welche Regeln für sie gelten (Bildschirmspiegelung, Q-19).

## Considered Options

1. **Namen speichern, so wenig wie möglich** (mit den Einzelpunkten E1 bis E4).
2. **Nur Kürzel oder Nummern;** die Namensliste führt die Lehrkraft außerhalb der App.
3. **Namen nur auf einem Gerät,** nie am Datenort.
4. **Keinen Sitzplan bauen.**

## Decision Outcome

**Entscheidung: Option 1, mit E1, E2, E3 und E4 jeweils „ja“** (Andreas, 2026-12-12).

### Einzelpunkte

- **E1 — Anzeigename (ja):** ein freies Feld, Vorschlag im Platzhalter „Vorname und Anfangsbuchstabe“, 1 bis 40
  Zeichen. Kein Nachname-Feld, kein Geburtsdatum, keine Kontaktdaten, kein Foto.
- **E2 — Geschlecht, optional (ja):** `female`, `male` oder keine Angabe. Einziger Zweck ist der Wunsch
  „Junge/Mädchen gemischt“ (`alternateGender`). Nur im Editor unter „Einrichten“ sichtbar.
- **E3 — Gleicher Datenort wie alles andere (ja):** Namen werden über iCloud bzw. OneDrive abgeglichen. Vor der
  ersten Namenseingabe erscheint einmal ein Hinweis: Die Regelung der Schule gilt; Verweis auf den Hilfeartikel
  „Datenschutz“.
- **E4 — Sitzplan mit Namen auf dem Zweitbildschirm (ja):** nur auf ausdrücklichen Tipp, nur Namen an Plätzen, nie
  Regeln oder Geschlecht. Gehört zum Klassenbildschirm und damit zum Einmalkauf (FR-13).

### Feste Folgen von Option 1

- Keine Leistungs- oder Verhaltensangaben, **kein Notizfeld und kein Freitext je Person, keine Begründung an
  Regeln.** Eine Person hat genau: Anzeigename, wahlweise Geschlecht, Reihenfolge. Ein Sitzplan hat einen Namen und
  einen Raumnamen, sonst keinen Freitext. Tests halten die Feldlisten fest.
- Gelöscht wird nie von selbst. Ist das Schuljahr einer Klassenliste vorbei, bietet die App das Löschen an;
  „Klassenliste löschen“ entfernt Personen, Regeln und Sitzpläne dieser Klasse.
- Namen stehen nie in Protokollen (`Logger`, `print`), Geräteangaben, Widgets, Benachrichtigungen oder Kurzbefehlen.
  Auf Oberflächen mit Namen bietet die Rückmeldung kein Fensterfoto an.
- Sitzregeln und Geschlecht erscheinen nur im Editor unter „Einrichten“. Die Ansicht in der Stunde und der
  Zweitbildschirm zeigen nur Anzeigenamen an Plätzen, weil die Tagesansicht per Bildschirmspiegelung für die Klasse
  sichtbar sein kann (Q-19).

### Consequences

- Gut, weil der Sitzplan in Vertretung und beim Neusetzen ohne Zettel funktioniert und auf allen Geräten derselbe ist.
- Gut, weil das Modell keinen Platz für Noten, Einschätzungen oder Begründungen hat: Was nicht gespeichert werden
  darf, kann auch nicht hineinrutschen.
- Schlecht, weil die App erstmals Personendaten Minderjähriger hält (RISK-18). Kosten: Hinweis vor der ersten
  Eingabe, Löschangebot, Abschnitt im Hilfeartikel „Datenschutz“, Prüfung der Datenschutzerklärung (FR-19.1).
- Schlecht, weil Namen mit am Datenort liegen; welcher Datenort an einer Schule zulässig ist, entscheidet deren
  Regelung, nicht die App.
- Schlecht, weil ein Sitzplan auf dem Smartboard fotografiert werden kann; das Restrisiko trägt RISK-18.

### Confirmation

- Kern-Test `studentPayloadHasOnlyAllowedFields` (Feldlisten der drei Datenordner-Inhalte).
- App-Test `studentRecordHasOnlyAllowedFields` (Attribute der Entität).
- App-Test `noCaptureWhilePersonalDataVisible` (kein Fensterfoto auf Oberflächen mit Namen).
- App-Test `secondScreenContentCarriesOnlyNames` (der Zweitbildschirm bekommt nur Aufbau und Namen).
- Suche nach `Logger`/`print` mit Namen im App-Code bleibt leer.

## Pros and Cons of the Options

### Namen speichern, so wenig wie möglich

- Gut, weil der Sitzplan ohne Hilfsliste lesbar ist, auch für die Vertretung.
- Gut, weil derselbe Abgleich wie für alles andere gilt; kein zweiter Speicher.
- Schlecht, weil Personendaten Minderjähriger am Datenort liegen.

### Nur Kürzel oder Nummern

- Gut, weil datensparsam.
- Schlecht, weil in Vertretung und beim Neusetzen kaum brauchbar: Die Lehrkraft muss die Nummern im Kopf oder auf
  Papier zuordnen, und genau das soll der Sitzplan ersparen.

### Namen nur auf einem Gerät

- Gut, weil die Namen den Datenort nie erreichen.
- Schlecht, weil der am Mac gebaute Sitzplan am iPad fehlt und es einen zweiten Speicher neben dem Abgleich bräuchte
  (eigene Löschwege, eigene Sicherung).

### Keinen Sitzplan bauen

- Gut, weil keine Personendaten entstehen.
- Schlecht, weil ein häufiger Wunsch von Lehrkräften offen bleibt (FR-22).
