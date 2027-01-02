# Nutzungsdaten freischalten: Texte und Checkliste

Die App kann Nutzungsdaten zählen und senden (FR-24, ADR-0029), ist aber **ausgeschaltet**: `UsageAvailability.isReleased = false`.
Hier liegen die Texte, die sich mit der Freischaltung ändern, und die Reihenfolge. Zeitpunkt: Q-107, Vorschlag ab etwa 20 Geräten im Test.

Geprüft von Claude am 2026-12-30 gegen Gesetzestext und die Orientierungshilfe der Datenschutzkonferenz (Quellen im
[Entwurf](../superpowers/specs/2026-12-30-nutzungsdaten-design.md), Abschnitt „Datenschutz“). **Keine Rechtsberatung.**

## Checkliste, in dieser Reihenfolge

Nichts davon früher veröffentlichen: Vorher stimmt es nicht.

1. [ ] **Verantwortlicher steht auf der Datenschutzseite** (Q-44): `LEGAL_NAME`, `LEGAL_ADDRESS`, `LEGAL_EMAIL` im Dockhand-Stack
   gesetzt, „Entwurf“ ist weg. Ohne ihn fehlt eine Pflichtangabe (Art. 13 Abs. 1 lit. a DSGVO), und die Zustimmung wäre nicht informiert.
2. [ ] **Dienst ausgerollt** mit der Seite „Nutzung“: `/admin/usage` zeigt nach der Anmeldung „Noch keine Nutzungsdaten“.
3. [ ] **Auftragsverarbeitung mit Cloudflare** deckt die neue Verarbeitung ab; eigenes Verzeichnis der Verarbeitungstätigkeiten ergänzt
   (Art. 30 DSGVO). Frist der Sicherungskopien festgelegt (Q-82), sonst stimmt „nach zwölf Monaten“ dort nicht.
4. [ ] **Rechtslage nachgesehen:** § 25 TDDDG und die Orientierungshilfe sind noch auf dem Stand vom 2026-12-30.
5. [ ] **Fassung 1 stimmt noch:** Wortlaut unten = `Localizable.xcstrings`; Zählerliste = `UsageMetric`.
6. [ ] **App:** `isReleased = true`, Test `notReleased` anpassen, `PrivacyInfo.xcprivacy`, Hilfeartikel. Ein CI-Lauf.
   Vorher: Solange die Frage offen ist, zeigt die App keine Kurz-Tipps; heute liegt am iPad einer über dem Text der Frage.
7. [ ] **Probe an einem Gerät** mit einem Debug-Bau und echter Dienstadresse: Datum eine Woche vorstellen, App öffnen, Ankunft unter
   `/admin/usage` ansehen. Unter fünf Geräten zeigt die Seite nur „zu wenige Geräte“.
8. [ ] **Datenschutzseite** veröffentlichen, **bevor** der Build verteilt wird.
9. [ ] **App Store Connect:** App-Datenschutz ergänzen; Store-Text und „Was testen“ anpassen.
10. [ ] **PRD:** FR-18.3, FR-18.4, FR-24 und FR-24.1 auf `[MVP]`, Lieferstufen; NFR-2 „gilt ab Version …“.

## Die Frage in der App (Fassung 1)

Schlüssel `usage.ask.*`. Wer den Sinn oder die Zählerliste ändert, erhöht `UsageConsent.currentVersion`, legt hier Fassung 2 an und
lässt Fassung 1 stehen: Sie belegt, worin eingewilligt wurde (Art. 7 Abs. 1 DSGVO).

