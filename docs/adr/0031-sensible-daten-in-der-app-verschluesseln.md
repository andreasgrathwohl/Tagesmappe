---
status: accepted
date: 2026-12-31
reversibility: one-way
area: daten
---

# ADR-0031 — Sensible Daten vor dem Speichern in der App verschlüsseln

- Amends: ADR-0012, ADR-0020, ADR-0021

> Vorgabe von Andreas vom 2026-12-31: „sensible daten muss die app egal wo sie die daten abspeichert verschlüsseln!“ (NFR-5).
> Angenommen von Andreas am 2026-12-31: Wiederherstellungscode (E4) „ja“, Ausnahmen „ja“ (Q-109).

## Context and Problem Statement

Stand v0.1.11 verschlüsselt die App selbst nichts; sie verlässt sich auf Gerät und Anbieter:

| Ort | Heute | Wer kann mitlesen |
|---|---|---|
| iPad, iPhone | Datenschutzklasse von iOS (Vorgabe für alle Apps), gesperrt durch den Gerätecode bis zum ersten Entsperren nach dem Start | wer das entsperrte Gerät hat |
| Mac | nur mit FileVault an das Passwort gebunden | ohne FileVault: wer den Mac starten und den Datenträger lesen kann |
| iCloud | bei Übertragung und auf Apples Servern verschlüsselt; gewöhnliche Felder nicht Ende-zu-Ende | Apple |
| OneDrive, `Apps/Frontstage` | **lesbare JSON-Dateien**, auch Namen aus Klassenlisten | wer Zugriff auf das Konto hat, etwa die Verwaltung des Schulmandanten |
| Rückmeldedienst | Übertragung verschlüsselt, Datenbank und Anhänge auf dem Server im Klartext | wer den Server oder eine Sicherung hat |

One-way: Sind Daten einmal verschlüsselt, lesen ältere App-Versionen sie nicht mehr, und ohne Schlüssel sind sie verloren.

## Decision Drivers

- An jedem Ort gleich geschützt, unabhängig von FileVault, Anbieter und Kontoeinstellungen
- Kein Datenverlust durch einen verlorenen Schlüssel
- Kein Server des Produkts kennt Daten oder Schlüssel (NFR-2)
- Abgleich, Koppeln und Widget funktionieren weiter

## Considered Options

1. **Die App verschlüsselt den Inhalt selbst**, bevor er in Datenbank oder Datenordner geht; ein Schlüssel für alle Orte.
2. Nur Mittel der Anbieter: `allowsCloudEncryption` für iCloud, strengere Datenschutzklasse am Gerät.
3. Nur die Klassenlisten verschlüsseln.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Was:** der ganze Inhalt (`payload`) jedes Datensatzes samt Anhängen: Namen, Geschlecht, Sitzregeln, Sitzpläne, Themen,
  Hausaufgaben, Stundenplan, Jahrespläne, Leistungsnachweise, Arbeitszeit, Tafelbilder, Stiftnotizen. Lesbar bleibt, was der Abgleich
  braucht: Kennung, Art, Zeitpunkt, Gerätekennung, gelöscht. Dazu die lokalen Nebenablagen: Schnappschuss für das Widget, Entwurf einer
  Rückmeldung, Vorschau eines Stundenplans, Zwischenspeicher von Notizen und Material.
- **E2 – Womit:** AES-256-GCM aus Apples CryptoKit, kein eigenes Verfahren. Kennung, Art und Zeitpunkt gehen als Zusatzdaten ein, damit
  niemand Inhalte zwischen Datensätzen vertauschen kann.
- **E3 – Schlüssel:** je Datenbestand einer, zufällig erzeugt, im Schlüsselbund. iCloud-Schlüsselbund verteilt ihn auf die Geräte derselben
  Apple-ID; sonst überträgt ihn „Gerät koppeln“. Der QR-Code trägt dann ein Geheimnis und gilt nur kurz.
- **E4 – Wiederherstellung:** Beim Einschalten zeigt die App einen Wiederherstellungscode zum Ausdrucken oder Sichern. Ohne Gerät und ohne
  Code sind die Daten verloren; auch wir können nicht helfen.
- **E5 – Speicherform:** iCloud und lokale Datenbank bekommen je Modell ein neues optionales Feld für den verschlüsselten Inhalt; die alten
  Felder bleiben im Schema und werden geleert (ADR-0020). Der Datenordner bekommt Formatversion 2.
- **E6 – Umstellung:** erst, wenn alle Geräte die neue Version haben, ausgelöst durch die Lehrkraft. Davor schreibt die App wie bisher.
- **E7 – Rückmeldedienst:** Texte und Anhänge verschlüsselt ablegen, Schlüssel als Variable des Stacks, nicht im Datenvolumen.

**Ausgenommen, weil andere Programme es lesen müssen:** Material der Lehrkraft, Freihand in Präsentationen, das lesbare Notizen-PDF und
geteilte Dateien (CSV, PDF). Die Notiz-Datei `….frontstage-notizen/` liest nur Frontstage; sie wird verschlüsselt.

### Consequences

- Gut: Eine Kopie des Datenordners, eine Sicherung oder ein Zugriff durch die Schulverwaltung zeigt keine Namen mehr.
- Schlecht: Verlust von Schlüssel und Code heißt Verlust der Daten (RISK-25).
- Schlecht: Ältere App-Versionen zeigen den umgestellten Bestand nicht mehr.
- Schlecht: Suche und Sortierung in der Datenbank gehen über verschlüsselte Felder nicht; die App filtert nach dem Entschlüsseln.
- Schlecht: Die alten Klartextfelder werden geleert, frühere Versionen in OneDrive und Gerätesicherungen bleiben aber beim Anbieter, bis er
  sie löscht. Die App weist darauf hin.
- Schlecht: Die Angabe zur Exportkontrolle (`ITSAppUsesNonExemptEncryption`) ist vor dem ersten Bau damit neu zu prüfen.
- Grenze: Verschlüsselung hilft nicht gegen jemanden, der die App am entsperrten Gerät öffnet.

### Confirmation

- Kern-Test: Kein Klartext eines Beispielnamens in den Bytes jeder Datensatzart.
- App-Test: Datenbankdatei samt `-wal` und App-Gruppe nach dem Beispielnamen durchsuchen, kein Treffer.
- Test: falscher Schlüssel, vertauschte Kennung und verändertes Byte werden abgelehnt, der Datensatz bleibt unverändert liegen.
- Am Gerät: zwei Geräte ohne iCloud-Schlüsselbund koppeln; Wiederherstellung mit dem Code auf einem leeren Gerät.

## Pros and Cons of the Options

### Nur Mittel der Anbieter

- Gut: wenig Code, kein eigener Schlüssel, kein Wiederherstellungscode.
- Schlecht: OneDrive bliebe lesbar, der Mac hinge an FileVault. Auch in iCloud sagt Apple Ende-zu-Ende für solche Felder nur mit dem
  erweiterten Datenschutz zu, und bestehende Felder lassen sich nicht umstellen.

### Nur die Klassenlisten

- Gut: kleinster Umbau.
- Schlecht: Sitzpläne, Notizen, Tafelbilder und Kamerabilder können ebenso Personen betreffen; die Grenze wäre kaum zu erklären.

## More Information

- Apple: „Encrypting User Data“ (CloudKit), `NSAttributeDescription.allowsCloudEncryption`, „iCloud data security overview“ (102651),
  „Data Protection classes“, `kSecAttrSynchronizable`; gelesen 2026-12-31.
- Nicht geprüft: ob OneDrive for Business des jeweiligen Schulträgers frühere Versionen löscht.
