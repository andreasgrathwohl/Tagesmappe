# Nutzungsdaten mit Zustimmung und Auswertung in der Verwaltung – Vorschlag

Stand 2026-12-30. **Vorschlag, nicht beschlossen und nicht gebaut.** Auftrag von Andreas: „Können wir dsgvo konform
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
| Womit wird Arbeitszeit bedient? | App, Widget, Live-Aktivität, Siri, Menüleiste – nur ob und wie oft | welche Wege bleiben |
| Wo hakt es? | Meldungen einer festen Liste: „Material nicht verfügbar“, „Abgleich fehlgeschlagen“, „Anmeldung abgelaufen“ | Fehler zuerst beheben |

## Was nie gesammelt wird

Namen, Klassen, Fächer, Themen, Dateinamen, Suchtexte, Notizen; erfasste Arbeitszeiten oder Uhrzeiten; Standort; Kennung des
Geräts, der Apple-ID oder der Installation; IP-Adresse; Bildschirminhalte; der Fehlertext selbst. Es gibt kein Feld für freien
Text. Der Dienst lehnt Unbekanntes ab.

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

Wortlaut (Entwurf): „Hilfst du uns, Frontstage zu verbessern? Einmal in der Woche schickt die App, welche Funktionen du
wie oft benutzt hast. Ohne Namen, Klassen, Inhalte und Arbeitszeiten. Du siehst vorher, was gesendet wird, und kannst jederzeit
aufhören.“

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

- `POST /api/v1/usage`, gleicher App-Schlüssel und gleiche Begrenzung wie bei Rückmeldungen, höchstens 8 KB, feste Liste erlaubter Namen.
- In einer Transaktion: Summen erhöhen, Rohdaten verwerfen. Gespeichert werden zwei Tabellen: `usage_totals` (Woche, Plattform,
  Name, Stufe, Anzahl) und `usage_versions` (Woche, Plattform, Version, Anzahl), bewusst ohne Verbindung.
- Prüfsumme von `batch` 21 Tage lang gegen Doppelzählung, ohne Verweis auf die Summen.
- Kein Zugriffsprotokoll. Die IP-Adresse liegt wie heute höchstens einen Tag im Arbeitsspeicher; Cloudflare verarbeitet sie bei der Übertragung.
- Summen nach zwölf Monaten löschen, über den vorhandenen Aufräumlauf.

### Dashboard unter `/admin/usage`

```
Nutzung                      Woche [KW 3 ▾]  Plattform [alle ▾]   23 Geräte haben gesendet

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

Keine Rechtsberatung; **vor dem Start fachkundig prüfen lassen.**

- **Zustimmung nach § 25 TDDDG:** Zähler auf dem Gerät speichern und auslesen ist für die Funktion der App nicht nötig und
  braucht deshalb grundsätzlich eine Einwilligung, auch ohne Personenbezug
  ([Gesetzestext](https://www.gesetze-im-internet.de/ttdsg/__25.html)). Ob reine Reichweitenmessung ausgenommen sein kann, habe ich
  nicht belegt gefunden; der Vorschlag verlässt sich nicht darauf.
- **DSGVO:** Beim Empfang fällt die IP-Adresse an, und in einer kleinen Testgruppe könnte jemand erkennbar sein. Deshalb gilt
  durchgehend Einwilligung (Art. 6 Abs. 1 lit. a), kein Verweis auf „anonym“.
- **Widerruf:** wirkt für die Zukunft. Bereits addierte Summen lassen sich keinem Gerät mehr zuordnen und nicht zurücknehmen. Das steht vor der Zustimmung da.
- **„DSGVO-konform“ schreiben wir nirgends hin.** Das ist eine rechtliche Bewertung; wir beschreiben, was geschieht.

Zu ändern, bevor die erste Version mit der Frage erscheint: Datenschutzseite („Kurz gesagt“, „Die App“, neuer Abschnitt),
Hilfeartikel „Wo deine Daten liegen“, `PrivacyInfo.xcprivacy` und App-Datenschutz in App Store Connect (Produktinteraktion,
Zweck Analyse, nicht verknüpft, kein Tracking), Store-Text, NFR-2, RISK-12 und eine neue ADR.

## Ablauf nach Zustimmung

1. **Dienst:** Annahme, Summen, Löschfrist, Dashboard, Tests. Ohne macOS-Lauf.
2. **App:** Zähler im Kern-Paket, Zustimmung, Vorschau, Versand. Ein CI-Lauf.
3. **Texte** prüfen lassen, dann Release.

Schritt 1 schadet allein nicht: Ohne die App kommt nichts an.

## Entscheidungen für Andreas

1. **Dürfen wir das Versprechen „Es kommt nur an, was du selbst abschickst“ ändern?** Empfehlung: ja, mit Zustimmung ab Werk aus.
   Einmal veröffentlicht, ist das Vertrauen schwer zurückzuholen, deshalb entscheidest du das.
2. **Wann?** Empfehlung: Dienst und App jetzt vorbereiten, die Frage in der App erst zeigen, wenn mehr als etwa 20 Geräte testen.
3. **Wer prüft die Texte?** Ohne Prüfung keine Veröffentlichung dieser Funktion.

Delegiert und hier gesetzt: Stufen, Schwelle fünf Geräte, wöchentliches Senden, zwölf Monate Aufbewahrung, Funktionsliste.