> **Hilfst du uns, Frontstage zu verbessern?**
>
> Wenn du mitmachst, zählt die App auf diesem Gerät, welche Funktionen du einrichtest und wie oft du sie benutzt, und wo Fehler auftreten. Das schickt sie einmal in der Woche mit Geräteart und App-Version an uns, die Entwickler von Frontstage. Wir sehen daran, was wir verbessern sollten.
>
> Ohne Namen, Klassen, Inhalte und Arbeitszeiten. Wir zählen die Angaben aller Geräte zusammen, behalten nur diese Summen und löschen sie nach zwölf Monaten.
>
> Du kannst jederzeit unter „Einrichten“ aufhören. Was schon in den Summen steckt, können wir dann nicht mehr herausrechnen.
>
> Das wird gesendet · Datenschutz
>
> [Nein danke] [Mitmachen]

Gezählt in Fassung 1: die 21 Namen in `UsageMetric.swift`, in der App unter „Das wird gesendet“ einzeln aufgeführt.

## Datenschutzseite (`server/landing/datenschutz/index.html`)

**„Kurz gesagt“, dritter Punkt.** Bisher: „Bei uns kommt nur an, was du selbst als Rückmeldung abschickst. Wir löschen es nach zwölf
Monaten.“ Neu:

> Bei uns kommt nur an, was du selbst als Rückmeldung abschickst, und, wenn du in der App zustimmst, einmal in der Woche eine
> Zählung, welche Funktionen du benutzt. Beides löschen wir nach zwölf Monaten.

**„Die App“, zweiter Absatz.** Bisher: „Die App enthält keine Werbung und keine Dienste, die dein Verhalten auswerten.“ (Der Satz danach,
„Ausnahme: der Player von YouTube …“, bleibt.) Neu:

> Die App enthält keine Werbung und keine Auswertungsdienste anderer Firmen. Wenn du zustimmst, zählt sie für uns, welche Funktionen
> du benutzt; mehr dazu unter „Nutzungsdaten aus der App“.

**„Rückmeldung aus der App“, erster Absatz.** Der Satz „Nur dabei kommen Daten bei uns an.“ entfällt.

**Neuer Abschnitt nach „Rückmeldung per E-Mail“:**

> ## Nutzungsdaten aus der App
>
> Wir möchten wissen, welche Funktionen gebraucht werden und wo etwas hakt. Dafür fragt dich die App einmal. Ohne deine Zustimmung
> zählt und sendet sie nichts, und alles funktioniert genauso.
>
> **Was die App auf deinem Gerät zählt:** wie oft du bestimmte Bereiche und Funktionen benutzt, ob Stundenplan und Material
> eingerichtet sind und wie oft bestimmte Fehler auftreten. Die ganze Liste steht in der App unter „Einrichten“ bei „Das wird gesendet“.
>
> **Was gesendet wird:** einmal in der Woche die Kalenderwoche, die Art des Geräts (iPad, Mac oder iPhone), die App-Version und je
> Funktion eine Stufe: 1–2-mal, 3–9-mal oder 10-mal und öfter. Dazu eine zufällige Nummer, die jede Woche neu entsteht; sie verhindert,
> dass eine wiederholte Sendung doppelt zählt.
>
> **Was nicht dabei ist:** Namen, Klassen, Fächer, Dateinamen, Notizen, erfasste Arbeitszeiten und jede Kennung deines Geräts.
>
> **Was wir daraus machen:** Unser Server zählt die Werte beim Eintreffen zu Summen je Woche, Geräteart und App-Version zusammen und speichert
> die einzelne Sendung nicht. Von der zufälligen Nummer behält er 21 Tage lang eine Prüfsumme, ohne Verbindung zu den Summen. Werte aus weniger
> als fünf Geräten zeigt unsere Auswertung nicht an.
>
> **Zweck:** die App verbessern.
>
> **Rechtsgrundlage:** deine Einwilligung, für das Zählen auf deinem Gerät nach § 25 Abs. 1 TDDDG und für das Verarbeiten bei uns
> nach Art. 6 Abs. 1 lit. a DSGVO. Sie ist freiwillig.
>
> **Aufhören:** jederzeit in der App unter „Einrichten“, mit demselben Schalter. Die App löscht dann ihre Zähler auf diesem Gerät und
> sendet nichts mehr. Die Zustimmung gilt je Gerät. Was bis dahin geschehen ist, bleibt rechtmäßig.
>
> **Speicherdauer:** Die Summen löschen wir nach zwölf Monaten. Zähler auf deinem Gerät, die nicht gesendet werden konnten, verfallen
> nach zwei Wochen.
>
> **Auskunft und Löschung:** In den Summen können wir dich nicht wiederfinden. Deshalb können wir zu einzelnen Nutzungsdaten keine
> Auskunft geben und sie nicht einzeln löschen (Art. 11 DSGVO).
>
> **Übertragung:** verschlüsselt über Cloudflare zu unserem Server, wie bei „Wer daran beteiligt ist“ beschrieben. Unser Server
> speichert deine IP-Adresse nicht; gegen Überlastung hält er sie höchstens einen Tag im Arbeitsspeicher.

