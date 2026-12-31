# Nutzungsdaten mit Zustimmung und Auswertung in der Verwaltung

Stand 2026-12-30. **Angenommen von Andreas am 2026-12-30:** „Ja, Versprechen ändern und Dienst und App jetzt vorbereiten / Du
prüfst“. Auftrag von Andreas: „Können wir dsgvo konform
Nutzungsdaten beziehen und in unserer Administration Page ein Dashboard integrieren um die App aufgrund Benutzung zu
verbessern.“ und „Arbeite gleich einen Vorschlag aus“.

## Kurz gesagt

Ja, mit freiwilliger Zustimmung. Die App zählt auf dem Gerät, wie oft eine Funktion benutzt wird, und schickt einmal in der
Woche eine kurze Liste mit Stufen an unseren eigenen Dienst. Der Dienst addiert sie sofort und behält nur die Summen. So
liegt nie ein Datensatz über ein einzelnes Gerät bei uns.

Die Grenze: Bei fünf bis zehn Testern sagen Zahlen wenig, und das Dashboard blendet kleine Gruppen aus. Für den Pilot
bleiben Rückmeldungen und Gespräche die bessere Quelle. Nützlich wird das Dashboard ab etwa 20 zustimmenden Geräten
(eigene Einschätzung).

## Ziel

Entscheiden können, was verbessert, erklärt oder weggelassen wird. Gesammelt wird nur, was eine dieser Fragen beantwortet:

| Frage | Was gezählt wird | Was daraus folgt |
|---|---|---|
| Welche Bereiche werden benutzt? | Öffnen von Heute, Vorbereiten, Jahresplan, Arbeitszeit, Sitzpläne | wo Arbeit lohnt |
| Kommt die Lehrkraft durch die Einrichtung? | erreichte Stufe: Stundenplan, erstes Material, erste Stunde geöffnet | Einrichtung vereinfachen |
| Wird Neues gefunden? | Schnellzugriff, Pause, Korrekturstapel, Sitzplan erzeugen, Tafel, Zweitbildschirm | besser zeigen oder streichen |
| Womit wird Arbeitszeit gestartet? | App; Menü, Menüleiste und Schnellzugriff; Widget, Live-Aktivität, Siri und Kurzbefehle (diese drei Gruppen, das System unterscheidet nicht feiner) | welche Wege bleiben |
| Wo hakt es? | Meldungen einer festen Liste: „Material nicht verfügbar“, „Abgleich fehlgeschlagen“, „Anmeldung abgelaufen“ | Fehler zuerst beheben |

## Was nie gesammelt wird

Namen, Klassen, Fächer, Themen, Dateinamen, Suchtexte, Notizen; erfasste Arbeitszeiten oder Uhrzeiten; Standort; Kennung des
Geräts, der Apple-ID oder der Installation; IP-Adresse; Bildschirminhalte; der Fehlertext selbst. Es gibt kein Feld für freien
Text. Unbekannte Felder lehnt der Dienst ab, unbekannte Zählernamen verwirft er ungespeichert (siehe „Festlegungen“).

## Approaches

### 1. Eigener Dienst, freiwillige Wochenzähler – Empfehlung

- Gut: Dienst, Verwaltung und Zustimmungsweg gibt es schon (ADR-0015). Kein weiterer Anbieter, Umfang vollständig in unserer Hand.
- Schlecht: Wir ändern unser Versprechen „Bei uns kommt nur an, was du selbst abschickst“. Nur ein Teil stimmt zu, und wer
  zustimmt, ist nicht unbedingt typisch.

### 2. Nur Apples Zahlen und eine kurze Umfrage

- Gut: nichts zu bauen, Datenschutztext bleibt. TestFlight zeigt Sitzungen und Abstürze je Version.
- Schlecht: Sagt nicht, welche Funktion benutzt wird. Kein Dashboard in unserer Verwaltung.

### 3. Fremder Dienst für App-Statistik (z. B. TelemetryDeck)

- Gut: fertige Auswertungen, wenig Bauarbeit.
- Schlecht: weiterer Auftragsverarbeiter, Vertrag und Prüfung nötig; fremder Baustein in der App. Gegen die Linie von NFR-2.

