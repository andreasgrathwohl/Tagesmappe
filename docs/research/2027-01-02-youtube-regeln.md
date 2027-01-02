# YouTube einbetten: was die Regeln verlangen (Q-108, FR-26)

Gelesen am 2027-01-02. Befunde, keine Entscheidung.

| Thema | Befund | Quelle |
|---|---|---|
| „Für Kinder“ | „API Clients must look up the Made For Kids status of each YouTube video that it embeds on its site or app“ – gilt für jede App, nicht nur für solche für Kinder. Bei „für Kinder“ muss die App Tracking abschalten. | Developer Policies III.E.4.j |
| Wie abfragen | Über die YouTube Data API (`videos.list`, `status.madeForKids`). Nötig sind ein Google-Entwicklerkonto und ein Projekt; 10 000 Punkte am Tag reichen laut Google für bis zu 5 000 Videos. Ein anderer Weg steht auf keiner der Seiten. | Made for Kids status guide |
| Zugangsdaten | Genau ein Projekt je App; keine Zugangsdaten in Open-Source-Projekten. | Developer Policies III.D.1 |
| Kennung | `WKWebView` muss einen Referer senden: `https://` und die Bundle-ID. Fehlt er: Fehler 153. | Required Minimum Functionality |
| Davor | Nichts vor dem Player, auch keine eigenen Bedienelemente; mindestens 200 × 200 Punkt. | Required Minimum Functionality |
| Ausschnitte | `loadVideoById` mit `startSeconds` und `endSeconds`; der Anfang liegt am nächsten Schlüsselbild, meist höchstens zwei Sekunden davor. | IFrame API, Player Parameters |
| Zustimmung | Die Datenschutzerklärung muss vor der Nutzung angenommen werden und YouTube samt Googles Erklärung nennen; dazu ein Link auf YouTubes Bedingungen. | Developer Policies III.A |
| Zweiter Bildschirm, AirPlay, Fernsteuern | Keine der gelesenen Seiten sagt etwas dazu. | – |

**Folge für Q-108:** „Ohne Google-Schlüssel“ geht nach diesen Regeln nicht. Ohne eigenen Server geht es, wenn die App selbst bei Google
fragt; der Schlüssel steckt dann in der App und gehört auf die Bundle-ID beschränkt.

**Noch offen:** Werbung läuft im Player am Smartboard. Ob sich „Überspringen“ vom iPad aus antippen lässt, zeigt nur ein Versuch; die
Schnittstelle nennt dafür keinen Befehl.

Quellen: developers.google.com/youtube/terms/developer-policies, /terms/required-minimum-functionality, /iframe_api_reference,
/player_parameters, /data/guides/made_for_kids_status

# Nachtrag vom 2027-01-02: Datenschutzmodus, Kopfzeilen, App Store

Gelesen beim Bau von FR-26 (Plan 43). Befunde, keine Entscheidung. Am Gerät ist davon noch nichts geprüft.

## Datenschutzmodus (`youtube-nocookie.com`)

| Befund | Quelle |
|---|---|
| Angesehenes beeinflusst dann weder die Empfehlungen auf YouTube noch Werbung außerhalb der App; Werbung im Player ist nicht personalisiert. Werbung gibt es also weiterhin. | YouTube-Hilfe 171780 |
| Google beschreibt den Modus nur für eingebettete Player auf Websites. Für Apps heißt es, man solle eine WebView-Instanz des eingebetteten Players verwenden; ob der Modus dort gilt, sagt die Seite nicht ausdrücklich. | YouTube-Hilfe 171780 |
| Netze mit Filter müssen `youtube-nocookie.com` eigens zulassen. | YouTube-Hilfe 171780 |
| Zu Cookies sagt der Abschnitt nichts. In der App begrenzt sie `WKWebsiteDataStore.nonPersistent()` auf den Arbeitsspeicher. | YouTube-Hilfe 171780; eigener Code |

Die Seite des Players lädt ihr Skript von `www.youtube.com`, den Player von `www.youtube-nocookie.com`, und die Abfrage geht an `www.googleapis.com`. Ein Schulnetz muss
alle drei zulassen. Welche Adressen Bilder und Videodaten liefern, ist nicht belegt und gehört zur Abnahme.

## Kopfzeilen

| Kopfzeile | Befund | Quelle |
|---|---|---|
| `Referer` des Players | Lädt eine App eine eigene Seite, setzt ihn die `baseURL` von `loadHTMLString`; Form `https://` und Bundle-ID. Fehlt er, meldet der Player Fehler 153. | Required Minimum Functionality, IFrame API |
| `X-goog-api-key` | Empfohlener Weg für den Schlüssel. Als `key=` in der Adresse wäre er leichter abzugreifen. | Google Cloud, „Use API keys“ |
| `X-Ios-Bundle-Identifier` | Nennt Google die App, wenn der Schlüssel auf eine Bundle-ID beschränkt ist. Eine amtliche Beschreibung wurde nicht gefunden, nur ein Beitrag in Googles Gruppe zu Cloud Endpoints und eine Änderung am Firebase-SDK, wonach Anfragen ohne sie abgelehnt werden. | Google Groups, firebase-ios-sdk #15515 |