### Abgleich mit Art. 13 DSGVO

| Pflichtangabe | Wo |
|---|---|
| Verantwortlicher, Kontakt (Abs. 1 lit. a) | „Verantwortlicher“ – **offen bis Punkt 1 der Checkliste** |
| Datenschutzbeauftragter (lit. b) | keiner benannt; nicht von uns entschieden, ob nötig |
| Zweck und Rechtsgrundlage (lit. c) | neuer Abschnitt |
| Berechtigtes Interesse (lit. d) | entfällt, Einwilligung |
| Empfänger (lit. e), Drittland (lit. f) | „Wer daran beteiligt ist“ (Cloudflare) |
| Speicherdauer (Abs. 2 lit. a) | neuer Abschnitt |
| Rechte (lit. b), Beschwerde (lit. d) | „Deine Rechte“ |
| Widerruf (lit. c) | neuer Abschnitt und „Deine Rechte“ |
| Pflicht zur Bereitstellung (lit. e) | „Ohne deine Zustimmung … funktioniert alles genauso“, „freiwillig“ |
| Automatisierte Entscheidung (lit. f) | „Deine Rechte“: keine, keine Profile |

## Hilfeartikel „Wo deine Daten liegen“ (`help.privacy.body`)

Der Satz „Frontstage sendet nichts im Hintergrund, und du siehst vorher, was mitgeht.“ wird zu „Du siehst vorher, was mitgeht.“
Neuer Abschnitt nach „Rückmeldung“ (Längengrenze der Artikel beachten, `HelpContentTests`):

> ## Nutzungsdaten
> Nur wenn du zustimmst, zählt die App, welche Funktionen du benutzt, und schickt das einmal in der Woche an uns. Was genau, steht
> unter **Einrichten** bei **Das wird gesendet**. Dort schaltest du es auch wieder aus.

Dieselbe Aussage in `server/guide/daten-und-geraete.html` nachziehen und die Anleitung neu bauen.

## Apple

- **`PrivacyInfo.xcprivacy`:** neuer Eintrag für Produktinteraktion, nicht verknüpft, kein Tracking, Zweck Analyse. Die Schlüssel heißen
  voraussichtlich `NSPrivacyCollectedDataTypeProductInteraction` und `NSPrivacyCollectedDataTypePurposeAnalytics`; **vor dem Eintragen in
  Apples Dokumentation nachsehen**, die Seite war am 2026-12-30 nicht lesbar. Kommentar im Kopf der Datei anpassen.
- **App Store Connect › App-Datenschutz:** Nutzungsdaten → Produktinteraktion, Zweck Analyse, nicht mit der Identität verknüpft, kein
  Tracking. Die Ausnahme für gelegentliche Angaben gilt nicht, weil laufend gesammelt wird. Abschnitt 8 in `README.md` nachziehen.
- **Store-Text**, „DEINE DATEN BLEIBEN BEI DIR“: nach „kein Tracking.“ ergänzen: „Nur wenn du zustimmst, zählt die App, welche
  Funktionen du nutzt – ohne Namen, Klassen und Inhalte.“
