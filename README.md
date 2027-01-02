# Frontstage

Tagesbegleiter für Lehrkräfte auf iPad und Mac, mit der Arbeitszeit auch am iPhone: Unterrichtsmaterial vorab den Stunden des festen
Stundenplans zuordnen – und im Unterricht nur den heutigen Tag sehen. Eine Stunde antippen, das
Material öffnet sich (z. B. in PowerPoint) und wird über die Klassenraum-Technik gezeigt. Das Material
bleibt in der eigenen Ablage (iCloud Drive, OneDrive, Google Drive, …) und ist immer der aktuelle
Stand.

> **Stand:** Umsetzung. Anforderungen und Architektur sind freigegeben (`docs/PRD.md`, `docs/ARCHITECTURE.md`);
> fünfunddreißig Architekturentscheidungen stehen in `docs/adr/`, eine davon noch als Vorschlag (ADR-0033). Die Teilpläne 01–29 sind umgesetzt (`docs/superpowers/plans/`),
> zuletzt Absichern und Datenformat (18, 19), der Notenschlüssel (20), der Sitzplan (21), OneDrive direkt (22), der Ferien-Import (23), Mac-Oberfläche, iPad-Bühne und Zweitbildschirm (24 bis 27) die Raumvorlagen (28) und die Arbeitszeit am iPhone (29): SwiftUI-App für iPad, Mac und iPhone unter `Frontstage/`, Kernlogik im
> Paket `Packages/FrontstageCore`; Rückmeldedienst und Startseite unter `server/`, erreichbar unter `frontstage.grathwohl.dev`.
> Die Verteilung zu TestFlight läuft (`docs/release/README.md`), der erste Build 0.1.0 (11) liegt seit 2026-12-12 in TestFlight. Offen sind Prüfungen auf
> echten Geräten, die Gestaltungsrunden und die Anbieterangaben in Impressum und Datenschutz (Q-44). Die Schulmanager-Anbindung ist abgeschaltet, bis ihre Zulässigkeit geklärt ist (ADR-0016). Unter `mockup/` liegen HTML-Mockups.
> Ein Review mit fünf unabhängigen Gutachten (2026-12-03, `docs/sessions/2026-12-03.md`) setzt einen Funktionsstopp bis zum ersten
> TestFlight-Lauf; vorher sichert Teilplan 18 Daten, Server und Release ab.
> Der Name „Frontstage“ ist intern festgelegt, die Registerprüfung steht aus (Q-31). Das Repository
> heißt weiter `Tagesmappe`.

## Worum es geht

- **Vorbereiten** am Mac oder iPad: Material den Unterrichtsstunden der Woche oder des nächsten Tages
  zuordnen – mehrere Dateien je Stunde, Übernehmen für Parallelklassen, Weiterschieben bei Ausfall. Am Mac als
  Wochenraster, Material per Ziehen aus dem Materialregal oder dem Finder, die Vorbereitung einer Stunde per Ziehen
  auf eine andere; „Heute“ startet dort mit einer Übersicht und zeigt die
  laufende Stunde als Stundenbühne und in der Menüleiste. Am iPad zeigt die Stunde ebenfalls die Stundenbühne,
  mit verbundenem Apple TV die Regieansicht: groß, was die Klasse sieht; Tafel und
  Material öffnen im selben Bild, darunter Stifte oder Timer, Sitzplan und Arbeitsform.
- **Stundenplan** von Hand anlegen; A/B-Wochen, Ferien und Feiertage (je Bundesland übernehmen),
  Ausfall und Vertretungen.
- **Vorladen**: Material der nächsten 7 Tage (einstellbar) liegt schon auf dem Gerät und lässt sich ohne
  Internet zeigen; Frontstage vergleicht von selbst, ob es eine neuere Version gibt.
- **Im Unterricht**: Tagesansicht, ein Tipp öffnet das Material. Mit Microsoft 365 öffnen
  OneDrive-Dateien mit AutoSpeichern, Notizen und Zeichnungen landen sofort in der Ablage. PDFs und
  Bilder zeigt die App selbst, mit Stift; diese Stiftnotizen gelten je Unterrichtsstunde und lassen
  die Datei unverändert. Das Smartboard zeigt dabei als Zweitbildschirm nur das Material – die
  Tagesansicht bleibt auf dem iPad. Hängt an einem Arbeitsblatt eine Lösung, sieht die Lehrkraft sie am
  iPad daneben, die Klasse nie. PowerPoint-Präsentationen aus OneDrive zeigt die App ebenfalls selbst, immer im
  aktuellen Stand, mit Stift und Sprechernotizen nur für die Lehrkraft; neue Striche speichert sie nach
  einmaliger Zustimmung beim Schließen von selbst als PowerPoint-Freihand in die Präsentation.
  Videos spielt sie ganz oder in vorbereiteten Ausschnitten; das Smartboard zeigt nur das Bild, und die App sagt, wo der Ton herauskommt.
  Auch Links auf Videos gehen so. YouTube im offiziellen Player ist gebaut, aber noch nicht verteilt und noch nicht am Gerät abgenommen (FR-26).
