# Überblick

> Zusammenfassung von [docs/PRD.md](../docs/PRD.md). Bei Abweichung gilt das PRD.

## Das Problem

Lehrkräfte suchen ihr Unterrichtsmaterial vor und in jeder Stunde in tiefen Ordnerstrukturen
zusammen. Das kostet Zeit und Ruhe vor der Klasse – besonders, wenn das Schulnetz wackelt.

## Die Idee

Material wird **vorher** den Stunden des Stundenplans zugeordnet. Im Unterricht zeigt das iPad nur
**den heutigen Tag**; ein Tipp öffnet das Material – PDFs, Bilder, Videos und Präsentationen aus OneDrive zeigt die App
selbst, anderes die gewohnte App –, gezeigt wird wie bisher, etwa per Apple TV auf dem Smartboard.

```
Mac oder iPad (Vorbereiten)                iPad (Unterricht)
┌──────────────────────────────┐           ┌───────────────────────────┐
│ Woche 47                     │           │ Dienstag, 17.11.          │
│ Di 2. Std 8b Englisch        │  ──────▶  │ 1  7a  Deutsch   [AB 3]   │
│   ▸ Unit 4 – Präsentation    │  Abgleich │ 2  8b  Englisch  [Unit 4] │
│   ▸ Arbeitsblatt Vokabeln    │           │ 3  —                      │
│ Mi 3. Std 8a Englisch  …     │           │ 4  9b  Englisch  [KA 1]   │
└──────────────────────────────┘           └───────────────────────────┘
          │                                            │ Tipp
          ▼                                            ▼
   Ablage der Lehrkraft (iCloud Drive, OneDrive, Google Drive, …)
   – Material bleibt dort, wird nie kopiert –
```

*(Skizze zur Veranschaulichung, kein Gestaltungsbeschluss – der gehört in `DESIGN.md`.)*

## Ablauf

1. Stundenplan einrichten – von Hand
2. Vorbereiten – Material den Unterrichtsstunden zuordnen
3. Tagesansicht im Unterricht öffnen
4. Material öffnen, präsentieren, darin schreiben und zeichnen
5. Änderungen landen sofort in der Ablage
6. Vorplanen – je Fach und Jahrgang das Schuljahr in Wochen planen; Wochenthema und Klassenarbeiten
   erscheinen beim Vorbereiten und im Unterricht

Der Schnellzugriff (⌘K; am iPad am Ende der Leiste, am Mac über dem Fenster) führt aus jedem Bereich zur laufenden Stunde, zu angeheftetem und
zuletzt geöffnetem Material und per Suche zu Material und Stunden (FR-23).

## Jahresplanung

Ein Jahresplan gilt für ein Fach, einen Jahrgang und ein Schuljahr (z. B. Englisch, Jahrgang 8, 2026/27);
alle Klassen des Jahrgangs folgen ihm. Je Unterrichtswoche stehen darin Thema, Tests und Klassenarbeiten
und Notizen. Frühere Jahre lassen sich nebeneinander ansehen und als Vorlage übernehmen.

Zu jeder Klassenarbeit rechnet der Notenschlüssel aus Höchstpunktzahl und Schema die Tabelle „Note ab Punkten“,
auch mit Tendenzen, Zwischen- oder Kommanoten; er wandert mit, wenn der Vorjahresplan übernommen wird. Ein
Notenspiegel zählt nur, wie oft jede Note vorkommt – ohne Namen, und gespeichert wird er nie.

## Sitzplan

Im eigenen Bereich „Sitzpläne“ legt die Lehrkraft je Klasse und Schuljahr eine Klassenliste mit Anzeigenamen wie
„Max M.“ an und dazu Sitzpläne auf einem Raster aus Tischen. Jede Klasse erscheint als Kachel mit einer Vorschau ihres
Sitzplans ohne Namen; auf ihrer Seite steht der Sitzplan zuerst (UI-38), darunter die
Klassenliste als Tabelle, in der man Namen und Geschlecht direkt ändert und neue Personen einträgt (UI-60). Eine Vorlage („Reihen“, „U-Form“, „U mit Tischen im U“,
„Gruppen“) legt den Raum in wenigen Tipps an, auf iPad und Mac; Tische zählen als Einheit, an den Seiten eines U sitzen
auch die Plätze darüber und darunter „neben“ einander. Sitzregeln (vorne, Einzelplatz, nicht nebeneinander,
fester Platz) hält jeder erzeugte Sitzplan ein; Wünsche wie „Junge/Mädchen gemischt“ so gut wie möglich. Passen die
Regeln nicht zum Raum, sagt die App, woran es liegt, statt still einen Plan zu liefern. In der Stunde öffnet ein Tipp
den aktuellen Sitzplan zum Nachsehen (ohne Stunde „Sitzplan ansehen“ im Bereich „Sitzpläne“), auch aus Sicht der Klasse, und „Drucken …“ gibt ihn auf einer Seite A4 aus; mit Abo oder Einmalkauf erscheint er am Smartboard – nach
Bestätigung im Dialog, nur mit Namen, nie mit Regeln, und bis die Stunde endet. Die Namen liegen nur am Datenort der Lehrkraft; es gibt kein Notizfeld und keine Noten zu
Personen (ADR-0021).

## Arbeitszeit

