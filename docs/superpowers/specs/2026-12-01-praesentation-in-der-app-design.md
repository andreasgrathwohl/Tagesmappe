# Präsentation in der App zeigen und mit dem Stift beschreiben — Design

Stand 2026-12-01. Wunsch von Andreas (2026-11-30/12-01): PowerPoint-Präsentationen in Frontstage öffnen und mit dem Stift
schreiben, die PowerPoint-App am iPad „ist Müll“ und arbeitet seit einem Update schlechter; die Präsentationen werden
laufend weiterverfeinert, ein Export kommt nicht in Frage; Striche sollen in die Präsentation zurück können –
„beides“: standardmäßig je Unterrichtsstunde, auf Wunsch dauerhaft in die Präsentation. Einzelentscheidungen delegiert.
Befunde: `docs/research/2026-12-01-pptx-freihand-und-graph-pdf.md` plus Test am 2026-12-01 (unten).

## Absicht

Die Lehrkraft zeigt ihre Präsentation aus OneDrive direkt in Frontstage – am Tablet mit Stift, am Smartboard als
Zweitbildschirm, mit Tafel, Timer und Klassenbildschirm daneben – immer im aktuellen Stand der Datei, die sie am Mac in
PowerPoint weiter verfeinert. Geschriebenes gehört zur Stunde; was dauerhaft in die Folien soll, übernimmt sie mit einem
Tipp als echte PowerPoint-Freihand in die Datei.

- **Ziele:** (1) PPTX aus OneDrive in der Anzeige zeigen, immer aktueller Stand, offline mit dem zuletzt geholten;
  (2) Stiftnotizen je Stunde wie bei PDFs, aber an der Folie verankert, nicht an der Seitenzahl; (3) „In die Präsentation
  übernehmen“ (Folie oder alle) schreibt die Striche als PowerPoint-Freihand in die Datei; (4) Sprechernotizen nur für
  die Lehrkraft neben der Folie; (5) Rückfall auf das bisherige Öffnen in PowerPoint, wenn etwas davon nicht geht.
- **Nicht-Ziele:** Folien bearbeiten (Text, Formen, Reihenfolge); Animationen, Übergänge, Videos abspielen; Keynote
  (`.key`) und Präsentationen außerhalb von OneDrive anzeigen (bleiben beim bisherigen Öffnen); ältere `.ppt`-Dateien.
- **Anti-Ziele:** (a) Die App beschädigt eine Präsentation oder überschreibt Änderungen, die am Mac gemacht wurden.
  (b) Notizen landen nach dem Verfeinern auf der falschen Folie. (c) Die Klasse sieht Sprechernotizen.

## Ansätze

- **Gewählt: Anzeige über die PDF-Fassung von OneDrive, Notizen an der Folien-Kennung, Übernehmen als
  PowerPoint-Freihand.** Microsoft Graph wandelt die PPTX beim Abruf um (`/content?format=pdf`, Ergebnis wie in
  PowerPoint). Die App holt die Fassung neu, sobald sich die Datei geändert hat (eTag), und hält sie für den Unterricht
  bereit. Struktur (Folien-Kennungen, ausgeblendete Folien, Foliengröße, Sprechernotizen) liest die App aus der PPTX
  selbst. Übernehmen ergänzt die Datei nur um Freihand-Teile (InkML), wie PowerPoint sie selbst schreibt.
- Verworfen: **eigener PowerPoint-Darsteller oder -Editor** – das Format ist riesig; schon Keynote importiert nicht
  verlustfrei; ein Teil-Editor würde echte Folien beim Speichern still verändern. Kein Swift-Baustein ohne Server
  (Nutrient nur mit Server, Syncfusion nur .NET, Aspose nur Cloud).
- Verworfen (vorerst): **PowerPoint für das Web eingebettet** – volle Bearbeitung, aber nur online, Anmeldung im
  eingebetteten Fenster bei Schulkonten unsicher; bleibt Option für „Folien bearbeiten“.
- Verworfen: **Export der Lehrkraft** (PDF selbst erzeugen) – passt nicht zum laufenden Verfeinern.
- Verworfen: **Striche immer direkt in die Datei** – dann sähe jede Klasse die Striche der vorigen.

## Geprüft am 2026-12-01 (PowerPoint für das Web, privates Konto)

- Eine PPTX mit eingeschriebener Freihand (InkML-Teil, `mc:AlternateContent`/`p:contentPart`, Beziehung `customXml`)
  öffnet **ohne Reparatur**, **mit und ohne** Ersatzbild; die Striche liegen **genau** an der berechneten Stelle
  (Einheit 0,01 mm, Begrenzungsbox → `p14:xfrm`); Farbe und Breite stimmen; die Striche sind als Freihand auswählbar.
- Graph leitet `content?format=pdf` für die PPTX an Microsofts Umwandlungsdienst weiter (`transform/pdf`,
  `inputFormat=pptx`); das Ergebnis selbst ließ der Graph Explorer (CSP) nicht durch.
- Nicht geprüft: PowerPoint am Mac und iPad; Größen- und Zeitgrenzen der Umwandlung; ob ausgeblendete Folien im PDF sind.

## Verhalten

### Öffnen

- Eine Präsentation (`.pptx`, `.ppsx`) in einem freigegebenen OneDrive-Ordner, mit angemeldetem Microsoft-Konto, öffnet
  per Tipp in der **Anzeige** (FR-6) statt in PowerPoint. Im Menü der Kachel bleibt „In PowerPoint öffnen“.
