# iPhone: Arbeitszeit mit Tagesrückblick – Entwurf

Stand 2026-12-29. Auftrag von Andreas: „erweitere frontstage um eine iphone app um die zeiterfassung darauf zu
machen. think out of the box!!! die daten sind wie in der tablet app in onedrive oder icloud.“ Der Vorschlag samt
beiden Folgen (unten) wurde vorgelegt und mit „arbeite den plan selbständig aus und implementiere. builde und release
zu testflight“ angenommen. Einzelheiten sind delegiert und hier so gekennzeichnet.

## Absicht

Eine Stoppuhr vergisst man. Das iPhone kennt aber den Stundenplan und weiß deshalb, welche Zeit des Tages schon erklärt
ist. Es fragt nur nach dem Rest: **Lücken füllen statt Uhr bedienen.** Die Uhr gibt es weiter, für alle, die sie wollen.

## Ziele

1. **Tagesrückblick:** Unterricht zählt schon; jede offene Lücke des Tages bekommt mit einem Tipp eine Tätigkeit oder
   „Frei“. Auch für die sechs Tage davor.
2. **Korrekturstapel:** Klasse und Anzahl Hefte, ein Tipp je Heft, Restzeit aus dem eigenen Tempo.
3. **Start ohne App:** Steuerelement (Kontrollzentrum, Sperrbildschirm, Aktionstaste), Live-Aktivität in der Dynamic
   Island, vorhandene Kurzbefehle (damit auch NFC-Sticker über die Kurzbefehle-App).
4. **Dieselben Daten** wie am iPad, über iCloud oder OneDrive.

## Nicht-Ziele

- Keine Standortverfolgung, auch nicht „nur für die Schule“.
- Kein Stundenplan-, Material-, Sitzplan- oder Tafelbereich am iPhone.
- Keine eigene Watch-App. Laut Apple erscheint die Live-Aktivität ab watchOS 11 von selbst im Smart Stack (ungeprüft).
- Keine Namen, keine Noten, kein Freitext je Heft: Der Stapel kennt nur Klasse und Anzahl (ADR-0021).

## Angenommene Folgen

- **Nicht umkehrbar nach einer App-Store-Veröffentlichung:** Ein Update darf nicht auf weniger Geräten laufen als die
  Version im Store (Apple QA1623). TestFlight allein löst das nach dieser Quelle nicht aus.
- **iCloud:** Der ganze Datenbestand samt Schülernamen liegt auch auf dem iPhone, angezeigt wird davon nichts. Die
  iCloud-Spiegelung von SwiftData kennt keinen Teilbestand.
- **OneDrive:** Das iPhone lädt nur, was Rückblick und Arbeitszeit brauchen.

## Ansätze

| | Ansatz | Urteil |
|---|---|---|
| A | **Dieselbe App auch fürs iPhone, eigene Wurzelansicht** | **gewählt:** gleiche Bundle-ID, gleicher iCloud-Container, gleiche Anmeldung, ein Release |
| B | Zweite App nur für Arbeitszeit | eigener Eintrag im Store, eigene Anmeldung bei Microsoft, zweiter Release-Weg |
| C | Vorhandene iPad-Oberfläche verkleinert | sechs Bereiche, die auf dem iPhone niemand braucht |

## Entscheidungen im Einzelnen (delegiert, umkehrbar)

**Oberfläche.** `PhoneRootView`, wenn `UIDevice.current.userInterfaceIdiom == .phone`. Drei Bereiche: **Heute** (Uhr,
Stapel, Rückblick), **Auswertung** (vorhandene Arbeitszeit-Ansicht), **Einrichten** (Datenort samt Koppeln,
Arbeitszeit, Erinnerung, Hilfe, Rückmeldung). Der Stundenplan wird am iPad oder Mac gepflegt; fehlt er, sagt der
Rückblick das und führt zum Koppeln.

