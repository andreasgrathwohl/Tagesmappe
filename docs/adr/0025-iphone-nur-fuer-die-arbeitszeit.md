---
status: accepted
date: 2026-12-29
reversibility: one-way
area: plattform
---

# ADR-0025 — Dieselbe App auch fürs iPhone, dort nur die Arbeitszeit

- Amends: ADR-0001, ADR-0012, ADR-0018

> Auftrag von Andreas vom 2026-12-29: „erweitere frontstage um eine iphone app um die zeiterfassung darauf zu machen.
> … die daten sind wie in der tablet app in onedrive oder icloud.“ Der Vorschlag samt den beiden Folgen unten (nicht
> umkehrbar nach einer Veröffentlichung im App Store; bei iCloud der ganze Bestand auf dem iPhone) wurde ihm vorgelegt
> und mit „arbeite den plan selbständig aus und implementiere“ angenommen. Die Einzelregeln sind delegiert.

## Context and Problem Statement

Arbeitszeit entsteht oft dort, wo weder iPad noch Mac zur Hand sind: auf dem Flur, in der Konferenz, am Schreibtisch mit
einem Stapel Hefte. ADR-0001 legt eine App mit zwei Zielen fest, iPadOS und macOS. Zu entscheiden ist, in welcher Form
Frontstage aufs iPhone kommt, welche Daten dort liegen und wie sich die Erfassung ohne geöffnete App bedienen lässt.

## Decision Drivers

- Dieselben Daten wie am iPad, ohne neue Anmeldung und ohne zweiten Datenort (ADR-0012)
- So wenig Personendaten wie möglich auf einem Telefon, das man überall dabeihat (ADR-0021)
- Kein neues Datenformat, kein von Hand zu übertragendes CloudKit-Schema (ADR-0020)
- Ein Release-Weg

## Considered Options

1. **Dieselbe App auch fürs iPhone, mit eigener Wurzelansicht nur für die Arbeitszeit.**
2. Eine zweite App nur für die Arbeitszeit.
3. Dieselbe App, vorhandene iPad-Oberfläche auf iPhone-Größe.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Ein Ziel, eine Kennung.** `Frontstage-iOS` und die Widget-Erweiterung laufen auf iPhone und iPad
  (`TARGETED_DEVICE_FAMILY` „1,2“). Auf dem iPhone zeigt die App `PhoneRootView` mit den Bereichen Heute, Auswertung
  und Einrichten. Stundenplan, Material, Sitzplan, Tafel und Smartboard gibt es dort nicht.
- **E2 – Umfang des Abgleichs (`SyncScope`).** Mit dem Datenort OneDrive lädt und schreibt das iPhone nur Stundenplan
  mit Stunden, unterrichtsfreie Zeiten, Änderungen, Schuljahre, Jahrespläne mit Wochen und Leistungsnachweisen,
  Erscheinungsbild und Arbeitszeit. Dateien außerhalb des Umfangs werden weder geladen noch geschrieben noch entfernt.
  Eltern und Kinder einer Beziehung liegen immer auf derselben Seite der Grenze. Zwei Folgen für den Wechsel von iCloud:
  Beim nächsten Start entfernt das iPhone seinen örtlichen iCloud-Spiegel (die Datei, keine Datensätze; in iCloud bleibt
  alles). Und tritt es einem schon gefüllten Datenordner bei, bringt es nur Arbeitszeit-Einträge mit, damit ein alter
  iCloud-Stand keine längst gelöschten Stunden zurückbringt.
- **E3 – iCloud gleicht alles ab.** Die Spiegelung von SwiftData kennt keinen Teilbestand. Der ganze Datenbestand samt
  Klassenlisten liegt dann auch auf dem iPhone, angezeigt wird davon nichts. „Einrichten“ sagt das und nennt OneDrive
  als Ausweg.
- **E4 – Umschalter im Kontrollzentrum.** Ein Steuerelement (auch für Sperrbildschirm und Aktionstaste) startet die
  häufigste Tätigkeit oder stoppt die laufende. ADR-0018 hatte das vorerst verworfen, weil Berichte von nicht
  ausgeführten Aktionen sprachen; sie betrafen `ForegroundContinuableIntent`. Das Steuerelement nutzt wie die
  Widget-Knöpfe `LiveActivityIntent`, schreibt also nur im App-Prozess.
- **E5 – „Frei“ und Korrekturstapel bleiben auf dem Gerät** (`UserDefaults`). Abgeglichen werden nur die daraus
  entstandenen Arbeitszeit-Einträge.

### Consequences

- Good, because iCloud-Container, Microsoft-Anmeldung, Kopplung, Einmalkauf und Release bleiben dieselben.
- Good, because mit OneDrive keine Klassenliste und kein Sitzplan auf das iPhone gelangt. Ein frisches iPhone beginnt
  allerdings mit iCloud: Bis zum Wechsel und dem Start danach können dort Klassenlisten liegen.
- Bad, because **nicht umkehrbar:** Ist die App einmal mit iPhone-Unterstützung im App Store, darf kein Update sie
  wieder nehmen (Apple, Technical Q&A QA1623). Eine Verteilung über TestFlight allein löst das nach dieser Quelle nicht
  aus.
- Bad, because mit iCloud Anzeigenamen Minderjähriger auf einem weiteren Gerät liegen (RISK-21).
- Bad, because „Frei“ und Stapel nicht am iPad erscheinen und bei einem Gerätewechsel ohne Sicherung verloren gehen
  (Q-105).
- Bad, because jede neue Funktion ab jetzt sagen muss, ob sie auf dem iPhone erscheint; Vorgabe: nein.

### Verworfen

- **Option 2:** eigener Eintrag im Store, eigene Anmeldung bei Microsoft, eigener Zugriff auf den Datenordner und ein
  zweiter Release-Weg. Vorzug: umkehrbar, die iPad-App bliebe unberührt.
- **Option 3:** sechs Bereiche, von denen auf dem Telefon einer gebraucht wird; jede dichte Ansicht müsste neu gestaltet
  werden. Vorzug: am iPhone ließe sich auch vorbereiten.
- **Neue SwiftData-Modelle für „Frei“ und Stapel:** nur additiv änderbar (ADR-0020), mit eigenem CloudKit-Schritt.
  Lohnt erst, wenn sich der Rückblick bewährt.
- **Ankunft und Weggang an der Schule per Standort erkennen:** Dauerhafte Standortabfrage für eine Zahl, die der
  Stundenplan schon kennt.

### Confirmation

Kern-Tests für Umfang, Lücken und Stapel; App-Tests für den Abgleich mit Umfang; AK-127 bis AK-130 am Gerät.

## More Information

Entwurf `docs/superpowers/specs/2026-12-29-iphone-arbeitszeit-design.md`; PRD FR-20.10 bis FR-20.12; UI-32.
