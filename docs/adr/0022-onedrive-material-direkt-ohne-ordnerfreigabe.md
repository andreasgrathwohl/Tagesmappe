---
status: accepted
date: 2026-12-12
reversibility: one-way
area: ablage
---

# ADR-0022 — OneDrive-Material direkt wählen, ohne Ordnerfreigabe

- Amends: ADR-0003

> Entschieden von Andreas am 2026-12-12 („ich will eher 2 haben“), nach der Rückmeldung aus TestFlight 0.1.0 (11):
> Was „Einrichten › Ablage“ von ihm will, war nicht zu verstehen.

## Context and Problem Statement

Nach ADR-0003 erreicht Frontstage Material über einen Ordner, den die Lehrkraft in der Dateien-App freigibt
(Security-Scoped Bookmark), auf jedem Gerät einmal. Für OneDrive-Material ermittelt die App dazu die OneDrive-Kennung,
um es mit AutoSpeichern zu öffnen (FR-5.1) und Präsentationen über die Folien-Fassung zu zeigen (ADR-0019).

Wer bei Microsoft angemeldet ist, hat damit zwei Schritte für dieselbe Sache: anmelden und zusätzlich einen
OneDrive-Ordner freigeben, auf dem zweiten Gerät noch einmal. Der zweite Schritt ist schwer zu verstehen. Frontstage
legt dabei nichts an und kopiert nichts, es merkt sich nur eine Leseerlaubnis. Im ersten Test blieb unklar, was die
Ablage überhaupt will.

Umkehrkosten: Wie eine Zuordnung auf eine Datei verweist, steht in jeder gespeicherten Zuordnung. Deshalb one-way.

## Decision Drivers

- ein Schritt statt zwei für Lehrkräfte mit Microsoft 365
- kein Nachholen der Freigabe auf dem zweiten Gerät
- keine Kopien in der Ablage (FR-3.4), keine eigenen Server (NFR-2)
- Datenformat nur additiv (ADR-0020): `MaterialReference` bekommt keine neuen Felder

## Considered Options

1. Nur besser erklären: Freigabe bleibt der einzige Weg, die Texte sagen, was zu tun ist
2. OneDrive-Material direkt über Microsoft Graph wählen, ohne Ordnerfreigabe; Freigaben bleiben für andere Anbieter
3. Alle Anbieter direkt anbinden (OneDrive, Google Drive, …)

## Decision Outcome

Chosen option: „2“, because sie für angemeldete Lehrkräfte den unverständlichen Schritt ganz streicht und dabei
den Mechanismus aus ADR-0003 für alle übrigen Anbieter behält. Option 1 wird trotzdem umgesetzt (Texte in
„Einrichten › Ablage“, 2026-12-12), weil iCloud Drive und Google Drive weiter die Freigabe brauchen.

Festgelegt:

- Ist die Lehrkraft bei Microsoft angemeldet, wählt sie Material direkt aus ihrem OneDrive, in der App, über Graph
  (`Files.Read`). Eine Ordnerfreigabe ist dafür nicht nötig, auch nicht auf dem zweiten Gerät.
- Der Verweis nutzt die vorhandenen Felder: OneDrive-Kennung und Laufwerk (`oneDriveItemID`, `oneDriveDriveID`), dazu
  ein fester Freigabename für „direkt aus OneDrive“ und der OneDrive-Pfad als `relativePath`. Kein neues Feld.
- Freigegebene Ordner bleiben (ADR-0003) für iCloud Drive, Google Drive und alle übrigen Anbieter. Bestehende
  Zuordnungen auf OneDrive-Material über eine Freigabe gelten weiter.

Im Teilplan festzulegen (Entscheidungen unterhalb dieser ADR):

- wie die Auswahl aussieht (Ordner durchblättern, zuletzt verwendet, Suche)
- wie PDFs und Bilder für den Unterricht bereitgehalten werden (NFR-1), wenn kein Ordner der Dateien-App sie liefert:
  über Graph laden, im Zwischenspeicher der App, nie in der Ablage
- wie Stiftnotizen neben das Dokument kommen (ADR-0011): über Graph hochladen, dafür `Files.ReadWrite`
- was beim Abmelden von Microsoft mit direkt gewählten Zuordnungen geschieht

### Consequences

- Nutzen: Mit Microsoft 365 braucht die Ablage keine Freigabe mehr; ein zweites Gerät ist nach der Anmeldung sofort
  vollständig.
- Kosten (Pflicht):
  - Drei Wege zu einer Datei statt zwei: Freigabe, Freigabe mit OneDrive-Kennung, direkt aus OneDrive. Mehr Code und
    Testfälle in Auflösen, Bereithalten und Neu verknüpfen.
  - Eine eigene Auswahl für OneDrive in der App, statt der Systemauswahl der Dateien-App.
  - Ohne Netz und ohne vorher geladene Fassung lässt sich direkt gewähltes Material nicht öffnen; das Bereithalten
    hängt an Graph statt an der Dateien-App.
  - Direkt gewähltes Material ist an die Microsoft-Anmeldung gebunden. Wer sich abmeldet, erreicht es nicht mehr.

### Confirmation

Am iPad mit Microsoft-Anmeldung und ohne freigegebenen Ordner lässt sich eine PowerPoint-Datei und ein PDF aus
OneDrive einer Stunde zuordnen und im Unterricht öffnen; am zweiten Gerät nach der Anmeldung ebenso. AK folgen mit
dem Teilplan.

### Revisit if

- Microsoft schränkt `Files.Read` für Schulkonten so ein, dass die Zustimmung regelmäßig scheitert (dann bleibt nur
  die Freigabe).
- Viele Lehrkräfte nutzen Google Drive und wünschen dasselbe (dann Option 3 für diesen Anbieter prüfen).

## Pros and Cons of the Options

### 1. Nur besser erklären

- Gut: kein neuer Code außer Texten, keine neuen Wege zu einer Datei.
- Schlecht: Der zweite Schritt bleibt, auch auf jedem weiteren Gerät.

### 2. OneDrive direkt, Freigabe für den Rest

- Gut: ein Schritt für Microsoft-365-Nutzer, nutzt die vorhandene Anmeldung und die vorhandenen Felder.
- Schlecht: dritter Weg zu einer Datei; Bereithalten und Stiftnotizen brauchen Graph.

### 3. Alle Anbieter direkt

- Gut: nirgends eine Freigabe.
- Schlecht: je Anbieter Anmeldung, App-Registrierung und Schnittstelle; widerspricht dem Grund für ADR-0003.

## More Information

- ADR-0003 (Grundlage), ADR-0011 (Stiftnotizen neben dem Dokument), ADR-0019 (Folien-Fassung), ADR-0020
  (Datenformat)
- Sitzungsnotiz `docs/sessions/2026-12-12.md`
- ADR-0021 ist für den Sitzplan (Teilplan 21) vorgesehen; daher diese Nummer.
