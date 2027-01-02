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