Die Lehrkraft startet und stoppt ihre Arbeitszeit mit einem Tipp – Korrektur, Vorbereitung, Konferenz … –,
an iPad, iPhone oder Mac; die anderen Geräte sehen dieselbe laufende Erfassung nach wenigen Sekunden und können sie
stoppen oder ändern. Eine Pause hält die Uhr an, später geht es mit einem Tipp weiter. Vergessenes lässt sich nachtragen. Den Unterricht rechnet die App aus dem Stundenplan selbst. Die Übersicht zeigt, wie
viel, wofür, wann und für welche Klasse gearbeitet wurde, und mit dem Jahreskonto, ob Schul- und Ferienwochen
sich übers Schuljahr ausgleichen. Start und Stopp gehen auch ohne die App zu öffnen: per Widget, Live-Aktivität auf dem Sperrbildschirm und Siri;
am Mac per Menü mit Tastenkürzeln und Uhr in der Menüleiste. Gelöscht wird ohne Rückfrage, mit Rückgängig.
Die Daten bleiben im eigenen Datenort; die Schule sieht nur, was die Lehrkraft selbst als CSV weitergibt.

Am iPhone zeigt Frontstage nur die Arbeitszeit. Der Tagesrückblick kennt den Unterricht aus dem Stundenplan und fragt nur
nach den Lücken; ein Tipp füllt sie oder merkt „Frei“. Beim Korrigieren zählt ein Stapel die Hefte und schätzt, wie lange
der Rest dauert. Ein Umschalter im Kontrollzentrum startet und stoppt, und auf Wunsch erinnert das iPhone abends.

## Am Smartboard

Das Smartboard ist ein Zweitbildschirm: Es zeigt nie die Tagesansicht, sondern genau eines von fünf
Dingen – den Klassenbildschirm (Klasse, Fach, Uhrzeit, Thema, Timer, Arbeitsform), das geöffnete
Material, die Tafel, den Sitzplan oder nichts (dunkel). Umgeschaltet wird am iPad, das immer zeigt, was die Klasse
gerade sieht. Was an die Tafel geschrieben wird, bleibt als Tafelbild bei der Unterrichtsstunde.
Hängt an einem Arbeitsblatt eine Lösung, zeigt das iPad sie neben dem Blatt; aufs Smartboard kommt sie nie,
und wird das iPad-Bild nur gespiegelt, blendet die App sie aus. Am Mac erscheint der Klassenbildschirm nur rund um den
Unterricht von selbst; sonst bleibt der zweite Bildschirm frei zum Arbeiten (UI-61).

## Hilfe und Rückmeldung

An jedem Bildschirm führt ein Fragezeichen zur passenden Erklärung, die in der App liegt und ohne Netz
lesbar ist; das Hilfecenter in Einrichten durchsucht alle Artikel. Ideen und Hinweise schickt die Lehrkraft
an den Rückmeldedienst der Entwickler – nach einmaliger Zustimmung, ersatzweise per E-Mail –, auf Wunsch mit
Bildschirmfotos, auf die sie zeichnen und auf denen sie Namen schwärzen kann. Die Entwickler lesen sie auf einer
Verwaltungsseite; nach zwölf Monaten werden sie gelöscht. Eine Startseite erklärt in Alltagssprache, was die App ist, und zeigt an einem Schultag, wie sie hilft; eine Anleitung daneben zeigt Schritt für Schritt, wie man die Funktionen bedient. Für die Genehmigung durch die Schulleitung gibt es ein Freigabepaket mit Datenblatt und Vorlagen. Nimmt der Betreiber Anfragen von Schulen an, nennt die Startseite auch das Angebot für ein ganzes Kollegium.

## Für wen

Lehrkräfte mit eigenem iPad, mit oder ohne Mac oder iPhone, mit oder ohne Microsoft 365. Nicht für Schüler,
Eltern oder Verwaltung; einzige Ausnahme sind die Anzeigenamen für den Sitzplan (ADR-0021).

Schulen sollen Frontstage später für ihr Kollegium kaufen können: per Rechnung, mit Zugangscodes, die sie selbst verwalten, und einer eigenen
App (FR-13.2, ADR-0033). Ob Apple das annimmt, ist angefragt. Gebaut ist die Verwaltung beim Betreiber: Schulen und Lizenzen
(FR-18.5) und Rechnungen (FR-18.8), auf Wunsch mit eigenen Konten für mehrere Personen (FR-18.10). Eine echte Rechnung gibt es erst, wenn Steuerart und Gewerbe geklärt sind (Q-116). Unterrichtsdaten sieht die Schule nie.

## Grundsätze

- **Keine Nutzerdaten auf unseren Servern** – nur eine Rückmeldung, die die Lehrkraft ausdrücklich sendet, erreicht den Dienst der Entwickler, dazu Vertrags-, Lizenz- und Rechnungsdaten der Schulen (NFR-2); alle Daten bleiben bei der Lehrkraft, wahlweise in iCloud oder in ihrem OneDrive; ein zweites Gerät koppelt per QR-Code. Eingeschaltet verschlüsselt die App alles selbst (NFR-5, FR-29).
- **Notizen neben dem Dokument** – Stiftnotizen liegen als Notiz-Datei und lesbares PDF im Ordner des Materials.
- **Ein Stand je Datei** – Zuordnen verweist, kopiert nie.
- **Folien bearbeiten bleibt in PowerPoint** – die App zeigt Präsentationen aus OneDrive selbst, mit Stift, und schreibt
  neue Striche nach einmaliger Zustimmung beim Schließen als Freihand in die Datei; Inhalt und Animationen bleiben PowerPoints Sache.
- **Kein Abozwang** – der Kern ist kostenlos, Klassenbildschirm und Tafel gibt es im Abo oder als Einmalkauf.
