---
status: draft
---

# Entwurf: Videos mit Ausschnitten, Websites und „Zeigen“

Stand 2026-12-30. Der Grundriss ist von Andreas angenommen („genau so“, „Passt“, „Super“), dieser Entwurf noch nicht. Nummern
in PRD, ADR und DESIGN.md werden mit der Abnahme vergeben.

## Absicht

Lehrkräfte zeigen oft Videos, meist nur Ausschnitte, dazu Websites und spontan ein Foto oder einen Link. Heute gibt die App Videos
an eine andere App weiter, Websites kennt sie nicht. Wunsch von Andreas: „Man will aber nur bestimmte Ausschnitte oder ganze Videos
zeigen“, „Website präsentieren“, „spontan noch andere Dinge teilen“; Quellen: „mp4 oder andere Formate, aber auch YouTube oder
videolinks“.

**Ziele:** Ausschnitte in Ruhe vorbereiten, im Unterricht mit einem Tipp zeigen; die Klasse sieht nur den Inhalt.
**Nicht-Ziele:** Videos schneiden, umwandeln oder herunterladen; YouTube ohne Werbung; fremde Apps live einbetten; iPhone (ADR-0025).

## Vier Teile, in dieser Reihenfolge

### 1. Videodateien

- Neue Dateiart Video (mp4, mov, m4v und was das System abspielt). Ob eine Datei läuft, prüft die App je Datei; was nicht läuft,
  öffnet wie heute eine andere App, mit einem Satz Erklärung.
- Beim Vorbereiten: „Ausschnitt hinzufügen“, Anfang und Ende am Video setzen, Name frei. Beliebig viele je Zuordnung. Ohne
  Ausschnitt läuft das ganze Video.
- Im Unterricht: Ausschnitte stehen als Knöpfe unter dem Video. Tipp = abspielen, am Ende Standbild. Pause, ±10 s, Ton aus, „Ganzes
  Video“.
- Smartboard: nur das Bild, bildschirmfüllend, ohne Bedienung. Schaltet die Lehrkraft auf einen anderen Inhalt oder „Dunkel“,
  pausiert das Video. Ohne Smartboard läuft es am Gerät.
- „Für Klasse übernehmen“ nimmt die Ausschnitte mit. Die Videodatei bleibt unverändert.

### 2. YouTube und Videolinks

- Link einfügen genügt. Führt er direkt auf eine Videodatei, gilt Teil 1 (gestreamt, Ausschnitte auf den Punkt).
- YouTube läuft im offiziellen Player, mit denselben Ausschnitten. Der Anfang kann bis zu zwei Sekunden früher liegen.
- Andere Seiten (Mediatheken, Vimeo) öffnen als Website, ohne Ausschnitte.
- Grenzen, die YouTube setzt: Werbung kann kommen und bleibt sichtbar; kein Herunterladen, also nur mit Internet; keine Einblendung
  darüber – Timer und Lärmampel weichen dem Player aus; manche Videos sind für fremde Player gesperrt, dann sagt die App das und
  bietet „In YouTube öffnen“ an.
- Vor dem ersten YouTube-Video fragt die App einmal: Beim Laden gehen Daten an Google. Erst nach „Erlauben“ wird geladen.

### 3. Websites

- Link an der Stunde oder spontan. Das Smartboard zeigt nur die Seite, die Bedienung bleibt am iPad oder Mac.
- Eingaben von Passwörtern soll die Klasse nicht sehen: „Anhalten“ friert das Smartboard ein, während die Lehrkraft weitermacht.
- Anmeldungen und Cookies bleiben am Gerät in einem eigenen Speicher, mit „Websitedaten löschen“ in den Einstellungen.

### 4. „Zeigen“

- Ein Knopf an der Smartboard-Leiste: Foto, Datei, Link, Zwischenablage; am Mac auch Hineinziehen. Es erscheint sofort. Nur die
  Zwischenablage zeigt erst eine Vorschau am Gerät, weil man ihr nicht ansieht, was darin liegt.
- Flüchtig. „Zur Stunde hinzufügen“ gibt es für Links und für Dateien aus dem Materialordner.
- Später: „Teilen → Frontstage“ aus anderen Apps. Eine solche Erweiterung kann Frontstage laut Apple nicht selbst öffnen; der Inhalt
  wartet dort, bis die Lehrkraft zurückwechselt.

## Lösungswege

**Bild der Website auf iPad und Smartboard** – noch offen, ein kleiner Versuch am Gerät entscheidet:

