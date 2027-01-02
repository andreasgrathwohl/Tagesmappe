# Verkaufsstart und Werbung

Startplan und fertige Texte. Abgeleitete Darstellung: Was kostenlos ist und was Abo und Einmalkauf freischalten, entscheidet das PRD (FR-13).
Ändert sich dort etwas, werden diese Texte und die Dateien unter `werbung/` mitgezogen. Texte für den Store: `store-texte.md`.

**Nie behaupten:** „zugelassen“, „DSGVO-konform“, „von Schulen empfohlen“, Nutzerzahlen oder Stimmen, die es nicht gibt. Erlaubt ist, was im
Datenblatt unter `/schule/` steht.

## Wer kauft

Lehrkräfte mit eigenem iPad, die selbst kaufen (RISK-7). Der Gratisteil hilft ab dem ersten Tag und spricht sich im Kollegium herum; gekauft
wird, wenn die Klasse etwas davon sieht: Klassenbildschirm, Timer und Tafel. Werbung zeigt deshalb immer das Smartboard, nicht das
Einrichten.

## Reihenfolge bis zum Verkauf

Die Schritte 1 bis 5 kann nur der Betreiber selbst erledigen.

1. **Marke prüfen (Q-31), vor dem ersten bezahlten Werbemittel.** DPMAregister, EUIPO eSearch und WIPO Global Brand Database, Klassen 9 und
   42, auch „Front Stage“. Bisheriger Befund: Risiko mittel bis hoch. Ein Namenswechsel nach dem Start kostet Bewertungen und Auffindbarkeit.
2. **Rechtstexte durchsehen (Q-44),** dann im Stack `NOINDEX` abschalten. Bis dahin findet keine Suchmaschine die Website.
3. **App Store Connect, „Geschäftliches“:** Vertrag für kostenpflichtige Apps annehmen, Bank- und Steuerangaben eintragen. Ohne ihn liefert
   Apple weder Abo noch Einmalkauf aus.
4. **Händlerstatus nach dem Digital Services Act angeben.** Wer in der EU verkauft, gilt in der Regel als Händler; Apple zeigt dann Anschrift,
   Telefon und E-Mail auf der Store-Seite. Vorher entscheiden, welche Anschrift dort stehen soll.