Die Bundle-ID ist öffentlich, und jede Anfrage kann diese Kopfzeile setzen. Die Beschränkung hält also Versehen ab, keinen Missbrauch (RISK-34).

## Ausschnitte und Werbung

- Nach `seekTo` gilt `endSeconds` nicht mehr; deshalb überwacht die App das Ende selbst (IFrame API).
- Fehler 101 und 150 bedeuten dasselbe: Einbetten nicht erlaubt (IFrame API).
- Zum Überspringen von Werbung nennt die IFrame API keinen Befehl.

## App-Datenschutz im App Store (Q-120)

**Heute angegeben** (`docs/release/README.md`, Abschnitt 8): Kundensupport, Fotos oder Videos, andere Diagnosedaten. Alles nur aus Rückmeldungen, nicht verknüpft, kein Tracking.

**Was Apple sagt:**

| Frage | Befund | Quelle |
|---|---|---|
| Zählt eine Webansicht? | „Data collected via web traffic must be declared, unless you are enabling the user to navigate the open web.“ | App privacy details |
| Zählen Dritte? | Anzugeben sind auch die Praktiken von „third-party partners whose code you integrate into your app“, darunter „external vendors whose code you've added to your app“. | App privacy details |
| Was heißt „erheben“? | Daten vom Gerät so übertragen, dass wir oder die Dritten länger darauf zugreifen können, als die Anfrage in Echtzeit braucht. | App privacy details |
| Welche Arten kämen infrage? | „Product Interaction“ nennt „video views“; „Advertising Data“ meint gesehene Werbung; eine gespeicherte IP-Adresse zählt je nach Verwendung als ungefährer Standort, Geräte-ID oder Diagnose. | App privacy details |
| Ist die Angabe freiwillig? | Nur wenn alle Bedingungen erfüllt sind, unter anderem: selten, nicht Teil der Hauptfunktion, keine Werbung Dritter, und die Person gibt die Daten jedes Mal selbst ein, mit sichtbarem Namen. | App privacy details |
| Tracking in der Webansicht? | Eine Webansicht für eine Funktion der App ist zu behandeln wie eigener Code. Findet darin Tracking statt, braucht es die Abfrage über App Tracking Transparency. | User privacy and data use |

**Was Google sagt:** Die Datenschutzerklärung nennt Aktivität in fremden Apps mit Google-Diensten, IP-Adresse, Kennungen von Browser oder Gerät und Serverprotokolle;
aus der IP-Adresse wird auch der ungefähre Ort bestimmt. Eingebettete YouTube-Videos erwähnt der gelesene Teil nicht eigens. Keine Seite sagt, was ein
eingebetteter Player in den Angaben einer fremden App bedeutet.

**Einordnung, getrennt nach den zwei Wegen:**

- **Eingebetteter Player:** Die Ausnahme „open web“ passt nicht gut: Die Lehrkraft surft nicht frei, die App lädt ein bestimmtes Video. Nach dem Wortlaut spricht
  deshalb viel dafür, dass die Angaben sich ändern. Infrage kommen Produktinteraktion, Werbedaten, ungefährer Standort und Geräte-ID.
- **Abfrage bei der YouTube Data API:** Übertragen werden Video-Kennung, Bundle-ID und IP-Adresse, keine Konto- oder Gerätekennung. Ob das „erheben“ ist, hängt daran, wie lange
  Google die Anfrage behält; dafür wurde keine Angabe gefunden.
- **Tracking:** Nicht geklärt. Der Datenschutzmodus verspricht nicht personalisierte Werbung, gilt aber nach dem Wortlaut nur für Websites. Ohne ihn wäre die heutige Angabe „kein Tracking“ fraglich.
- **Folgen an anderer Stelle:** Ändern sich die Angaben, betrifft das auch `PrivacyInfo.xcprivacy` und den Satz „keine Werbung, kein Tracking“ im Store-Text. Die Altersfreigabe (4+) wurde
  nicht geprüft.

- **Freiwillige Funktion:** befreit nicht. Apple verlangt die Angabe auch für Daten, die nur bei einem Teil der Nutzer oder erst nach Zustimmung anfallen; die Ausnahme
  setzt unter anderem voraus, dass keine Werbung Dritter im Spiel ist (App privacy details, erneut gelesen 2027-01-02).
- **Manifest:** Daten, die eingebundene SDKs erheben, muss das Manifest der App laut Apple nicht abdecken; zu Webinhalten sagt die Seite nichts (Describing data use in privacy manifests).

Entschieden am 2027-01-02, siehe Q-120 im PRD. Keine Rechtsberatung.

Quellen des Nachtrags (gelesen 2027-01-02): support.google.com/youtube/answer/171780; developers.google.com/youtube/iframe_api_reference, /terms/required-minimum-functionality,
/terms/developer-policies; docs.cloud.google.com/docs/authentication/api-keys-use; groups.google.com/g/google-cloud-endpoints/c/I-u3sAUU3Ts und
github.com/firebase/firebase-ios-sdk/pull/15515 (beide nur als Suchtreffer); developer.apple.com/app-store/app-privacy-details, /app-store/user-privacy-and-data-use;
policies.google.com/privacy (nicht bis zum Ende gelesen)