- **Schnellzugriff**: am iPad ein Eintrag am Ende der Leiste, am Mac eine Palette über dem Fenster (beides ⌘K) mit der laufenden oder nächsten Stunde, angeheftetem und
  zuletzt geöffnetem Material, den Klassen und einer Suche; alles öffnet in „Heute“. Auf der Stundenbühne steht
  das Material der letzten Stunde der Klasse gleich mit dabei.
- **Smartboard und Tafel**: Ist nichts geöffnet, zeigt das Smartboard einen Klassenbildschirm (Klasse,
  Fach, Uhrzeit, Thema, Timer, Arbeitsform). Mit einem Tipp wird das iPad zur Tafel; das Tafelbild
  bleibt bei der Unterrichtsstunde.
- **Jahresplanung**: je Fach und Jahrgang das Schuljahr in Unterrichtswochen vorplanen – Themen, Tests und
  Klassenarbeiten, Notizen; frühere Jahre nebeneinander ansehen und den Vorjahresplan übernehmen. Das
  Wochenthema erscheint in Vorbereiten als Vorschlag, Leistungsnachweise an den Unterrichtsstunden.
- **Notenschlüssel**: zu jeder Klassenarbeit aus Höchstpunktzahl und Schema (IHK, linear, Bestehensgrenze, Oberstufe,
  eigene Grenzen) die Tabelle „Note ab Punkten“ – als ganze Noten, Tendenzen, Zwischennoten oder Kommanoten, mit
  „Punkte → Note“. Ein Notenspiegel zählt nur Anzahlen ohne Namen und wird nie gespeichert.
- **Sitzplan**: im eigenen Bereich „Sitzpläne“ je Klasse eine Klassenliste mit Anzeigenamen als Tabelle zum Hineinschreiben und mehrere Sitzpläne auf einem Raster aus Tischen; Vorlagen für Reihen, U-Form und Gruppentische legen den Raum
  in wenigen Tipps an, auf iPad und Mac, und der Sitzplan lässt sich drucken;
  Sitzregeln (vorne, Einzelplatz, nicht nebeneinander, fester Platz) hält jeder erzeugte Sitzplan ein, Wünsche so gut
  wie möglich. In der Stunde ein Tipp zum Nachsehen, ohne Stunde „Sitzplan ansehen“, auch aus Sicht der Klasse, und auf Wunsch, nach Bestätigung, am Smartboard. Kein
  Notizfeld, keine Noten zu Personen; die Namen liegen nur am Datenort der Lehrkraft (ADR-0021).
- **Arbeitszeit**: mit einem Tipp starten und stoppen – an iPad, iPhone oder Mac; die anderen Geräte sehen dieselbe
  Erfassung nach wenigen Sekunden und können sie stoppen oder ändern (ADR-0027); pausieren und fortsetzen (ADR-0028); nachtragen und korrigieren. Der Unterricht zählt automatisch aus dem Stundenplan mit. Die
  Übersicht zeigt Woche, Monat und Schuljahr: Jahreskonto mit Ferienausgleich, wofür, wann (Abende, Wochenende)
  und für welche Klasse gearbeitet wurde; Ausfuhr als CSV. Auch ohne die App zu öffnen: Widget, Live-Aktivität
  auf dem Sperrbildschirm und Siri bzw. Kurzbefehle; am Mac Menü mit Tastenkürzeln und eine Uhr in der Menüleiste;
  Löschen mit Rückgängig. Die Daten bleiben im eigenen Datenort.
- **Arbeitszeit am iPhone**: dieselbe App, dort nur für die Arbeitszeit. Der Tagesrückblick kennt den Unterricht und fragt
  nur nach den Lücken, ein Tipp füllt sie; ein Korrekturstapel zählt Hefte und schätzt die Restzeit; Umschalter für
  Kontrollzentrum und Aktionstaste, auf Wunsch eine Erinnerung am Abend. Mit OneDrive lädt das iPhone nur Stundenplan,
  Jahrespläne und Arbeitszeit (ADR-0025).
- **Erscheinungsbild**: warmer Standard; Grundton, Akzentfarbe (frei, mit Kontrastschutz) und Hell/Dunkel
  einstellbar, außerhalb des Standards mit Abo oder Einmalkauf.
- **Hilfe und Rückmeldung**: ein Fragezeichen an jedem Bildschirm öffnet die passende Erklärung, auch ohne Netz;
  das Hilfecenter durchsucht alle Artikel. Ideen und Hinweise gehen an den Rückmeldedienst der Entwickler (ersatzweise per E-Mail),
  mit Bildschirmfotos, auf die man zeichnen und Stellen schwärzen kann. Kurz-Tipps erklären das Wichtigste beim
  ersten Gebrauch.
