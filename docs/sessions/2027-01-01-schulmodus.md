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
- **Registrierung der Schulen (Andreas):** kommt dazu; der Entwurf schloss sie bisher aus. Umgesetzt als Schulanfrage, siehe unten.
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

### Nachtrag nach der Prüfung

- **Hinweise zu Aufträgen ohne Rechnung (15e624d):** Verlorener Lizenzeintrag, noch nicht begonnene, abgelaufene und entfernte Lizenz haben eigene
  Texte, damit der Hinweis nur sagt, was stimmt. Über 100.000 € im laufenden Jahr gilt der dringliche Wortlaut.
- **Beenden des Dienstes (a3abaf9):** Das Abbrechen einer Aufgabe beendete nur das Warten, nicht den Thread. Beenden wartet jetzt höchstens fünf
  Sekunden auf Aufräumen und Sicherung zugleich und lässt die Verbindung sonst offen, auch bei Abbruch während des ersten Laufs. Kosten: In diesem Fall
  schließt der Dienst die Datenbank nicht selbst.

## Schulanfragen (Plan 35, FR-18.9)

Gebaut auf `feature/schulanfragen`, Migration 6. Umgesetzt ohne erneute Planabnahme („Und Schul Registrierung“, „mach weiter bis alles fertig ist“);
der Schalter steht auf aus. Kosten: Umbau, falls Andreas den Ablauf anders will.

### Entschieden, mit Grund und Kosten

- **Anfrage statt Konto:** Zugang gibt es erst mit dem Schulportal.
- **Standard aus, Schalter in der Verwaltung:** Andreas liest den Rechtstext zuerst. Ausgeschaltet antworten Seite und Sendung mit 404 und einer
  lesbaren Seite.
- **Keine automatische Mail an die angegebene Adresse:** sonst Mailschleuder.
- **Kein Cookie, daher Prüfung der Herkunft:** Die Datenschutzseite verspricht, dass die Website kein Cookie setzt. Der Dienst prüft deshalb
  `Sec-Fetch-Site`, ersatzweise `Origin`. Kosten: Fehlen beide, nimmt er an; es gibt dort keine Anmeldung, die eine fremde Seite ausnutzen könnte.
- **Datensparsamkeit:** kein Telefon, kein Bundesland, keine IP-Adresse in der Datenbank (nur höchstens einen Tag im Arbeitsspeicher). Kosten: Das
  Bundesland trägt der Betreiber bei der Schule nach, wenn er es braucht.
- **Grenzen:** gespeichert werden je Absender höchstens 3 Anfragen je Stunde und 10 je Tag, über alle 50 je Stunde, offen höchstens 200, je Sendung
  32 KB. So kommt eine Schule mit einem gemeinsamen Anschluss durch, und ein Einzelner füllt den Platz nicht. Kosten: Eine vierte ehrliche Anfrage vom
  selben Anschluss wartet bis zu einer Stunde; viele Absender zusammen können den Platz trotzdem füllen (RISK-29).
- **Angenommene Schule ohne Bestellung wird gemeldet, nicht gelöscht:** Von Hand Ergänztes ginge verloren. Kosten: Die Frist hängt am Betreiber.
- **Als Bestellung zählt nur angenommener Auftrag, Beleg oder Lizenz:** sonst bleiben Kontaktdaten ohne Bestellung liegen. Kosten: Hinweis auch bei
  laufendem Angebot; „Heute Kontakt gehabt“ verschiebt ihn.
- **Datenschutzseite je nach laufender Funktion:** Sie soll nie weniger sagen, als läuft. Kosten: Bedingungen im Text; Bestellungen und Sicherungen
  erscheinen ohne eigenen Schalter, Andreas liest sie vielleicht erst nach dem Ausrollen. Der Abschnitt zu Anfragen bleibt nach dem Ausschalten,
  solange Angaben da sein können, also bis zu sechs Monate länger. Beim Abschnitt zu Bestellungen steht genau, was verschlüsselt ist, weil Beträge und
  Daten lesbar bleiben. Auch die Kurzfassung und der Stand der Seite richten sich danach. Für Bestellungen durch die Endprüfung geändert, siehe unten.
- **Gezählt wird nur Gespeichertes:** Tippfehler und Wiederholungen verbrauchen das Kontingent nicht. Durch die Endprüfung ergänzt, siehe unten.
- **Unsichtbare Zeichen werden still entfernt** wie in den übrigen Formularen, nicht gemeldet.
- **„Rechnung per E-Mail“:** Der Empfänger bekommt beim Annehmen die Adresse der Ansprechperson; ohne Anschrift steht der Wunsch in der Notiz. Kosten:
  Andreas ändert die Adresse, falls Rechnungen woanders hingehen.