**Empfehlung:** Weg 1. Weg 2 läuft bis dahin ohnehin mit.

## So funktioniert es

### Zustimmung

- Ab Werk aus. Ohne Zustimmung zählt die App nichts, auch nicht auf dem Gerät.
- Die Frage kommt einmal, frühestens nach fünf Tagen mit Nutzung, nie im Unterricht und nie beim ersten Start. „Mitmachen“ und „Nein danke“
  sind gleich groß. Ein Nein wird nicht erneut gefragt.
- Unter „Einrichten“ steht der Schalter mit „Das wird gesendet“: die nächste Liste im Klartext.
- Ausschalten löscht die Zähler auf dem Gerät und beendet das Senden sofort. Die Zustimmung gilt je Gerät.

Wortlaut (nach der Prüfung unten; Titel, Text, Knöpfe):

> **Hilfst du uns, Frontstage zu verbessern?**
> Wenn du mitmachst, zählt die App auf diesem Gerät, welche Funktionen du einrichtest und wie oft du sie benutzt, und wo Fehler auftreten. Das schickt sie einmal in der Woche mit Geräteart und App-Version an uns, die Entwickler von Frontstage. Wir sehen daran, was wir verbessern sollten.
> Ohne Namen, Klassen, Inhalte und Arbeitszeiten. Wir zählen die Angaben aller Geräte zusammen, behalten nur diese Summen und löschen sie nach zwölf Monaten.
> Du kannst jederzeit unter „Einrichten“ aufhören. Was schon in den Summen steckt, können wir dann nicht mehr herausrechnen.
> [Das wird gesendet] [Datenschutz]
> [Nein danke] [Mitmachen]

### Senden

Beim ersten Öffnen nach Wochenende geht die Liste der vergangenen Woche hinaus; älter als zwei Wochen wird sie verworfen.

```json
{
  "schema": 1, "batch": "zufällig, je Sendung neu", "week": "2027-W03",
  "platform": "ipad", "appVersion": "0.2.0",
  "counts": { "section.today": "10+", "quickAccess.open": "3-9", "workTime.pause": "1-2" }
}
```

Stufen statt genauer Zahlen (1–2, 3–9, 10+): Sie genügen für die Fragen oben und machen ein Muster schwerer wiedererkennbar.
Der Schlüssel `batch` verhindert nur, dass eine wiederholte Sendung doppelt zählt.

### Dienst

- `POST /api/v1/usage`, gleicher App-Schlüssel wie bei Rückmeldungen, eigene Begrenzung, höchstens 8 KB, feste Liste erlaubter Namen.
- In einer Transaktion: Summen erhöhen, Rohdaten verwerfen. Gespeichert werden zwei Tabellen: `usage_totals` (Woche, Plattform,
  Name, Stufe, Anzahl) und `usage_versions` (Woche, Plattform, Version, Anzahl), bewusst ohne Verbindung.
- Prüfsumme von `batch` 21 Tage lang gegen Doppelzählung, ohne Verweis auf die Summen.
- Kein Zugriffsprotokoll. Die IP-Adresse liegt wie heute höchstens einen Tag im Arbeitsspeicher; Cloudflare verarbeitet sie bei der Übertragung.
- Summen nach zwölf Monaten löschen, über den vorhandenen Aufräumlauf.

### Dashboard unter `/admin/usage`

```
Nutzung                      Woche [KW 3 ▾]  Gerät [iPad und Mac ▾] 23 Geräte haben gesendet

Bereiche · Anteil der Geräte              Neue Funktionen
Heute         ██████████████ 96 %         Schnellzugriff     48 %   +9 zur Vorwoche
Vorbereiten   ██████████     70 %         Pausieren          35 %
Arbeitszeit   ████████       57 %         Korrekturstapel    zu wenige Geräte
Jahresplan    ████           26 %
                                          Fehlermeldungen
Einrichtung                               Abgleich           22 %   -4
Stundenplan 91 % → Material 74 % → Stunde 65 %

Gezählt werden nur Geräte, die zugestimmt haben. Eine Person mit iPad und Mac zählt zweimal.
```