**Lücke.** Gerechnet wird aus den nicht ausgefallenen Stunden des Tages:
- *Dazwischen:* vom Ende einer Stunde bis zum Beginn der nächsten, sobald die nächste begonnen hat.
- *Danach:* ab dem Ende der letzten Stunde, Vorschlag 60 Minuten, höchstens bis jetzt. Die Dauer ist an der Karte
  änderbar (30, 60, 90, 120, 180 Minuten), denn das Ende kennt die App nicht.
- Abgezogen werden Einträge (auch die laufende Erfassung) und „Frei“. Reste unter 30 Minuten zählen nicht, damit große
  Pausen nicht als Lücke erscheinen.
- Tage ohne Unterricht haben keine Lücken. Fällt eine Stunde aus, entsteht von selbst eine.

**Vorschläge.** Drei Tätigkeiten je Lücke: zuerst, was in den letzten 30 Tagen am selben Wochentag zu dieser Uhrzeit
erfasst wurde, dann die meistgenutzten. Weitere über „Andere“. Ein Tipp legt einen Eintrag mit Herkunft `manual` an;
Rückgängig 6 s wie beim Löschen (UI-19).

**Speicherort von „Frei“ und Stapeln:** gerätelokal in `UserDefaults`. Verworfen: neue SwiftData-Modelle. Sie wären
nur additiv änderbar (ADR-0020) und brauchen ein von Hand übertragenes CloudKit-Schema; das lohnt erst, wenn sich der
Rückblick bewährt. Kosten: Beides erscheint nicht am iPad. Die erfassten Zeiten selbst werden abgeglichen.

**Stapelzeit** kommt aus den Einträgen, die der Stapel gestartet hat (`entryIDs`), nicht aus einer eigenen Uhr. So
stimmt sie auch, wenn am iPad gestoppt oder die Zeit später berichtigt wird. Restzeit = Zeit je fertigem Heft × offene
Hefte, erst ab dem ersten fertigen Heft. Nach dem letzten Heft läuft die Uhr weiter, bis gestoppt wird.

**OneDrive-Umfang** (`SyncScope.workTime`): Stundenplan, Stunden, unterrichtsfreie Zeiten, Änderungen, Schuljahre,
Jahrespläne mit Wochen und Klassenarbeiten, Erscheinungsbild, Arbeitszeit. Nicht: Material, Stiftnotizen,
Stundeninfos, Tafelseiten, Sitzplan-Daten. Eltern und Kinder liegen immer auf derselben Seite, sonst löschte das
Zusammenführen Eltern, deren Kinder das Gerät nicht kennt. Dateien außerhalb des Umfangs werden weder gelesen noch
geschrieben noch entfernt. Beim Wechsel von iCloud nach OneDrive nimmt das iPhone ebenfalls nur den Umfang mit.

**Erinnerung.** Lokale Benachrichtigung, von Hand einzuschalten, Vorgabe 18:00, nur an Tagen mit Unterricht, sieben Tage
voraus geplant. Sie entfällt heute, wenn keine Lücke offen ist. Der Text nennt weder Klasse noch Tätigkeit.

**Steuerelement.** Umschalter: läuft etwas, stoppt er; sonst startet er die meistgenutzte Tätigkeit. Das war bisher
Nicht-Ziel, weil Berichte von nicht ausgeführten Aktionen sprachen; sie betrafen `ForegroundContinuableIntent`. Mit
`LiveActivityIntent` startet das System laut Apple den App-Prozess, ohne die App zu öffnen. Das passt zu ADR-0018.

## Prüfung

Lücken, Vorschläge, Stapel, Umfang und Erinnerungstage sind reine Kernlogik mit Tests unter Windows. App-Tests decken
Modelle und Abgleich mit Umfang ab. Bilder vom iPhone-Simulator entstehen in der CI. **Nur am Gerät prüfbar:** Dynamic
Island, Aktionstaste, Kontrollzentrum, Benachrichtigung, Koppeln per Kamera.
