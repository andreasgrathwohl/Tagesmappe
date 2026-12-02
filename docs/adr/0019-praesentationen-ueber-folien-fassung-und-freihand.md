---
status: accepted
date: 2026-12-01
reversibility: one-way
area: anzeige
---

# ADR-0019 — Präsentationen über die Folien-Fassung von OneDrive zeigen, Striche als PowerPoint-Freihand zurückschreiben

- Amends: ADR-0003, ADR-0011

## Context and Problem Statement

Andreas will PowerPoint-Präsentationen in Frontstage öffnen und mit dem Stift beschreiben (FR-6.4 bis FR-6.7): Die
PowerPoint-App am iPad „ist Müll“ und läuft seit einem Update schlechter; die Präsentationen werden laufend am Mac
weiterverfeinert, ein Export kommt nicht in Frage; Striche sollen je Stunde bleiben und auf Wunsch dauerhaft in die
Präsentation. Bisher öffnet die App Präsentationen nur in PowerPoint (ADR-0003, FR-5.1), und sie schreibt nie in
Material (ADR-0011: Notizen neben dem Dokument, Original unverändert). Zu entscheiden ist, wie die App eine PPTX
darstellt und wie Striche zurück in die Datei kommen. Die Umkehrkosten sind hoch: Der Notiz-Anker an der Folie steckt
in jeder Notiz-Datei, und zurückgeschriebene Freihand steht in den Präsentationen der Lehrkräfte.

## Decision Drivers

- Immer der aktuelle Stand der Präsentation, ohne Zutun der Lehrkraft
- Darstellung wie in PowerPoint (Schriften, Layout, Grafiken)
- Kein eigener Server (NFR-2), kein Fremdbaustein mit Lizenzkosten
- Die App darf eine Präsentation nie beschädigen oder fremde Änderungen überschreiben
- Notizen müssen Einfügen und Umsortieren von Folien überstehen

## Considered Options

- Folien-Fassung (PDF) von OneDrive anzeigen, Struktur aus der PPTX, Striche als InkML-Freihand zurückschreiben
- Eigener PPTX-Darsteller und -Editor
- PowerPoint für das Web eingebettet
- Fremdbaustein (Nutrient, Syncfusion, Aspose)

## Decision Outcome

Chosen option: "Folien-Fassung von OneDrive + Freihand zurückschreiben", because Microsoft selbst umwandelt (Darstellung
wie PowerPoint), die App nur das Hinzufügen von Freihand beherrschen muss (ein eng umrissener, dokumentierter Teil des
Formats) und alles ohne eigenen Server läuft. Andreas hat die Richtung („beides“) am 2026-12-01 vorgegeben; die
Festlegungen hat der Controller getroffen (delegiert).

Festgelegt:

- **Darstellung:** Graph `content?format=pdf` für `.pptx`/`.ppsx` in OneDrive; Fassung mit eTag im Zwischenspeicher der
  App, neu geholt bei geändertem eTag, morgens bereitgehalten. Sonst bisheriges Öffnen in PowerPoint.
- **Notiz-Anker:** die Folien-Kennung `p:sldId/@id`; Seitenzahl nur, wenn die Zuordnung Seite → Folie unsicher ist.
- **Zurückschreiben:** nur auf ausdrücklichen Tipp; die App fügt je Folie einen Freihand-Teil (InkML) mit Ersatzbild an,
  wie PowerPoint selbst, und ändert sonst nichts; Upload nur bei unverändertem eTag, sonst neu laden und erneut anfügen.
  Dies ist die einzige Stelle, an der die App Material verändert (Ausnahme zu ADR-0011 und FR-3.4).

### Consequences

- Good, because die Lehrkraft am Mac weiterarbeitet und die App ohne Zutun den neuen Stand zeigt.
- Good, because zurückgeschriebene Striche in PowerPoint normale Freihand sind (geprüft im Web am 2026-12-01).
- Bad, because Animationen, Übergänge und Videos fehlen; die Darstellung braucht beim ersten Mal Netz.
- Bad, because die Umwandlung bei Microsoft Grenzen hat (RISK-14); dann bleibt PowerPoint.
- Bad, because nur Präsentationen in OneDrive; andere Ablagen bleiben beim bisherigen Öffnen.

### Confirmation

Kern-Tests für ZIP/OPC, Struktur, Zuordnung und Freihand; AK-80 bis AK-83 am Gerät; Öffnen zurückgeschriebener Dateien in
PowerPoint am Mac und iPad.

## Pros and Cons of the Options

### Eigener PPTX-Darsteller und -Editor

- Good, because offline und ohne Microsoft.
- Bad, because das Format ist riesig; ein Teil-Editor würde Folien beim Speichern still verändern (Anti-Ziel).

### PowerPoint für das Web eingebettet

- Good, because volle Bearbeitung ohne Verlust.
- Bad, because nur online; Anmeldung im eingebetteten Fenster bei Schulkonten unsicher; Bedienung wie im Browser.

### Fremdbaustein

- Bad, because für Swift ohne Server nicht verfügbar (Nutrient nur mit Document Engine, Syncfusion nur .NET, Aspose nur
  Cloud).

## More Information

Prüfnotiz `docs/research/2026-12-01-pptx-freihand-und-graph-pdf.md`; Design
`docs/superpowers/specs/2026-12-01-praesentation-in-der-app-design.md`; PRD FR-6.4 bis FR-6.8, RISK-14; UI-20.