- Werte aus weniger als fünf Geräten erscheinen als „zu wenige Geräte“, auch in der Ausfuhr. Senden in einer Auswahl weniger als fünf Geräte, bleibt sie ganz leer.
  Lässt sich ein ausgeblendeter Wert aus „alle“ minus den übrigen Plattformen errechnen, wird auch die nächstkleinere Plattform ausgeblendet.
- Ansicht für zwölf Wochen, Ausfuhr als CSV. Keine Ansicht je Gerät, weil es die Daten nicht gibt.

## Datenschutz

Geprüft am 2026-12-30 gegen die unten genannten Quellen, im Auftrag von Andreas („Du prüfst“). **Das ist keine Rechtsberatung** und
ersetzt keine; offen bleibt, was eine Aufsichtsbehörde im Einzelfall sagt.

| Anforderung | Quelle | Umsetzung |
|---|---|---|
| Speichern und Auslesen auf dem Gerät braucht Einwilligung, auch ohne Personenbezug | [§ 25 Abs. 1 TDDDG](https://www.gesetze-im-internet.de/ttdsg/__25.html); [DSK, OH Digitale Dienste 1.2](https://www.datenschutzkonferenz-online.de/media/oh/OH_Digitale_Dienste.pdf) Rn. 28 | Vor der Zustimmung wird nichts gezählt oder gespeichert |
| Keine Zusage, dass Reichweitenmessung ohne Einwilligung geht | DSK Rn. 87–90 | Kein Verlass auf die Ausnahme nach § 25 Abs. 2 |
| Eine Zustimmung darf beides abdecken, wenn Zählen **und** Senden genannt sind | DSK Rn. 29 | Der Wortlaut nennt beides |
| Wer, wozu, wie lange, Folge des Widerrufs schon in der Frage | DSK Rn. 37, 38, 53 | im Wortlaut enthalten, Rest über „Datenschutz“ |
| Ablehnen gleichwertig, eindeutig beschriftet, ohne Mehraufwand | DSK Rn. 58–60, 135–137 | zwei gleiche Knöpfe, ohne Scrollen sichtbar |
| Widerruf so einfach wie die Zustimmung | Art. 7 Abs. 3 DSGVO; DSK Rn. 61, 62 | ein Schalter unter „Einrichten“ |
| Ändert sich der Fall, ist neu zu fragen | DSK Rn. 63 | Zustimmung trägt eine Fassung; ein neuer Zählername braucht eine neue Fassung |
| Nachweis ohne Kennung | Art. 7 Abs. 1 DSGVO; DSK Rn. 84, 85 | Antwort, Fassung und Zeitpunkt nur auf dem Gerät; alte Wortlaute bleiben im Repo |
| Pflichtangaben | Art. 13 DSGVO | Entwurf in `docs/release/nutzungsdaten-texte.md` |

- **Rechtsgrundlage** ist durchgehend die Einwilligung (Art. 6 Abs. 1 lit. a DSGVO). Beim Empfang fällt die IP-Adresse an, und in
  einer kleinen Testgruppe könnte jemand erkennbar sein; deshalb kein Verweis auf „anonym“ (Erwägungsgrund 26).
- **Auskunft und Löschung:** In den Summen lässt sich niemand finden (Art. 11 DSGVO). Das sagt die Datenschutzseite.
- **„DSGVO-konform“ schreiben wir nirgends hin.** Das ist eine rechtliche Bewertung; wir beschreiben, was geschieht.
- **Apple** verlangt die Angabe „Product Interaction“ mit Zweck „Analytics“, weil laufend gesammelt wird
  ([App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)). Nicht verknüpft, kein Tracking.

Zu ändern, bevor die erste Version mit der Frage erscheint: Datenschutzseite („Kurz gesagt“, „Die App“, neuer Abschnitt),
Hilfeartikel „Wo deine Daten liegen“, `PrivacyInfo.xcprivacy` und App-Datenschutz in App Store Connect (Produktinteraktion,
Zweck Analyse, nicht verknüpft, kein Tracking), Store-Text, NFR-2, RISK-12 und eine neue ADR.

## Festlegungen für den Bau

Delegiert, soweit nicht anders genannt.

1. **Alles aus, bis freigeschaltet wird.** `UsageAvailability.isEnabled` ist im Release `false`: keine Frage, kein Schalter, kein
   Zählen, kein Senden. Nur der Debug-Bau schaltet es mit `-FrontstageUsage` ein. Verworfen: Schalter vom Server, weil die App dafür
   ungefragt Kontakt aufnehmen müsste.
2. **Texte werden erst mit der Freischaltung veröffentlicht.** Bis dahin liegen sie als Entwurf mit Checkliste in
   `docs/release/nutzungsdaten-texte.md`; die öffentliche Seite behauptet nichts, was noch nicht stimmt.
3. **Unbekannte Zählernamen verwirft der Dienst still** und zählt den Rest. Ein 422 verlöre die ganze Woche, sobald die App neuer ist
   als der Dienst (Lehre aus 0.1.1, `HelpTopic`). Der Name wird weder gespeichert noch protokolliert.
4. **Eigene Begrenzer** statt der von Rückmeldungen (geändert gegenüber „gleiche Begrenzung“): Am Montagmorgen senden viele Geräte,
   oft hinter derselben Schuladresse. Das darf nie eine Rückmeldung verdrängen.
5. **Auswertung für „iPad und Mac“, „iPad“, „Mac“ oder „iPhone“**, nie über alle vier. Am iPhone gibt es nur die Arbeitszeit; eine
   gemeinsame Quote wäre falsch, und aus der Differenz ließen sich kleine Gruppen errechnen.
6. **Wochen sind sofort sichtbar und bis zwei Wochen nach ihrem Ende als „vorläufig“ markiert**, weil Geräte nachliefern. Preis: Wer
   vor und nach einem Nachzügler hinsieht, könnte dessen Werte abschätzen. Das kann nur, wer ohnehin auf die Datenbank zugreift.
7. **„Fünf Nutzungstage“ werden nicht gezählt, sondern aus vorhandenen Daten gelesen** (verschiedene Tage mit verknüpftem Material oder
   erfasster Arbeitszeit). Ein eigener Zähler vor der Zustimmung wäre genau das, wofür wir erst fragen.
8. **Einrichtung:** `setup.timetable` und `setup.material` zählen je Woche höchstens einmal, solange der Zustand besteht. Dritte Stufe
   ist `material.open`.
9. **Fehlerzähler** steigen beim Wechsel in den Fehler, nicht bei jedem erneuten Versuch.
10. **Die Schwelle gilt auch für die Gegenseite** (nach der Prüfung vom 2026-12-30): Fehlen weniger als fünf Geräte zu allen, steht
    „höchstens 4 fehlen“ statt einer Zahl. Angenommen bleibt: Dass auf einer Plattform niemand oder jeder etwas benutzt hat, kann aus
    zwei Auswahlen ableitbar sein; das betrifft immer eine Gruppe von mindestens fünf.
11. **Der Wortlaut nennt auch Einrichtung, Fehler, Geräteart und App-Version** (nach derselben Prüfung); der angenommene Entwurf nannte
    nur Funktionen.

## Ablauf nach Zustimmung

1. **Dienst:** Annahme, Summen, Löschfrist, Dashboard, Tests. Ohne macOS-Lauf.
2. **App:** Zähler im Kern-Paket, Zustimmung, Vorschau, Versand. Ein CI-Lauf.
3. **Texte** als geprüfter Entwurf mit Checkliste; veröffentlicht werden sie mit der Freischaltung.

Schritt 1 schadet allein nicht: Ohne die App kommt nichts an.

## Entscheidungen von Andreas (2026-12-30: alle nach Empfehlung, Prüfung der Texte durch Claude)

1. **Dürfen wir das Versprechen „Es kommt nur an, was du selbst abschickst“ ändern?** Empfehlung: ja, mit Zustimmung ab Werk aus.
   Einmal veröffentlicht, ist das Vertrauen schwer zurückzuholen, deshalb entscheidest du das.
2. **Wann?** Empfehlung: Dienst und App jetzt vorbereiten, die Frage in der App erst zeigen, wenn mehr als etwa 20 Geräte testen.
3. **Wer prüft die Texte?** Ohne Prüfung keine Veröffentlichung dieser Funktion.

Delegiert und hier gesetzt: Stufen, Schwelle fünf Geräte, wöchentliches Senden, zwölf Monate Aufbewahrung, Funktionsliste.
