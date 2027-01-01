# Sitzung 2027-01-01 – Schulmodus

Zweite Notiz des Tages; die andere Sitzung (Website, Abo) führt `2027-01-01.md`.

## Entschieden

- **Ablauf (Andreas):** Die Schule bestellt beim Betreiber, zahlt per Rechnung, Lehrkräfte bekommen Zugangscodes, die Schule verwaltet und sperrt sie.
- **Eigene App „Frontstage Schule“ (Andreas, ADR-0033 `proposed`):** passt am besten zu Apples Richtlinie 3.1.3(c). Verworfen: Codefeld in der
  heutigen App (widerspricht 3.1.1), bezahlte Fassung über Apple School Manager (keine eigene Rechnung, kein Sperren durch die Schule).
- **Rechnungen vollständig in der eigenen Verwaltung (Andreas, ADR-0034).** Verworfen: fremdes Rechnungsprogramm (doppelte Eingabe).
- **Schulen geben Funktionen wie die Klassenliste selbst frei (Andreas, FR-13.4).**
- **Preis (Andreas):** gestaffelte Jahreslizenz, netto je Code: 1–10 9,90 €, 11–30 7,90 €, 31–60 5,90 €, ab 61 4,90 €; mindestens 99 € je Rechnung. Jeder
  Stufenpreis gilt nur für die Codes der Stufe. Verworfen: ein Preis für alle Codes (31 wären billiger als 30).
- **Registrierung der Schulen (Andreas):** kommt dazu; der Entwurf schloss sie bisher aus. Entwurf folgt.
- **Zweiter Faktor (delegiert):** TOTP. Verworfen: Passkeys (mehr JavaScript, eigener Rückweg).

## Gebaut

Abschnitt A (Plan 33): Schulen, Rechnungsempfänger, Lizenzen, Übersicht, zweiter Faktor. Migration 4.

Verwaltungsseite neu gestaltet (UI-53, Q-47 beantwortet). Vier Design-Gutachten; die wichtigsten Befunde: Abgelaufene Lizenzen fielen nach dem Nachlauf
still aus der Übersicht, Stand und Notiz einer Rückmeldung konnten einander verdrängen, Fehler erschienen als JSON. Alles behoben.

**Zurückgestellt:** Eine Folge von Lizenzzeiträumen je Schule. Verlängern ändert weiter das Ende; das Formular warnt vor einem neuen Beginn. Den
Verlauf halten künftig die Rechnungen fest, sie frieren Zeitraum und Codes ein.

## Kosten

- Ohne `DATA_KEY` keine Schulen. Wer den Schlüssel verliert, verliert die Schuldaten.
- Unveränderbarkeit, Archiv und Sicherung der Rechnungen trägt künftig der Betreiber (RISK-28).
- Zwei offene Fenster überschreiben einander ohne Hinweis; bei einem einzigen Betreiber hingenommen.

## Offen

- Antwort von Apple, Fall 103060250483 (Q-114). Ohne sie werden Codes, Schulportal und Schul-App nicht gebaut.
- Andreas: `DATA_KEY` im Stack setzen, Gewerbe und Steuerart klären (Q-116), Vertrag zur Auftragsverarbeitung prüfen lassen (Q-117).

## Weiter

Abschnitt B (Rechnungen), danach Registrierung der Schulen.