- **Datenschutz**: keine Nutzerdaten auf Servern des Produkts – Stundenplan, Zuordnungen und Material bleiben bei der
  Lehrkraft; nur eine ausdrücklich gesendete Rückmeldung erreicht den Rückmeldedienst, der sie nach zwölf Monaten löscht. Dazu kommen
  Vertrags-, Lizenz- und Rechnungsdaten von Schulen (NFR-2). YouTube-Videos laden erst nach „Erlauben“, dann direkt von Google (FR-26).
- **Rückmeldedienst und Startseite**: ein Container beim Betreiber nimmt Rückmeldungen an, bietet eine Verwaltungsseite
  und liefert die Startseite mit Impressum und Datenschutz aus, dazu eine Anleitung zur Bedienung unter `/anleitung/`
  und ein Freigabepaket für Schulen unter `/schule/` (`server/`, ADR-0015).
- **Für Schulen**: Der Betreiber verwaltet Schulen und Lizenzen auf der Verwaltungsseite (FR-18.5) und stellt dort
  Rechnungen aus, vom Angebot bis zum Storno (FR-18.8, ADR-0034). Schulen können über die Website unverbindlich anfragen, sobald der
  Betreiber das Formular einschaltet (FR-18.9). Mehrere Personen arbeiten dort mit eigenen Konten und zwei Rollen (FR-18.10). Später folgt, wenn Apple zustimmt, eine eigene App mit Zugangscodes, die jede Schule selbst verwaltet (ADR-0033). Zu kaufen gibt es das noch nicht.

## Dokumente

| Dokument | Inhalt |
|---|---|
| [docs/PRD.md](docs/PRD.md) | Was, für wen, warum: Glossar, Anforderungen, Lieferstufen, Risiken, offene Fragen, Abnahmekriterien |
| [docs/adr/](docs/adr/) | Architekturentscheidungen, je Entscheidung eine Datei |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Wie gebaut wird, je Bereich: Bausteinbild, Datenmodell, Abgleich, Dateizugriff, Stundenplan-Quellen, Rückmeldedienst, Anzeige |
| [DESIGN.md](DESIGN.md) | Gestaltungsbeschlüsse UI-1 bis UI-32 (App-Icon, Tagesansicht, Farben, Schrift, Formen, Sprache, Mac- und iPad-Oberflächen); offen u. a.: Klassenbildschirm, Tafel, Kaufangebot |
| [mockup/](mockup/LIESMICH.md) | HTML-Mockups von Tagesansicht, Vorbereiten und Einrichten – Veranschaulichung, kein Beschluss |
| [CLAUDE.md](CLAUDE.md) | Projektregeln: Bauen, Skills, Dokument-Konvention |
| [docs/release/](docs/release/README.md) | Verteilen: Apple-Konto, Kennungen, App Store Connect, GitHub-Werte, Tag → TestFlight; [Prüfliste vor jedem Release](docs/release/pruefliste.md); [Verfahrensbeschreibung Rechnungen](docs/release/verfahrensbeschreibung-rechnungen.md) |
| [wiki/](wiki/Home.md) | Einstieg, Überblick und Wegweiser in die Dokumente |

Maßgeblich sind immer die Dokumente unter `docs/` und `DESIGN.md`; das Wiki verweist nur darauf.

## Entwicklung

- Verteilung: Tag `vX.Y.Z` pushen → `release.yml` baut, signiert und lädt iPad- und Mac-App zu TestFlight hoch und
  fügt sie der externen Testgruppe hinzu (Jobs `distribute-ipad`, `distribute-mac`);
  einmalige Einrichtung in [docs/release/README.md](docs/release/README.md).
- Native Apple-App für iPad und Mac (ADR-0001), am iPhone nur die Arbeitszeit (ADR-0025); App-Daten wahlweise in iCloud oder in OneDrive, direkt über
  Microsoft Graph, ein zweites Gerät koppelt per QR-Code (ADR-0012); auf Wunsch von der App selbst verschlüsselt (ADR-0031, ADR-0032); Stiftnotizen neben dem Dokument (ADR-0011); Material über die Dateien-App, mit
  Microsoft-Anmeldung OneDrive-Material direkt über Graph, ohne Ordnerfreigabe (ADR-0003, ADR-0022).
- Projektlokaler Claude-Code-Skill `apple-design` (Apple Human Interface Guidelines). Er ist nicht im
  Repo enthalten (Inhalt ohne Lizenz bzw. Apple-Texte); wiederherstellen mit
  `npx skills add dickwu/apple-design-skill --skill apple-design -y`.

## Verwandt

[OneDrive Opener](https://github.com/andreasgrathwohl/OneDriveMac) – macOS-App, die Office-Dateien aus
OneDrive mit AutoSpeichern öffnet. Eigenständig; Frontstage übernimmt die dort gewonnenen
Erkenntnisse zum Öffnen von OneDrive-Dokumenten in Office.