- **Zurück-Taste kann eine zweite Anfrage erzeugen:** bleibt so, die Verwaltung markiert gleichnamige. Kosten: ein Handgriff.
- **Zweiter Faktor später ausgeschaltet:** Das Formular bleibt offen, die Einstellungen sagen es deutlich; stilles Schließen überraschte. Kosten:
  Anfragen warten.
- **Lieber zu viel melden:** Auch ein von Hand angelegter Empfänger ohne Schule gilt nach dem ersten Einschalten als übrig und hält den Abschnitt der
  Datenschutzseite. Kosten: Abschnitt und Hinweis eventuell länger sichtbar.
- **Häkchen zum Mitlöschen ist vorausgewählt,** außer der Empfänger ist älter als die Schule, auch wenn er nach dem Annehmen von Hand angelegt wurde: Er
  gehört zu keiner anderen Schule und steht namentlich da. Kosten: Empfänger neu anlegen.
- **Sperre mit Frist beim Speichern,** damit eine hängende Datenbank nicht alle Threads belegt.

### Nach der Endprüfung geändert

- **Grenze für alle Sendeversuche:** 20 je Minute und Absender, auch Wiederholungen. Anlass: Ein Absender, der auf 8 Verbindungen dieselbe Anfrage
  wiederholte, sperrte bei 150 gespeicherten Anfragen 23 von 30 anderen Schulen aus; danach keine mehr. Eine Wiederholung öffnet jetzt höchstens einen
  Datensatz statt aller. Dafür ist die Kennung einer geänderten Anfrage mit `DATA_KEY` aus Formular und Inhalt abgeleitet. Kosten: Kommt derselbe
  Angriff von sehr vielen Absendern, werden weiter einzelne abgewiesen (gemessen 4 von 30, vorher 25); das Log meldet es.
- **Abschnitt zu Bestellungen erst mit gespeicherten Daten,** nicht schon mit `DATA_KEY`: So ändert das Ausrollen öffentlich nichts, und Andreas liest
  den Text vor der ersten Schule. Ein Hinweis beim Anlegen und Annehmen der ersten Schule verweist auf die Vorschau, die auch ohne `DATA_KEY`
  erreichbar ist. Kosten: eine Datenbankabfrage je Aufruf der Seite.
- **Zurückspielen schaltet das Formular immer aus:** lieber einmal neu einschalten als unbemerkt offen. Kosten: ein Klick nach jeder Rücksicherung.
  Abgelehnte Anfragen kommen aus der Sicherung zurück und sind erneut abzulehnen; das Kommando sagt es.
- **Abschnitt zur Anfrage nennt Cloudflare und den Mailwechsel:** vollständiger. Kosten: Die Mails löscht der Betreiber von Hand im Postfach.
- **Aufräumen in einzelnen Schritten:** Ein Fehler bei den Rückmeldungen hält das Löschen abgelaufener Anfragen nicht mehr auf.
- **Später, erst bei Bedarf:** Sammelablehnung für Spam. Kosten: im Spamfall viele Klicks. Die Vorbelegung des Auftrags aus der Notiz bleibt.

### Verworfen

- CSRF-Token aus einer Sitzung: bräuchte ein Cookie.
- Abschnitt zu Bestellungen schon mit `DATA_KEY`: veröffentlichte den Text vor dem Lesen.
- Konto oder Online-Bezahlung für Schulen.
- Schalter als Umgebungsvariable: braucht einen neuen Stack-Lauf.
- Angenommene Schulen ohne Bestellung automatisch löschen.
- Überschreiben bei geändertem erneutem Senden (könnte Daten verlieren) und Ignorieren (verlöre die Korrektur).

### Bewusst liegen gelassen

Die Fehlerfarbe der Website hat keinen Beschluss (Q-119 in `DESIGN.md`). Die Tests zur Verwaltung entstanden nach dem Code; ersatzweise wurden acht
Fehler eingebaut, jeder machte mindestens einen Test rot. Treffer des versteckten Felds nach der letzten Protokollzeile erscheinen erst mit dem
nächsten.

## Weiter

Andreas liest den Datenschutztext und schaltet die Anfragen ein (`docs/release/pruefliste.md`, Abschnitt 23), dann die Schritte vor der ersten echten
Rechnung (Abschnitt 22). Teil C (Codes, Schulportal, Schul-App) erst nach der Antwort von Apple; vorher Q-118.
