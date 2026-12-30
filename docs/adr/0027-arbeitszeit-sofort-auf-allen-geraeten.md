---
status: accepted
date: 2026-12-30
reversibility: two-way
area: daten
---

# ADR-0027 — Arbeitszeit sofort auf allen Geräten: schnelle Abfrage und inhaltsloses Gerätesignal

- Amends: ADR-0017

> Auftrag von Andreas vom 2026-12-30: „Wenn die zeiterfassung an einem Gerät gestartet wird, will ich Instant über alle
> Geräte diese auch beenden oder ändern können!“ Der Weg dorthin ist delegiert.

## Context and Problem Statement

ADR-0017 nahm hin, dass das andere Gerät Start und Stopp mit OneDrive erst nach bis zu 60 Sekunden sieht, und nur, wenn
die App dort offen ist. Widget, Kontrollzentrum und Live-Aktivität eines ruhenden Geräts zeigten den alten Stand. Zu
entscheiden ist, wie eine Änderung die anderen Geräte sofort erreicht, ohne dass Arbeitszeit den Datenort verlässt.

## Decision Drivers

- Wenige Sekunden bei offener App, möglichst auch bei geschlossener
- Kein Server des Produkts für Nutzerdaten (NFR-2); Offline bleibt möglich (RISK-3)
- Die Grenzen von Microsoft Graph gelten je App und Mandant: Viele Lehrkräfte einer Schule teilen sie sich
- Das Datenformat bleibt, wie es ist (ADR-0020)

## Considered Options

1. **Schneller abfragen, solange die App offen ist, und ruhende Geräte über das iCloud der Lehrkraft wecken.**
2. Eigener Server, der die Geräte benachrichtigt.
3. Änderungsmeldungen von Microsoft Graph (Webhook oder socket.io).
4. Direkte Verbindung im lokalen Netz (Bonjour).
5. iCloud-Schlüsselwertspeicher (`NSUbiquitousKeyValueStore`).

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Sofort schreiben.** Start, Stopp und Änderung einer Erfassung gehen ohne Entprellzeit in den Datenordner.
- **E2 – Alle fünf Sekunden fragen.** Bei offener App fragt der Abgleich OneDrive alle fünf Sekunden nach Neuem. Gibt es
  nichts, ist das eine einzige kleine Anfrage. Der volle Durchgang bleibt bei einmal je Minute. Nach einem Fehler gilt
  eine Minute, nach einer Drosselung (429) die Zeit, die Microsoft nennt. Am Mac läuft die Abfrage ohne Fenster weiter,
  weil die Menüleiste die Uhr zeigt.
- **E3 – Gerätesignal.** Nach dem Hochladen schreibt das Gerät einen Datensatz mit nichts als einem Zeitpunkt in die
  private iCloud-Datenbank der Lehrkraft. iCloud schickt ihren anderen Geräten daraufhin eine stille Mitteilung; diese
  gleichen mit OneDrive ab und frischen Widget, Live-Aktivität und Kontrollzentrum auf. Tätigkeit, Klasse und Dauer
  stehen nie im Signal.
- **E4 – Erst nachsehen, dann stoppen.** Widget, Siri, Kontrollzentrum und Live-Aktivität holen vor einem Stopp höchstens
  zwei Sekunden lang den Stand der anderen Geräte und laden danach gleich hoch.
- **E5 – Datenort iCloud.** Hier meldet iCloud Änderungen selbst; die App führt sie nach einer halben statt nach zwei
  Sekunden zusammen.

### Consequences

- Gut: Bei offener App erscheint eine Änderung nach wenigen Sekunden, ohne neue Berechtigung und ohne eigenen Server.
- Schlecht: Das Signal ist ein Versuch, keine Zusage. Apple fasst stille Mitteilungen zusammen und hält sie bei
  Stromsparmodus oder beendeter App zurück; ohne dieselbe Apple-ID auf allen Geräten gibt es keines (RISK-22).
- Schlecht: Eine Live-Aktivität kann iOS auf einem ruhenden Gerät nur aktualisieren und beenden, nicht neu beginnen.
- Schlecht: Etwa zwölfmal so viele Abfragen. Microsoft erlaubt je App und kleinem Mandanten 1.250 Einheiten in der Minute;
  das reicht für rund 100 gleichzeitig offene Geräte je Schule. Darüber wird der Abgleich langsamer, nicht falsch.
- Schlecht: Bis der Record-Typ `DeviceSignal` in der Produktionsumgebung von CloudKit steht (`docs/release/README.md`,
  Abschnitt 7), legt die App statt des Datensatzes eine leere Zone an. Ob iCloud auch dafür eine Mitteilung schickt, ist
  nicht belegt. Seit 2026-12-30 steht der Typ dort; der Ausweg bleibt für den Fehlerfall.

### Confirmation

- Tests: `DataFolderSyncTests` (sofort schreiben, Signal, Nachfragen, schnelle Abfrage, Drosselung),
  `DataLocationControllerTests.workTimeSendsSignal`, `WorkTimeIntentBridgeTests.bridgeStopSeesOtherDevice`
- Am Gerät: AK-145, AK-146

## Pros and Cons of the Options

### Eigener Server

- Gut: der zuverlässigste Weg, auch ohne iCloud.
- Schlecht: Er wüsste, wann welche Lehrkraft arbeitet. Das widerspricht NFR-2.

### Änderungsmeldungen von Microsoft Graph

- Gut: kein Abfragen.
- Schlecht: Webhooks brauchen einen eigenen Server. Der socket.io-Weg braucht eine weitere Bibliothek, wirkt nur bei
  offener App und kommt nach Berichten anderer Entwickler erst nach 30 bis 40 Sekunden an.

### Direkte Verbindung im lokalen Netz

- Gut: schnell, auch ohne Internet.
- Schlecht: Schulnetze trennen Geräte oft voneinander, iOS fragt nach einer Erlaubnis, und im Hintergrund wirkt es nicht.

### iCloud-Schlüsselwertspeicher

- Gut: kein Schema nötig.
- Schlecht: Apple verteilt ihn, wann es passt, und weckt keine ruhende App. Dazu käme eine neue Berechtigung im Profil.

## More Information

- Revisit if: Microsoft drosselt den Abgleich im Alltag (dann den Abstand vergrößern)
- Revisit if: Testerinnen sehen im Widget regelmäßig einen alten Stand, obwohl das Schema in der Produktion steht
- Grenzen von Graph: learn.microsoft.com, „Avoid getting throttled or blocked in SharePoint Online“
- ADR-0012 (Datenordner), ADR-0018 (Widget und Live-Aktivität), ADR-0025 (iPhone)