5. **App Store Small Business Program beantragen.** Es senkt Apples Anteil in der EU von 26 auf 15 Prozent und
   gilt erst nach dem Antrag (Apple, gelesen 2027-01-01: <https://developer.apple.com/app-store/small-business-program/>,
   <https://developer.apple.com/support/dma-and-apps-in-the-eu/>).
6. **Abos und Einmalkauf**: am 2027-01-01 angelegt. Offen: Abrechnungsnachfrist (`README.md`, Abschnitt 3c).
7. **Bilder aus `werbung/app-store/` und Texte aus `store-texte.md`:** eingetragen am 2027-01-01. Offen: Kontakt und Prüfnotiz (`README.md`,
   Zeile „Store-Eintrag“), dann App, Abos und Einmalkauf zusammen zur Prüfung einreichen.
8. **Pilotschule:** mit dem Paket unter `/schule/` eine schriftliche Genehmigung holen, erst ohne Klassenliste.
9. **Startwoche:** Texte unten verschicken, Flyer im eigenen Lehrerzimmer aufhängen.

## Preis

Rechnung für Deutschland, 19 % Umsatzsteuer, 15 % Anteil für Apple, ohne Ertragsteuer:

| Angebot | Preis im Store | bleibt je Zahlung | Zahlungen für 1.000 € |
|---|---|---|---|
| Monatsabo | 1,99 € | 1,42 € | 704 |
| Jahresabo (hervorgehoben) | 11,99 € | 8,56 € | 117 |
| Einmalkauf | 29,99 € | 21,42 € | 47 |

Beschlossen am 2027-01-01. Alle drei schalten dasselbe frei. Das Jahresabo kostet halb so viel wie zwölf einzelne Monate; der Einmalkauf
entspricht zweieinhalb Jahren Abo und ist für alle da, die kein Abo möchten. Ein Einstiegspreis mit festem Ende ist ehrlich, ein
dauerhafter „Rabatt“ nicht.

Schulen kaufen nicht im App Store, sondern per Jahreslizenz mit Staffelpreis; Preise und Ablauf stehen im PRD. Die Startseite nennt den niedrigsten
Preis der Staffel, solange die Anfragen eingeschaltet sind (FR-19.5). Auf Papier steht kein Preis, weil die Staffel sich ändern kann. Dass die Fassung
für Schulen in Vorbereitung ist, gehört immer dazu.

## Werbematerial

| Datei | Wofür |
|---|---|
| `werbung/flyer-a5.pdf` | Lehrerzimmer, Fortbildung, Mailanhang |
| `werbung/flyer-schulen-a5.pdf` | Schulleitungen und Schulträger, QR-Code zu `/schule/`. **Erst verteilen, wenn die Anfragen eingeschaltet sind** (`pruefliste.md`, Abschnitt 23), sonst gibt es dort noch kein Formular |
| `werbung/plakat-a3.pdf` | Aushang |
| `werbung/social/*.png` | Instagram und Mastodon (4:5), Vorschau beim Teilen eines Links (1200 × 630) |
| `werbung/app-store/*.png` | Store-Bilder für iPad 13", iPhone und Mac, dazu Kopfzeile und Bild für die Suchergebnisse |

Neu bauen nach neuen Bildern oder Texten, in `server/`: `uv run --with segno python tools/build_marketing.py <Ordner mit den CI-Fotos>`.
Einzelne Motive: Namen anhängen, etwa `app-store/kopfzeile`. iPhone-Bilder kommen aus einem Lauf von `ci.yml` mit `nur_iphone` und `werbebilder` zusammen.
Die Linkvorschau liegt zusätzlich unter `server/landing/assets/bilder/`; die Startseite nennt sie als `og:image`.

## Nachricht an das eigene Kollegium

```
Betreff: App für den Schultag – wer mag testen?

Liebe Kolleginnen und Kollegen,

ich benutze im Unterricht die App Frontstage. Sie kennt meinen Stundenplan und legt mir zu jeder Stunde das Material bereit. Ich tippe es am
iPad an, und die Klasse sieht es am Smartboard. Mein Tagesplan bleibt dabei auf dem iPad.

Der Alltag ist kostenlos. Klassenbildschirm, Timer und Tafel gibt es im Abo oder als Einmalkauf.

Ansehen: https://frontstage.grathwohl.dev/
Für die Genehmigung durch die Schulleitung: https://frontstage.grathwohl.dev/schule/

Wer es ausprobieren möchte, spricht mich einfach an. Ich zeige es gern in einer Freistunde.
```

Gehört die Absenderin oder der Absender zum Anbieter, steht das dabei: „Ich habe die App selbst entwickelt.“

## Nachricht an eine Schulleitung (Pilotschule)

```
Betreff: Anfrage: Unterrichts-App Frontstage erproben

Sehr geehrte Schulleitung,

ich entwickle Frontstage, eine App für Lehrkräfte auf iPad und Mac. Sie ordnet Unterrichtsmaterial dem Stundenplan zu und zeigt es am
Smartboard. Schülerinnen und Schüler benutzen sie nicht und haben kein Konto.

Ich suche eine Schule, an der ein bis drei Lehrkräfte sie ein halbes Jahr erproben, zunächst ohne Namen von Schülerinnen und Schülern.
Kosten entstehen Ihnen dabei nicht.

Ein Datenblatt für Sie und Ihre Datenschutzbeauftragte oder Ihren Datenschutzbeauftragten liegt bei. Mich interessiert besonders, was Ihnen
für eine Genehmigung noch fehlt.

Darf ich Ihnen die App in 20 Minuten zeigen?
```

## Kurztexte für soziale Netze

Zu `social/01-smartboard.png`:

```
Stunde beginnt, Material antippen, Klasse sieht es. Mehr muss vorne nicht passieren.

Frontstage legt dir zu jeder Stunde dein Material bereit. Für iPad und Mac, der Alltag ist kostenlos.
#FediLZ #iPadimUnterricht
```

Zu `social/02-tafel.png`:

```
Tafelanschrieb am iPad, und nächste Woche ist er wieder da. Er liegt bei der Stunde, zu der er gehört.
#FediLZ #iPadimUnterricht
```

Zu `social/03-arbeitszeit.png`:

```
Wie viel arbeitest du wirklich? Unterricht zählt aus dem Stundenplan mit, Korrektur startest du mit einem Tipp. Die Zahlen gehören dir, die Schule sieht sie nicht.
#FediLZ #Lehrerleben
```

Zu `social/04-sitzplan.png`:

```
Neuer Sitzplan in einer Minute: Raum nachbauen, Regeln festlegen, erzeugen, drucken.
#FediLZ #iPadimUnterricht
```

## Kurzbeschreibung für Blogs, Newsletter und Medienzentren

```
Frontstage ist eine App für Lehrkräfte auf iPad und Mac. Sie verbindet den Stundenplan mit dem eigenen Unterrichtsmaterial: Zu Beginn der Stunde liegen Präsentation und Arbeitsblatt bereit und erscheinen mit einem Tipp am Smartboard, während der Tagesplan auf dem iPad bleibt. Dazu kommen Tafel, Klassenbildschirm mit Timer, Jahresplan, Sitzplan und eine Erfassung der eigenen Arbeitszeit.

Die Dateien bleiben in der Ablage der Lehrkraft. Stundenplan und Zuordnungen liegen in deren iCloud oder OneDrive, auf Wunsch verschlüsselt; ein Konto beim Anbieter gibt es nicht. Der Alltag ist kostenlos, Klassenbildschirm, Timer und Tafel schaltet ein Abo oder ein einmaliger Kauf frei.

Website: https://frontstage.grathwohl.dev/
Unterlagen für die Genehmigung an Schulen: https://frontstage.grathwohl.dev/schule/
```

## Woran man den Erfolg misst

App Store Connect zeigt Aufrufe der Store-Seite, Downloads, Käufe und laufende Abos, ohne dass die App etwas sendet. Entscheidend ist der Anteil der
Käufe an den Downloads. Liegt er nach 200 Downloads unter 2 %, zuerst die Stelle ändern, an der die App den Kauf anbietet, nicht den Preis.
Die Schwelle ist eine Annahme, kein Erfahrungswert aus dieser App.