| Weg | Für | Gegen |
|---|---|---|
| A: Seite läuft am iPad, das Smartboard bekommt laufend Bilder davon | beide sehen immer dasselbe, auch nach Anmeldung | Bewegung womöglich ruckelig; ob Videos im Bild sind, dokumentiert Apple nicht |
| B: Seite läuft am Smartboard, das iPad steuert fern | flüssig, Ton und Video sicher | Tippen und Scrollen müssten nachgebaut werden |
| C: zwei Kopien mit gleichem Scrollstand | einfach, scharf | Kopien laufen auseinander (Anmeldung, Menüs, Zufallsinhalte) |

Empfehlung: A. Für Videos auf Websites zieht die Seite auf Tipp ganz auf das Smartboard um (B, nur mit Start und Pause). Bleibt A im
Versuch unter etwa zehn Bildern je Sekunde beim Scrollen, wird C geprüft.

**Speichern der Ausschnitte und Links** – schwer umkehrbar, weil ältere App-Versionen denselben Datenbestand lesen:

| Weg | Für | Gegen |
|---|---|---|
| A: Ausschnitte als neues optionales Feld an der Materialzuordnung, Links als eigene neue Datensatzart | ältere Versionen übergehen beides und bleiben heil | neue Schemaversion, einmal Übertragung nach CloudKit-Production |
| B: Link als Materialzuordnung ohne Datei | keine neue Datensatzart | ältere Versionen zeigten eine kaputte Datei |
| C: Ausschnitte in einer Datei neben dem Video | keine Schemaänderung | schreibt in den Materialordner, geht beim Verschieben verloren |

Empfehlung: A, beides in einer einzigen Schemaversion.

**YouTube:** eingebetteter Player statt der normalen YouTube-Seite. Nur er kennt Anfang und Ende, und die Klasse sieht weder
Kommentare noch Vorschlagsleiste. Dafür gelten die Entwicklerregeln von YouTube.

## Vorgaben

- NFR-2 bleibt: Nichts davon läuft über unseren Server. Links und Ausschnitte liegen im Datenort der Lehrkraft.
- Der Ton läuft über die Tonausgabe des Systems, bei AirPlay also im Klassenraum.
- Ältere Geräte: Die neue Dateiart wird beim Lesen aus der Endung bestimmt; unbekannte Werte lesen ältere Versionen schon heute als
  „Sonstiges“ (`RecordConversion.swift`).
- YouTube verlangt: Verweis auf Nutzungsbedingungen und Googles Datenschutzerklärung, Player mindestens 200 × 200 Punkt, nichts davor,
  Start nur durch die Nutzerin oder den Nutzer, kein Entgelt fürs Ansehen. YouTube gehört deshalb zum kostenlosen Teil.
- Datenschutzseite, Datenschutzangaben im App Store und PRD (NFR-2, FR-18.3) nennen YouTube und Websites, bevor Teil 2 zu Testern geht.

## Risiken und offene Punkte

- **Pflicht „Made for Kids“:** YouTube verlangt, für jedes eingebettete Video abzufragen, ob es für Kinder gemacht ist. Dafür bräuchte
  es vermutlich einen Google-Schlüssel und eine zusätzliche Abfrage. Vor Teil 2 zu klären; geht es nicht sauber, öffnet YouTube
  als normale Website ohne Ausschnitte.
- Zum zweiten Bildschirm und zur Fernsteuerung sagen YouTubes Regeln nichts. Zu prüfen, bevor Teil 2 zu Testern geht.
- Ob ein Tipp am iPad den Player am Smartboard starten darf, zeigt erst das Gerät.
- Ob ein Video oder eine Website im Unterricht gezeigt werden darf (Urheberrecht, Schulregeln), entscheidet die Lehrkraft.
- Große Videos in OneDrive oder iCloud müssen vor der Stunde geladen sein; „Bereitlegen“ zeigt den Stand.

## Dem Bau überlassen

Bedienelemente nach DESIGN.md; Reihenfolge von Links zwischen Dateien; Tastenkürzel am Mac; Zähler für Nutzungsdaten kommen vorerst
nicht dazu (die Liste in FR-24 ist geschlossen).

## Quellen

- YouTube: developers.google.com/youtube/player_parameters, /iframe_api_reference, /terms/required-minimum-functionality,
  /terms/developer-policies (gelesen 2026-12-30)
- Apple: AVPlayer, AVPlayerItem.forwardPlaybackEndTime, AVURLAsset, WKWebView, App Extension Programming Guide (Archiv)