- Die App holt die PDF-Fassung, wenn keine vorliegt oder sich die Datei geändert hat (eTag der Datei weicht vom eTag der
  Fassung ab). Während des Holens: Fortschritt mit „In PowerPoint öffnen“ als Ausweg. Offline oder bei Fehler mit
  vorhandener Fassung: die vorhandene mit dem Hinweis „Stand von 14:05 – neuere Fassung nicht geladen“.
- Ohne Fassung und ohne Netz, bei Fehler der Umwandlung (z. B. zu groß, Zeitüberschreitung), ohne Microsoft-Konto oder
  außerhalb von OneDrive: wie bisher öffnen (Übergabe an PowerPoint, FR-5/5.1) mit einem Satz, warum.
- **Bereithalten** (morgens, FR-5/NFR-1) holt für die Präsentationen der kommenden Stunden auch die Fassung.

### Folien und Seiten

- Die App liest aus der PPTX: Reihenfolge der Folien mit Kennung (`p:sldId/@id`), ausgeblendet ja/nein, Foliengröße,
  Sprechernotizen (Text).
- Zuordnung PDF-Seite → Folie: Seitenzahl = alle Folien → 1:1; Seitenzahl = sichtbare Folien → nur sichtbare;
  sonst nach Seitenzahl, mit dem Hinweis „Folien und Seiten passen nicht zusammen – Notizen hängen an der Seitenzahl“.
- Ausgeblendete Folien (falls im PDF) erscheinen in der Anzeige nicht, wie in PowerPoint beim Präsentieren.

### Stiftnotizen

- Wie bei PDFs (FR-6.1, ADR-0011): je Unterrichtsstunde in der Notiz-Datei neben der Präsentation, Notiz-PDF daneben,
  Zweitbildschirm zeigt sie.
- **Verankert an der Folien-Kennung:** Jede Notizseite trägt zusätzlich die Kennung der Folie. Beim Öffnen gilt: Notiz
  mit Kennung → Seite dieser Folie; ohne Kennung (älter oder Zuordnung unsicher) → Seitenzahl. Fügt die Lehrkraft am Mac
  Folien ein oder sortiert um, bleiben die Notizen bei ihrer Folie. Gibt es die Folie nicht mehr, bleibt die Notiz in der
  Datei, und die Anzeige sagt „2 Notizen gehören zu Folien, die es nicht mehr gibt“.
- Am Mac: ansehen, nicht zeichnen (wie bei PDFs).

### In die Präsentation übernehmen

- In der Anzeige, Menü „Notizen“: „Diese Folie in die Präsentation übernehmen“ und „Alle Folien übernehmen“; nur aktiv,
  wenn es Striche der Stunde gibt. Ein Satz erklärt vorher: „Die Striche werden Teil der Präsentation – jede Klasse sieht
  sie. In PowerPoint kannst du sie später verschieben oder löschen.“ mit „Übernehmen“/„Abbrechen“.
- Ablauf: Berechtigung `Files.ReadWrite` (beim ersten Mal nachgefragt) → aktuelle PPTX über Graph laden (nie die lokale
  Kopie) → Striche als Freihand an die Folie anfügen (mit Ersatzbild, wie PowerPoint selbst) → hochladen nur, wenn die
  Datei seither unverändert ist (eTag); sonst neu laden und erneut anfügen (einmal), dann melden.
- Danach sind die übernommenen Striche aus der Stundennotiz entfernt (sie stehen jetzt in der Datei, sonst wären sie
  doppelt), die Fassung wird neu geholt.
- Fehler (offline, keine Berechtigung, Konflikt zweimal, Datei gesperrt): nichts geändert, die Striche bleiben in der
  Stunde, Hinweis mit Grund.
- Farbe und Breite übernehmen den Stift; Textmarker als halbdurchsichtige Freihand.

### Sprechernotizen

- Knopf „Notizen“ (`note.text`) in der Anzeige blendet eine Spalte mit den Sprechernotizen der aktuellen Folie ein – nur am
  Tablet bzw. Mac, nie am Zweitbildschirm und nie bei erkannter Spiegelung (gleiche Regel wie die Lösung, FR-6.3, UI-17).
- Ohne Sprechernotizen ist der Knopf ausgeblendet.

### Kosten und Grenzen

- Kostenlos (FR-6 gehört zum Kern).
- Animationen, Übergänge und Videos fehlen (jede Folie ist ein Standbild); Schriften so, wie Microsoft umwandelt.
- Erste Anzeige einer neuen Fassung braucht Netz und einige Sekunden; große Präsentationen können an der Umwandlung
  scheitern (dann PowerPoint).

## Technik (für die Planung)

- Kern (unter Windows testbar): ZIP-/OPC-Lesen und -Schreiben (Inflate in Swift, unveränderte Einträge byte-genau
  kopieren, geänderte/neue Einträge ungepackt), Struktur der Präsentation, Seiten-Folien-Zuordnung, InkML-Erzeugung und
  Einfügen in die Folie, `PenNotePage.slideID` (optional, alte Dateien ohne Feld bleiben gültig).
- App: Fassung über Graph mit eTag und Zwischenspeicher auf dem Gerät; Weiche im Öffnen (`OpenRouter`); Notiz-Anker;
  Übernehmen mit Upload-Sitzung und `If-Match`; Spalte Sprechernotizen.

## Was der Planung überlassen bleibt

Dateiaufteilung, Ort und Aufräumen des Zwischenspeichers, genaue Texte innerhalb UI-15.
