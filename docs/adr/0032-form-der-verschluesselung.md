---
status: accepted
date: 2026-12-31
reversibility: one-way
area: daten
---

# ADR-0032 — Form der Verschlüsselung: Rahmen, Schlüssel, Umstellung

- Amends: ADR-0012, ADR-0020, ADR-0031

> Umsetzung von ADR-0031, das Andreas am 2026-12-31 angenommen hat; die Einzelregeln hier sind delegiert. Die eine Abweichung von E1
> (Zwischenspeicher für Material) steht unten und wird ihm vor v0.1.13 genannt.

## Context and Problem Statement

ADR-0031 legt fest, dass und womit verschlüsselt wird. Offen waren die Form der Bytes, der Umgang mit mehreren Schlüsseln, mit altem
Bestand und mit Geräten ohne Schlüssel. Die Form ist unumkehrbar, sobald die erste Lehrkraft einschaltet.

## Decision Drivers

- Im Zweifel nicht speichern statt lesbar speichern
- Ein Gerät ohne Schlüssel darf nichts verändern oder als gelöscht melden
- Abbruch an jeder Stelle hinterlässt einen lesbaren Bestand
- Neuere Felder überleben ein Gerät mit älterer Version (ADR-0020), auch verschlüsselt

## Considered Options

1. **Ein Feld je Datensatz** (`sealedContent`) mit einem einzigen Zugang `content` im Code.
2. Datenbank nur im Arbeitsspeicher, auf der Platte ein verschlüsselter Spiegel.
3. Verschlüsselung der ganzen Datenbankdatei durch eine Fremdbibliothek.

## Decision Outcome

**Entscheidung: Option 1.**

- **F1 – Rahmen:** `FSE1`, 4 Byte Schlüsselkennung, dann Nonce, Chiffrat und Prüfwert von AES-256-GCM. Der Kontext (Art und Kennung des
  Datensatzes, im Datenordner auch Zeitpunkt und Gerät) geht als Zusatzdaten ein.
- **F2 – Geheimnis:** 128 Bit Zufall. Datenschlüssel und Kennung entstehen daraus mit HKDF-SHA256. Der Wiederherstellungscode ist das
  Geheimnis selbst: 28 Zeichen in 7 Gruppen, die letzten zwei prüfen den Rest.
- **F3 – Mehrere Schlüssel:** Schalten zwei Geräte zugleich ein, bleiben beide lesbar; geschrieben wird mit dem älteren. Ein beim Koppeln
  oder per Code übernommener Schlüssel geht dem eigenen vor. Umgeschrieben wird nur beim Start, im Vordergrund und beim Einschalten, nie
  als Antwort auf eine Fernänderung: Sonst trieben sich zwei Geräte mit verschiedener Reihenfolge endlos an. Ein einmal gelesener
  Schlüssel gilt bis zum Beenden der App, und Verschlüsseltes wird nie durch Lesbares ersetzt.
- **F4 – Schlüssel fehlt:** Der Datensatz bleibt liegen, wird überall übergangen, und die App speichert nichts. Ein Umzug des Datenorts
  bricht vor der ersten Änderung ab. Ein fremder Code wird nie gespeichert. Ein beschädigter Datensatz wird übergangen, hält das
  Zusammenführen aber nicht an. Beim Koppeln wird der Schlüssel erst unmittelbar vor dem Umzug abgelegt; ein Abbruch schaltet nichts ein.
- **F5 – Umstellung:** in Schritten zu 200 Datensätzen, jeder für sich gespeichert, wiederholbar. Danach schreibt die App die
  Datenbankdateien beim nächsten Start neu, damit keine alten Bytes darin stehen. Liefert ein Gerät mit älterer Version noch Lesbares,
  wird es beim Zusammenführen verschlüsselt. **Die alten Felder bekommen je Datensatz eindeutige oder ungültige Platzhalter:** Eine App vor
  0.1.13 hielte gleiche Leerwerte für Doppelte und löschte sie über iCloud auf allen Geräten. Steht neben dem verschlüsselten Inhalt
  Lesbares mit jüngerem Änderungszeitpunkt, werden die geänderten Felder übernommen.
