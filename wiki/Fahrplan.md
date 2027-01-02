# Fahrplan

> Abgeleitet aus den Lieferstufen in [docs/PRD.md](../docs/PRD.md#lieferstufen). Bei Abweichung gilt
> das PRD.

## Erste Version (MVP)

| Bereich | Anforderungen |
|---|---|
| Stundenplan | von Hand (FR-1), A/B-Wochen (FR-1.1), zügig eintragen mit Vorschlägen und „Sichern und nächste“ (FR-1.3) |
| Verschlüsselung | Daten überall verschlüsselt (NFR-5), einschalten mit Wiederherstellungscode (FR-29), Schlüssel auf weiteren Geräten (FR-29.1) |
| Vorbereiten | zuordnen am Mac und iPad (FR-3), mehrere Materialien in Reihenfolge (FR-3.1), für Parallelklasse übernehmen (FR-3.2), in nächste Stunde schieben (FR-3.3), nie Dateien kopieren (FR-3.4), für 7 Tage vorladen und mit OneDrive vergleichen (FR-3.8), OneDrive-Material direkt wählen, ohne Ordnerfreigabe (FR-3.5), am Mac als Wochenraster mit Materialregal (FR-3.6), Finder-Dateien aus OneDrive wie aus dem Regal (FR-3.9), Vorbereitung auf eine andere Stunde verschieben (FR-8.1) |
| Abweichungen | Ferien und Feiertage (FR-7), übernommen je Bundesland (FR-7.1), Ausfall (FR-8), Vertretungsstunde (FR-9) |
| Unterricht | Tagesansicht (FR-4), am Mac Übersicht als Start (FR-4.1), Stundenbühne (FR-4.2) und Stunde in der Menüleiste (FR-4.3), am iPad Stundenbühne (FR-4.4), mit einem Tipp öffnen (FR-5), OneDrive mit AutoSpeichern (FR-5.1), PDFs und Bilder mit Stift (FR-6), Stiftnotizen je Unterrichtsstunde (FR-6.1), Zweitbildschirm zeigt nur das Material (FR-6.2), Präsentationen aus OneDrive in der App mit Stift (FR-6.4), Notizen bleiben bei ihrer Folie (FR-6.5), Striche beim Schließen direkt in die Präsentation speichern oder von Hand übernehmen (FR-6.6), Sprechernotizen nur für die Lehrkraft (FR-6.7), Videos zeigen (FR-25) mit Ausschnitten (FR-25.1) und Anzeige der Tonausgabe (FR-25.2), Links und Videos aus dem Internet (FR-26.1), YouTube im offiziellen Player (FR-26; gebaut, noch nicht verteilt, Abnahme am Smartboard und CI-Lauf stehen aus) |
| Smartboard | Klassenbildschirm als Ruhezustand (FR-11) mit Thema und Hinweis (FR-11.1), Timer (FR-11.2), Arbeitsform (FR-11.3), Dunkel (FR-11.4), Vorschau und Umschalten am iPad (FR-11.5), Verbindung erkennen und hinführen (FR-11.6), folgt dem Verlauf der Stunde (FR-11.7), Regieansicht bei verbundenem Zweitbildschirm (FR-11.8), Zweitbildschirm am Mac (FR-11.9), keine Bedienung vor der Klasse beim App-Wechsel (FR-11.10), zweiter Bildschirm am Mac außerhalb des Unterrichts frei (FR-11.11) |
| Tafel | mit dem Stift an die Tafel schreiben (FR-12), Seiten und Hintergründe (FR-12.1), Tafelbild bleibt an der Unterrichtsstunde (FR-12.2), letztes Tafelbild der Klasse (FR-12.3), als PDF sichern (FR-12.4), Dokumentenkamera (FR-12.5), Vorlage aus Ablage oder Material (FR-12.6), Abdecken und Aufdecken (FR-12.7) |
| Jahresplanung | Jahresplan je Fach, Jahrgang und Schuljahr (FR-15), Schuljahr und Halbjahre (FR-15.1), Wochen mit Thema, Tests, Klassenarbeiten und Notizen (FR-15.2), frühere Jahre im Blick (FR-15.3), Vorjahresplan übernehmen (FR-15.4), Wochenthema als Vorschlag beim Vorbereiten (FR-15.5), Leistungsnachweise in Tagesansicht und Vorbereiten (FR-15.6), Notenschlüssel (FR-21) mit Schemata, Punkteschritt und Rundung (FR-21.1), am Leistungsnachweis (FR-21.2), vier Notenformaten (FR-21.3) und Notenspiegel ohne Namen, nicht gespeichert (FR-21.4) |
| Sitzplan | Sitzplan je Klasse (FR-22) als eigener Bereich „Sitzpläne“ mit Klassenliste als Tabelle (FR-22.1, UI-31, UI-60), Raumaufbau als Raster (FR-22.2), Raumvorlagen und Tische (FR-22.10), Sitzregeln und Wünsche (FR-22.3), Erzeugen, Tauschen und Festhalten (FR-22.4), Nachsehen in der Stunde und ohne Stunde im Bereich „Sitzpläne“, auch aus Sicht der Klasse (FR-22.5), am Smartboard nur mit Namen und erst nach Bestätigung im Dialog (FR-22.6, ADR-0024), Schutz der Namen (FR-22.7), Namen aus Excel, CSV oder Textdatei übernehmen (FR-22.9), Drucken (FR-22.11); Namen gemäß ADR-0021 |
| Erscheinungsbild | Grundton, Akzentfarbe und Hell/Dunkel einstellbar (FR-16), freie Akzentfarbe mit Kontrastschutz (FR-16.1), Hell/Dunkel unabhängig vom iPad (FR-16.2) |
| Arbeitszeit | erfassen und auswerten (FR-20), Start und Stopp an jedem Gerät (FR-20.1), nachtragen und korrigieren (FR-20.2), Unterricht zählt aus dem Stundenplan (FR-20.3), Soll und Jahreskonto mit Ferienausgleich (FR-20.4), Auswertung wie viel, wofür, wann, für wen (FR-20.5), als CSV ausführen (FR-20.6), erfassen ohne die App zu öffnen mit Widget, Live-Aktivität und Siri (FR-20.7), Mac-Menü, Tastenkürzel und Uhr in der Menüleiste (FR-20.8), Löschen mit Rückgängig (FR-20.9), am iPhone Tagesrückblick (FR-20.10), Korrekturstapel (FR-20.11), Umschalter und Erinnerung (FR-20.12), Pausieren und Fortsetzen (FR-20.13), Mitteilung bei einem Start auf einem anderen Gerät (FR-20.14); kostenlos |
| Hilfe und Rückmeldung | Hilfeknöpfe an jedem Bildschirm (FR-17.1), Hilfecenter mit Suche, ohne Netz, am Mac im Menü „Hilfe“ (FR-17.2), Idee oder Hinweis an den Rückmeldedienst, ersatzweise per E-Mail (FR-17.3), Bildschirmfotos mit Zeichnung und Schwärzen (FR-17.4), Kurz-Tipps beim ersten Gebrauch (FR-17.5); immer kostenlos (FR-17) |
| Rückmeldedienst | Rückmeldungen beim Betreiber annehmen und aufbewahren (FR-18), Verwaltungsseite (FR-18.1), Löschen nach zwölf Monaten und auf Anfrage (FR-18.2); Nutzungsdaten mit Zustimmung vorbereitet, noch nicht freigeschaltet (FR-18.3, FR-18.4, FR-24) |
| Verkauf an Schulen | Schulen, Rechnungsempfänger und Lizenzen verwalten (FR-18.5), Übersicht der Verwaltung (FR-18.6), zweiter Faktor (FR-18.7), Rechnungen von Angebot bis Storno (FR-18.8, ADR-0034), unverbindliche Anfragen von Schulen über die Website (FR-18.9, anfangs ausgeschaltet), eigene Konten mit den Rollen Inhaber und Mitarbeit (FR-18.10, ADR-0036); gebaut, vor der ersten echten Rechnung offen: Q-116 und die Prüfliste, Abschnitt 22 |
| Startseite | erklärt sich selbst und zeigt einen Schultag mit der App (FR-19), Impressum und Datenschutz (FR-19.1), Anleitung zur Bedienung mit Beispielansichten (FR-19.2), Einladung zum Testen über TestFlight (FR-19.3), Freigabepaket für Schulen (FR-19.4), Angebot für Schulen mit Preis und Verweis zur Anfrage, solange sie eingeschaltet ist (FR-19.5) |
| Qualität | sofort und aktuell verfügbar (NFR-1), keine Nutzerdaten auf Servern des Produkts, nur ausdrücklich gesendete Rückmeldungen und Vertragsdaten der Schulen (NFR-2), jede Ablage (NFR-3), Zugangsdaten nur auf dem Gerät (NFR-4) |
| Preis | Kern kostenlos, Klassenbildschirm, Tafel und Anpassung des Erscheinungsbilds per Jahresabo (11,99 €), Monatsabo (1,99 €) oder Einmalkauf (29,99 €) (FR-13, ADR-0035); Hilfe und Rückmeldung immer kostenlos |

## Als Nächstes

Laut Review vom 2026-12-03 ([Sitzungsnotiz](../docs/sessions/2026-12-03.md)) gilt bis zum ersten TestFlight-Lauf ein
Funktionsstopp. Teilplan 18 „Absichern vor TestFlight“ und Teilplan 19 (Datenformat versioniert erweitern, ADR-0020)
sind umgesetzt ([Sitzungsnotiz](../docs/sessions/2026-12-04.md)); der erste Build liegt seit 2026-12-12 in TestFlight
([Sitzungsnotiz](../docs/sessions/2026-12-12.md)). Danach kamen Teilplan 20 (Notenschlüssel) und Teilplan 21
(Sitzplan, ADR-0021); der Sitzplan wartet auf den CI-Lauf und die Prüfung am Gerät (AK-88 bis AK-93, Namen am
Smartboard aus der letzten Reihe lesen). Offen sind noch:

1. die Prüfung am Gerät (Q-22, Q-33, Q-34, Q-54, Q-55, RISK-14) – dazu die offenen Fragen aus dem Review vom 2026-12-16
   (Q-73 bis Q-104, [Sitzungsnotiz](../docs/sessions/2026-12-16.md))
2. die Design-Runden – Runde UI-28 „Glas und Jetzt-Moment“ gebaut 2026-12-13 auf `feature/design-glas` (Jetzt-Kapsel
   mit Restzeit und Fortschritt, Glasspalte, schwebende Smartboard-Leiste, Kacheln mit Vorschaubild, eine Sprache für
   Vorbereiten und Jahresplan, Mac-Skala, leere Zustände mit Ausblick, Blättern mit Richtung); offen: CI-Lauf,
   Bestätigung der Werte an den Bildschirmfotos (Q-66), Icon in Ebenen und Symbol „Heute“ durch Andreas (Q-67)
3. ein Pilot mit fünf bis zehn Lehrkräften (Q-52)
4. Mac-Feinschliff (vorgemerkt 2026-12-12): Die Gestaltung wurde am iPad entschieden (UI-2), der Mac hat sie nur
   geerbt. Erster Teil gebaut (UI-26, 2026-12-12, am Gerät zu bestätigen, Q-64, Q-65): Menü „Darstellung“ mit ⌘1 bis ⌘5
   (seit dem Bereich „Sitzpläne“, UI-31, ⌘1 bis ⌘6), ⌘T und ⌘←/⌘→, Betrachter mit Pfeiltasten, Leertaste und Esc, Kontextmenüs, Hilfe als eigenes Fenster, Fenstergröße,
   Hover und Tooltips, Blättern links in der Werkzeugleiste. Wartet auf Bildschirmfotos vom Mac: „Einrichten“ als
   Einstellungsfenster (⌘,), Betrachter und Tafel als eigene Fenster, Dichte (44 pt), mehrere Hauptfenster, Tabellen
   statt Listen, Wochenraster, Hilfeknöpfe in den Leisten – als eigener Teilplan nach dem Sitzplan (Teilplan 21).
   Abgelöst am 2026-12-13 durch eine eigene Mac-Oberfläche (UI-29, FR-3.6, FR-4.1 bis FR-4.3): Übersicht als Start,
   Stundenbühne für die laufende Stunde, Wochenraster mit Materialregal, Stunde in der Menüleiste; gewählt von Andreas
   an drei gerenderten Richtungen. Der Mac bespielt auch den Beamer (Q-68 mit Ja, FR-11.9) – Teilplan 26, gebaut 2026-12-13.
   Dazu am iPad (UI-30, FR-4.4, FR-11.8): Stundenbühne mit runder Leiste, mit verbundenem Zweitbildschirm die
   Regieansicht – Teilplan 25, gebaut. AirPlay als Zweitbildschirm bespielen: Schreiben mit dem Stift in der
   Regieansicht (Q-69 mit Ja, UI-30.3), am Mac Hinweis bei Spiegelung – Teilplan 27, gebaut 2026-12-13 (Branch
   `feature/zweitbildschirm` mit 24 bis 27). Am Gerät zu prüfen: AK-117 bis AK-119; Q-70 beantwortet (Knöpfe gesperrt, solange eingebettet).
   Abgelöst am 2026-12-31 (UI-49, Rückmeldungen zu 0.1.10): Material und Tafel öffnen auch in der Regieansicht als Vollbild;
   „Heute“ und Regieansicht bekommen große Flächen – Zweig `feature/heute-ipad`, am Gerät zu prüfen: AK-181 bis AK-187.
   Weiter am 2026-12-31 (UI-51): Schreiben ohne Leisten, großes Bild, Materialliste, Schloss – Zweig `feature/regie-schreiben`,
   am Gerät zu prüfen: AK-188, AK-189.
   Regieansicht neu am 2026-12-31 (UI-52, Variante C, gewählt von Andreas): Tafel und Material im Bild der Klasse, feste Aufteilung –
   Zweig `feature/regie-ein-bild`, am Gerät zu prüfen: AK-190 bis AK-193.
5. OneDrive-Material direkt wählen, ohne Ordnerfreigabe (FR-3.5, ADR-0022, entschieden 2026-12-12 nach der ersten
   TestFlight-Rückmeldung) – Teilplan 22 gebaut auf `feature/onedrive-direkt`, CI-Lauf und Prüfung am Gerät
   (AK-100 bis AK-104, UI-25) ausstehend
6. Ferien und Feiertage je Bundesland übernehmen (FR-7.1) – gebaut 2026-12-12 auf `feature/ferien-import`, Ferien live
   aus der OpenHolidays API (ADR-0023); offen: CI-Lauf, Prüfung am Gerät (AK-106 bis AK-109), Q-63

## Später

- Stundenplan aus Schulmanager Online (FR-2) und Vertretungen morgens (FR-2.2), kostenlos (FR-13.1) – abgeschaltet, bis die Zulässigkeit geklärt ist (ADR-0016)
- Stundenplan aus WebUntis (FR-2.1)
- Unterrichtsstunden als Kalender-Abo (FR-10)
- Am Mac Suche mit ⌘K über Material, Klassen und Themen (FR-3.7)
- Schrittweise aufdecken in Präsentationen statt Animationen (FR-6.8)
- Schulversion mit Schullizenz (FR-13.2, ADR-0033 `proposed`): Schulportal (FR-13.3), Funktionen freigeben (FR-13.4), Schul-App (FR-13.5); erst nach der Antwort von Apple (Q-114)
- Klassenliste ins nächste Schuljahr mitnehmen (FR-22.8; Gruppentische und U-Form sind mit FR-22.10 geliefert)
- Websites (FR-27) und „Zeigen“ für Fotos, Dateien und Links (FR-28), in dieser Reihenfolge

## Nicht geplant

Folien bearbeiten (Text, Formen, Reihenfolge) und Animationen abspielen – dafür bleibt PowerPoint; Keynote, eigene Cloud-Ablage, Schüler-/Eltern-/Verwaltungsfunktionen (außer den Anzeigenamen für den Sitzplan, ADR-0021, und der Verwaltung von Zugangscodes, FR-13.3), geteilte
Tablets, Android und Windows (vorerst).
