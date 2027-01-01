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

## Rechnungen (Abschnitt B, Plan 34)

Gebaut auf `feature/rechnungen`: Auftrag, Angebot, Rechnung, Storno, Nachbestellung, Zahlung, Versand, Erinnerung, Ausfuhr, Sicherung (FR-18.8).
Migration 5. Die Einzelregeln sind delegiert, umgesetzt mit Subagenten ohne erneute Planabnahme („mach weiter bis alles fertig ist“).

### Entschieden, mit Grund und Kosten

- **Auch die einzelne XML-Datei wird eingefroren:** Ausgestelltes darf sich nicht ändern (ADR-0034, E1). Kosten: etwas Platz.
- **Aufträge ohne Rechnung gehen mit der Schule:** Eine Schule ohne Rechnung darf man löschen (FR-18.5). Kosten: Auch ein Angebot ist dann weg.
- **Nach Ablauf der Frist** wird erst die Zahlung, dann das Storno, dann die Rechnung gelöscht, zuletzt der Auftrag ohne verbleibenden Beleg, gleich
  in welchem Stand (Datensparsamkeit). Das steht im Protokoll.
- **Lizenz als Kette:** Jeder angenommene Auftrag merkt sich die Lizenz davor und danach; Ändern und Ablehnen rechnen alle späteren neu. So hängt das
  Ergebnis nicht an der Klickreihenfolge. Kosten: Nach einer Änderung von Hand zieht der Betreiber die Lizenz selbst nach.
- **Ablehnen und Zurücknehmen nehmen die Codes sofort zurück,** auch direkt bei einem angenommenen Auftrag ohne gültige Rechnung; der Umweg war nicht
  auffindbar.
- **Ein früheres Ende verkürzt die Lizenz nie.** Kosten: im ungünstigen Fall zu viele Codes im Folgejahr; auf der Annehmen-Seite sichtbar.
- **Steuerart nur ab einem Tag nach dem letzten Beleg,** damit ein Tippfehler nicht endgültig ist. Kosten: rückwirkend nur über Storno und Steuerberater.
- **Anrechnung:** der tatsächlich bezahlte Zuschlag nach Rabatt, erkannt an einem Merkmal der Position statt am Namen. Kosten: Nach 100 % Rabatt zahlt
  die nächste Bestellung den vollen Mindestbetrag.
- **Geänderte Codes ohne geänderte Positionen** verlangen eine ausdrückliche Wahl, sonst passen Preis und Lizenz still nicht zusammen.
- **Sicherung nach jedem Beleg und `--last-number` beim Zurückspielen,** damit keine Nummer doppelt vergeben wird. Aufgeräumt wird nach Tagen, nicht
  nach Dateizahl, weil viele Neustarts sonst den Zeitraum verkürzen. Kosten: Gelöschtes bleibt bis zu 30 Tage in den Sicherungen.
- **Vorjahresumsatz gegen 25.000 €** prüft die Übersicht zusätzlich, solange Kleinunternehmer eingetragen ist. Kosten: ein Hinweis mehr im Januar.
- **Warnung vor einer Anrechnung ohne Zuschlag** zählt zu dem, was die Ausstellen-Seite gezeigt haben muss; eine veraltete Seite stellt nichts aus.
- **Kürzere Anschlusslizenz:** Sie kürzt die Codes sofort; jetzt nur ein deutlicher Hinweis, weil es noch keine Codes gibt. Kosten: vor Teil C
  eventuell eine weitere Migration (Q-118).
- **Ohne Zustimmung zur E-Rechnung warnt der Versand, sperrt aber nicht;** sie kann gerade erst eingeholt sein. Kosten: Eine Warnung lässt sich übersehen.
- **Datenschutzseite erst mit den Schulanfragen,** weil ihr Wortlaut mit der anderen Sitzung abgestimmt ist; bis dahin bleibt `BACKUP_DIR` aus.
  Kosten: bis dahin keine Rechnung.

### Verworfen

- Lizenz je Auftrag nur um die Differenz ändern: Bauen mehrere Aufträge aufeinander auf, konnte Ablehnen eine gültige Lizenz löschen.
- Jede Nachbestellung für sich staffeln: Zwei kleine Bestellungen kosten dann mehr als eine große.
- Zuschlag am Namen der Position erkennen: Umbenennen hätte die Anrechnung still verhindert.
- Schule beim Ablehnen sperren: Sie kann zurücktreten, ohne etwas falsch gemacht zu haben.

### Bewusst liegen gelassen

Gemeinsame Helfer zwischen den Seitenmodulen sind noch nicht aufgeräumt. Es können 31 statt 30 Sicherungen liegen. Endet der Prozess mitten im
Sichern, kann eine unverschlüsselte Kopie im temporären Ordner zurückbleiben. Ein Commit trägt einen anderen Modellnamen im Trailer; er bleibt, weil
nicht umgeschrieben wird.

### Offen

- Andreas: Q-116, `DATA_KEY`, Ordner für die Sicherung, E-Mail mit SMTP und Netzfreigabe oder bewusst ohne; alles in `docs/release/pruefliste.md`,
  Abschnitt 22.
- Die Rücksicherung ist im echten Stack noch nicht gelaufen, der Versand nicht an einem echten Mailserver.
- Q-118 vor Teil C.

## Weiter

Schulanfragen (Plan 35, FR-18.9), zusammen mit der Datenschutzseite. Danach die Schritte vor der ersten echten Rechnung. Teil C erst nach der Antwort
von Apple.