- **F6 – Datenordner:** Formatversion 2. Umgeschriebene Dateien behalten Zeitpunkt und Gerät, sonst verlöre eine noch nicht gesendete
  Änderung eines anderen Geräts. `library.json` nennt die Schlüsselkennung. Frühere Fassungen der Anhänge werden dabei gelöscht,
  Anhänge gelöschter Datensätze nach einer Woche.
- **F7 – Geräteablagen** (Buch, Entwurf, Vorschau, Notiz-Zwischenspeicher, Widget): immer verschlüsselt, ohne Schalter, mit einem
  Schlüssel, der das Gerät nie verlässt. App und Widget teilen ihn über eine zweite Schlüsselbund-Gruppe.
- **F8 – Koppeln:** Sind die Daten verschlüsselt, trägt der QR-Code das Geheimnis (Version 2) und gilt fünf Minuten.

### Consequences

- Gut: Ein vergessener Zugriff auf ein altes Feld liest nur Leeres; dieselben Tests laufen lesbar und verschlüsselt.
- **Abweichung von ADR-0031, E1:** Der Zwischenspeicher für Material bleibt lesbar. Er enthält Kopien des ausgenommenen Materials, und die
  Anzeige von PDF und Video braucht eine Datei.
- Schlecht: In iCloud gewinnt bei gleichzeitiger Änderung jetzt der ganze Datensatz statt des einzelnen Felds.
- Schlecht: Ändert ein anderes Gerät Lesbares in einem schon umgestellten Datensatz ohne Änderungszeitpunkt (Stundenplan, Zuordnung,
  Abweichung), geht diese Änderung verloren.
- Schlecht: **Notiz-Dateien neben dem Material aus der Zeit vor dem Einschalten bleiben lesbar, bis jemand in ihnen schreibt.** Sie alle
  umzuschreiben hieße, jeden Materialordner zu durchlaufen; offen als Q-111.
- Schlecht: Schalten zwei Geräte zugleich ein und erfahren erst danach voneinander, gilt nur noch der Code des älteren Schlüssels.
  „Einrichten“ zeigt immer den gültigen. Erfährt das Gerät es noch während des Einschaltens, zeigt das Blatt den gültigen Code.
- Die Live-Aktivität trägt Tätigkeit und Klasse lesbar beim System; sie steht ohnehin auf dem Sperrbildschirm.
- Schlecht: Der Dateiname eines Anhangs im Datenordner enthält eine Prüfsumme des Inhalts. Wer den Inhalt schon hat, kann ihn erkennen.
- Schlecht: Der Versionsverlauf von OneDrive behält ältere, lesbare Fassungen, bis Microsoft sie löscht.
- Schlecht: Nach einem Wechsel des Datenorts bleibt am alten Ort liegen, was dort lag; war es lesbar, bleibt es lesbar. Die örtliche
  Kopie von OneDrive wird beim nächsten Start entfernt, der iCloud-Spiegel auf iPad und Mac nicht: Ohne ihn entstünden beim Zurückwechseln
  Doppelte.
- Lesbar auf dem Gerät bleiben Einstellungen ohne Personenbezug (Ordnerfreigaben, Korrekturstapel, Verlauf des Schnellzugriffs nur mit
  Kennungen, der eigene Kontoname).
- Schlecht: Der Kopplungscode als Foto bleibt gefährlich: Die fünf Minuten prüft nur die App, das Geheimnis gilt weiter.
- Nicht geprüft: welche Metadaten die Spiegelung in iCloud neben den Feldern ablegt.

### Confirmation

Kern-Tests `SealingTests`, App-Tests `SealedStoreTests`, `DataVaultTests`, `StoreCompactorTests`, `LocalSealerTests`; am Gerät Prüfliste,
Abschnitt 19.

## Pros and Cons of the Options

### Datenbank im Arbeitsspeicher

- Gut: kein Umbau der Zugriffe.
- Schlecht: Jeder Start entschlüsselt alles, und alle Tafelbilder lägen im Arbeitsspeicher. iCloud bliebe ungelöst.

### Verschlüsselte Datenbankdatei

- Gut: nichts am Modell ändert sich.
- Schlecht: SwiftData unterstützt es nicht, es brauchte fremden Code, und iCloud wie OneDrive blieben lesbar.
