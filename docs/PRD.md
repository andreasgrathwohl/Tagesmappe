---
status: ready
ready-since: 2026-11-13
date: 2026-11-13
---

# Frontstage — Product Requirements

**Besitzt:** was gebaut wird, für wen, warum. Anforderungen, Lieferstufen, Risiken, offene Fragen,
Kennzahlen, Abnahmekriterien — und das Glossar, an das alle späteren Ebenen gebunden sind.

**Besitzt nicht:** wie etwas gebaut wird. Steht hier eine Technologie, gehört sie eine Ebene tiefer.

---

## Zweck in drei Sätzen

Lehrkräfte suchen ihr Unterrichtsmaterial vor und in jeder Stunde in tiefen Ordnerstrukturen
zusammen und verlieren damit Zeit und Ruhe vor der Klasse. Dieses Produkt lässt sie das Material
vorab den Stunden ihres festen Stundenplans zuordnen und zeigt im Unterricht nur den heutigen Tag:
eine Stunde antippen, das Material öffnet sich und wird über die vorhandene Klassenraum-Technik
gezeigt. Gelöst ist es, wenn eine Lehrkraft im Unterricht ihr Material ohne Suchen öffnet und es
dabei immer der aktuelle Stand aus ihrer eigenen Ablage ist.

## Nutzerschaft

Lehrkräfte, die mit einem Tablet unterrichten und ihr Material in einer Cloud-Ablage halten — mit
oder ohne Microsoft 365, mit oder ohne Mac. Ausgangsfall (Kontext, keine Anforderung): eine Realschul-Lehrkraft mit
Mac, iPad und OneDrive, die PowerPoint vom iPad per Apple TV auf ein Smartboard spiegelt und auf dem
iPad in der Präsentation schreibt und zeichnet.

| Gruppe | Braucht vor allem | Bindet an |
|---|---|---|
| Lehrkraft beim Vorbereiten | Material schnell den kommenden Stunden zuordnen | FR-1, FR-2, FR-3 |
| Lehrkraft im Unterricht | den heutigen Tag auf einen Blick, Material mit einem Tipp öffnen und zeigen, an die Tafel schreiben | FR-4, FR-5, FR-6, FR-11, FR-12 |
| Lehrkraft beim Vorplanen des Schuljahrs | je Fach und Jahrgang festlegen, in welcher Woche welches Thema und welcher Leistungsnachweis dran ist; sehen, was frühere Jahre gemacht wurde | FR-15 |
| Lehrkraft vor dem Laden | auf der Startseite sehen, wie die App einen Schultag erleichtert | FR-19 |
| Lehrkraft, die ihre Arbeitszeit kennen will | mit einem Tipp erfassen, an iPad, Mac oder iPhone, und sehen, wie viel, wofür und wann sie arbeitet | FR-20 |
| Betreiber (Entwickler) | Rückmeldungen lesen, bearbeiten und fristgerecht löschen | FR-18, FR-18.1, FR-18.2 |
| Betreiber (Verkauf an Schulen) | Schulen, Lizenzen, Rechnungen und Anfragen an einem Ort führen, auch zu mehreren mit eigenen Konten | FR-18.5 bis FR-18.10 |
| Schule, die für ihr Kollegium kauft | per Rechnung bestellen, Zugangscodes selbst verwalten, Funktionen freigeben | FR-13.2 bis FR-13.5 |
| Schule, die sich interessiert | ohne Konto unverbindlich anfragen und die Preise sehen | FR-18.9 |

Nicht Zielgruppe: Schülerinnen und Schüler, Eltern, Schulverwaltung.

Geändert 2027-01-01: „Schulverwaltung“ gilt nur noch für den Unterrichtsteil der App. Eine Schule kann Kunde sein und ihre Zugangscodes
verwalten (FR-13.2, FR-13.3); Unterrichtsfunktionen bekommt sie nicht.

Das Tablet ist persönlich: Es gehört einer Lehrkraft, und sie ist auf ihm immer die handelnde
Person (Q-13).

## Glossar — bindend

| Begriff | Bedeutung | Nicht zu verwechseln mit | Im Code |
|---|---|---|---|
| Stundenplan | die wiederkehrende Wochenstruktur einer Lehrkraft: welche Klasse in welchem Fach an welchem Wochentag in welcher Stunde | Tagesansicht | `Timetable` |
| Stundenplan-Eintrag | ein Feld im Stundenplan, z. B. „Dienstag, 2. Stunde, 8b, Englisch“ | Unterrichtsstunde | `TimetableEntry` |
| Unterrichtsstunde | ein konkreter Stundenplan-Eintrag an einem bestimmten Datum, z. B. „Di 17.11., 2. Stunde, 8b“ — Material wird Unterrichtsstunden zugeordnet | Stundenplan-Eintrag | `Lesson` |
| Schlüssel der Unterrichtsstunde | woran eine Unterrichtsstunde wiedererkannt wird (ADR-0005) | Stundenplan-Eintrag | `LessonKey` |
| Stundenangaben | Thema, „Bereitlegen“ und Hausaufgabe einer Unterrichtsstunde (FR-11.1) | Stundenplan-Eintrag | `LessonInfo` |
| Vorbereitung | alles, was an einer Unterrichtsstunde für sie bereitliegt: Material, Links, Stundenangaben, Stiftnotizen und Tafelbilder (FR-8.1) | Vor- und Nachbereitung (Tätigkeit der Arbeitszeit, FR-20) | `hasPreparation`, `PreparationMove` |
| Klasse | die Klasse, wie ihr Name im Stundenplan steht, normalisiert verglichen; kein eigener Datensatz (ADR-0005) | Jahrgang | `SchoolClass` |
| Fach | das Unterrichtsfach eines Stundenplan-Eintrags | Arbeitsform | `Subject` |
| Abweichung | was für ein bestimmtes Datum vom Stundenplan abweicht: Ausfall oder Vertretungsstunde | Stundenplan-Eintrag (gilt jede Woche) | `ScheduleChange` |
| Material | eine Datei aus der Ablage der Lehrkraft (z. B. Präsentation, Dokument, PDF, Bild, Video), die einer Unterrichtsstunde zugeordnet ist | Ablage | `MaterialReference` |
| Zuordnung | der Verweis einer Unterrichtsstunde auf ein Material in der Ablage — nie eine Kopie der Datei | Material | `MaterialLink` |
| Ablage | der Cloud-Speicher, in dem die Lehrkraft ihr Material hält (z. B. iCloud Drive, OneDrive, Google Drive, Schul-Nextcloud) | Material | `Storage` |
| Ordnerfreigabe | die Erlaubnis, die die Lehrkraft der App für einen Ordner ihrer Ablage gibt (ADR-0003) | Datenordner | `FolderGrant` |
| Vorbereiten | Material den Unterrichtsstunden kommender Tage zuordnen | Präsentieren | `Preparation` |
| Tagesansicht | die Ansicht im Unterricht: alle Unterrichtsstunden eines Tages mit ihrem Material | Stundenplan | `DayView` |
| Präsentieren | Material über die Technik im Klassenraum zeigen (z. B. iPad per Apple TV auf Smartboard) | Öffnen | `present` |
| Zeitraster | Beginn und Ende jeder Stunde des Schultags (z. B. 2. Stunde 8:35–9:20); gilt für den ganzen Stundenplan | Stundenplan | `BellSchedule` |
| Wochenvariante | eine von zwei Fassungen des Stundenplans, die sich wöchentlich abwechseln (A-Woche / B-Woche) | Stundenplan-Quelle | `WeekVariant` |
| unterrichtsfreier Tag | Ferientag oder Feiertag: an ihm gibt es keine Unterrichtsstunden | Ausfall | `NonTeachingPeriod` (Zeitraum; ein einzelner Tag hat keinen eigenen Typ) |
| Ausfall | eine einzelne Unterrichtsstunde, die nicht stattfindet; der Stundenplan-Eintrag bleibt bestehen | unterrichtsfreier Tag | `ScheduleChange.cancellation` |
| Bundesland | eines der 16 Länder der Bundesrepublik; bestimmt die gesetzlichen Feiertage und die Ferientermine; Kennung nach ISO 3166-2 ohne Präfix (`BW`, `BY`, `BE` …) | Land als Staat, Standort der Schule | `GermanState` |
| gesetzlicher Feiertag | ein durch Landesgesetz im ganzen Bundesland geltender Feiertag, berechnet je Jahr und Bundesland; nur in einzelnen Gemeinden geltende Feiertage zählen nicht | unterrichtsfreier Tag (Oberbegriff, der auch Ferien umfasst) | `PublicHoliday` (Schlüssel: `PublicHolidayKey`) |
| Ferienkalender | Schulferien je Bundesland und Schuljahr aus der OpenHolidays API (ADR-0023); Übernehmen legt sie zusammen mit den gesetzlichen Feiertagen als unterrichtsfreie Zeiträume an | gesetzlicher Feiertag (berechnet, nicht abgerufen) | `SchoolHoliday`, Übernehmen: `HolidayImport` |
| übernommener Zeitraum | unterrichtsfreier Zeitraum aus dem Ferienkalender; erneutes Übernehmen ersetzt ihn, von Hand geändert wird er zu einem von Hand eingetragenen | von Hand eingetragener Zeitraum (bleibt beim Übernehmen immer unberührt) | `NonTeachingPeriodOrigin.imported` (von Hand: `.manual`) |
| Vertretungsstunde | eine zusätzliche, einmalige Unterrichtsstunde, die nicht aus dem Stundenplan stammt (z. B. Vertretung in einer fremden Klasse) | Unterrichtsstunde aus dem Stundenplan | `ScheduleChange.substituteLesson` |
| Stundenplan-Quelle | woher der Stundenplan kommt: von Hand angelegt oder aus einem Schulverwaltungssystem importiert | Ablage | `TimetableSource` |
| Zweitbildschirm | der Bildschirm im Klassenraum (z. B. Smartboard über Apple TV), wenn er vom Produkt einen eigenen Inhalt erhält statt des Tablet-Bilds. „Zweitbildschirm“ ist der Begriff der Dokumente und des Codes; die Oberfläche sagt „Smartboard“ | Bildschirmspiegelung (zeigt dasselbe wie das Tablet) | `SecondScreen` |
| Klassenbildschirm | was der Zweitbildschirm zeigt, solange weder Material noch Tafel gezeigt wird: ein für die Klasse bestimmter Bildschirm zur laufenden Unterrichtsstunde | Tagesansicht (nur für die Lehrkraft) | `ClassScreen` |
| Tafel | eine leere Seite im Produkt, auf die die Lehrkraft mit dem Stift schreibt und die der Zweitbildschirm zeigt | Material (eine Datei aus der Ablage) | `Board` |
| Tafelbild | was in einer Unterrichtsstunde auf die Tafel geschrieben wurde, alle Seiten zusammen; gehört zur Unterrichtsstunde und bleibt erhalten | Stiftnotiz (liegt auf einem Material) | Seiten: `BoardPageRecord`; als PDF: `BoardDrawingPDF` |
| Tafelseite | eine Seite eines Tafelbilds mit Hintergrund und Strichen | Folie, Seite eines PDFs | `BoardPageRecord` |
| Stiftnotiz | was die Lehrkraft in der Anzeige des Produkts mit dem Stift auf ein PDF oder Bild schreibt oder zeichnet; gehört zu einer Zuordnung, nicht zur Datei | Zeichnungen in einer Präsentation (die gehören zur Datei und landen in der Ablage) | `PenNote` |
| Notiz-Datei | der Ordner `<Name>.frontstage-notizen` neben einem Dokument; enthält je Unterrichtsstunde die Stiftnotizen in einer Form, die Frontstage weiter bearbeiten kann | Material | `PenNoteFile` |
| Notiz-PDF | lesbare Fassung eines Dokuments mit den Stiftnotizen einer Unterrichtsstunde, neben dem Dokument | Material (das Original bleibt unverändert) | `PenNotePDF` |
| Lösung | eine zweite Datei aus der Ablage (PDF oder Bild), die an einer Zuordnung hängt und die nur die Lehrkraft in der Anzeige neben dem Material sieht – nie der Zweitbildschirm | Material (das sieht die Klasse) | `solution` (Verweis an `MaterialLink`), Spalte `SolutionPane` |
| Ausschnitt | Teil eines Videos mit Anfang, Ende und optional einem Namen, an einer Zuordnung oder einem Link; das Video bleibt unverändert | Kopie, geschnittenes Video | `VideoClip` (`videoClips` an `MaterialLink` und `WebLink`) |
| Link | eine Internetadresse, die wie Material an einer Unterrichtsstunde steht, mit optionalem Namen; was dahinter liegt (Video, YouTube, Website), erkennt die App an der Adresse | Verweis auf eine Datei (Zuordnung) | `WebLink`, gespeichert als `WebLinkRecord` |
| YouTube-Player | der offizielle Player von YouTube, in dem ein YouTube-Link in der App läuft; es gibt je geöffnetem Video einen, am Smartboard oder am Gerät (FR-26) | der eigene Player für Videodateien und Streams; die YouTube-App | `YouTubePlaybackModel`, `YouTubeWebPlayer` |
| Erlaubnis (YouTube) | die Antwort „Erlauben“ auf die Frage vor dem ersten YouTube-Video; gilt je Gerät und je Fassung der Frage, zurückzunehmen unter „Einrichten“ | Zustimmung (Nutzungsdaten), Zustimmung zum Senden einer Rückmeldung | `YouTubeConsent` |
| Tonausgabe | wo der Ton eines Videos herauskommt: die Lautsprecher des Geräts oder ein angeschlossener Ausgang wie Apple TV, HDMI oder Bluetooth; gewählt wird sie im System (FR-25.2) | Lautstärke, Ton aus | `AudioOutput` |
| Folie | eine Folie einer Präsentation (PowerPoint), erkannt an ihrer festen Kennung in der Datei, nicht an der Position | Seite (eines PDFs) | `Slide` (Kennung `slideID`) |
| Folien-Fassung | das PDF, das OneDrive aus der aktuellen Präsentation erzeugt und das die Anzeige zeigt; nie eine Datei in der Ablage | Notiz-PDF | `PresentationRendition` |
| Sprechernotiz | der Notiztext einer Folie aus der Präsentation; nur die Lehrkraft sieht ihn neben der Folie | Stiftnotiz | `SpeakerNote` |
| In die Präsentation übernehmen | Stiftnotizen einer Stunde als PowerPoint-Freihand dauerhaft in die Präsentation schreiben, von Hand oder beim Schließen von selbst („direkt speichern“, ADR-0026, im Code `InkAutoSaver`) | Notiz-PDF (lässt das Original unverändert) | `InkCommit` |
| Stand | Zeitpunkt, zu dem der Stundenplan zuletzt aus der Stundenplan-Quelle geholt wurde; die Tagesansicht zeigt ihn | Datum einer Unterrichtsstunde; „Stand“ einer Datei (ihre Fassung, FR-3.5, FR-6.4) | `sourceFetchedAt` |
| Arbeitsform | wie die Klasse gerade arbeitet: Einzelarbeit, Partnerarbeit oder Gruppenarbeit | Fach | `WorkMode` (`individual`, `pairs`, `groups`) |
| Vorlage (Tafelhintergrund) | Seite oder Ausschnitt aus Material oder Ablage als Hintergrund einer Tafelseite | Material (bleibt unverändert in der Ablage) | `BoardBackground.image`, erzeugt von `TemplateRenderer` |
| Standbild | eingefrorenes Bild der Tablet-Kamera als Hintergrund einer Tafelseite | Material | `BoardBackground.image`, erzeugt von `CameraFeed` |
| Bereithalten | Material der kommenden Unterrichtsstunden vorab auf das Gerät laden; in der Oberfläche „Vorladen“ (FR-3.8) | Kopieren (es entsteht keine zweite Datei) | `prefetch`, `preload` |
| Neu verknüpfen | einen Verweis, der nicht mehr auflöst, auf die Datei in der Ablage zurückführen | Zuordnen | `relink` |
| Timer | eine Zeitspanne für eine Arbeitsphase, die der Klassenbildschirm herunterzählt | Uhrzeit | `PhaseTimer` |
| Abdecken | einen Teil der Tafelseite für die Klasse verdecken und schrittweise freigeben | Löschen | `BoardCover` |
| Kaufangebot | was statt einer bezahlten Funktion erscheint, solange weder Abo noch Einmalkauf noch eine Schullizenz besteht | Shop | `PurchaseOffer` |
| Abo | Jahresabo oder Monatsabo einer Lehrkraft im App Store; verlängert sich, bis sie kündigt (ADR-0035). Nicht das Kalender-Abo (FR-10) | Mitgliedschaft | `UnlockPlan.yearly`, `.monthly` |
| Einmalkauf | einmalige Zahlung im App Store ohne Ablauf; schaltet dasselbe frei wie ein Abo | Lizenz | `UnlockPlan.lifetime` |
| Zustand des Materials | ob ein Material auf dem Gerät liegt, geladen wird oder nicht verfügbar ist | Ausfall | `MaterialAvailability` |
| Übergabe | Material zum Bearbeiten an die zuständige App geben, ohne Kopie | Präsentieren | `handOff` |
| Datenort | wo die App-Daten zwischen den Geräten einer Lehrkraft abgeglichen werden: iCloud oder OneDrive (direkt, nach Microsoft-Anmeldung) | Ablage (dort liegt das Material) | `DataLocation` (`iCloud`, `oneDrive`) |
| Datenordner | der Ordner der App in OneDrive (`Apps/Frontstage`), in dem die App-Daten liegen, wenn OneDrive der Datenort ist; die App schreibt dort hinein | Ordnerfreigabe für Material | `DataFolder` |
| Koppeln | ein zweites Gerät übernimmt per QR-Code den Datenort (und bei OneDrive den Datenordner) des ersten | Ordnerfreigabe (gibt einen Ordner für Material frei) | `pairing` |
| Verschlüsselung | die App verschlüsselt den Inhalt der App-Daten selbst, bevor sie ihn speichert; lesbar nur mit dem Schlüssel der Lehrkraft (NFR-5) | Verschlüsselung durch Apple oder Microsoft | `encryption`, `DataVault` |
| Wiederherstellungscode | der Schlüssel als Text: 28 Zeichen in sieben Gruppen, zum Ausdrucken oder Sichern; öffnet die Daten auf einem neuen Gerät | Code beim Koppeln (gilt fünf Minuten) | `RecoverySecret` |
| Schuljahr | Zeitraum vom ersten bis zum letzten Schultag eines Jahres, mit dem Tag, an dem das zweite Halbjahr beginnt; benannt nach seinen Kalenderjahren, z. B. „2026/27“ | Kalenderjahr | `SchoolYear` (Kennung: `startYear`, z. B. 2026) |
| Halbjahr | erste oder zweite Hälfte eines Schuljahrs; jede Unterrichtswoche gehört zu genau einem | Woche | `Term` (`first`, `second`) |
| Unterrichtswoche | eine Kalenderwoche (ISO-Woche) im Schuljahr mit mindestens einem Unterrichtstag; gezählt ab Beginn des Schuljahrs (Woche 1, 2, …) | Wochenvariante (A-/B-Woche) | `TeachingWeek` |
| Jahrgang | Klassenstufe, z. B. 8 für die Klassen 8a und 8b; aus dem Klassennamen abgeleitet oder von Hand gesetzt | Klasse | `GradeLevel` |
| Jahresplan | Vorplanung eines Schuljahrs für ein Fach und einen Jahrgang (z. B. Englisch, Jahrgang 8, 2026/27): je Unterrichtswoche Thema, Leistungsnachweise und Notizen; alle Klassen dieses Jahrgangs folgen ihm | Stundenplan (wann welche Klasse Unterricht hat) | `CoursePlan` |
| Planwoche | der Eintrag eines Jahresplans für eine Unterrichtswoche: Thema und Notizen; ohne Woche „nicht zugeordnet“ | Unterrichtsstunde | `PlanWeek` |
| Leistungsnachweis | im Jahresplan vorgemerkte Prüfung: Test oder Klassenarbeit, mit Titel, in einer Unterrichtswoche, wahlweise an einem Tag | Ausfall | `Assessment` (`kind`: `test`, `classTest`) |
| Notenschlüssel | Zuordnung von Punktzahlen zu Noten für einen Leistungsnachweis | Notenspiegel | `GradingKey` |
| Schema (des Notenschlüssels) | Herkunft der Grenzen: IHK, linear, mit Bestehensgrenze, eigene Grenzen oder Oberstufe (15 Punkte) | Schlüssel (die fertige Zuordnung) | `GradingScheme` (`ihk`, `linear`, `passMark`, `custom`, `upperSecondary`) |
| Notenformat | wie die Noten des Schlüssels erscheinen: ganze Noten, Tendenzen („2+“), Zwischennoten („1-2“) oder Kommanoten („2,3“) | Schema | `GradeFormat` (`whole`, `tendencies`, `intermediate`, `decimal`) |
| Notenstufe | eine Zeile des Schlüssels: Note im gewählten Notenformat und Punktbereich | Leistungsnachweis | `GradeBand` |
| Notenspiegel | Anzahl je Note für eine Arbeit, ohne Namen, nie gespeichert | Notenverwaltung (Out of Scope) | `GradeDistribution` |
| Erscheinungsbild | wie die App für die Lehrkraft aussieht: Grundton, Akzentfarbe und Hell/Dunkel; ein Standard ist voreingestellt | Gestaltungsbeschluss (DESIGN.md, gilt für alle) | `Theme` |
| Grundton | Färbung aller neutralen Flächen, Linien und Texte: warm (Standard), System, kühl oder Petrol | Akzentfarbe | `BaseTone` (`warm`, `system`, `cool`, `petrol`) |
| Akzentfarbe | die eine Farbe für Bedienbares (Material-Ziele, Knöpfe, Auswahl); frei wählbar, mit Kontrastschutz | Signalfarbe (Ausfall, Warnung) | `ThemeAccent` |
| Hell/Dunkel | ob die App hell, dunkel oder wie das System erscheint | Dunkel auf dem Zweitbildschirm (FR-11.4) | `AppearanceMode` (`system`, `light`, `dark`) |
| Hilfethema | der Bildschirm oder Bereich, zu dem es einen Hilfeartikel gibt, z. B. „Datenort“ oder „Tafel“ | Thema der Stunde (FR-11.1) | `HelpTopic` |
| Hilfeartikel | der Erklärtext zu einem Hilfethema – kurz, mit Schritten und verwandten Themen; liegt in der App und ist ohne Netz lesbar | Rückmeldung | `HelpArticle` |
| Hilfeknopf | das Fragezeichen an einem Bildschirm oder Bereich; öffnet den Hilfeartikel genau dazu | Kurz-Tipp | `HelpButton` |
| Hilfecenter | alle Hilfeartikel mit Suche, in Einrichten und am Mac im Menü „Hilfe“; von dort geht es auch zur Rückmeldung | Hilfeknopf (führt zu einem Artikel) | `HelpCenter` |
| Rückmeldung | eine Idee oder ein Hinweis der Lehrkraft an die Entwickler, nach Zustimmung zum Rückmeldedienst hochgeladen; ist er nicht erreichbar oder nicht eingerichtet, als E-Mail aus ihrem eigenen Mail-Konto oder über Teilen (ADR-0015) | Bewertung im App Store (öffentlich); Hinweis der Stunde (FR-11.1) | `Feedback` (`kind`: `idea`, `issue`) |
| Bildschirmfoto | Bild in einer Rückmeldung: Aufnahme des App-Fensters oder Foto aus der Mediathek, wahlweise mit Zeichnung und geschwärzten Stellen | Standbild (Tafel), Stiftnotiz | `FeedbackAttachment` (Zeichnung `markup`, Schwärzung `redactions`) |
| Rückmeldedienst | der Dienst der Entwickler, der Rückmeldungen aus der App entgegennimmt und aufbewahrt; läuft als Container beim Betreiber | Datenort (dort liegen die App-Daten der Lehrkraft) | `FeedbackService` (Paket `frontstage_service`, Ordner `server/`) |
| Verwaltungsseite | die passwortgeschützte Webseite des Rückmeldedienstes, auf der die Entwickler Rückmeldungen lesen, bearbeiten, ausführen und löschen; mit FR-18.5 auch Schulen und Lizenzen führen | Einrichten (in der App); Schulportal | `admin` |
| Konto (Verwaltung) | Zugang einer Person zur Verwaltungsseite: Name, E-Mail-Adresse, Passwort, eigener zweiter Faktor und genau eine Rolle (FR-18.10) | Lehrkraft und Schule (haben dort keins) | `Admin` |
| Inhaber | Rolle eines Kontos der Verwaltung, die alles darf, auch Konten, Einstellungen und Löschen | Betreiber (wer den Dienst führt) | `Role.owner` |
| Mitarbeit | Rolle eines Kontos der Verwaltung für die tägliche Arbeit, ohne Konten, Einstellungen und Löschen | Lehrkraft; Schulverwaltung | `Role.staff` |
| Schule | Kunde, dessen Lehrkräfte die Schul-App nutzen | Klasse; Schulträger (kann Rechnungsempfänger sein) | `School` |
| Rechnungsempfänger | wer die Rechnung bekommt: die Schule selbst oder ihr Schulträger | Schule | `BillingParty` |
| Schulanfrage | unverbindliche Anfrage einer Schule über das Formular der Website, ohne Konto (FR-18.9) | Auftrag (legt der Betreiber an); Rückmeldung (aus der App) | `SchoolRequest` |
| Schullizenz | Recht einer Schule auf eine Zahl von Zugangscodes für einen Zeitraum | Kauf (FR-13) | `SchoolLicense` |
| Zugangscode | Code für genau eine Lehrkraft; öffnet die Schul-App | Wiederherstellungscode, Code beim Koppeln | `AccessCode` |
| Schulverwaltung (Zugang) | Person der Schule, die im Schulportal die Zugangscodes verwaltet | Schulverwaltungssystem (Stundenplan-Quelle) | `SchoolAdmin` |
| Schulportal | Administrationsseite der Schule | Verwaltungsseite (des Betreibers) | `portal` |
| Funktionsfreigabe | Entscheidung der Schule, ob ihre Lehrkräfte eine Funktion wie die Klassenliste in der Schul-App nutzen können | Freischaltung durch Kauf (FR-13) oder Schullizenz | `FeatureRelease` |
| Bearbeitungsstand | wie weit eine Rückmeldung in der Verwaltung ist: neu, in Arbeit, erledigt oder verworfen | Art der Rückmeldung (Idee, Hinweis) | `FeedbackStatus` (`new`, `inProgress`, `done`, `rejected`) |
| Nutzungsdaten | nach Zustimmung auf dem Gerät gezählte Benutzung von Funktionen, einmal je Woche in Stufen an den Rückmeldedienst gesendet; ohne Namen, Inhalte und Kennung (ADR-0029) | Rückmeldung (schickt die Lehrkraft selbst ab); Auswertung der Arbeitszeit | `Usage` (`UsageLog`, `UsagePayload`) |
| Nutzungszähler | ein Eintrag der festen Liste, der zählt, wie oft eine Funktion benutzt wurde oder ein Fehler auftrat | Zahl der Einträge oder Inhalte einer Lehrkraft | `UsageMetric` |
| Zustimmung (Nutzungsdaten) | die Antwort auf die Frage, ob dieses Gerät Nutzungsdaten sendet; gilt je Gerät und je Fassung der Frage | Zustimmung zum Senden einer Rückmeldung | `UsageConsent` |
| Startseite | die öffentliche Webseite des Produkts, die an einem Schultag zeigt, wie die App im Unterricht hilft, mit Impressum und Datenschutz | Tagesansicht (in der App) | `landing` |
| Anleitung | die öffentlichen Seiten unter `/anleitung/`, die Schritt für Schritt und mit Beispielansichten zeigen, wie man die App bedient | Hilfeartikel (in der App, ohne Netz lesbar); Startseite (erklärt, was die App ist) | `guide` |
| Kurz-Tipp | kurzer Hinweis beim ersten Gebrauch eines Bildschirms, der nach dem Schließen nicht wiederkommt | Hilfeartikel | `HelpTips` (einzelne Tipps als TipKit-`Tip`, z. B. `DaySelectionTip`) |
| Arbeitszeit | Bereich der App, in dem die Lehrkraft ihre Arbeitszeit erfasst und auswertet | Unterrichtszeit (nur der Unterricht) | `WorkTime` |
| Arbeitszeit-Eintrag | eine Zeitspanne mit Tätigkeit, optional Klasse, Fach und Notiz; ohne Ende läuft er noch | Unterrichtsstunde | `WorkTimeEntry` |
| Tätigkeit | wofür gearbeitet wurde, aus einer festen Liste (Vor- und Nachbereitung, Korrektur, Konferenzen …) | Arbeitsform (FR-11.3) | `WorkActivity` |
| laufende Erfassung | der Arbeitszeit-Eintrag ohne Ende; es gibt höchstens einen, auf allen Geräten derselbe | Timer (FR-11.2) | `runningEntry` |
| Pause | Unterbrechung einer Erfassung: Der Arbeitszeit-Eintrag endet, bleibt aber bis zu acht Stunden fortsetzbar; zählt nie als Arbeitszeit | große Pause im Zeitraster; Lücke im Tagesrückblick | `WorkTimePause` |
| Unterrichtszeit | aus Stundenplan, Zeitraster, Ausfällen und Vertretungsstunden berechnete Zeit des gehaltenen Unterrichts; nie gespeichert | Arbeitszeit-Eintrag mit Tätigkeit Unterricht | `TeachingTime` |
| Wochensoll | vereinbarte Wochenarbeitszeit der Lehrkraft (z. B. 41 h, bei Teilzeit weniger) | Deputat (Zahl der Unterrichtsstunden) | `weeklyTargetMinutes` |
| Jahreskonto | Arbeitszeit im Schuljahr bis heute minus anteiliges Soll; zeigt, ob Schul- und Ferienwochen sich ausgleichen | Wochensoll | `WorkTimeBalance` |
| Auswertung | Übersicht über die Arbeitszeit eines Zeitraums (Woche, Monat, Schuljahr) | Jahresplan | `WorkTimeReport` |
| Schnappschuss der Arbeitszeit | kleiner Auszug (laufende Erfassung, heute, diese Woche, Schnellstart-Tätigkeiten), den die App für Widget und Live-Aktivität ablegt; nie Quelle von Änderungen | Arbeitszeit-Eintrag | `WorkTimeSnapshot` |
| Tagesrückblick | die Ansicht am iPhone, die Unterricht, erfasste Zeiten und Lücken eines Tages zeigt | Auswertung (über einen Zeitraum) | `DayReview` |
| Lücke | eine Zeitspanne eines Schultags, die weder Unterricht noch Eintrag noch „Frei“ erklärt, mindestens 30 Minuten; nie gespeichert | Freistunde im Stundenplan | `DayGap` |
| Korrekturstapel | Klasse und Anzahl Hefte, die gerade korrigiert werden, mit der Zahl der fertigen; ohne Namen und Noten | Leistungsnachweis | `GradingStack` |
| Abgleich-Umfang | welche Arten von Daten ein Gerät mit dem Datenordner abgleicht: alle oder nur die für die Arbeitszeit | Datenort | `SyncScope` |
| Gerätesignal | Hinweis ohne Inhalt über das iCloud der Lehrkraft, dass ein anderes ihrer Geräte die Arbeitszeit geändert hat; weckt den Abgleich | Mitteilung (die sieht die Lehrkraft) | `DeviceSignal` |
| Klassenliste | die Schülerinnen und Schüler einer Klasse in einem Schuljahr, nur mit Anzeigenamen | Notenverwaltung (Out of Scope) | `[Student]` je `schoolClassText` und `startYear` (`ClassYear`) |
| Schülerin/Schüler | eine Person der Klassenliste: Anzeigename, wahlweise Geschlecht, Reihenfolge – sonst nichts | Lehrkraft | `Student` |
| Anzeigename | wie eine Person in der Klassenliste heißt, frei eingegeben, Vorschlag „Vorname und Anfangsbuchstabe“ (1 bis 40 Zeichen); darf auch „Vorname und Nachname“ sein (FR-22.9) | eigene Felder für Vor- und Nachname (gibt es nicht) | `displayName` |
| Sitzplan | wer in einem Raumaufbau auf welchem Platz sitzt; aktuell ist der zuletzt aktivierte | Stundenplan | `SeatingPlan` |
| Raumaufbau | Reihen und Plätze eines Raums, als Raster von vorne (Tafel) nach hinten | Raum als eigener Datensatz (gibt es nicht) | `SeatingLayout` |
| Platz | eine Zelle des Raumaufbaus, an der jemand sitzen kann | Tisch | `SeatPosition` |
| Tisch | eine zusammengehörige Fläche aus Plätzen mit Art und Ausrichtung; ohne Tischangaben ein lückenloser waagerechter Lauf von Plätzen in einer Reihe | Reihe | `SeatingTable`, `SeatingLayout.tableList` |
| Tischart | Einzeltisch, Doppeltisch oder Gruppentisch; gilt für den ganzen Aufbau einer Vorlage | Raumart | `TableKind` |
| Einzeltisch | Tisch mit einem Platz | Einzelplatz | `TableKind.single` |
| Doppeltisch | Tisch mit zwei Plätzen nebeneinander (an den Seiten des U senkrecht) | Zweiertisch | `TableKind.double` |
| Gruppentisch | Tisch mit vier Plätzen (2 × 2) oder sechs Plätzen (2 Reihen × 3 Spalten); alle Plätze sind einander Nachbarn | Inseltisch | `TableKind.group` |
| Vorlage (Raumaufbau) | Anordnung, die Raster und Tische in wenigen Tipps anlegt: Reihen, U-Form, U mit Tischen im U, Gruppen | Raum (als eigener Datensatz) | `SeatingTemplate` |
| Ausrichtung (Tisch) | waagerecht oder senkrecht im Raster; nur an den Seiten des U senkrecht, sonst wird nichts gedreht | Drehung | `TableOrientation` |
| neben | zwei Plätze am selben Tisch, die aneinander grenzen (an einem Gruppentisch alle Plätze der Gruppe), oder an verschiedenen Tischen ohne Gang aneinander, in einer Richtung, die der Ausrichtung mindestens eines der Tische entspricht; ein Gang trennt, in Reihen sind Vor- und Hintermann nicht „neben“ | in der Nähe | `SeatingLayout.neighbors(of:)` |
| vorne | die Reihen bis zur Angabe „vorne bis Reihe n“ des Sitzplans; ohne Angabe die erste Reihe, die mindestens einen Platz hat | an der Tafel (Reihe 0, auch ohne Platz) | `SeatingLayout.frontRows`, `isFront(_:)` |
| Einzelplatz | die Plätze neben der Person bleiben frei (Tisch mit freiem Nachbarplatz oder ein Einzeltisch ohne Nachbarn) | Einzeltisch | `SeatingRule.alone` |
| Sitzregel | Vorgabe, die ein Sitzplan einhalten muss: fester Platz, vorne, Einzelplatz, nicht nebeneinander | Wunsch | `SeatingRule` (`fixedSeat`, `front`, `alone`, `apart`) |
| Wunsch | Vorgabe, die ein Sitzplan so gut wie möglich erfüllt: Junge/Mädchen gemischt, möglichst vorne | Sitzregel | `SeatingRule` mit `isWish` (`alternateGender`, `preferFront`) |
| Drucken (Sitzplan) | der Sitzplan als eine Seite A4 quer, Schwarz auf Weiß, mit Tafel, Tischflächen und Anzeigenamen, über den Druckdialog des Systems | Teilen als PDF | `SeatingPrintout` |
| Erzeugen (Sitzplan) | aus Klassenliste, Raumaufbau, Sitzregeln und Wünschen einen Sitzplan berechnen oder sagen, welche Regel ihn verhindert | Zufällig mischen | `SeatingGenerator` |
| Übersicht | am Mac der Startbildschirm von „Heute“: die laufende oder nächste Unterrichtsstunde groß, daneben der Tag, die Arbeitszeit der Woche, offene Vorbereitung und die nächsten Ferien als Kacheln | Tagesansicht (Liste und Detail, am iPad) | `Overview` |
| Stundenbühne | am Mac und am iPad eine Unterrichtsstunde groß: Zeitstrahl des Tages, Thema, Restzeit, Material als Vorschaubilder, daneben was zur Klasse gehört | Klassenbildschirm (zeigt die Klasse, nicht die Lehrkraft) | `LessonStage` |
| Wochenraster | am Mac die Form von Vorbereiten: Tage als Spalten, Stunden als Zeilen, jede Unterrichtsstunde eine Karte | Stundenplan (die wiederkehrende Struktur, nicht eine bestimmte Woche) | `WeekGrid` |
| Regieansicht | am iPad die Form einer Unterrichtsstunde, solange ein Zweitbildschirm verbunden ist: groß, was die Klasse sieht, darin Tafel und Material zum Beschreiben, darunter die Bedienung für den Unterricht | Stundenbühne (ohne Zweitbildschirm) | `ControlRoom` |
| Schnellzugriff | am iPad der letzte Eintrag der Leiste, am Mac eine Palette über dem Fenster (⌘K): die laufende oder nächste Unterrichtsstunde, angeheftetes und zuletzt geöffnetes Material, Klassen und Handgriffe, dazu eine Suche; öffnet alles in „Heute“ | Tagesansicht, Übersicht | `QuickAccess` |
| Angeheftet | Material (als Zuordnung), das die Lehrkraft im Schnellzugriff festhält, höchstens acht, nur auf diesem Gerät | Zuordnung (gehört zur Unterrichtsstunde) | `QuickAccessHistory.pinned` |
| Materialregal | am Mac die Spalte neben dem Wochenraster mit Dateien aus OneDrive und den freigegebenen Ordnern, aus der Material auf Unterrichtsstunden gezogen wird | Ablage (wo die Dateien liegen) | `MaterialShelf` |
| Auftrag | ein Vorgang mit einer Schule vom Entwurf bis zur Rechnung: Positionen, Zeitraum, Zahl der Codes | Rechnung (der Beleg daraus) | `Order` |
| Angebot | die Fassung eines Auftrags, die dem Rechnungsempfänger mit eigener Nummer angeboten wird | Kaufangebot (in der App) | `quote_*` am `Order` |
| Rechnung, Stornorechnung | der ausgestellte Beleg zu einem Auftrag; die Stornorechnung hebt eine Rechnung vollständig auf | Angebot | `Invoice` mit `InvoiceKind.invoice`, `.cancellation` |
| Zahlung | ein eingegangener Betrag zu einer Rechnung | Fälligkeit | `Payment` |
| Versand | ein Mal, dass eine Rechnung, Stornorechnung oder Zahlungserinnerung per E-Mail hinausging oder von Hand als verschickt vermerkt wurde | Zustellung beim Empfänger, die der Dienst nicht kennt | `Delivery` |
| Absender | wer die Belege ausstellt, mit Anschrift, Steuernummer und Bankverbindung | Rechnungsempfänger | `Seller` |
| Steuerart | ob als Kleinunternehmer ohne Umsatzsteuer oder mit dem Regelsatz berechnet wird | Steuersatz | `TaxMode.small_business`, `.standard` |
| Preisstaffel | Preis je Code nach Stufen der Zahl der Codes | Rabatt (gilt für das ganze Dokument) | `PriceTier` |
| Protokoll | Aufzeichnung, wann welcher Vorgang an Aufträgen und Belegen geschah, nur mit Kennungen und Nummern | Log des Dienstes | `AuditEntry` |
| Sicherung | verschlüsselte Datei mit dem Stand der Datenbank, aus der sie sich zurückholen lässt | Datenordner; Wiederherstellungscode | `Backup` |

## Constraints

### CON-1 — Eigenständiges Produkt in eigenem Repository

Herkunft: Andreas, 2026-11-13 — als Produkt gedacht, nicht als Erweiterung von OneDrive Opener;
eigenes Repo.

### CON-2 — Funktioniert auch ohne Microsoft 365

Herkunft: Andreas, 2026-11-13 — die Zielgruppe ist breiter als Lehrkräfte mit Microsoft 365.

## Ablauf von Anfang bis Ende

1. Stundenplan einrichten (von Hand oder importieren); je Klasse wahlweise Klassenliste und Sitzplan (FR-22)
2. Vorbereiten: Material den Unterrichtsstunden der Woche oder des nächsten Tages zuordnen
3. Im Unterricht: Tagesansicht öffnen, Unterrichtsstunde wählen
4. Material öffnen und präsentieren, darin schreiben und zeichnen
5. Änderungen am Material landen sofort in der Ablage
6. Vorplanen (vor Schuljahresbeginn und nebenher): je Fach und Jahrgang das Schuljahr in Wochen planen;
   das Wochenthema und die Leistungsnachweise erscheinen in 2 und 3; ein Leistungsnachweis kann einen Notenschlüssel tragen (FR-21)
7. Nebenher: Arbeitszeit erfassen (Start/Stopp oder nachtragen); der Unterricht zählt aus dem Stundenplan mit,
   die Auswertung zeigt Woche, Monat und Schuljahr

## Anforderungen

### FR-1 — Stundenplan von Hand anlegen [MVP]

Die Lehrkraft legt ihren festen Stundenplan selbst an: je Stundenplan-Eintrag Wochentag, Stunde,
Klasse und Fach.

### FR-1.1 — A/B-Wochen [MVP]

Der Stundenplan kann zwei Wochenvarianten haben, die sich wöchentlich abwechseln (Q-5).

### FR-1.2 — Zeitraster der Stunden [MVP]

Die Lehrkraft legt einmal fest, wann jede Stunde beginnt und endet (z. B. 1. Stunde 7:45–8:30). Liefert
die Stundenplan-Quelle Zeiten, werden sie übernommen. Abgeleitet am 2026-11-13 aus FR-11 und FR-11.7,
die Stundenende, „Gleich:“ und die letzten fünf Minuten zeigen und dafür Uhrzeiten brauchen; vom Nutzer
bestätigt am 2026-11-13.

### FR-1.3 — Stundenplan zügig von Hand eintragen [MVP]

Beim Anlegen einer Stunde schlägt die App Klassen und Fächer vor, die im Stundenplan schon vorkommen – für die
eingegebene Klasse deren Fächer zuerst. Ein Tipp auf einen Vorschlag setzt nur das Feld. „Sichern und nächste“
sichert und springt zum nächsten freien Feld; Klasse und Fach bleiben stehen. Neu am 2026-11-20: Seit der Import
abgeschaltet ist (ADR-0016), ist die Eingabe von Hand der einzige Weg zum Stundenplan; Auftrag von Andreas („so
umsetzen“). Design: `docs/superpowers/specs/2026-11-20-stundenplan-schnell-eintragen-design.md`.

Geändert 2026-11-20: Eine gesicherte Stunde lässt sich auf andere Wochentage übernehmen (gleiche Stunde, Klasse, Fach
und Woche); belegte Felder bleiben unverändert und werden genannt. Hat der Stundenplan noch keinen Eintrag, zeigt die
Tagesansicht statt „keine Stunde“ den Hinweis „Noch kein Stundenplan“ mit einem Knopf nach Einrichten (Ferien gehen vor).

Geändert 2026-12-16 (Review-Behebung, delegiert): Ein Eintrag gilt beim Sichern auch dann als doppelt, wenn sich die
Wochenvarianten überschneiden („beide“ und A oder B im selben Feld, gleiche Klasse und gleiches Fach); A und B
nebeneinander bleiben erlaubt.

### FR-2 — Stundenplan aus Schulmanager Online importieren [Later]

Die Lehrkraft kann ihren Stundenplan alternativ aus Schulmanager Online übernehmen. Schulmanager
bietet keine offizielle Schnittstelle; die Anbindung ist inoffiziell (siehe RISK-1).

Geändert 2026-11-20: von [MVP] auf [Later] – die Anbindung ist abgeschaltet, bis ihre Zulässigkeit
(Recht, Datenschutz) geklärt ist; der Baustein bleibt im Code (ADR-0016). Der Kern (FR-13) umfasst
FR-2 und FR-2.2 erst wieder, wenn sie eingeschaltet sind.

### FR-2.1 — Stundenplan aus WebUntis importieren [Later]

Als weitere Stundenplan-Quelle — vom Nutzer genannt („Untis könnte noch angebunden werden“).

### FR-2.2 — Vertretungen aus Schulmanager morgens sichtbar [Later]

Nutzt die Lehrkraft den Schulmanager-Import, zeigt die Tagesansicht Vertretungen und Änderungen des
Tages bereits am Morgen desselben Tages. Vom Nutzer: „müssen morgens da sein“ (Q-15).

Geändert 2026-11-20: von [MVP] auf [Later], folgt FR-2 (ADR-0016). Vertretungen und Ausfälle trägt
die Lehrkraft bis dahin als Abweichung von Hand ein.

### FR-3 — Material Unterrichtsstunden zuordnen [MVP]

Die Lehrkraft ordnet Material aus ihrer Ablage den Unterrichtsstunden der kommenden Tage zu — für
die Woche oder für morgen. Vom Nutzer genannt: „am Mac vorbereiten für die Woche oder morgen“.
Vorbereiten geht am Mac und am Tablet; ein Mac ist nicht Voraussetzung (Q-2).

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Material aus einer Stunde zu entfernen – Menü, Wischen oder ⌫ – fragt
vorher nach und nennt dabei eine angehängte Lösung.

Ergänzt 2026-12-29 (UI-35, delegiert): Am iPad ist in Vorbereiten bei breiter Ansicht schon eine Unterrichtsstunde
gewählt: die laufende, sonst die nächste der Woche, nach einem Wochenwechsel die erste der neuen Woche. Der Jahresplan
öffnet ebenso den Plan zu Fach und Jahrgang der laufenden oder nächsten Stunde, sonst den ersten. Eine Wahl der
Lehrkraft bleibt immer stehen.

### FR-3.1 — Mehrere Materialien in fester Reihenfolge [MVP]

Eine Unterrichtsstunde kann mehrere Materialien haben, in einer Reihenfolge, die die Lehrkraft
festlegt; die Tagesansicht zeigt sie in dieser Reihenfolge (Q-6).

### FR-3.2 — Zuordnung für Parallelklasse übernehmen [MVP]

„Für <Klasse> übernehmen“ kopiert die Zuordnung einer Unterrichtsstunde in die passende
Unterrichtsstunde einer anderen Klasse (Q-7).

Geändert 2026-11-13: Die Lehrkraft wählt die Zielstunde selbst aus einer Liste der kommenden
Unterrichtsstunden der gewählten Klasse (bis vier Wochen voraus, ohne Ausfälle); es gibt keine
automatische Zielwahl. Verworfen: automatisch die erste Stunde der Zielklasse im selben Fach – ein Tipp
weniger, aber die Gefahr, die falsche Stunde zu treffen.

### FR-3.3 — Material in die nächste Stunde der Klasse schieben [MVP]

Nicht behandeltes Material lässt sich mit einem Tipp in die nächste Unterrichtsstunde derselben
Klasse schieben (Q-7).

Präzisiert 2026-11-13: „Nächste Unterrichtsstunde“ heißt gleiche Klasse und gleiches Fach, Ausfälle
übersprungen – Englisch-Material der 8b wandert nicht in deren Mathestunde. Gilt ebenso für FR-8.

### FR-3.4 — Zuordnen kopiert nie Dateien [MVP]

Zuordnen, Übernehmen und Schieben verweisen auf die Datei in der Ablage; es entsteht nie eine Kopie
der Datei, damit es immer nur einen Stand des Materials gibt (Q-7, NFR-1).

Präzisiert 2026-11-14: Das lesbare Notiz-PDF neben dem Dokument (FR-6.1, ADR-0011) und das als PDF
gesicherte Tafelbild (FR-12.4) sind abgeleitete Dateien, keine Kopien des Materials; Zuordnungen
verweisen immer auf das Original.

Präzisiert 2026-12-01: Die Folien-Fassung einer Präsentation (FR-6.4) liegt nur im Zwischenspeicher der App,
nie in der Ablage. „In die Präsentation übernehmen“ (FR-6.6) ändert das Original selbst – nur auf ausdrücklichen
Tipp, nur durch Hinzufügen von Freihand (ADR-0019); es entsteht keine Kopie.

Geändert 2026-12-29: Hat die Lehrkraft dem direkten Speichern zugestimmt, schreibt die App neue Striche beim Schließen
auch ohne Tipp in die Präsentation (FR-6.6, ADR-0026). Weiterhin nur durch Hinzufügen von Freihand.

### FR-3.5 — OneDrive-Material direkt wählen, ohne Ordnerfreigabe [MVP]

Ist die Lehrkraft bei Microsoft angemeldet, wählt sie Material direkt aus ihrem OneDrive, ohne vorher einen Ordner
freizugeben, und ein zweites Gerät braucht nach der Anmeldung keine Freigabe mehr (ADR-0022). Für iCloud Drive,
Google Drive und andere Anbieter bleibt die Ordnerfreigabe (ADR-0003). Auch hier entsteht keine Kopie in der Ablage
(FR-3.4). Vom Nutzer am 2026-12-12 nach dem ersten Test: Was die Ablage will, war nicht zu verstehen; „ich will eher
2 haben“.

Präzisiert 2026-12-12 (Teilplan 22): Gewählt wird in einer eigenen Auswahl der App („Material hinzufügen › Aus
OneDrive“): Ordner durchblättern oder im ganzen OneDrive suchen; eine Liste „zuletzt verwendet“ gibt es nicht, weil
Microsoft sie abgekündigt hat. PDFs und Bilder der kommenden Stunden hält die App über Graph im eigenen
Zwischenspeicher bereit, nie in der Ablage (NFR-1, FR-3.4); einen älteren Stand zeigt sie nie still. Andere Dateien
öffnen als Cloud-Dokument (FR-5.1) oder über ihre OneDrive-Webadresse, nie als Kopie. Stiftnotizen landen wie bei
freigegebenen Ordnern neben dem Dokument (FR-6.1); dafür braucht die App die Zustimmung zu `Files.ReadWrite`, fehlt
sie, bleiben die Notizen in den App-Daten. Wer sich bei Microsoft abmeldet, behält alle Zuordnungen; direkt gewähltes
Material ist bis zur nächsten Anmeldung nicht verfügbar, und der Zwischenspeicher wird geleert. Wird eine Datei in
OneDrive umbenannt oder verschoben, findet die App sie über ihre Kennung und zeigt den neuen Namen.

### FR-3.6 — Mac: Vorbereiten als Wochenraster mit Materialregal [MVP]

Am Mac zeigt Vorbereiten die Woche als Wochenraster: Tage als Spalten, Stunden als Zeilen, jede Unterrichtsstunde eine
Karte mit Klasse, Fach, Thema und der Zahl ihrer Materialien. Stunden ohne Material sind sichtbar markiert,
unterrichtsfreie Zeiträume (FR-7) liegen als Fläche im Raster, und ein Fuß nennt, wie viele Stunden der Woche
vorbereitet sind. Rechts steht das Materialregal mit Dateien aus OneDrive (FR-3.5) und den freigegebenen Ordnern; die
Lehrkraft zieht Material daraus auf eine Karte, ebenso eine Datei aus dem Finder (ADR-0003, FR-3.9). Zuordnen
kopiert nie (FR-3.4). Ein Klick auf eine Karte öffnet die Unterrichtsstunde zum Bearbeiten wie bisher. Am iPad bleibt
Vorbereiten unverändert. Wunsch von Andreas am 2026-12-13 nach drei gerenderten Richtungen („C als Startbildschirm, B
für Vorbereiten, A für die laufende Stunde“ – „passt so“), Gestaltung UI-29.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Das Materialregal zeigt bei freigegebenen Ordnern auch die
Unterordner zum Hineingehen. Jede Datei lässt sich über ihr Kontextmenü „Zuordnen …“ auch ohne Ziehen einer Stunde
der Woche zuordnen.

### FR-3.7 — Mac: Suche über Material, Klassen und Themen [Later]

Am Mac öffnet ⌘K eine Suche über Material, Klassen und Stundenthemen, die zur gefundenen Unterrichtsstunde springt.
Im Mockup zu UI-29 gezeigt, aber nicht Teil des ersten Baus.

Geändert 2026-12-30: Aufgegangen in FR-23.4, dem Schnellzugriff am Mac. Die Nummer bleibt stehen.

### FR-3.8 — Material vorladen, Zeitraum wählbar [MVP]

Die App lädt das Material der kommenden Stunden von selbst auf das Gerät, damit es sich ohne Internet zeigen lässt. Wie weit im Voraus, stellt die
Lehrkraft je Gerät ein: nächster Unterrichtstag, 7 Tage (Vorgabe) oder 14 Tage. Der nächste Unterrichtstag ist immer dabei, auch nach Ferien. Vom
Nutzer am 2027-01-02: „Dokumente schon vorladen als Einstellung“, „7 Tage als Vorgabe“.

- **Woche vorladen:** Ein Knopf in Vorbereiten lädt die angezeigte Woche ab heute, auch wenn sie hinter dem Zeitraum liegt, und nennt den Stand
  („10 von 12 geladen“, „Alles geladen, geprüft um 14:05“).
- **Immer die neueste Version:** Die App vergleicht von selbst mit OneDrive und lädt geänderte Dateien nach: beim Aktivwerden, mit neuem Netz, alle
  15 Minuten im Vordergrund, auf Knopfdruck und vor jedem Öffnen. Bei freigegebenen Ordnern meldet der Anbieter der Ablage, ob es einen neueren
  Stand gibt; die App kann das dort nicht selbst abfragen.
- **Was geladen wird:** PDFs, Bilder, Videos (nie über Mobilfunk) und die Folien-Fassung von Präsentationen, diese auch schon beim Zuordnen. Word-,
  Excel- und andere Dateien direkt aus OneDrive öffnen außerhalb der App und brauchen Internet; die App nennt ihre Zahl.
- **Was fehlt,** steht mit Namen in Einrichten › Ablage.

### FR-3.9 — Mac: Dateien aus dem Finder wie aus dem Materialregal verknüpfen [MVP]

Zieht die Lehrkraft eine Datei aus dem Finder auf eine Stunde und liegt sie im eigenen OneDrive, entsteht derselbe Verweis wie aus dem Materialregal
(FR-3.5): Er gilt ohne Ordnerfreigabe auf jedem Gerät. Vom Nutzer (Rückmeldung BPKXSJ9R): „Beim hinzufügen von material per drag&drop aus dem finder soll
es so verknüpft werden wie wenn es aus dem materialregal kommt.“ Einzelheiten delegiert, 2027-01-02:

- **Nie raten:** Ordner, Name, Art des Kontos sowie Größe oder Änderungszeit müssen zum Eintrag in OneDrive passen. Sonst, ohne Anmeldung, ohne Netz oder
  nach 10 Sekunden gilt der Weg über die Ordnerfreigabe (ADR-0003) mit seinen Meldungen.
- **Überall gleich:** Ziehen aufs Wochenraster und in die Einzelheiten der Stunde, „Aus Dateien“, Lösung und Neu verknüpfen. Beim Neu verknüpfen bleibt
  ein Verweis über eine Freigabe einer, solange sie die neue Datei enthält; nur so wandern die Notizen mit.
- **Schon verknüpft:** Steht die Datei bereits über die Freigabe an der Stunde, bleibt es bei dieser Zuordnung. Bestehende Zuordnungen stellt die App
  nicht um.
- **Nicht erfasst:** freigegebene Bibliotheken und Ordner anderer sowie Dateien, die OneDrive noch nicht hochgeladen hat.

### FR-4 — Tagesansicht mit Fokus auf den Tag [MVP]

Auf dem Tablet zeigt das Produkt die Unterrichtsstunden eines Tages mit ihrem Material, mit
einfacher Navigation.

### FR-4.1 — Mac: Übersicht als Startbildschirm [MVP]

Am Mac öffnet „Heute“ mit der Übersicht: groß die laufende Unterrichtsstunde (sonst die nächste des Tages) mit Klasse,
Fach, Thema, Restzeit und ihrem Material in Reihenfolge, daneben der Tag als kurze Liste, die Arbeitszeit der Woche
(FR-20), die Unterrichtsstunden der nächsten fünf Schultage ohne Material und der Abstand bis zum nächsten
unterrichtsfreien Zeitraum (FR-7). Ein Klick auf eine Unterrichtsstunde öffnet sie als Stundenbühne (FR-4.2), ein
Klick auf eine offene Stunde öffnet sie in Vorbereiten (FR-3.6). Das Blättern durch die Tage (UI-26.1) bleibt.

Geändert 2026-12-30 (UI-41, delegiert): Die laufende Unterrichtsstunde steht über die ganze Breite, höchstens vier
Materialien groß; darunter Tag, offene Stunden, Arbeitszeit und unterrichtsfreier Zeitraum. Eine offene Stunde öffnet sich
als Stundenbühne (so gebaut seit 2026-12-16, Q-74).

### FR-4.2 — Mac: Stundenbühne [MVP]

Am Mac zeigt die Stundenbühne eine Unterrichtsstunde groß: oben der Tag als Zeitstrahl mit der aktuellen Uhrzeit,
darunter Thema, Restzeit, das Material als Vorschaubilder in Reihenfolge (ein Klick öffnet es wie FR-5 und FR-6),
Hinweis und Hausaufgabe, und was danach kommt. Daneben steht, was zur Klasse gehört: Sitzplan (FR-22.5) und
Leistungsnachweise (FR-15.6). Bedienung für den Zweitbildschirm (Klassenbildschirm, Timer, Arbeitsform) zeigt sie erst,
wenn Q-68 sie für den Mac vorsieht. Geändert 2026-12-13 (Q-68): Ist ein Zweitbildschirm verbunden (FR-11.9), zeigt die
Stundenbühne seine Bedienung mit Vorschaubild, Klassenbildschirm, Material, Tafel, Dunkel, Timer und Arbeitsform.

### FR-4.3 — Mac: laufende Unterrichtsstunde in der Menüleiste [MVP]

Während einer Unterrichtsstunde zeigt die Uhr in der Menüleiste (FR-20.8) die Klasse und die Restzeit („9c · 23
Min.“); ihr Menü nennt die Stunde und was danach kommt und öffnet die Stundenbühne. Außerhalb des Unterrichts zeigt sie
wie bisher nur die Arbeitszeit; abschaltbar wie FR-20.8.

### FR-4.4 — iPad: Stundenbühne [MVP]

Am iPad zeigt eine geöffnete Unterrichtsstunde die Stundenbühne wie am Mac (FR-4.2): oben der Tag als Zeitstrahl,
darunter Thema, Restzeit, das Material als große Vorschaubilder in Reihenfolge, „Bereitlegen“ und was danach kommt.
Die Bedienung für den Zweitbildschirm (FR-11.5) liegt als Leiste darüber. Die Liste der Stunden bleibt erreichbar
(FR-4).
Ergänzt 2026-12-31 (UI-49): Die Tafel der Stunde öffnet mit einem Tipp, und Material lässt sich hier hinzufügen, ohne
zu „Vorbereiten“ zu wechseln.

Ergänzt 2026-12-29 (UI-35, delegiert): Unter dem Material steht am iPad „Letzte Stunde“ mit dem Material der vorigen
stattgefundenen Unterrichtsstunde derselben Klasse im selben Fach, höchstens 60 Tage zurück; ein Tipp öffnet die
damalige Zuordnung samt ihren Stiftnotizen. Hatte die vorige Stunde kein Material, fehlt der Abschnitt.

### FR-5 — Material mit einem Tipp öffnen [MVP]

Aus der Tagesansicht öffnet ein Tipp das Material in der App, mit der die Lehrkraft es bearbeitet
und präsentiert (z. B. PowerPoint), sodass sie darin wie gewohnt schreiben und zeichnen kann.

### FR-5.1 — Bei Microsoft 365: öffnen mit AutoSpeichern [MVP]

Liegt das Material in OneDrive und hat die Lehrkraft Microsoft 365, öffnet es als Cloud-Dokument mit
AutoSpeichern, sodass Notizen und Zeichnungen sofort in der Ablage landen.

### FR-6 — PDFs und Bilder selbst zeigen, mit Stift [MVP]

PDFs und Bilder zeigt das Produkt selbst an; die Lehrkraft kann darauf mit dem Stift schreiben und
zeichnen. So können auch Lehrkräfte ohne PowerPoint präsentieren und notieren.

### FR-6.1 — Stiftnotizen gelten je Unterrichtsstunde [MVP]

Eine Stiftnotiz gehört zur Zuordnung, nicht zur Datei: Wird dasselbe Material in einer anderen
Unterrichtsstunde gezeigt, beginnt es dort ohne Notizen. „In die nächste Stunde schieben“ (FR-3.3) und
das Weiterreichen bei Ausfall (FR-8) nehmen die Stiftnotizen mit; „Für <Klasse> übernehmen“ (FR-3.2)
nicht. Die Datei in der Ablage bleibt unverändert (Q-17, Q-20).

Geändert 2026-11-14 (ADR-0011): Die Stiftnotizen einer Unterrichtsstunde liegen neben dem Dokument in
der Ablage – als Notiz-Datei für Frontstage und als lesbares PDF „<Name> – Notizen <Klasse> <Datum>.pdf“,
damit sie auch außerhalb von Frontstage auffindbar sind. Das Original bleibt unverändert. Vom Nutzer:
„Notizen zu Dokumenten müssen neben dem eigentlichen Dokument liegen, sonst findet man es nie wieder.“

### FR-6.2 — Zweitbildschirm zeigt nur das Material [MVP]

Ist das Tablet mit dem Bildschirm im Klassenraum verbunden (z. B. per AirPlay mit einem Apple TV) und
das Produkt im Vordergrund, erhält dieser als Zweitbildschirm einen eigenen Inhalt: das in der Anzeige
des Produkts geöffnete PDF oder Bild samt Stiftnotizen, im Vollbild. Die Tagesansicht und alle
Bedienelemente bleiben auf dem Tablet und erscheinen nie auf dem Zweitbildschirm. Ohne verbundenen
Bildschirm ist das Produkt uneingeschränkt nutzbar. Vom Nutzer: „wichtig ist, dass die AirPlay-Funktion
funktioniert“, „die App zeigt was anderes wie das Smartboard“. Für Material, das in einer anderen App
öffnet (FR-5, z. B. PowerPoint), bestimmt diese App, was der Bildschirm zeigt (RISK-5).

Ergänzt 2026-11-13: Neben dem Material kann der Zweitbildschirm die Tafel (FR-12) zeigen; ist beides
nicht offen, zeigt er den Klassenbildschirm (FR-11).

### FR-6.3 — Lösung neben dem Blatt, nur für die Lehrkraft [MVP]

An ein PDF oder Bild lässt sich eine Lösung hängen – eine zweite Datei aus der Ablage, ohne Kopie (FR-3.4).
Liegt im Ordner des Blatts eine Datei mit demselben Namen und einem Lösungswort („Lösung“, „Loesung“, „Lsg“
u. ä.), schlägt das Produkt sie vor. Öffnet die Lehrkraft das Blatt in der Anzeige, sieht sie am Tablet links
das Blatt und rechts die Lösung (bei schmaler Breite übereinander); die Lösung blättert standardmäßig mit dem
Blatt mit, lässt sich davon lösen und ausblenden. Der Zweitbildschirm zeigt nur das Blatt, nie die Lösung
(FR-6.2). Wird das Tablet-Bild nur gespiegelt, blendet das Produkt die Lösung aus und warnt. Schieben und
Weiterreichen (FR-3.3, FR-8) und „Für <Klasse> übernehmen“ (FR-3.2) nehmen die Lösung mit. Kostenlos wie die
Anzeige (FR-13). Für Material in einer anderen App (FR-5) gibt es keine Lösung. Vom Nutzer: „die schüler sollen
ein dokument sehen, es gibt aber auch noch ein lösungs dokument, welches der lehrer gleichzeitig offen hat, so
eine art splitscreen.“

Geändert 2026-12-16 (Review-Behebung, delegiert): Das Lösungswort darf am Anfang oder am Ende des Dateinamens stehen;
beides wird geprüft, auch wenn der Name des Blatts selbst mit einem Lösungswort beginnt. Am Mac gilt der Schutz wie am
iPad: Bei Bildschirmspiegelung und ohne eigenen Zweitbildschirm sind Lösung und Sprechernotizen ausgeblendet. Ob die
Lehrkraft sie trotzdem einblenden darf, ist offen (Q-73).

### FR-6.4 — Präsentationen in der Anzeige zeigen [MVP]

Eine PowerPoint-Präsentation aus OneDrive öffnet per Tipp in der Anzeige (FR-6) statt in PowerPoint – mit Stift,
Zweitbildschirm (FR-6.2), Tafel und Klassenbildschirm wie ein PDF. Gezeigt wird immer der aktuelle Stand der Datei:
Hat sie sich geändert, holt die App eine neue Folien-Fassung; offline zeigt sie die zuletzt geholte mit ihrem Stand.
Ohne Microsoft-Konto, außerhalb von OneDrive, ohne Fassung und ohne Netz oder wenn die Umwandlung scheitert, öffnet
die Präsentation wie bisher in PowerPoint (FR-5, FR-5.1). Animationen, Übergänge und Videos gibt es in der Anzeige
nicht. Wunsch von Andreas (2026-11-30/12-01): „die pptx app ist müll“, Präsentationen werden „laufend weiter
verfeinert“, ein Export „nicht zielführend“. Siehe `docs/superpowers/specs/2026-12-01-praesentation-in-der-app-design.md`.

### FR-6.5 — Stiftnotizen bleiben bei ihrer Folie [MVP]

Stiftnotizen auf einer Präsentation gehören wie bei PDFs zur Unterrichtsstunde (FR-6.1) und hängen an der Folie,
nicht an der Seitenzahl: Fügt die Lehrkraft Folien ein oder sortiert um, bleiben sie bei ihrer Folie. Gibt es die Folie
nicht mehr, gehen sie nicht verloren; die Anzeige nennt ihre Zahl.

### FR-6.6 — Striche in die Präsentation übernehmen [MVP]

Auf Wunsch schreibt die App die Striche einer Folie oder aller Folien als PowerPoint-Freihand dauerhaft in die
Präsentation; danach sieht jede Klasse sie, in PowerPoint lassen sie sich verschieben oder löschen. Die App fügt nur
Freihand hinzu, ändert sonst nichts an der Datei und überschreibt keine Änderung, die inzwischen anderswo gemacht
wurde. Übernommene Striche verlassen die Stundennotiz. Wunsch von Andreas: „beides“ (je Stunde und dauerhaft).
Vor dem Übernehmen sagt die Bestätigung jedes Mal, dass die Präsentation in PowerPoint am Mac und an anderen Geräten
zuerst geschlossen sein soll, weil PowerPoint sonst womöglich eine Kopie anlegt. Erkennen kann die App eine offene
Sitzung nicht (Prüfnotiz `docs/research/2026-12-03-praesentation-offen-am-mac.md`); sie sperrt deshalb nichts nach
Vermutung, sondern sagt vor dem Schreiben, worauf es ankommt. Entscheidung von Andreas am 2026-12-12 (Variante „immer
warnen“).

Geändert 2026-12-29 (Andreas: „Stiftzeichnungen auf pptx direkt speichern und nicht erst auf Button anweisung“,
ADR-0026): Neue Striche speichert die App beim Schließen der Anzeige von selbst in die Präsentation. Beim ersten Mal
fragt sie einmal je Gerät und nennt dabei die Folgen, auch die Warnung vor der am Mac offenen Datei; danach fragt und
warnt sie nicht mehr. Gespeichert werden nur Folien, auf denen neu geschrieben wurde. Ohne Netz, bei gesperrter Datei
oder unklarer Zuordnung bleiben die Striche in der Stunde, die App nennt den Grund und versucht es erneut. Eine
Wiederholung fügt dieselbe Freihand nicht noch einmal an (Grenzfall in RISK-14). Wer nicht zustimmt oder das Speichern ausschaltet, übernimmt weiter von Hand.

### FR-6.7 — Sprechernotizen nur für die Lehrkraft [MVP]

Hat eine Folie Sprechernotizen, kann die Lehrkraft sie in der Anzeige neben der Folie einblenden – nie am
Zweitbildschirm und nie bei erkannter Bildschirmspiegelung (wie die Lösung, FR-6.3).

### FR-6.8 — Schrittweise aufdecken statt Animationen [Later]

Abdecken und schrittweises Aufdecken (FR-12.7) auch in der Anzeige von Präsentationen, als Ersatz für
Klick-Animationen.

### FR-7 — Unterrichtsfreie Tage [MVP]

Die Lehrkraft trägt Ferien und Feiertage ein; an diesen Tagen gibt es keine Unterrichtsstunden.
Bereits zugeordnetes Material bleibt erhalten und lässt sich auf eine andere Unterrichtsstunde
verschieben (Q-5).

Ergänzt 2026-12-16 (Review-Behebung, delegiert): „Zuordnen …“ bietet dabei die Unterrichtsstunden der nächsten
14 Tage ab dem gezeigten Tag an, nie vor heute.

### FR-7.1 — Ferien und Feiertage aus einem Ferienkalender übernehmen [MVP]

Statt von Hand: unterrichtsfreie Tage aus einem Ferienkalender übernehmen (Q-5).

Das Bundesland ist wählbar. Gesetzliche Feiertage werden je Bundesland berechnet (`PublicHoliday`, keine Übernahme
aus einer Quelle); nur in einzelnen Gemeinden geltende Feiertage (Augsburger Friedensfest, Mariä Himmelfahrt in Teilen
Bayerns, Fronleichnam in Teilen Sachsens und Thüringens) werden nicht geliefert. Quelle der Ferien offen (Q-62), siehe
`docs/research/ferien-quellen.md`.

**Geändert 2026-12-12 (ADR-0023, Andreas):** Die Lehrkraft wählt unter „Einrichten › Unterrichtsfrei“ Bundesland und
Schuljahr (laufendes oder nächstes, je 1. August bis 31. Juli) und übernimmt die Schulferien live aus der OpenHolidays
API, auf Wunsch zusammen mit den gesetzlichen Feiertagen (Montag bis Freitag, nicht in den Ferien). Vor dem Übernehmen
zeigt eine Vorschau, was dazukommt, was ersetzt wird und was schon von Hand eingetragen ist. Übernommene Zeiträume sind
gekennzeichnet (Herkunft „übernommen“). Erneutes Übernehmen ersetzt nur übernommene Zeiträume des gewählten Schuljahrs;
von Hand eingetragene bleiben immer unberührt. Ändert die Lehrkraft einen übernommenen Zeitraum von Hand, wird er zu
einem von Hand eingetragenen. Abgerufen wird nur auf Tipp; Bundesland und Schuljahr verlassen dabei das Gerät, keine
Personendaten. Fällt der Dienst aus oder liefert er keine Ferien, ändert sich nichts, und die Handeingabe nach FR-7
bleibt (RISK-20). Die Daten stehen unter der ODbL; die Namensnennung steht im Blatt, in der Hilfe und in der
Datenschutzerklärung. Wunsch der Lehrkraft: Termine nicht jedes Jahr eintippen, keine Tippfehler.

### FR-8 — Ausfall markieren und Material weiterreichen [MVP]

Die Lehrkraft markiert eine Unterrichtsstunde als Ausfall. Ihr Material lässt sich mit einem Tipp in
die nächste Unterrichtsstunde derselben Klasse verschieben (Q-5).

Ergänzt 2026-12-16 (Review-Behebung, delegiert): „Ausfall aufheben“ gibt es nur für von Hand markierte Ausfälle.

### FR-8.1 — Vorbereitung auf eine andere Stunde verschieben [MVP]

Die Lehrkraft verschiebt die ganze Vorbereitung einer Unterrichtsstunde auf eine andere, am Mac durch Ziehen der Karte im Wochenraster. Der Stundenplan
ändert sich dabei nicht. Vom Nutzer (Rückmeldung 7HJN6A6Z): „Stunden mit drag and drop verschieben.“ Einzelheiten delegiert, 2027-01-02:

- **Was mitgeht:** Dateien und Links in ihrer Reihenfolge, Lösung, Ausschnitte, Stiftnotizen, Stundenangaben und Tafelbilder. Ausfall und Jahresplan
  bleiben, wo sie sind.
- **Zielstunde schon vorbereitet:** Beide Vorbereitungen tauschen. Nichts wird überschrieben oder vermischt.
- **Andere Klasse oder anderes Fach:** erlaubt, die Lehrkraft hat das Ziel selbst gewählt. Der Hinweis danach nennt beide Stunden. Eine ausgefallene
  Zielstunde nimmt nichts an.
- **Rückgängig:** über den Hinweis, am Mac auch mit ⌘Z. Was seitdem dazukam oder geändert wurde, bleibt stehen.
- **Ohne Ziehen:** „Vorbereitung verschieben …“ im Kontextmenü, in den Einzelheiten der Stunde und für VoiceOver. Zur Wahl stehen die Stunden derselben
  Klasse von der Vorwoche bis vier Wochen danach und die übrigen Stunden der angezeigten Woche. Am iPad ist das der einzige Weg.

### FR-9 — Vertretungsstunde anlegen [MVP]

Die Lehrkraft legt eine Vertretungsstunde frei an (Datum, Stunde, Klasse, Fach) und kann ihr Material
zuordnen wie jeder anderen Unterrichtsstunde (Q-5).

### FR-10 — Unterrichtsstunden als Kalender-Abo [Later]

Die Lehrkraft kann ihre Unterrichtsstunden samt Material über einen Kalender-Link in einer
Kalender-App (z. B. iPhone, Outlook) sehen (Q-8). Die erste Version bietet keine Daten nach außen an.

### FR-11 — Klassenbildschirm als Ruhezustand des Zweitbildschirms [MVP]

Zeigt der Zweitbildschirm weder Material noch die Tafel, zeigt er immer den Klassenbildschirm: Klasse
und Fach der laufenden Unterrichtsstunde, die Uhrzeit und das Ende der Stunde. Er zeigt nichts, was
nicht für diese Klasse bestimmt ist – keine anderen Klassen, keine Dateinamen. Vom Nutzer: „wenn nichts
auf dem Smartboard angezeigt wird, zeigt unsere App immer einen für die Klasse bestimmten
Default-Screen“ (Q-21).

### FR-11.1 — Thema und Hinweis der Stunde [MVP]

Die Lehrkraft kann je Unterrichtsstunde ein Thema und einen Hinweis (z. B. „Bitte bereitlegen: Buch,
Heft“ oder die Hausaufgabe) eintragen – beim Vorbereiten oder im Unterricht. Der Klassenbildschirm
zeigt beides; leere Felder zeigt er nicht.

Geändert 2026-11-13 (Q-25): Der Hinweis besteht aus zwei Feldern, „Bereitlegen“ und „Hausaufgabe“;
wann der Klassenbildschirm welches zeigt, regelt FR-11.7.

### FR-11.2 — Timer für Arbeitsphasen [MVP]

Die Lehrkraft stellt am Tablet eine Dauer ein und startet, hält an oder beendet den Timer; der
Klassenbildschirm zeigt die Restzeit groß.

Ergänzt 2026-11-13 (Q-26): Der Timer läuft sichtbar weiter, auch während der Zweitbildschirm Material
oder die Tafel zeigt, und gibt am Ende ein sichtbares und hörbares Signal.
Ergänzt 2026-12-31: Ein laufender oder abgelaufener Timer lässt sich um eine Minute verlängern. Die Restzeit wächst mit dem
Bildschirm (UI-50).

### FR-11.3 — Arbeitsform anzeigen [MVP]

Die Lehrkraft wählt am Tablet die Arbeitsform – Einzelarbeit, Partnerarbeit oder Gruppenarbeit –, und
der Klassenbildschirm zeigt sie als Symbol mit Wort. Ohne Auswahl zeigt er keine.
Ergänzt 2026-12-31 (Rückmeldung zu 0.1.10): Das gilt auch in der Pause und vor der ersten Stunde.

### FR-11.4 — Zweitbildschirm dunkel schalten [MVP]

Die Lehrkraft kann den Zweitbildschirm mit einem Tipp dunkel schalten und wieder zurück; dunkel zeigt
er nichts.

### FR-11.5 — Am Tablet sehen und umschalten, was die Klasse sieht [MVP]

Das Tablet zeigt jederzeit ein Vorschaubild dessen, was der Zweitbildschirm gerade zeigt, und lässt
zwischen Klassenbildschirm, Material, Tafel und Dunkel umschalten. Der Bildschirm im Klassenraum nimmt
selbst keine Eingaben entgegen; bedient wird nur am Tablet.

### FR-11.6 — Verbindung erkennen und zum Verbinden hinführen [MVP]

Das Produkt erkennt sofort, wenn ein Bildschirm verbunden oder getrennt wird – per AirPlay oder per
Kabel –, und zeigt den Stand am Tablet an. Mit dem Verbinden erscheint der Klassenbildschirm ohne
weiteren Handgriff. Ist kein Bildschirm verbunden, führt „So verbinden“ in wenigen Schritten zur
Bildschirmsynchronisierung des Systems und nennt die Kabelverbindung als Weg, der ohne Handgriff und
ohne Schulnetz steht. Das Produkt startet die Verbindung nicht selbst – das lässt das System nicht zu
(Q-28). Geändert 2027-01-02: Ohne weiteren Handgriff gilt am Mac nur zur Unterrichtszeit (FR-11.11).

### FR-11.7 — Klassenbildschirm folgt dem Verlauf der Stunde [MVP]

Der Klassenbildschirm zeigt je nach Zeitpunkt Verschiedenes. Vor Beginn einer Unterrichtsstunde:
„Gleich:“ mit Klasse und Fach der nächsten Unterrichtsstunde des Tages und dem, was bereitzulegen ist
– ohne Countdown bis zum Beginn. Während der Stunde: wie FR-11, mit Thema und „Bereitlegen“. In den
letzten fünf Minuten: die Hausaufgabe groß. Kommt an diesem Tag keine Unterrichtsstunde mehr: nur
Uhrzeit und Datum. Ein Ausfall zählt dabei nicht als Unterrichtsstunde (Q-25).

### FR-11.8 — Regieansicht bei verbundenem Zweitbildschirm [MVP]

Ist ein Zweitbildschirm verbunden, zeigt das Tablet die geöffnete Unterrichtsstunde als Regieansicht: groß, was die
Klasse gerade sieht, mit Stift darauf, daneben Restzeit, Timer, Arbeitsform, Sitzplan und was danach kommt. Mit dem
Verbinden wechselt sie ohne Handgriff dorthin, beim Trennen zurück zur Stundenbühne (FR-4.4). Bei reiner
Bildschirmspiegelung gibt es keine Regieansicht.
Geändert 2026-12-13 (Q-69 mit Ja): Material und Tafel öffnen bei verbundenem Zweitbildschirm in der Regieansicht an der
Stelle des Live-Bilds statt bildschirmfüllend; dort wird mit dem Stift geschrieben, die Klasse sieht die Striche sofort.
Geändert 2026-12-31 (Rückmeldung zu 0.1.10, UI-49): Material und Tafel öffnen auch hier bildschirmfüllend, weil sich auf der
kleinen Fläche nicht schreiben ließ. Alle Funktionen für den Unterricht liegen als große Flächen offen da.
Geändert 2026-12-31 (Auftrag von Andreas, UI-51): Das Bild der Klasse ist wieder der größte Teil. Die laufende Stunde steht klein in
einer Zeile, die nächste entfällt, Material ist eine Liste zum Aufklappen. Wo geschrieben wird, sind alle Leisten anfangs zu.
Geändert 2026-12-31 (Variante C, gewählt von Andreas, UI-52): Tafel und Material öffnen im großen Bild der Klasse, das immer an derselben
Stelle steht; dort wird geschrieben. Darunter schalten vier Tasten um, eine Zeile trägt Timer, Sitzplan und Arbeitsform oder die Stifte.
Die anderen Bereiche sind ausgeblendet, „Heute“ führt hinaus und ein Tipp zurück. Offenes bleibt bei Gong und gezogenem Kabel stehen.

### FR-11.9 — Mac: Zweitbildschirm [MVP]

Ist am Mac ein zweiter Bildschirm angeschlossen oder per AirPlay als erweiterter Bildschirm verbunden, kann das Produkt
ihn als Zweitbildschirm bespielen wie am iPad: Klassenbildschirm (FR-11, FR-11.7), Material (FR-6.2), Tafel (FR-12),
Timer, Arbeitsform und Dunkel (FR-11.2 bis FR-11.4). Bedient wird aus der Stundenbühne (FR-4.2) mit Vorschaubild
(FR-11.5); auf dem Zweitbildschirm erscheint nie Bedienung. Bei Bildschirmspiegelung zeigt der Mac nur sein eigenes Bild.
Geändert 2026-12-13 (AirPlay als Hauptweg, Andreas: „im Grunde will ich AirPlay als Zweitbildschirm haben und diesen
bespielen“): Spiegelt der Mac per AirPlay, sagt die Stundenbühne das und führt mit „So verbinden“ zu „Als separaten
Bildschirm verwenden“; Kabel bleibt der Weg ohne Schulnetz (wie FR-11.6). Das Produkt startet AirPlay nicht selbst (Q-28).
Geändert 2027-01-02: Wann der Klassenbildschirm von selbst erscheint, regelt FR-11.11.

### FR-11.10 — Beim Wechsel zwischen Apps sieht die Klasse keine Bedienung [MVP]

Wechselt die Lehrkraft am iPad zu einer anderen App oder zurück, sieht die Klasse in der Zeit, in der das System das iPad
spiegelt, von Frontstage nur das, was der Zweitbildschirm zuletzt zeigte – nie „Heute“, Namen oder das Vorschaubild. Was
andere Apps und das System zeigen, kann das Produkt nicht verdecken.

### FR-11.11 — Mac: zweiter Bildschirm frei zum Arbeiten [MVP]

Am Mac erscheint der Klassenbildschirm von selbst nur zur Unterrichtszeit: ab 15 Minuten vor einer Unterrichtsstunde bis
10 Minuten nach ihrem Ende. Ausgefallene Stunden und Stunden ohne Uhrzeit zählen nicht. Sonst bleibt der zweite Bildschirm
frei, etwa an einer Dockingstation am Schreibtisch. In Einrichten wählt die Lehrkraft je Mac „Nur im Unterricht“ (Vorgabe),
„Immer“ oder „Nur auf Knopfdruck“. Von Hand zeigt und verbirgt sie ihn jederzeit, auch ohne geöffnete Unterrichtsstunde;
das gilt, bis die Einstellung von selbst dasselbe ergäbe oder der Bildschirm getrennt wird. Sieht die Klasse gerade
Material, Tafel oder Sitzplan, endet die Anzeige nicht von selbst. Anlass (Andreas, 2027-01-02): An der Dockingstation
belegte der Klassenbildschirm den zweiten Monitor auch außerhalb des Unterrichts.

### FR-12 — Tafel [MVP]

Aus der Tagesansicht öffnet ein Tipp die Tafel: eine leere Seite, auf die die Lehrkraft mit dem Stift
schreibt und zeichnet, mit Radierer und einigen Farben. Der Zweitbildschirm zeigt die Tafel ohne
Bedienelemente. Vom Nutzer: „dass man in der App was auf die Tafel schreiben kann ohne großen Aufwand“.
Die Tafel funktioniert auch ohne verbundenen Bildschirm.
Ergänzt 2026-12-31 (UI-49): In der Tagesansicht zeigt die Kachel der Tafel das gespeicherte Tafelbild.
Ergänzt 2026-12-31 (UI-51): Am Tablet füllt die Tafel beim Öffnen den Bildschirm; Seiten- und Smartboard-Leiste holt ein Knopf.
Geändert 2026-12-31 (UI-52): Bei verbundenem Zweitbildschirm steht sie im Bild der Regieansicht, mit Stiften, Radierer und „Zurück“ darunter.

### FR-12.1 — Seiten und Hintergründe [MVP]

Die Tafel hat mehrere Seiten, zwischen denen die Lehrkraft blättert und die sie hinzufügt. Jede Seite
hat einen Hintergrund: leer, liniert oder kariert.

### FR-12.2 — Das Tafelbild gehört zur Unterrichtsstunde und bleibt [MVP]

Was auf die Tafel geschrieben wird, gehört als Tafelbild zur Unterrichtsstunde, in der es entstand,
und bleibt nach der Stunde erhalten, bis die Lehrkraft es löscht (Q-23).

### FR-12.3 — Letztes Tafelbild der Klasse aufrufen [MVP]

In einer Unterrichtsstunde lässt sich das Tafelbild der vorigen Unterrichtsstunde derselben Klasse im
selben Fach aufrufen und zeigen.

### FR-12.4 — Tafelbild als PDF sichern [MVP]

Die Lehrkraft kann ein Tafelbild als PDF sichern oder weitergeben; wohin, wählt sie dabei selbst. Das
Tafelbild im Produkt bleibt davon unberührt.

### FR-12.5 — Kamera des Tablets als Dokumentenkamera [MVP]

Die Tafel kann das Livebild der Tablet-Kamera zeigen – ein Heft, eine Buchseite, einen Versuch –, auch
auf dem Zweitbildschirm. „Standbild“ friert das Bild als Hintergrund einer neuen Tafelseite ein, auf
die die Lehrkraft schreiben kann (Q-24).

### FR-12.6 — Tafelhintergrund aus der Ablage oder dem Material [MVP]

Als Hintergrund einer neuen Tafelseite lässt sich eine Seite aus dem Material der Unterrichtsstunde
oder eine Datei aus der Ablage wählen – ganz oder als vergrößerter Ausschnitt. Die Datei in der Ablage
bleibt unverändert (Q-24).

### FR-12.7 — Abdecken und Aufdecken [MVP]

Die Lehrkraft kann einen Teil der Tafelseite für die Klasse verdecken und schrittweise freigeben. Am
Tablet sieht sie das Verdeckte weiterhin (Q-24).

### FR-13 — Kern kostenlos, Smartboard und Tafel per Abo oder Einmalkauf [MVP]

Das Produkt ist kostenlos zu laden. Kostenlos und unbefristet nutzbar ist der Kern: Stundenplan (FR-1,
FR-1.1, FR-2, FR-2.2, FR-7 bis FR-9), Vorbereiten (FR-3 bis FR-3.4), Tagesansicht (FR-4), Öffnen und
Anzeigen von Material (FR-5, FR-5.1, FR-6, FR-6.1) sowie der Zweitbildschirm mit Material (FR-6.2) und
das Erkennen der Verbindung (FR-11.6). Ein einmaliger Kauf schaltet auf allen Geräten derselben
Apple-ID dauerhaft frei: Klassenbildschirm mit seinen Unterpunkten (FR-11, FR-11.1 bis FR-11.5,
FR-11.7) und Tafel mit ihren Unterpunkten (FR-12 bis FR-12.7). Es gibt kein Abo. Vom Nutzer:
Vorschlag am 2026-11-13 angenommen (Q-9).

Geändert 2026-11-13: Kostenlos sind zusätzlich das Eintragen und Anzeigen von Thema, Bereitlegen und
Hausaufgabe in Tagesansicht und Vorbereiten (FR-11.1) sowie „Dunkel“ (FR-11.4). Zum Kauf gehören die
Anzeige des Klassenbildschirms auf dem Zweitbildschirm (FR-11, FR-11.7, samt Thema und Hinweisen dort),
Timer (FR-11.2), Arbeitsform (FR-11.3) und die Tafel (FR-12 bis FR-12.7). Ohne Kauf zeigt der
Zweitbildschirm im Ruhezustand eine neutrale Fläche.
Ergänzt 2026-12-31 (UI-51): Was nicht freigeschaltet ist, bleibt am iPad sichtbar, aber klein und mit einem Schloss. Gilt auch in der Regieansicht nach UI-52.

Geändert 2026-11-15: Zum Kauf gehören zusätzlich die Anpassung des Erscheinungsbilds außerhalb des Standards
(FR-16): andere Grundtöne, eine eigene Akzentfarbe (FR-16.1) und Hell/Dunkel unabhängig vom iPad (FR-16.2).
Kostenlos bleibt der Standard; Hell/Dunkel wie das System gilt immer.

Geändert 2026-11-16: Hilfe, Hilfecenter, Kurz-Tipps und Rückmeldung (FR-17 bis FR-17.5) gehören immer zum
kostenlosen Teil – auch die Hilfeartikel zu bezahlten Funktionen sind ohne Kauf lesbar.

Geändert 2026-11-22: Die Lösung neben dem Blatt (FR-6.3) gehört als Teil der Anzeige zum kostenlosen Kern.

Geändert 2026-12-12: Der Notenschlüssel (FR-21 bis FR-21.4) gehört zum kostenlosen Kern.

Geändert 2026-12-12: Klassenliste und Sitzplan (FR-22 bis FR-22.5, FR-22.7) sind kostenlos; das Zeigen auf dem
Zweitbildschirm (FR-22.6) gehört zum Einmalkauf.

Geändert 2026-12-30: Videos mit Ausschnitten (FR-25, FR-25.1), YouTube und Videolinks (FR-26), Websites (FR-27) und „Zeigen“
(FR-28) gehören zum kostenlosen Kern (Entscheidung von Andreas; für YouTube verlangen es auch dessen Regeln).
Ergänzt 2027-01-02 (FR-26 gebaut): Auf dem Weg zum YouTube-Video fragt die App den Kauf nirgends ab. Zum Kauf gehört nur der Timer, der am Smartboard
unter dem Video steht (FR-11.2); ohne Kauf fehlt er, das Video läuft trotzdem.

Geändert 2026-12-12: Eine Fassung aus TestFlight schaltet alles ohne Kauf frei, damit Testende jede Funktion
prüfen können. Erkannt wird sie an der vom App Store signierten App-Transaktion aus der Sandbox; die Fassung aus
dem App Store ist davon nicht betroffen. Den Kaufablauf selbst prüft der StoreKit-Test in Xcode.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): „Käufe wiederherstellen“ sagt, was herauskam (freigeschaltet oder kein
Kauf gefunden), bei einem Fehler mit dem nächsten Schritt.

Geändert 2027-01-01 (ADR-0035, Entscheidung von Andreas): Die bezahlten Funktionen gibt es als Jahresabo (11,99 €), als Monatsabo (1,99 €)
oder als Einmalkauf (29,99 €); alle drei schalten dasselbe frei. „Es gibt kein Abo“ oben gilt nicht mehr, und wo dieses Dokument
„Einmalkauf“ als Bedingung nennt, genügt auch ein Abo. Nach dem Ende eines Abos sind die bezahlten Funktionen gesperrt, die Daten bleiben
erhalten; gesperrt wird nie, während etwas am Zweitbildschirm gezeigt wird oder die Tafel offen ist, höchstens aber zwölf Stunden länger. Das
Kaufangebot nennt Preis, Zeitraum und Verlängerung und ist auch unter „Einrichten › Kauf“ erreichbar; dort führt „Abo verwalten“ zu Apple.

### FR-13.1 — Schulmanager-Import ohne Bezahlung und ohne Gewähr [Later]

Der Import aus Schulmanager Online (FR-2, FR-2.2) gehört immer zum kostenlosen Teil und wird in der
App als inoffizielle Anbindung ohne Gewähr bezeichnet, solange es keine Vereinbarung mit dem Anbieter
gibt (RISK-1).

Geändert 2026-11-20: von [MVP] auf [Later], folgt FR-2 (ADR-0016).

### FR-13.2 — Schulversion für den Sammelkauf [Later]

Für Schulen, die für ihr Kollegium kaufen, eine eigene, bezahlte Fassung mit allen Funktionen ohne
In-App-Kauf, die über Apple School Manager verteilt werden kann (RISK-7). Erst, wenn Schulen danach
fragen.

**Geändert 2027-01-01 (Entwurf von Andreas abgenommen, ADR-0033 `proposed`, Q-114):** Der Absatz oben ist überholt und bleibt stehen. Die Schule
bestellt beim Betreiber, zahlt per Rechnung (FR-18.8) und bekommt eine Schullizenz über eine Zahl von Zugangscodes. Ihre Lehrkräfte nutzen die
eigene App „Frontstage Schule“ (FR-13.5); die Schule verwaltet die Codes im Schulportal (FR-13.3) und gibt Funktionen frei (FR-13.4). Der
Kauf für einzelne Lehrkräfte (FR-13) bleibt davon unberührt. Gebaut wird erst nach der Antwort von Apple.
Verworfen: Codefeld in der heutigen App (widerspricht
Apples Richtlinie 3.1.1 und gefährdet sie); bezahlte Fassung über Apple School Manager (keine eigene Rechnung, kein Deaktivieren durch die Schule).

### FR-13.3 — Schulportal [Later]

Die Schule verwaltet ihre Zugangscodes auf einer eigenen Seite: erzeugen bis zur Zahl der Schullizenz, bezeichnen, sperren, entsperren und
ersetzen. Gesperrte Codes geben ihren Platz frei; Entsperren braucht einen freien Platz. Ersetzen sperrt den alten Code, erzeugt einen neuen
und setzt damit alle Geräte zurück. Unter die Zahl der vergebenen Codes lässt sich die Lizenz nicht verringern: erst sperren, dann verringern.
Je Code gibt es einen druckbaren Zettel mit Anleitung und QR-Code zur Schul-App. Eine Bezeichnung ist freiwillig; am Feld steht, dass ein Kürzel
genügt und kein Name nötig ist. Auf dem Zettel steht auch, dass ein privates Abo nicht von selbst endet und bei Apple zu kündigen ist; in der
Schul-App steht das nicht (ADR-0033). Die Schule sieht, ob ein Code benutzt ist und auf wie vielen Geräten, aber keine Zeitpunkte, Gerätenamen oder
Nutzung. Rechnungen stehen dort nicht, weil oft der Schulträger zahlt.

Zugang bekommt eine Person per Einladung des Betreibers an ihre E-Mail-Adresse, sobald das Datum des Vertrags zur Auftragsverarbeitung eingetragen
ist (Q-117); mehrere Zugänge je Schule sind möglich. Der Link gilt sieben Tage und einmal, darüber setzt die Person ihr Passwort. Ist es
vergessen, bekommt sie einen neuen Link per E-Mail; ohne eingerichteten Versand erzeugt ihn der Betreiber zum Kopieren. Hat der Betreiber die Schule
gesperrt (FR-18.5), ist das Portal nur noch lesbar. Nach Vertragsende werden Codes, Bezeichnungen, Geräteeinträge und Zugänge nach 90 Tagen
gelöscht.

### FR-13.4 — Funktionen freigeben [Later]

Im Schulportal schaltet die Schule Funktionen für alle ihre Zugangscodes ein und aus: Klassenliste und Sitzplan (FR-22 samt Unterpunkten, anfangs
aus), YouTube, Videolinks und Websites (FR-26, FR-27, anfangs an). Beim Einschalten der Klassenliste bestätigt sie, dass die Nutzung bei ihr
genehmigt ist; Datum und Zugang werden festgehalten. Nicht Freigegebenes bleibt sichtbar, mit Schloss und „Von deiner Schule nicht
freigegeben“. Abschalten löscht nichts: Vorhandene Listen sind nicht mehr zu sehen, lassen sich aber löschen. Eine Änderung wirkt beim nächsten
Kontakt der App, nie während etwas gezeigt wird. Nach Sperre oder Lizenzende gilt die zuletzt bekannte Freigabe weiter. Der
Betreiber sieht die Freigaben, ändert sie aber nicht. Sie gelten nur in der Schul-App.
Vom Nutzer: „schulen sollen funktionen wie klassenliste freischalten können in ihrer admin seite“.

### FR-13.5 — Schul-App „Frontstage Schule“ [Later]

Eine eigene App mit denselben Funktionen, ohne Kauf und ohne Hinweis auf andere Kaufwege. Beim ersten Start gibt die Lehrkraft ihren Zugangscode
ein oder scannt ihn, auch am iPhone; sonst geht es nicht weiter. Auch ein gesperrter oder abgelaufener Code öffnet die App, dann nur mit dem
kostenlosen Kern (FR-13) und ohne Geräteplatz; so kommt nach einer Neuinstallation niemand um seine Daten. Ein Code gilt für bis zu fünf Geräte.
Die Lehrkraft kann ein Gerät in der App abmelden; „Ersetzen“ im Schulportal setzt alle zurück.

Eine Bestätigung des Dienstes gilt 30 Tage ohne Netz; die App erneuert sie höchstens einmal am Tag. Eine Sperre wirkt beim nächsten Kontakt,
spätestens nach 30 Tagen. Läuft die Bestätigung ab oder kommt eine Sperre an, während etwas am Zweitbildschirm gezeigt wird, wirkt das erst nach dem
Beenden. Nach dem Lizenzende bleiben die bezahlten Funktionen 30 Tage mit Hinweis an, und keine Bestätigung gilt länger als bis zum Ende dieses
Nachlaufs; sperrt der Betreiber die Schule, entfällt er. Danach läuft der kostenlose Kern weiter, und alle Daten bleiben. Statt des
Kaufangebots steht dort: „Nicht freigeschaltet. Wende dich an deine Schule.“

An den Dienst gehen nur Code, zufällige Gerätekennung und Geräteart (NFR-2). Wer die Schule verlässt, findet seine Daten in der privaten App, sofern
das Apple- oder Microsoft-Konto ihm gehört. Wie die Fassung für den Mac vertrieben wird, ist offen (Q-115).

### FR-14 — Datenort wählbar: iCloud oder OneDrive [MVP]

**Geändert 2026-11-14 (ADR-0012 löst ADR-0010 ab):** Datenort ist iCloud oder OneDrive – direkt über
Microsoft Graph nach der Microsoft-Anmeldung, im Ordner der App in OneDrive (Datenordner). Ein
beliebiger Ordner der Ablage (Nextcloud, Google Drive, iCloud Drive über die Dateien-App) wird aktuell
nicht angeboten. Vom Nutzer: „Nextcloud will ich aktuell nicht anbieten, sondern OneDrive nativ.“ Der
übrige Inhalt gilt weiter. Ursprünglicher Wortlaut (überholt, bleibt stehen):

Die Lehrkraft wählt beim Einrichten, wo die App-Daten (Stundenplan, Abweichungen, Zuordnungen,
Stiftnotizen, Stundenangaben, Tafelbilder) zwischen ihren Geräten abgeglichen werden: in iCloud oder
in einem Ordner ihrer Ablage (z. B. OneDrive, Google Drive, Schul-Nextcloud, iCloud Drive). Mit beiden
Datenorten funktionieren Vorbereiten am Mac und Unterrichten am iPad gleich. Ein späterer Wechsel des
Datenorts nimmt alle Daten mit. Die App schreibt dabei nur in diesen Datenordner, nie in Material
(FR-3.4). Vom Nutzer: „Nicht jeder nutzt iCloud, daher soll es auswählbar sein“ (ADR-0010).

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Der Wechsel auf iCloud gelingt auch, wenn der letzte Abgleich mit
OneDrive gescheitert ist oder Änderungen noch ausstehen; die App sagt dann, dass nicht alle Änderungen OneDrive erreicht
haben. Was ein Wechsel des Datenorts an
Gelöschtem zurückbringen kann, ist offen (Q-78, Q-79).

Ergänzt 2026-12-30 (Rückmeldung einer Testerin oder eines Testers): Wer OneDrive als Datenort wählt, stimmt bei Microsoft
genau einmal zu. Bis v0.1.9 fragte die App zweimal direkt hintereinander, und die zweite Frage scheiterte oft.

### FR-14.1 — Geräte per QR-Code koppeln [MVP]

Auf dem ersten Gerät (Mac oder iPad) zeigt Einrichten einen QR-Code. Das zweite Gerät scannt ihn mit der
Kamera und übernimmt Datenort und Datenordner, sodass beide Geräte denselben Datenort nutzen, ohne ihn
von Hand zu wählen. Bei OneDrive meldet sich die Lehrkraft am zweiten Gerät mit demselben
Microsoft-Konto an; die App prüft, dass sie denselben Datenordner erreicht. Funktioniert ohne jeden
Server. Hat ein Gerät keine Kamera, zeigt es den QR-Code, und das andere scannt; von Hand wählen bleibt
immer möglich. Vom Nutzer: „ohne Server und QR-Code zum Koppeln“. Verworfen: eigener Server mit
Konto – widerspricht NFR-2.

### FR-15 — Jahresplanung je Fach und Jahrgang [MVP]

Die Lehrkraft plant ein Schuljahr oder Halbjahr vor: in welcher Unterrichtswoche welches Thema behandelt
wird und wann Tests und Klassenarbeiten geschrieben werden, mit Notizen. Ein Jahresplan gilt für ein Fach,
einen Jahrgang und ein Schuljahr (z. B. Englisch, Jahrgang 8, 2026/27) und wird so gespeichert; alle
Klassen dieses Jahrgangs (8a, 8b) folgen ihm, Abweichungen einzelner Klassen stehen als Notiz darin
(ADR-0013). Den Jahrgang einer Klasse leitet das Produkt aus den Ziffern ihres Namens ab („8b“ → 8,
„Q11“ → 11); hat der Name keine Ziffern („EF“), setzt ihn die Lehrkraft von Hand. Jahrespläne werden wie
alle App-Daten über den Datenort abgeglichen (FR-14). Vom Nutzer (2026-11-14): „dass der Lehrer das
Schuljahr/Halbjahr für eine Klasse vorplanen kann. Vorplanen heißt, in welcher Woche welches Thema
behandelt wird, wo Tests und Klassenarbeiten geschrieben werden. Das kann der Lehrer pro Fach und
Jahrgang abspeichern. Notizen machen usw.“ Verworfen: ein Jahresplan je Klasse – feiner, aber doppelte
Arbeit für Parallelklassen und kein Vergleich über die Jahre, weil Klassennamen jedes Jahr wechseln.

### FR-15.1 — Schuljahr und Halbjahre [MVP]

Die Lehrkraft legt in Einrichten je Schuljahr den ersten Schultag, den ersten Tag des zweiten Halbjahrs und
den letzten Schultag fest. Ferien und Feiertage kommen aus den unterrichtsfreien Tagen (FR-7). Der
Jahresplan zeigt nur Unterrichtswochen – Kalenderwochen mit mindestens einem Unterrichtstag (Montag bis
Freitag, nicht unterrichtsfrei) –, gezählt ab Beginn des Schuljahrs und je dem ersten oder zweiten
Halbjahr zugeordnet; eine Woche gehört zum Halbjahr ihres ersten Unterrichtstags.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Ein Schuljahr zu entfernen fragt nach und meldet, wenn es nicht
gelingt.

### FR-15.2 — Planwochen mit Thema, Leistungsnachweisen und Notizen [MVP]

Je Unterrichtswoche trägt die Lehrkraft ein Thema, beliebig viele Leistungsnachweise (Art Test oder
Klassenarbeit, Titel, wahlweise ein Tag dieser Woche) und freie Notizen ein; dazu eine Notiz zum ganzen
Jahresplan. Die Wochen erscheinen nach Halbjahren getrennt. Ändern sich die Daten des Schuljahrs oder die
unterrichtsfreien Tage so, dass eine Woche mit Einträgen keine Unterrichtswoche mehr ist, gehen die
Einträge nicht verloren, sondern stehen am Ende unter „nicht zugeordnet“ und lassen sich einer Woche
zuweisen.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Einen Leistungsnachweis zu entfernen fragt nach und nennt einen
vorhandenen Notenschlüssel. Ein Titel wird beim Verlassen des Felds, mit der Eingabetaste und beim Schließen
gesichert, nicht bei jedem Tastendruck. Einen ganzen Jahresplan zu löschen ist offen (Q-84).

### FR-15.3 — Rückblick auf frühere Schuljahre [MVP]

Zu einem Jahresplan zeigt das Produkt die Jahrespläne früherer Schuljahre für dasselbe Fach und denselben
Jahrgang – auf einen Blick als Liste und nebeneinander, Woche für Woche ab Beginn des Schuljahrs, nur zum
Lesen. Vom Nutzer: „schnellen Überblick darüber haben, was er für das Fach und die Klassenstufe in den
letzten Jahren gemacht hat“.

### FR-15.4 — Vorjahresplan übernehmen [MVP]

„Vorjahresplan übernehmen“ kopiert Themen, Leistungsnachweise und Notizen eines früheren Jahresplans in
den Jahresplan des neuen Schuljahrs: Woche 1 in Woche 1, Woche 2 in Woche 2 usw., gezählt ab Beginn des
Schuljahrs. Ein Leistungsnachweis mit Tag landet am selben Wochentag der Zielwoche; ist der dort
unterrichtsfrei, bleibt er ohne Tag in der Woche. Was keine Zielwoche findet (das neue Schuljahr hat
weniger Unterrichtswochen) oder auf eine Woche mit eigenem Thema bzw. eigenen Notizen träfe, steht am Ende
unter „nicht zugeordnet“. Vorhandene Einträge werden nie überschrieben; der frühere Jahresplan bleibt
unverändert.

### FR-15.5 — Wochenthema in Vorbereiten als Stundenthema vorschlagen [MVP]

Vorbereiten zeigt zu einer Unterrichtsstunde das Thema der Planwoche aus dem Jahresplan ihres Fachs und
des Jahrgangs ihrer Klasse und bietet es mit einem Tipp als Thema der Stunde an (FR-11.1). Übernommen
wird nur auf Tipp; ein schon eingetragenes Thema bleibt, bis die Lehrkraft es ersetzt.

### FR-15.6 — Leistungsnachweise in Tagesansicht und Vorbereiten [MVP]

Ein Leistungsnachweis erscheint als Hinweis an den Unterrichtsstunden der Klassen seines Jahrgangs im
Fach des Jahresplans – mit Tag an diesem Tag, ohne Tag an jeder dieser Unterrichtsstunden der Woche
(„diese Woche“). Vorbereiten zeigt die Leistungsnachweise zusätzlich bei der Woche. Ausfälle tragen keinen
Hinweis.

### FR-16 — Erscheinungsbild anpassbar [MVP]

Die Lehrkraft stellt in Einrichten das Erscheinungsbild der App ein: den Grundton (warm, System, kühl, Petrol),
die Akzentfarbe und Hell/Dunkel. Voreingestellt ist der Standard aus DESIGN.md (warmer Grundton, Standardakzent,
Hell/Dunkel wie das System). Die Einstellung gilt auf allen Geräten der Lehrkraft (Datenort, FR-14). Der
Zweitbildschirm mit Material und Klassenbildschirm folgt ihr nicht; was die Klasse sieht, bleibt eine eigene
Gestaltungsfrage (Q-37). Vom Nutzer am 2026-11-15: „Theme sollte anpassbar sein“; Umfang Grundton, Akzentfarbe,
Hell/Dunkel in der App; freie Farbwahl; Standard frei, Rest im Kauf.

### FR-16.1 — Freie Akzentfarbe mit Kontrastschutz [MVP]

Die Akzentfarbe ist mit dem Farbwähler des Systems frei wählbar. Die App prüft sie gegen den gewählten Grundton,
hell und dunkel: Text in Akzentfarbe auf seiner Tönung braucht mindestens 4,5:1, Symbole mindestens 3:1. Reicht
eine Farbe nicht, verschiebt die App ihre Helligkeit je Modus, bis der Kontrast reicht, und zeigt die so
angepasste Farbe in der Vorschau; die Lehrkraft sieht also immer, was tatsächlich erscheint. Signalfarben
(Ausfall, Warnung, „jetzt, gezeigt“) sind nicht wählbar und bleiben fest.

### FR-16.2 — Hell/Dunkel unabhängig vom iPad [MVP]

Die App kann hell, dunkel oder wie das System erscheinen, unabhängig von der Einstellung des Geräts.

### FR-17 — In-App-Hilfe und Rückmeldung [MVP]

Die App erklärt sich selbst: Zu jedem Bildschirm und jedem schwierigen Bereich gibt es einen Hilfeartikel auf
Deutsch, der in der App liegt und ohne Netz lesbar ist. Aus der Hilfe heraus kann die Lehrkraft den Entwicklern
eine Idee oder einen Hinweis schicken, mit Bildschirmfotos, auf die sie zeichnen kann. Hilfe und Rückmeldung
sind kostenlos, auch für bezahlte Funktionen (FR-13), und brauchen keinen Server des Produkts (NFR-2,
ADR-0014). Geändert 2026-11-16 (ADR-0015): Rückmeldungen gehen bevorzugt an den Rückmeldedienst der Entwickler
(FR-18); die Hilfe bleibt vollständig in der App. Vom Nutzer am 2026-11-16: „implementiere eine in app hilfe. viele hilfe buttons und eine
rückmeldungsmöglichkeit mit idee und hinweise. möglichkeit screenshots mit zeichnung“.

### FR-17.1 — Hilfeknöpfe an jedem Hauptbildschirm und jedem schwierigen Bereich [MVP]

Heute, Vorbereiten, Jahresplan und Einrichten tragen je einen Hilfeknopf (Fragezeichen); dazu jeder Bereich,
der erfahrungsgemäß Fragen aufwirft: Datenort, Koppeln, Ablage und Ordner freigeben, Stundenplan-Quelle
(Schulmanager), Stundenplan, Zeitraster, Ferien und Feiertage, Schuljahr, Erscheinungsbild, Tafel, Anzeige von
PDF und Bild mit Stift, Smartboard verbinden, Klassenbildschirm und Kauf. Ein Hilfeknopf öffnet den Artikel
genau zu diesem Bereich, mit verwandten Themen und „Rückmeldung geben“. VoiceOver nennt ihn „Hilfe zu
<Thema>“; die Artikel folgen der Textgröße des Systems.

Ergänzt 2026-12-16: Solange nur „von Hand“ angeboten wird (ADR-0016), gibt es den Eintrag „Stundenplan-Quelle“ und
seinen Hilfeknopf nicht.

### FR-17.2 — Hilfecenter: alle Artikel, durchsuchbar, ohne Netz [MVP]

In Einrichten › Hilfe und Rückmeldung stehen alle Hilfeartikel nach Bereichen geordnet, mit einer Suche über
Titel, Stichwörter und Text; die Suche findet auch ohne Umlaute („ubernehmen“ findet „übernehmen“) und
ohne Groß-/Kleinschreibung. Am Mac öffnet das Menü „Hilfe“ das Hilfecenter (⌘?) und bietet „Rückmeldung
geben …“; am iPad gilt dasselbe mit Tastatur.

### FR-17.3 — Rückmeldung: Idee oder Hinweis, per E-Mail [MVP]

Die Lehrkraft wählt „Idee“ oder „Hinweis“ (etwas klappt nicht oder ist unklar), schreibt einen Text und
schickt ihn über das Mail-Programm des Systems an die Adresse der Entwickler; sie sieht die Mail vor dem
Senden vollständig. Wahlweise hängt sie Geräteangaben an (App-Version, System, Gerätemodell, Art des
Datenorts, Erscheinungsbild, Kaufstand) – voreingestellt aus, nie mit Gerätenamen, Klassen, Dateinamen oder
anderen Inhalten. Ein angefangener Entwurf bleibt auf dem Gerät, bis er gesendet oder verworfen ist; er
wird nicht abgeglichen. Ist kein Mail-Konto eingerichtet, teilt sie die Rückmeldung über den Teilen-Dialog
oder kopiert den Text. Die Mail geht vom Mail-Konto der Lehrkraft aus, nicht über einen Server des Produkts
(NFR-2, ADR-0014).

Geändert 2026-11-16 (ADR-0015 ergänzt ADR-0014): Ist ein Rückmeldedienst hinterlegt (Build-Einstellung
`FEEDBACK_URL`), lädt die App Art, Text, Hilfethema, Bildschirmfotos und – nur wenn eingeschaltet – Geräteangaben
dorthin hoch, mit Fortschritt und erneutem Versuch. Vor dem ersten Senden zeigt sie einmal, was gesendet wird, wohin
und wie lange es aufbewahrt wird (FR-18.2), und verlinkt die Datenschutzseite (FR-19.1); erst nach Zustimmung wird
gesendet. Ist kein Dienst hinterlegt oder ist er nicht erreichbar, bleibt der Weg über Mail, Teilen und Kopieren wie
oben. Der Entwurf bleibt bis zum erfolgreichen Senden auf dem Gerät. Vom Nutzer: „ist es möglich diese funktion in
einen container auszulagern?“

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Wird ein Entwurf nach einem Sendeversuch geändert, sendet die App ihn
als neue Rückmeldung. Kostet: War der erste Versuch doch angekommen, liegen zwei Einträge beim Dienst. Verworfen: der
Dienst überschreibt den vorhandenen Eintrag (Vertragsänderung). Scheitert das Hochladen, steht das im Formular, ohne
zusätzlichen Dialog. Ein vorhandener Entwurf ohne Hilfethema übernimmt das Thema des neuen Aufrufs, seine Art bleibt.

### FR-17.4 — Bildschirmfotos mit Zeichnung [MVP]

Beim Start einer Rückmeldung nimmt die App das aktuelle Fenster auf – ohne das Hilfe- oder
Rückmeldungsfenster – und bietet es als erstes Bildschirmfoto an; beigelegt wird es erst auf ihren Tipp
(„Beilegen“), sonst nicht. Weitere
Bilder kommen aus der Mediathek, höchstens fünf insgesamt. Auf jedes Bild kann sie zeichnen (Stift, Marker,
Radierer) und Stellen schwärzen; Geschwärztes ist im gesendeten Bild vollständig verdeckt. Ein Hinweis
erinnert daran, dass Bildschirmfotos Klassen-, Datei- und Personennamen zeigen können (RISK-11). Der
Zweitbildschirm wird nie aufgenommen.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Die Vorschau zeigt Zeichnung und Schwärzung. Lässt sich ein Bild nicht
zusammensetzen, sind Senden und Teilen gesperrt, mit Hinweis; kein Bild fällt still weg.

### FR-17.5 — Kurz-Tipps beim ersten Gebrauch [MVP]

Wenige Kurz-Tipps erklären beim ersten Öffnen eines Bildschirms das Wichtigste (z. B. dass die laufende
Stunde schon gewählt ist) und erscheinen nach dem Schließen nicht wieder. Im Hilfecenter lassen sie sich
abschalten und zurücksetzen; zurückgesetzte Tipps erscheinen ab dem nächsten Start der App erneut.

### FR-18 — Rückmeldedienst [MVP]

Ein Dienst der Entwickler nimmt Rückmeldungen aus der App entgegen und bewahrt sie auf (ADR-0015). Er prüft jede
Rückmeldung: Art, Text bis 10 000 Zeichen, höchstens fünf Bilder (PNG oder JPEG, je bis 8 MB, zusammen bis 25 MB),
ein gemeinsamer App-Schlüssel als einfache Sperre gegen Fremdeinsendungen und eine Begrenzung je Absenderadresse gegen
Überflutung. IP-Adressen speichert er nicht dauerhaft. Er läuft als ein Container beim Betreiber, hinter dessen
Reverse-Proxy mit TLS. Vom Nutzer am 2026-11-16: „ist es möglich diese funktion in einen container auszulagern? dann
eine admin page und landing page dazu zu bauen“.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Je Bild höchstens 16 Mio. Bildpunkte. „Je Absenderadresse“ heißt je
IPv4-Adresse oder IPv6-/64-Präfix. Zusätzlich nimmt der Dienst über alle Absender höchstens 200 Rückmeldungen je Stunde
an; gezählt wird nur Gespeichertes, eine Ablehnung an dieser Grenze verbraucht kein Kontingent des Absenders.

### FR-18.1 — Verwaltungsseite [MVP]

Die Entwickler melden sich mit einem Passwort an und sehen alle Rückmeldungen als Liste, filterbar nach Art,
Bearbeitungsstand und Zeitraum, neueste zuerst. Eine Rückmeldung zeigt Text, Hilfethema, Geräteangaben und die
Bildschirmfotos mit Zeichnung und Schwärzung, so wie sie gesendet wurden. Sie setzen den Bearbeitungsstand (neu, in
Arbeit, erledigt, verworfen), schreiben eine interne Notiz, führen die gefilterte Liste als CSV oder JSON aus und
löschen einzelne Rückmeldungen samt Bildern.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Die Anmeldung gilt 8 Stunden, vom Dienst geprüft; Abmelden, ein neues
Passwort und jeder Neustart des Dienstes beenden alle Sitzungen. „Von“ und „Bis“ im Filter sind Kalendertage in
Berlin. Fehlen zu einer Rückmeldung Bilder, sagt ihre Ansicht „n von m Bildern fehlen“.

Ergänzt 2027-01-01: Startseite der Verwaltung wird die Übersicht (FR-18.6), die Rückmeldungen bekommen eine eigene Seite. Zum Passwort kommt ein
zweiter Faktor (FR-18.7).

Ergänzt 2027-01-02 (FR-18.10): Mit Konten meldet sich jede Person mit E-Mail-Adresse, Passwort und Code an. Ein Neustart beendet die Sitzungen dann nicht
mehr; die 8 Stunden bleiben. Löschen dürfen nur Inhaber.

### FR-18.2 — Aufbewahrung und Löschen [MVP]

Rückmeldungen werden zwölf Monate nach Eingang automatisch gelöscht, samt Bildern; die Frist ist einstellbar (Q-45).
Bittet eine Lehrkraft um Löschung, löschen die Entwickler ihre Rückmeldung auf der Verwaltungsseite; dafür zeigt die
App nach dem Senden eine kurze Kennung der Rückmeldung.

Ergänzt 2027-01-01 (FR-18.8): Ist die tägliche Sicherung des Dienstes eingeschaltet, bleiben gelöschte Texte und Angaben noch bis zu 30 Tage in den
verschlüsselten Sicherungen. Gezählt werden Tage, an denen es eine Sicherung gibt; fällt sie aus, dauert es entsprechend länger. Bilder der
Rückmeldungen sind nicht in dieser Sicherung. Nach einer Rücksicherung löscht der Betreiber erneut, was auf Anfrage gelöscht war.

Ergänzt 2027-01-01 (FR-18.9): Für Schulanfragen gilt eine eigene Frist, sechs Monate nach dem letzten Kontakt. Steht dort. Scheitert das Löschen der
Rückmeldungen, löscht derselbe Lauf die abgelaufenen Anfragen trotzdem, und umgekehrt.

### FR-18.3 — Nutzungsdaten annehmen [Later]

Der Dienst nimmt Nutzungsdaten an, die eine App nach Zustimmung sendet (FR-24), addiert sie beim Empfang zu Summen je Woche und
Geräteart und behält keine einzelne Sendung (ADR-0029). Eine wiederholte Sendung zählt einmal. Unbekannte Zählernamen verwirft er und
zählt den Rest. Summen löscht er nach zwölf Monaten, die Prüfsummen gegen Doppelzählung nach 21 Tagen.

Ergänzt 2027-01-02 (FR-26): YouTube bekommt keinen Zähler. Ob und welche YouTube-Videos jemand zeigt, erfährt der Dienst nie.

### FR-18.4 — Seite „Nutzung“ [Later]

Die Verwaltungsseite zeigt je Woche, welcher Anteil der sendenden Geräte eine Funktion benutzt hat, mit Veränderung zur Vorwoche und
zwölf Wochen Verlauf, wahlweise für iPad und Mac, iPad, Mac oder iPhone, dazu eine Ausfuhr als CSV. Werte aus weniger als fünf Geräten
erscheinen nirgends, auch nicht errechenbar aus Summe und übrigen Werten. Fehlen weniger als fünf Geräte zu allen, steht dort
„höchstens 4 fehlen“.

### FR-18.5 — Schulen und Lizenzen verwalten [MVP]

Der Betreiber führt auf der Verwaltungsseite Schulen mit Name, Ort, Bundesland, Ansprechperson und interner Notiz. Der Rechnungsempfänger ist ein
eigener Eintrag mit Anschrift, E-Mail, Bestellnummer, Leitweg-ID und der Zustimmung zum elektronischen Empfang; mehrere Schulen können denselben
haben. Je Schule gibt es eine Schullizenz mit Zahl der Zugangscodes, Beginn und Ende; vorgeschlagen wird der nächste 31. Juli. Verlängern
setzt das Ende neu, die Codes bleiben gültig. Mehr Codes während der Laufzeit: Zahl erhöhen und eine weitere Rechnung stellen (FR-18.8). Codes
gelten ab Auftrag, nicht ab Zahlungseingang. Nach dem Ende läuft die Lizenz 30 Tage nach. Der Betreiber trägt das Datum
des Vertrags zur Auftragsverarbeitung ein (Q-117), sperrt und entsperrt eine Schule und archiviert sie; löschen lässt sie sich nur, solange es keine Rechnung zu ihr gibt. Sperren entscheidet immer der
Betreiber, auch bei Zahlungsverzug; eine Sperre nimmt allen Codes die bezahlten Funktionen ohne Nachlauf,
in der App beim nächsten Kontakt (FR-13.5). Die Inhalte liegen verschlüsselt (NFR-5). Bis es die Schul-App gibt (FR-13.5), öffnet eine Lizenz nichts.
Auftrag von Andreas, Entwurf abgenommen am 2027-01-01.

Ergänzt 2027-01-01 (FR-18.8): Mehr Codes und Verlängern gehen auch über einen Auftrag. Wird er angenommen, trägt die Verwaltung ihn selbst in die
Lizenz ein. Endet er nicht später als die Lizenz, kommen seine Codes dazu und das Ende bleibt. Endet er später, ersetzen seine Zahl und sein Ende die
bisherigen, sofort und auch nach unten; der Beginn einer laufenden Lizenz bleibt. Ob das so bleibt: Q-118. Von Hand ändern geht weiter: Ändert oder
beendet der Betreiber danach einen früheren Auftrag, bleibt die von Hand geänderte Lizenz stehen, mit Hinweis. Eine Schule ohne Rechnung wird samt
ihren Aufträgen gelöscht.

Ergänzt 2027-01-01 (FR-18.9): Schulen entstehen auch aus einer Schulanfrage. Beim Löschen einer solchen Schule ohne Bestellung bietet die
Verwaltung an, ihren Rechnungsempfänger mitzulöschen, wenn er zu keiner anderen Schule gehört.

### FR-18.6 — Übersicht der Verwaltung [MVP]

Nach der Anmeldung sieht der Betreiber zuerst, was zu tun ist: Lizenzen, die in höchstens 30 Tagen enden, im Nachlauf oder abgelaufen sind, Schulen
ohne Lizenz, ohne Rechnungsempfänger oder ohne Vertrag zur Auftragsverarbeitung und neue Rückmeldungen, je mit Verweis. Abgelaufenes bleibt stehen, bis
die Lizenz verlängert oder die Schule archiviert ist. Archivierte und gesperrte Schulen erscheinen nicht. Ist nichts offen, steht dort „Nichts zu erledigen.“
Überfällige Rechnungen, der Umsatz, der Stand der Sicherung und die Meldung, welche Rechnungen nach Ablauf der Aufbewahrung gelöscht werden
dürfen, kommen mit FR-18.8 dazu.

Geändert 2027-01-01 (FR-18.8 gebaut): Die Übersicht nennt jetzt auch überfällige Rechnungen mit dem offenen Betrag, angenommene Aufträge ohne
Rechnung, eine fehlende oder mehr als zwei Tage alte Sicherung, sobald es einen Auftrag gibt, und Rechnungen, die gelöscht werden dürfen. Zum Umsatz
steht dort nur ein Hinweis, wenn eine Grenze zu 80 % erreicht oder überschritten ist; die Zahlen stehen auf der Seite „Rechnungen“. Auch Aufträge und
Rechnungen archivierter oder gesperrter Schulen erscheinen.

Geändert 2027-01-01 (Endprüfung von FR-18.8, delegiert): Statt „angenommene Aufträge ohne Rechnung“ nennt die Übersicht jeden Auftrag, dessen Codes schon
gelten und der keine gültige Rechnung hat, also auch einen, der nach Storno und Änderung wieder Entwurf oder Angebot ist. Dazu kommen Beträge, die nach einem
Storno noch zu erstatten sind. Der Umsatz des laufenden Jahres steht dort immer, sobald es eine Rechnung gibt, in einem eigenen ruhigen Abschnitt
mit den Grenzen; „Zu erledigen“ nennt ihn weiter erst ab 80 %.

Ergänzt 2027-01-01 (FR-18.9): Die Übersicht nennt auch offene Schulanfragen (bei 200 mit dem Hinweis, dass weitere abgewiesen werden),
angenommene Schulen ohne Bestellung, deren Löschfrist in höchstens 30 Tagen endet oder vorbei ist, auch archivierte und gesperrte, und
Rechnungsempfänger ohne Schule, sobald das Anfrageformular je eingeschaltet war.

### FR-18.7 — Zweiter Faktor für die Verwaltung [MVP]

Zur Anmeldung gehört neben dem Passwort ein Einmalcode aus einer Authenticator-App. Jeder Code gilt einmal. Beim Einrichten erscheinen einmalig zehn
Wiederherstellungscodes, die je einmal statt des Einmalcodes gelten; zusätzlich lässt sich der Faktor am Server zurücksetzen. Er muss eingerichtet sein,
bevor die erste Schule angelegt wird. Grund: In der Verwaltung liegen künftig Kundendaten und Rechnungen. Verworfen: Passkeys (sicherer, aber mehr
JavaScript und ein eigener Rückweg).

Ergänzt 2027-01-01 (FR-18.8): Der Faktor lässt sich wieder ausschalten. Gesperrt ist dann nur das Anlegen von Schulen, Empfängern und Aufträgen; vorhandene
Rechnungen lassen sich mit dem Passwort allein ansehen, ausstellen, stornieren und nach Ablauf der Frist löschen. Er soll deshalb eingeschaltet bleiben.

Ergänzt 2027-01-01 (FR-18.9): Ohne zweiten Faktor lässt sich das Anfrageformular nicht einschalten und keine Anfrage annehmen. Wird der
Faktor später ausgeschaltet, bleibt das Formular offen, und die Einstellungen sagen das.

Ergänzt 2027-01-02 (FR-18.10): Das gilt nur, solange es kein Konto gibt. Danach hat jedes Konto seinen eigenen Faktor; er lässt sich ersetzen, aber nicht
ausschalten, und falsche Codes sperren nur das eine Konto.

### FR-18.8 — Rechnungen [MVP]

Der Betreiber führt Angebot (freiwillig), Auftrag, Rechnung, Zahlung, Erinnerung und Storno auf der Verwaltungsseite, ohne zweites
Rechnungsprogramm (ADR-0034).

- **Preis:** Jahreslizenz, gestaffelt nach der Zahl der Codes (Andreas, 2027-01-01), netto je Code und Schuljahr: Codes 1 bis 10 je 9,90 €,
  11 bis 30 je 7,90 €, 31 bis 60 je 5,90 €, ab dem 61. je 4,90 €; mindestens 99 € je Rechnung. Jeder Stufenpreis gilt nur für die Codes in der
  Stufe: 10 Codes kosten 99 €, 30 Codes 257 €, 60 Codes 434 €, 100 Codes 630 €. Die Staffel steht in den Einstellungen und ist in jedem Angebot und
  jeder Rechnung überschreibbar, dazu kommen freie Positionen und Rabattzeilen. Vorgeschlagen wird
  immer der volle Preis; für ein angebrochenes Jahr trägt der Betreiber einen Rabatt ein. Preise sind Nettopreise:
  als Kleinunternehmer der Endbetrag, bei Regelbesteuerung kommen 19 % dazu.
- **Ausstellen und Korrigieren:** Eine ausgestellte Rechnung hat eine fortlaufende Nummer und ist nicht mehr änderbar; korrigiert wird durch
  Storno. Ein Storno ändert keine Lizenz; die Verwaltung fragt danach, ob die Schule gesperrt werden soll.
- **Steuerart:** Kleinunternehmer oder Regelbesteuerung, umgestellt nur vom Betreiber (Q-116). Beim Umstellen listet die Verwaltung offene Angebote
  auf, damit sie neu erstellt werden.
- **Umsatz:** Die Übersicht stellt den vereinnahmten Umsatz den Grenzen von 25.000 € und 100.000 € gegenüber. Umsätze außerhalb (App Store,
  andere Tätigkeiten) trägt der Betreiber als Jahressumme ein. Ab 80 % erscheint der Hinweis, mit dem Steuerberater zu sprechen.
- **Dateien und Versand:** PDF mit eingebetteten Daten, auf Wunsch XRechnung; mit Leitweg-ID ist sie vorausgewählt. Versandt wird per E-Mail oder
  nach dem Herunterladen.
- **Zahlung:** Betrag und Datum trägt der Betreiber von Hand ein, auch in Teilen. Fällig ist eine Rechnung nach 30 Tagen, wenn nichts anderes
  eingetragen ist; überfällig ist, was nach der Fälligkeit offen ist.
- **Erinnerung:** als PDF und E-Mail, ohne Gebühren, nur auf Knopfdruck.
- **Ausfuhr:** für den Steuerberater je Zeitraum eine Liste als CSV und alle Belege als ZIP.
- **Verfahrensbeschreibung:** kurz, unter `docs/release/`; sie gehört zur ersten echten Rechnung (RISK-28).
- **Aufbewahrung:** acht Jahre ab Jahresende, ausgenommen vom Löschen nach FR-18.2. Danach meldet die Übersicht, was gelöscht werden darf.
- **Sicherung:** Vor der ersten echten Rechnung muss eine tägliche Sicherung mit nachgewiesener Rücksicherung laufen. Die Übersicht warnt, wenn die
  letzte älter als zwei Tage ist.

Geändert 2027-01-01 (gebaut, Einzelregeln delegiert). Wo der Text oben abweicht, gilt das Folgende:

- **Auftrag:** Er beginnt auf der Seite der Schule mit Codes und Zeitraum und bekommt Positionen vorgeschlagen, höchstens acht, dazu höchstens einen
  Rabatt in Prozent auf das ganze Dokument. Beim Annehmen zeigt die Verwaltung die Lizenz vorher und nachher und trägt sie ein: Endet der
  Auftrag nicht später als die Lizenz, kommen seine Codes dazu und das Ende bleibt. Endet er später, ersetzt er Zahl und Ende, sofort und auch nach
  unten (FR-18.5, Q-118). Wird ein angenommener Auftrag zurückgenommen, gilt sofort wieder die Lizenz, die ohne ihn gälte; das geht nur ohne gültige
  Rechnung. Ändern sich Codes oder Zeitraum, aber nicht die Positionen, verlangt das Speichern eine Entscheidung.
- **Angebot:** als PDF mit eigener Nummer (`AN-JJJJ-NNNN`), nur zum Herunterladen. Ein neues Angebot zum selben Auftrag ersetzt das alte.
- **Nachbestellung:** Mehr Codes mit demselben Ende kosten die Differenz, als wären alle auf einmal bestellt. Die Stufen zählen also weiter, und ein
  schon bezahlter Zuschlag auf den Mindestbetrag wird angerechnet: 5 Codes kosten 99,00 €, 5 weitere 0,00 €; zu 30 berechneten Codes kosten
  10 weitere 59,00 €. Verworfen: jede Bestellung für sich staffeln, weil zwei kleine Bestellungen dann mehr kosten als eine große.
- **Ausstellen:** über eine eigene Seite, die Empfänger, Betrag, Steuerart und Fälligkeit zeigt; ausgestellt wird nur, was dort stand. Möglich ist es
  erst mit vollständigem Absender, Anschrift des Empfängers und einer Sicherung, die höchstens zwei Tage alt ist. Ein angenommenes Angebot mit anderer
  Steuerart sperrt ebenfalls. Die „Vorschau“ geht immer, ohne Nummer und als Entwurf gekennzeichnet.
- **Storno:** hebt immer die ganze Rechnung auf, mit eigener Nummer (`ST-JJJJ-NNNN`). Der Auftrag ist danach wieder offen und lässt sich ändern, neu
  ausstellen oder zurücknehmen. Schon eingegangenes Geld steht als „zu erstatten“ da.
- **Steuerart:** mit Gültig-ab-Datum, nur ab einem Tag nach dem letzten Beleg. Ein Wechsel für die Vergangenheit geht deshalb nur über Storno und
  neue Rechnung, nach Rücksprache mit dem Steuerberater.
- **Umsatz:** Die Gegenüberstellung steht auf der Seite „Rechnungen“ und für das laufende Jahr in der Übersicht. Verglichen wird je Kalenderjahr mit
  100.000 € für das laufende und 25.000 € für das folgende Jahr; im neuen Jahr erinnert die Übersicht auch an überschrittene 25.000 € im Vorjahr. Geld
  zählt am Tag des Eingangs samt Umsatzsteuer, Erstattungen mindern. Ob das steuerlich so zu rechnen ist, ist nicht fachlich geprüft (Q-116).
- **Dateien und Versand:** Hat der Empfänger eine E-Mail-Adresse, entsteht die XRechnung immer mit; ohne enthält das PDF trotzdem die Rechnungsdaten.
  Verschickt wird per E-Mail nur, wenn ein Mailserver eingerichtet ist, und nur auf Knopfdruck; sonst lädt der Betreiber herunter und vermerkt den Versand.
  Die Zustimmung zum elektronischen Empfang steht beim Empfänger; ist keine vermerkt, warnt die Versandseite, sperrt aber nicht.
- **Zahlung:** Eingetragenes bleibt stehen, korrigiert wird mit einem Minusbetrag.
- **Aufbewahrung:** Gelöscht wird nie von selbst, sondern nach Ablauf der Frist von Hand. Eine stornierte Rechnung wartet auf die Frist ihrer
  Stornorechnung.
- **Protokoll:** Angebot, Annahme, Ablehnen, Ausstellen, Versand, Zahlung, Storno, geänderte Einstellungen und das Löschen von Belegen und ihren
  Aufträgen nach Ablauf der Frist stehen mit Zeitpunkt in einem Protokoll, das nur wächst. Es nennt Nummern und Kennungen, keine Namen, Beträge oder
  früheren Werte. Nicht protokolliert wird das Löschen eines bloßen Entwurfs und einer Schule ohne Rechnung, mit der auch ihre angebotenen und
  angenommenen Aufträge gehen.
- **Sicherung:** täglich, beim Start und nach jeder Rechnung und jedem Storno, verschlüsselt. Ohne frische Sicherung warnt die Übersicht nicht nur, es
  lässt sich auch nichts ausstellen.

Geändert 2027-01-01 (Endprüfung, delegiert). Wo der Text oben abweicht, gilt das Folgende:

- **Codes ohne Rechnung:** Nach Storno und Änderung ist der Auftrag wieder Entwurf, seine Codes gelten aber weiter. Die Seite des Auftrags sagt das, und er
  bleibt in „Zu erledigen“ und unter „Noch nicht ausgestellt“, bis es eine gültige Rechnung gibt oder er abgelehnt ist. Ausstellen lässt er
  sich weiter erst nach erneutem Annehmen.
- **Anschluss mit weniger Codes:** Beginnt ein Auftrag erst später und senkt er die Zahl der Codes, gilt die kleinere Zahl schon ab dem Annehmen. Die
  Bestätigungsseite warnt mit beiden Zahlen und rät, ihn erst zum Beginn anzunehmen. Die Regel selbst bleibt (Q-118).
- **Ausfuhr:** Neben der Liste der Rechnungen gibt es eine Liste der Zahlungen: eine Zeile je Bewegung mit Datum, Betrag (Erstattung mit Minus),
  Rechnungsnummer und Empfänger, ausgewählt nach dem Tag des Eingangs. Ihre Summe je Jahr ist das „Eingegangen“ der Umsatzseite. Das ZIP enthält beide.
- **Zustimmung zur elektronischen Rechnung:** Ist beim Empfänger keine vermerkt, warnt die Versandseite mit Verweis dorthin; sie sperrt nicht. Es zählt der
  heutige Stand des Empfängers; fehlt er, der beim Ausstellen.
- **Nichts zu zahlen:** Ein Beleg über 0,00 € nennt weder Frist noch Bankverbindung, sondern „Es ist nichts zu zahlen.“, in PDF, XML und E-Mail.
- **Umsatz:** Das laufende Jahr steht auch in der Übersicht (FR-18.6). Ist die Vorjahresgrenze überschritten, heißt es: „Nach den hinterlegten Grenzen gilt
  die Kleinunternehmerregelung … nicht mehr. Bitte sofort mit dem Steuerberater klären.“
- **Protokoll:** Die letzten 20 Änderungen an den Einstellungen stehen am Ende der Einstellungen zu Rechnungen, ohne Werte.

Ablauf, Zugriff und Aufbewahrung im Zusammenhang: `docs/release/verfahrensbeschreibung-rechnungen.md`. Schritte vor der ersten echten Rechnung:
`docs/release/pruefliste.md`, Abschnitt 22.

### FR-18.9 — Anfragen von Schulen [MVP]

Eine Schule fragt über die Website unverbindlich an; sie bekommt dabei weder ein Konto noch einen Zugang. Der Betreiber legt aus der Anfrage
in der Verwaltung Schule und Rechnungsempfänger an. Auftrag von Andreas am 2027-01-01 („Und Schul Registrierung“), Einzelregeln delegiert. Löst das
Nicht-Ziel „keine Selbstregistrierung von Schulen“ ab, soweit es die Anfrage betrifft.

- **Schalter:** „Anfragen annehmen“ in den Einstellungen der Verwaltung, Vorgabe aus. Einschalten lässt er sich nur mit `DATA_KEY`, eingerichtetem
  zweitem Faktor und dem Häkchen „Ich habe den Datenschutz-Text gelesen“; die Vorschau zeigt den Datenschutztext mit allen bedingten Abschnitten,
  auch ohne `DATA_KEY` und ohne zweiten Faktor.
  Ausgeschaltet antwortet `/schule/anfrage/` mit einer lesbaren Seite und dem Status 404, auch auf ein noch offenes Formular, und speichert nichts;
  `/schule/` zeigt dann den bisherigen Satz ohne Verweis auf das Formular. Nach dem Zurückspielen einer Sicherung ist das Formular immer aus, und
  seit der Sicherung abgelehnte Anfragen sind erneut abzulehnen; das Kommando sagt beides.
- **Formular:** ohne JavaScript. Pflicht sind Name und Ort der Schule, Ansprechperson, E-Mail-Adresse und Zahl der Lehrkräfte (1 bis 1000). Freiwillig
  sind der Rechnungsempfänger (Name, Adresszusatz, Straße, PLZ, Ort, Leitweg-ID; wer etwas davon einträgt, braucht Name, Straße, PLZ und Ort), die
  Zustimmung zur Rechnung per E-Mail und eine Nachricht bis 1000 Zeichen. Über dem Formular stehen die Preise aus der Staffel der Einstellungen mit
  einem Rechenbeispiel für 40 Lehrkräfte, wenn sie lesbar sind. Nach dem Senden bestätigt eine Seite den Eingang.
- **Keine automatische Mail** an die angegebene Adresse, sonst ließe sich das Formular als Mailschleuder benutzen.
- **Schutz:** ein verstecktes Feld gegen Programme (Ausgefülltes wird nicht gespeichert, die Seite sieht aus wie gesendet); je Absender höchstens
  20 Sendeversuche je Minute, auch Wiederholungen und Tippfehler, damit niemand allein das Formular für alle blockiert; davon gespeichert höchstens
  drei je Stunde und zehn je Tag, über alle Absender 50 je Stunde; höchstens 200 offene Anfragen;
  höchstens 32 KB je Sendung; Sendungen von fremden Websites werden abgewiesen. Erneutes Senden desselben Formulars legt nichts Zweites an, mit
  geändertem Inhalt entsteht eine eigene Anfrage. Die öffentliche Seite setzt kein Cookie; die IP-Adresse steht nicht in der Datenbank; Logs nennen
  nichts aus einer Anfrage.
- **Bearbeiten:** Die Anfragen stehen bei den Schulen und in der Übersicht, älteste zuerst. „Schule anlegen“ zeigt zuerst, was entsteht, und nennt
  gleichnamige Schulen, Rechnungsempfänger und Anfragen. Es legt die Schule an (Zahl der Lehrkräfte und Nachricht stehen in der internen Notiz),
  dazu den Rechnungsempfänger, wenn eine Anschrift genannt ist; mit Zustimmung zur Rechnung per E-Mail bekommt er die Adresse der Ansprechperson.
  Die Anfrage wird dabei gelöscht, eine Lizenz entsteht nicht, die Schule bekommt keine Nachricht. „Ablehnen“ löscht sofort, nach einer
  Bestätigungsseite. Eine beschädigte Anfrage lässt sich nur ablehnen. Der nächste Auftrag der Schule ist mit der angefragten Zahl vorbelegt.
- **Löschen ohne Bestellung:** Eine Anfrage löscht der Dienst selbst, sobald seit dem letzten Kontakt mehr als sechs Monate vergangen sind (täglicher
  Aufräumlauf, auch beim Start). Der letzte Kontakt ist anfangs der Eingang; „Heute Kontakt gehabt“ setzt ihn neu. Eine angenommene Schule ohne
  Bestellung wird **nicht** von selbst gelöscht: Die Übersicht meldet sie ab 30 Tage vor Ablauf und danach als überfällig, der Betreiber löscht sie
  oder trägt einen Kontakt ein.
- **Was als Bestellung zählt:** ein angenommener Auftrag, ein ausgestellter Beleg oder eine Lizenz. Entwürfe, Angebote und abgelehnte Aufträge halten
  die Frist nicht an. Danach gelten die Aufbewahrungsfristen; Belege löscht der Betreiber nach Ablauf von Hand (FR-18.8).
- **Verwaiste Rechnungsempfänger:** Bleibt ein Empfänger ohne Schule zurück, meldet ihn die Übersicht zum Löschen oder Zuordnen. Ob er aus einer
  Anfrage stammt, ist nicht gespeichert; deshalb zählt jeder, sobald das Formular je eingeschaltet war.
- **Datenschutzseite** zeigt nur, was läuft: der Hinweis auf das Formular, solange es eingeschaltet ist; der Abschnitt zu Anfragen, solange es
  eingeschaltet ist oder noch Angaben ohne Bestellung da sein können; der Abschnitt zu Bestellungen, sobald eine Schule, ein Rechnungsempfänger, ein
  Auftrag oder ein Beleg gespeichert ist; der Abschnitt zu Sicherungen, sobald `DATA_KEY` und `BACKUP_DIR` gesetzt sind. Die beiden letzten hängen
  nicht am Schalter. `DATA_KEY` allein ändert an der Seite nichts. Vor der ersten Schule, beim Anlegen wie beim Annehmen, sagt ein Hinweis, dass damit
  der Abschnitt öffentlich wird, und verweist auf die Vorschau. Der Abschnitt zu Anfragen nennt auch den Weg über Cloudflare und den Mailwechsel
  danach; Mails zu Anfragen ohne Bestellung löscht der Betreiber selbst im Postfach.

Verworfen: Konto für die Schule (Zugang gibt es erst mit dem Schulportal, FR-13.3); Online-Bezahlung; Abschnitt zu Bestellungen schon mit `DATA_KEY` (stünde
öffentlich, bevor ihn jemand gelesen hat); CSRF-Token aus einer Sitzung (bräuchte ein Cookie); Schalter als Umgebungsvariable (braucht einen neuen
Stack-Lauf, und der Betreiber soll den Rechtstext vorher lesen); angenommene Schulen ohne Bestellung automatisch löschen (von Hand Ergänztes
ginge verloren).

### FR-18.10 — Konten und Rollen für die Verwaltung [MVP]

Mehrere Personen arbeiten in der Verwaltung, jede mit eigenem Konto: E-Mail-Adresse, Passwort (12 bis 128 Zeichen) und zweiter Faktor, der Pflicht ist.
Freigegeben von Andreas am 2027-01-02 („Passt so“), Einzelheiten delegiert (ADR-0036).

- **Rollen:** Ein Inhaber darf alles. Mitarbeit darf alles außer Konten, Einstellungen und Löschen; Anfragen ablehnen, Rechnungen ausstellen und stornieren
  gehören dazu. Der Dienst prüft das bei jeder Anfrage, die Seiten blenden es zusätzlich aus.
- **Umstieg:** Ohne Konto bleibt alles wie bisher. Das erste Konto legt an, wer das bisherige Passwort und, falls eingerichtet, den bisherigen Code hat. Es
  wird Inhaber; danach gelten das gemeinsame Passwort und der alte Faktor nicht mehr. Gebraucht wird `DATA_KEY`.
- **Einladung:** Ein Inhaber bekommt einen Link und verschickt ihn selbst. Er gilt 48 Stunden und einmal; Aufrufen verbraucht ihn nicht. Die eingeladene Person
  gibt Namen und Passwort an und verbindet ihr Telefon. Das Konto entsteht erst mit dem richtigen Code.
- **Ändern:** Rolle ändern, sperren, entsperren, Zugang zurücksetzen (neuer Link), löschen. Sperren, Löschen und Rollenwechsel beenden die Sitzungen der
  Person sofort. Mindestens ein nicht gesperrter Inhaber bleibt immer; das eigene Konto ändert niemand an dieser Stelle. Einladen, Zurücksetzen, Rolle
  ändern und Löschen verlangen das eigene Passwort.
- **Mein Konto:** Passwort ändern, Telefon wechseln, Wiederherstellungscodes erneuern.
- **Verlauf:** Rechnungen, Einstellungen und Konten zeigen, wer etwas getan hat. Gespeichert wird nur die Kennung; nach dem Löschen steht dort
  „gelöschtes Konto“. Anmeldungen werden nicht protokolliert, nur die letzte steht am Konto.
- **Notfall:** Kommt kein Inhaber mehr hinein, erzeugt ein Befehl am Server einen Link zum Zurücksetzen. Nach einer Rücksicherung ist die Mitarbeit gesperrt, und
  offene Links sind gelöscht.

Ergänzt 2027-01-02 (Sicherheitsprüfung, delegiert):

- **Offene Links** enden, wenn die Person, die sie erstellt hat oder für die sie gelten, Passwort oder Telefon ändert oder zurückgesetzt wird. Offene Links zum
  Zurücksetzen stehen wie Einladungen in der Liste und lassen sich zurückziehen, auch am eigenen Konto.
- **Falsche Codes beim Anmelden:** je Konto und Absender 5 in zehn Minuten und 10 in einer Stunde, je Konto über alle Absender 30 in einer Stunde. Wer angemeldet
  ist, zählt für sich und lässt sich so nicht aussperren.
- **Hinweis:** Ab drei falschen Codes nach richtigem Passwort sagen Übersicht und „Mein Konto“ der Person, dass vermutlich jemand ihr Passwort kennt. Er
  bleibt auch nach der nächsten Anmeldung, bis sie das Passwort ändert oder „Das war ich“ drückt.
- **Beschädigte Angaben:** Sind Name und E-Mail-Adresse eines Kontos nicht mehr lesbar, fragt der Link zum Zurücksetzen beides neu ab.
- **Einrichten:** Ohne Konto führen alle Seiten zum ersten Konto statt zum alten zweiten Faktor; er entsteht dabei mit.

Verworfen: freie Rechte je Person (Aufwand ohne Bedarf); Faktor freiwillig (es geht um Kundendaten und Rechnungen); Passwörter vergeben (der Inhaber
kennte sie); Mailversand der Einladung und „Passwort vergessen“ ohne Inhaber (ein übernommenes Postfach wäre ein Zugang); weitere Rollen.

### FR-19 — Startseite [MVP]

Eine öffentliche Webseite zeigt an einem realistischen Schultag, wie die App im Unterricht hilft: der Blick am
Morgen auf den Tag, ein Tipp und das Material steht am Smartboard, die Tafel mit Stift, der Jahresplan beim
Vorplanen, das eigene Erscheinungsbild. Beispiele nur mit erfundenen Klassen (8b, 9c) und Materialien, ohne
Personennamen. Sie nennt, was kostenlos ist und was der Einmalkauf freischaltet, und führt zum Laden (bis zum
App-Store-Eintrag ein Platzhalter für TestFlight). Sie lädt nichts von fremden Servern – auch Schriften liegen auf
dem eigenen Server – und setzt keine Cookies. Vom Nutzer: „landing page muss eine richtig gute, praxisnahe anwendung mit der app darstellen“.

Seit 2026-12-02 erklärt sich die Seite zuerst selbst, in Alltagssprache für Lehrkräfte ohne Technikbezug: Der
erste Bildschirm sagt, was Frontstage ist und für wen; danach folgen „Was ist Frontstage?“, der Einstieg in drei
Schritten und – nach dem Schultag – „Das brauchst du“ (iPad, Smartboard/Beamer/Fernseher, wahlweise Mac). Der
Schultag bleibt das Herzstück. Vom Nutzer: „Die Website muss selbst erklärend sein. Für nicht Techniker.“

Seit 2026-12-17: Die Darstellungen zeigen die App, wie sie jetzt aussieht (Tagesansicht mit Zeitstrahl oben und
Bühne darunter, Vorbereiten als Wochenraster). Nach dem Schultag kommen zwei Abschnitte dazu: der Sitzplan (FR-22)
und die Arbeitszeit (FR-20). Die Seite verweist auf die Anleitung (FR-19.2) und lädt zum Testen ein, sobald ein
Link hinterlegt ist (FR-19.3). Im Sitzplan stehen offensichtlich erfundene Anzeigenamen wie „Mira K.“; sonst
bleibt es bei Beispielen ohne Personennamen. Ursprünglicher Wortlaut (bleibt stehen): „ohne Personennamen“ und
„bis zum App-Store-Eintrag ein Platzhalter für TestFlight“. Vom Nutzer: „die landingpage ist nun veraltet“.

Seit 2027-01-01: Die Darstellungen sind echte Bildschirmfotos der App mit einer erfundenen Beispielschule (Modus
`-FrontstageShowcase`, nur in Debug-Bauten). Nachgebaut bleibt allein die Vorschau der Farben, weil man dort selbst umschaltet.
Die Seite verweist auf das Freigabepaket für Schulen (FR-19.4). Vom Nutzer: „aktualisiere mit realen Bildern. Überarbeite alles.“

### FR-19.1 — Impressum und Datenschutz [MVP]

Die Startseite hat ein Impressum und eine Datenschutzerklärung, die den Rückmeldedienst (FR-18) beschreibt: was
gesendet wird, wozu, wie lange es bleibt, wer es liest, wie man Löschung verlangt. Die App verlinkt diese Seite vor dem
ersten Senden (FR-17.3). Die Texte sind bis zur Prüfung erkennbare Platzhalter (Q-44).

Seit 2026-12-02: Die Texte sind ausformuliert (§ 5 DDG, § 18 Abs. 2 MStV, DSGVO mit Rechtsgrundlagen,
Betroffenenrechten, Cloudflare als Auftragsverarbeiter, Hinweis auf Daten Dritter in Bildschirmfotos). Platzhalter
sind nur noch Name, Anschrift und Kontakt des Anbieters: Der Dienst setzt sie beim Ausliefern aus seiner Umgebung
ein (`LEGAL_NAME`, `LEGAL_ADDRESS`, `LEGAL_EMAIL`, freiwillig `LEGAL_PHONE`), damit sie nicht im öffentlichen
Repository stehen. Solange eine Pflichtangabe fehlt, zeigen beide Seiten den Hinweis „Entwurf“ (Q-44).

Seit 2026-12-12: Die Datenschutzerklärung zählt die Klassenlisten mit den Namen für den Sitzplan zu den Daten, die nur
auf den Geräten und am Datenort der Lehrkraft liegen (FR-22, ADR-0021).

Seit 2027-01-01 (FR-18.9): Die Datenschutzerklärung beschreibt auch Schulanfragen, Bestellungen und Sicherungen, jeweils nur, wenn die Funktion
läuft; Kurzfassung und Stand richten sich mit. Gezeigt wird sie dann mit den Abschnitten nach FR-18.9. Auch diese Texte sind vorher zu
lesen (Q-44): vor der ersten Schule, vor `BACKUP_DIR` und vor dem Einschalten der Anfragen. Zwischenspeicher fragen bei jedem Aufruf nach, ob die Seite
noch gilt.

Seit 2027-01-02 (FR-26): Die Datenschutzerklärung hat einen eigenen Absatz zu YouTube, mit Links auf YouTubes Nutzungsbedingungen und Googles
Datenschutzerklärung; der Wortlaut ist freigegeben. Er muss online sein, bevor eine Fassung mit dem Player verteilt wird.

### FR-19.2 — Anleitung [MVP]

Neben der Startseite gibt es eine Anleitung unter `/anleitung/`: eine Übersicht und je eine Seite zu den ersten
Schritten, zum Tag im Unterricht, zu Smartboard und Tafel, zu Klassenliste und Sitzplan, zum Vorbereiten und
Jahresplan, zur Arbeitszeit sowie zu Daten, Geräten und Kauf. Jede Seite erklärt in Alltagssprache und in
Schritten, wie man die Funktion bedient, und zeigt Beispielansichten der App. Die Beispielansichten sind
nachgebaut, als solche bezeichnet und tragen nur erfundene Daten (Klassen 8b und 9c, erfundene Anzeigenamen wie
„Mira K.“); sie haben eine Beschreibung für Vorleseprogramme. Die Wortlaute von Knöpfen und Bereichen entsprechen
denen der App. Wie die Startseite lädt die Anleitung nichts von fremden Servern und setzt keine Cookies. Startseite
und Anleitung verweisen aufeinander. Die Hilfeartikel in der App (FR-17) bleiben die Hilfe am Gerät und ohne Netz;
die Anleitung ersetzt sie nicht. Vom Nutzer: „erstelle auf der website anleitungs/wiki seiten. mit screenshots,
können auch nur exemplarisch sein. wie man sitzpläne erstellt, eben die funktionen bedient.“

### FR-19.3 — Einladung zum Testen über TestFlight [MVP]

Ist ein öffentlicher TestFlight-Link hinterlegt, lädt die Startseite zum Testen ein: Die Knöpfe heißen „Jetzt
testen“, und der Abschnitt am Ende nennt drei Schritte (TestFlight laden, Einladung öffnen, Frontstage
installieren) mit einem Knopf, der zu Apple führt. Die Anmeldung läuft allein bei Apple: Die Seite hat kein
Formular und erhebt keine Adresse (NFR-2). Ohne Link bleibt es bei „Bald im App Store“. Den Link setzt der Betreiber
in der Umgebung des Dienstes (`TESTFLIGHT_URL`); gilt er nicht als öffentlicher TestFlight-Link, zählt er als nicht
gesetzt. Vom Nutzer: „wäre cool wenn man sich hier für testflight registrieren könnte“.

### FR-19.4 — Freigabepaket für Schulen [MVP]

Unter `/schule/` bekommt eine Lehrkraft, was sie für die Genehmigung durch ihre Schulleitung braucht: eine Erklärung des Wegs mit und
ohne Klassenliste, ein Datenblatt als PDF und Vorlagen als Word-Datei (Anschreiben, Entwurf für das Verzeichnis der
Verarbeitungstätigkeiten, Checkliste). Die Seite empfiehlt, ohne Klassenliste zu beginnen. Sie behauptet weder eine Zulassung noch
ein Prüfsiegel und nennt die Quelle zu jeder Aussage über ein Bundesland. Befunde: `docs/research/2027-01-01-freigabe-an-schulen.md`.
Vom Nutzer: „wie wir eine Zulassung bekommen … dass Lehrer diese auch einsetzen dürfen“; Form delegiert.

Ergänzt 2027-01-01 (FR-18.9): Ist das Anfrageformular eingeschaltet, sagt die Seite statt „gibt es noch nicht“, dass eine Fassung für Schulen in
Vorbereitung ist, und verweist auf die Anfrage.

Ergänzt 2027-01-02 (FR-18.9): Dann steht außerdem oben auf der Seite der Knopf „Für deine Schule anfragen“, und die Startseite verweist im
Abschnitt „Deine Daten bleiben bei dir.“ mit denselben Worten auf das Formular. Ausgeschaltet fehlt beides, ebenso auf der Startseite, wenn die
Datenbank nicht antwortet. Die Verwaltung des Betreibers ist auf der Website nicht verlinkt.

### FR-19.5 — Angebot für Schulen auf der Startseite [MVP]

Wer Frontstage nicht kennt, erfährt auf der Startseite, dass es auch für ein ganzes Kollegium gedacht ist, was es kostet und wie eine Schule
anfragt. Alles hier gilt nur, solange die Anfragen eingeschaltet sind (FR-18.9); sonst bleibt die Startseite, wie sie war. Freigabe von Andreas am
2027-01-02 („Passt so“), Einzelheiten delegiert.

- **Abschnitt „Für dein ganzes Kollegium.“** nach den Preisen: Die Fassung für Schulen ist in Vorbereitung, Klassenbildschirm, Timer und Tafel
  sollen für alle dabei sein, eine Rechnung statt vieler Käufe, unverbindliche Anfrage, Knopf zum Formular. Dass die Schule ihre Codes selbst
  verwaltet (FR-13.3), steht dort nicht, weil es das noch nicht gibt.
- **Preis** aus der Staffel der Einstellungen, derselben wie über dem Formular: groß der niedrigste, darunter, was die ersten Lehrkräfte kosten, ab
  der wievielten der niedrigste gilt, und der Mindestbetrag je Rechnung, mit Verweis auf alle Preise. Ist die Staffel nicht lesbar, steht der
  Abschnitt ohne Preis da; antwortet die Datenbank nicht, fehlt er ganz, und die Seite lädt trotzdem.
- **Hinweiskarte** am unteren Rand mit Verweis auf den Abschnitt: frühestens nach 30 Sekunden sichtbarer Seite und einer Bildschirmhöhe Scrollen.
  Sie fehlt, solange der Abschnitt, „Testen“ oder der Fuß im Bild ist. Sie nimmt keinen Fokus, verdeckt keinen Link mit Tastaturfokus,
  belegt höchstens ein Viertel der Höhe, schließt mit Knopf und Escape und kommt bis zum nächsten Laden nicht wieder. Gespeichert wird dafür
  nichts, auch nicht im Browser (FR-19.1). Ohne JavaScript erscheint sie nicht.
- **Flyer für Schulleitungen** (A5) mit QR-Code zu `/schule/`, ohne Preise. Verteilt wird er erst, wenn die Anfragen eingeschaltet sind.

Verworfen: Pop-up über der Seite (unterbricht beim Lesen); fester Preis im Text (wird mit der nächsten Staffel falsch); „ab 4,90 €“ ohne Zusatz
(gilt erst ab der 61. Lehrkraft); Merken des Schließens im Browser (widerspricht der Datenschutzseite).

### FR-20 — Arbeitszeit erfassen und auswerten [MVP]

Die Lehrkraft erfasst ihre Arbeitszeit in einem eigenen Bereich „Arbeitszeit“, am Tablet und am Mac, und sieht sie
ausgewertet. Die Daten liegen nur im Datenort der Lehrkraft (NFR-2); die Schule sieht nichts, was die Lehrkraft nicht
selbst ausführt (FR-20.6). Kostenlos (FR-13). Wunsch von Andreas, 2026-11-30: „Zeiterfassung für Lehrer … mit
Start/Stop oder im Nachgang … Übersichtsseite mit Auswertungen, think out of the box“. Gestaltung und Einzelregeln
delegiert, siehe `docs/superpowers/specs/2026-11-30-arbeitszeit-design.md`.

### FR-20.1 — Start und Stopp an jedem Gerät [MVP]

Ein Tipp auf eine Tätigkeit startet die Erfassung, „Stoppen“ beendet sie, „Wechseln zu“ beendet sie und startet
die nächste ohne Lücke. Klasse und Fach lassen sich vorher wählen. Die laufende Erfassung erscheint nach dem Abgleich
auf dem anderen Gerät und lässt sich dort stoppen oder wechseln. Es gibt höchstens eine laufende Erfassung: Haben zwei
Geräte ohne Verbindung je eine gestartet, läuft nach dem Abgleich die zuletzt begonnene, die ältere endet bei deren
Beginn. Läuft eine Erfassung länger als 10 Stunden, fragt die App „vergessen?“ und bietet an, das Ende festzulegen –
sie beendet nichts selbst.

**Geändert 2026-12-30 (Auftrag von Andreas, ADR-0027):** „Nach dem Abgleich“ heißt jetzt sofort: Bei offener App erscheinen
Start, Stopp und Änderung innerhalb weniger Sekunden auf den anderen Geräten. Ruht die App dort, weckt sie ein
Gerätesignal, und Widget und Live-Aktivität ziehen nach; das gelingt nicht immer (RISK-22), spätestens beim Öffnen stimmt
der Stand. Die laufende Erfassung lässt sich auf jedem Gerät auch ändern: „Ändern …“ an der Uhr berichtigt Tätigkeit,
Beginn, Klasse, Fach und Notiz, ohne sie zu stoppen. „Wechseln zu“ beginnt weiterhin eine neue.

### FR-20.2 — Nachtragen und korrigieren [MVP]

Einträge lassen sich nachträglich anlegen (Tätigkeit, Datum, Beginn und Ende oder Dauer, Klasse, Fach, Notiz), in
einer Liste nach Tagen mit Tagessumme ansehen, ändern und löschen. Löschen wirkt sofort und lässt sich rückgängig
machen (FR-20.9). Ein Ende vor dem Beginn wird nicht gespeichert;
Überschneidungen mit anderen Einträgen sind erlaubt, das Blatt weist darauf hin.

### FR-20.3 — Unterricht zählt aus dem Stundenplan [MVP]

Die gehaltenen Unterrichtsstunden bis heute zählen ohne Zutun als Unterrichtszeit: aus dem Stundenplan (FR-1), mit
Dauer aus dem Zeitraster (FR-1.2, sonst 45 Minuten), ohne Ausfälle (FR-8), mit Vertretungsstunden (FR-9), nicht an
unterrichtsfreien Tagen (FR-7). Abschaltbar; eingeschaltet bietet die Erfassung die Tätigkeit Unterricht nicht an,
damit nichts doppelt zählt.

Ergänzt 2026-12-16 (Review-Behebung): Ob Unterricht gestartet werden darf, prüfen Kurzbefehl, Siri, Widget, Adresse und
Menü gleich wie die App; zählt er aus dem Stundenplan, wird er abgelehnt.

### FR-20.4 — Soll und Jahreskonto mit Ferienausgleich [MVP]

Die Lehrkraft stellt ihr Wochensoll und ihre freien Arbeitstage im Jahr (Urlaub und Feiertage auf Mo–Fr) ein; beides
gilt auf allen Geräten. Mit einem Schuljahr (FR-15.1) zeigt die App das Jahreskonto (Ist minus anteiliges Soll bis
heute), das Wochensoll umgerechnet auf Unterrichtswochen („in Schulwochen entspricht dein Soll … je Woche“) und eine
Hochrechnung aufs Schuljahr. Ohne Schuljahr gibt es Woche und Monat und einen Hinweis, wie das Jahreskonto entsteht.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Das Bilanzjahr endet spätestens am Tag vor dem ersten Schultag des
folgenden eingerichteten Schuljahrs, damit kein Tag in zwei Jahreskonten zählt.

### FR-20.5 — Auswertung: wie viel, wofür, wann, für wen [MVP]

Die Übersicht zeigt für Woche, Monat oder Schuljahr: Ist, Soll und Abweichung, Jahreskonto und Durchschnitt je
Arbeitstag; den Verlauf nach Tätigkeit mit Soll-Linie; die Verteilung nach Tätigkeit; wann gearbeitet wurde
(Wochentag × Uhrzeit, Anteil abends und am Wochenende); Zeit je Klasse und Vor- und Nachbereitung je
Unterrichtsstunde; bis zu drei Auffälligkeiten (längster Tag, Tage über 10 Stunden, Arbeit in Ferienwochen,
Korrekturspitze in Wochen mit Leistungsnachweisen, FR-15.2).

### FR-20.6 — Als Tabelle ausführen [MVP]

Die Einträge eines Zeitraums samt Unterrichtszeit lassen sich als CSV teilen, die ein deutsches Excel und Numbers
ohne Umweg öffnen (Semikolon, Dezimalkomma). Nur auf Tipp der Lehrkraft.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Ein Eintrag über Mitternacht steht in der CSV mit einer Zeile je Tag,
auf den Zeitraum beschnitten; die Klasse ist in allen Zeilen gleich geschrieben. Laufende Erfassungen fehlen wie
bisher.

### FR-20.7 — Erfassen ohne die App zu öffnen [MVP]

Start, Stopp und Wechsel über ein Widget (iPad und Mac, mit laufender Dauer und Schnellstart), eine Live-Aktivität auf
dem Sperrbildschirm des iPads und Kurzbefehle bzw. Siri („Starte Korrektur in Frontstage“, „Arbeitszeit stoppen“,
„Arbeitszeit heute“). Jede Änderung landet wie ein Tipp in der App im Datenort und erreicht das andere Gerät über den
Abgleich. Wunsch von Andreas, 2026-11-30 („bauen“); Einzelregeln delegiert, siehe
`docs/superpowers/specs/2026-11-30-arbeitszeit-ausbau-design.md`.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Läuft die gewählte Tätigkeit schon, beginnt nichts Neues („… läuft
schon“); eine andere Klasse ist ein Wechsel.

Ergänzt 2026-12-29: Widget und Live-Aktivität gibt es auch am iPhone, die Live-Aktivität dort auch in der Dynamic
Island; dazu ein Umschalter im Kontrollzentrum (FR-20.12).

### FR-20.8 — Mac: Menü, Tastenkürzel und Uhr in der Menüleiste [MVP]

Ein Menü „Arbeitszeit“ bietet Starten, Stoppen, Nachtragen, Einträge und Arbeitszeit zeigen mit Tastenkürzeln (am Mac
und am iPad mit Tastatur). Am Mac zeigt eine Uhr in der Menüleiste die laufende Erfassung und bietet Stoppen,
Wechseln und Starten; abschaltbar.

### FR-20.9 — Löschen mit Rückgängig [MVP]

Ein gelöschter Eintrag lässt sich zurückholen: über einen Hinweis mit „Rückgängig“ und über ⌘Z. Am Mac löscht die
Entf-Taste den ausgewählten Eintrag. Eine Rückfrage vor dem Löschen gibt es nicht.

### FR-20.10 — Tagesrückblick am iPhone [MVP]

Frontstage läuft auch auf dem iPhone und zeigt dort nur die Arbeitszeit (ADR-0025). Statt eine Uhr zu bedienen, füllt die
Lehrkraft Lücken: Der Tagesrückblick zieht vom Schultag ab, was schon erklärt ist – Unterricht aus dem Stundenplan,
erfasste Zeiten, die laufende Erfassung –, und fragt nur nach dem Rest. Ein Tipp trägt eine von drei vorgeschlagenen
Tätigkeiten ein, „Andere Tätigkeit“ bietet alle, „Frei“ nimmt die Lücke weg; alles mit „Rückgängig“ (FR-20.9). Auch die
sechs Tage davor lassen sich nachholen. Der Tag steht als Band da, mit der Arbeitszeit des Tages darüber (UI-33). Wunsch von Andreas, 2026-12-29; Einzelregeln delegiert:

- Lücken liegen zwischen zwei Unterrichtsstunden (sobald die nächste begonnen hat) und nach der letzten (Vorschlag
  60 Minuten, höchstens bis jetzt, Dauer änderbar). Reste unter 30 Minuten zählen nicht, damit große Pausen nicht als
  Lücke erscheinen. Tage ohne Unterricht haben keine Lücken; eine ausgefallene Stunde wird zur Lücke.
- Nach der letzten Stunde fragt der Rückblick nur nach der Zeit, die direkt daran anschließt. Beginnt dort schon ein
  Eintrag, gilt der Tag als erklärt, auch wenn der Eintrag kurz ist.
- Vorschläge: zuerst, was in den letzten 30 Tagen am selben Wochentag zu dieser Uhrzeit erfasst wurde, dann die
  meistgenutzten Tätigkeiten.
- Fehlt einer Stunde des Tages die Uhrzeit im Zeitraster, fragt der Rückblick an diesem Tag nicht und sagt, was fehlt.
- „Rückgängig“ nimmt nur einen unveränderten Eintrag zurück; wurde er inzwischen bearbeitet, bleibt er stehen.
- „Frei“ merkt sich das iPhone nur für sich (Q-105). Der Stundenplan wird am iPad oder Mac gepflegt; fehlt er, sagt der
  Rückblick das.
- Mit OneDrive lädt das iPhone nur, was Rückblick und Arbeitszeit brauchen; mit iCloud den ganzen Bestand (ADR-0025, E2
  und E3; RISK-21). „Einrichten“ sagt, was davon gilt.
- Keine Standortabfrage.
- Geändert 2026-12-29 (UI-37): Zwischen den sieben Tagen wechselt auch ein Wisch zur Seite, in der Auswertung ebenso zwischen
  den Zeiträumen. „Einträge“ und die Einstellungen der Arbeitszeit sind am iPhone Seiten, die ein Wisch vom Rand schließt.

### FR-20.11 — Korrekturstapel [MVP]

Am iPhone legt die Lehrkraft einen Stapel aus Klasse und Anzahl Hefte an, startet damit die Korrektur und zählt mit einem
Tipp je Heft, auch in der Live-Aktivität. Aus dem eigenen Tempo entsteht die Restzeit („Noch etwa 1 Std., 45 Min.“), ab
dem ersten fertigen Heft. Die Zeit kommt aus den Arbeitszeit-Einträgen, die der Stapel gestartet hat, und stimmt deshalb
auch, wenn am iPad gestoppt oder später berichtigt wird. Der Stapel kennt weder Namen noch Noten noch einzelne Hefte
(ADR-0021) und bleibt auf dem iPhone (Q-105). Delegiert, 2026-12-29.

### FR-20.12 — Start ohne App und Erinnerung am Abend [MVP]

Ein Umschalter für Kontrollzentrum, Sperrbildschirm und Aktionstaste stoppt die laufende Erfassung oder startet die
häufigste Tätigkeit. Läuft die Uhr so lange, dass sie wohl vergessen wurde (über zehn Stunden), stoppen Kurzbefehl
und NFC-Aufkleber sie nicht, sondern verweisen auf die App; der Umschalter im Kontrollzentrum
stoppt immer. Derselbe Umschalter steht als Kurzbefehl bereit und lässt sich dort an einen NFC-Aufkleber binden.
Auf Wunsch erinnert das iPhone abends (Vorgabe 18:00, aus) an Tagen mit Unterricht an den Rückblick; heute nur, wenn noch
eine Lücke offen ist. Die Mitteilung nennt weder Klasse noch Tätigkeit und entsteht auf dem Gerät. Delegiert, 2026-12-29.

### FR-20.13 — Pausieren und fortsetzen [MVP]

„Pausieren“ hält die laufende Erfassung an, „Fortsetzen“ macht mit derselben Tätigkeit, Klasse und demselben Fach weiter.
Eine Pause wirkt wie ein Stopp und zählt nirgends als Arbeitszeit; sie ist aber überall als Pause zu sehen. Wunsch von
Andreas, 2026-12-30: „Funktioniert wie ein stop aber dass eben fortgesetzt werden kann und es ersichtlich ist.“
Einzelregeln delegiert (ADR-0028):

- In der Pause steht die Uhr. Sie zeigt „Pausiert seit 14:50“ mit der Dauer der Pause; nach dem Fortsetzen zählt sie ab dem
  bisherigen Stand weiter und nennt die Pausen („seit 14:05, davon 15 Min. Pause“).
- „Stoppen“ beendet auch eine Pause. „Wechseln zu“ beginnt eine andere Tätigkeit und beendet die Pause ebenfalls.
- Nach acht Stunden ohne Fortsetzen gilt die Erfassung als beendet; Zeiten ändern sich dadurch nicht.
- „Einträge“ zeigt die Teile einzeln, dazwischen „Danach Pause 14:50–15:05 (15 Min.)“. Der Tagesrückblick fragt nach einer
  Pause nicht.
- Pausieren und Fortsetzen gehen überall, wo Stoppen geht: Uhr, iPhone-Leiste, Widget, Live-Aktivität, Menüleiste (⌥⌘P),
  Schnellzugriff und Siri. Der Umschalter (FR-20.12) setzt eine Pause fort. Ein Korrekturstapel (FR-20.11) zählt danach weiter.
- Ausnahme: Das kleine Widget am Mac hat keine Knöpfe. Ein Klick stoppt wie bisher oder setzt eine Pause fort.

### FR-21 — Notenschlüssel [MVP]

Die Lehrkraft legt an einem Leistungsnachweis (FR-15.2) einen Notenschlüssel an: aus der Höchstpunktzahl und einem
Schema entsteht eine Tabelle „ab X Punkten Note Y“, die sie am Blatt liest und als Text teilen kann. Dazu gibt es ein
Feld „Punkte → Note“ und einen Notenspiegel für eine einzelne Arbeit. Kostenlos, Teil des Kerns (FR-13). Wunsch von
Andreas, 2026-12-08; Einzelregeln delegiert.

**Keine Leistungsdaten zu Personen.** Vorgabe von Andreas, 2026-12-08: „Noten der Schüler dürfen nicht abgespeichert
werden. Das ist datenschutzrechtlich nicht vereinbar.“ Keine Note, Punktzahl oder Leistungsangabe wird einer Person
zugeordnet gespeichert – nicht in der Datenbank, im Datenordner, in den Einstellungen, in Protokollen, Rückmeldungen
oder Exporten, auch nicht vorübergehend auf der Platte. Gespeichert wird nur der Schlüssel, also die Regel, nie ein
Ergebnis (siehe Out of Scope).

### FR-21.1 — Schemata, Punkteschritt und Rundung [MVP]

Grenze heißt: „ab so viel Prozent der Höchstpunktzahl gibt es diese Note“. Die Schemata:

- `ihk`: 92, 81, 67, 50, 30 Prozent für die Noten 1 bis 5, darunter 6.
- `linear` (Note = 6 − 5 × Anteil, auf ganze Noten gerundet): 90, 70, 50, 30, 10 Prozent.
- `passMark` (mit Bestehensgrenze `p` in ganzen Prozent, Vorgabe 50, erlaubt 1 bis 99): Note 4 ab `p`; die Noten 1 bis
  4 teilen den Bereich von `p` bis 100 Prozent in vier gleiche Stufen, die Noten 5 und 6 den Bereich unter `p` in
  zwei. Für p = 50: 87,5, 75, 62,5, 50 und 25 Prozent.
- `upperSecondary` (15 Punkte): 95, 90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 33, 27, 20 Prozent für 15 bis 1
  Punkt, darunter 0 Punkte. Das Notenformat gilt hier nicht.
- `custom`: fünf eigene Grenzen, Startwert sind die IHK-Grenzen.

Punkteschritt 1, 0,5 oder 0,25 (Vorgabe 0,5). Höchstpunktzahl: mehr als 0, höchstens 1000 Punkte, ein Vielfaches des
Schritts. Die Mindestpunktzahl einer Note ist die kleinste Punktzahl im Schrittraster, die die Grenze erreicht: Die
Grenze gilt einschließlich, es wird aufgerundet. Die Bestehensgrenze bei `passMark` ist die vierte Grenze und wird
nicht gesondert gespeichert. Die App merkt sich gerätelokal Schema und Schritt des zuletzt gespeicherten Schlüssels
als Vorgabe für den nächsten; das sind keine Personendaten und werden nicht abgeglichen.

### FR-21.2 — Schlüssel am Leistungsnachweis [MVP]

Der Notenschlüssel gehört zum Leistungsnachweis (FR-15.2), nicht zur Klasse: Ein Leistungsnachweis gilt für alle
Klassen seines Jahrgangs, also auch sein Schlüssel. „Vorjahresplan übernehmen“ (FR-15.4) nimmt den Schlüssel mit.
Fehlt er, hat der Leistungsnachweis keinen Notenschlüssel; das ist der Normalfall. Beim Zusammenführen doppelter
Leistungsnachweise (zwei Geräte legen denselben an) bleibt der älteste; hat er keinen Schlüssel und ein
aufgegebenes Duplikat hat einen, wird dessen Schlüssel übernommen, haben beide einen, gilt der des Behaltenen.
Der Schlüssel gehört nicht zum fachlichen Schlüssel eines Leistungsnachweises (Woche, Tag, Art, Titel).

### FR-21.3 — Notenformat: ganze Noten, Tendenzen, Zwischennoten, Kommanoten [MVP]

Wunsch von Andreas, 2026-12-08: „Noten sind als wirkliche Kommazahl von 1–6 darstellbar oder mit 1-2, 2+ usw.“ Das
Notenformat bestimmt, wie die Stufen des Schlüssels heißen; fehlt der Wert oder ist er unbekannt, gilt „ganze Noten“.

- **Ganze Noten:** 1 bis 6.
- **Tendenzen:** Jede Stufe wird in Drittel geteilt, oben „+“, Mitte ohne Zeichen, unten „-“. Bleibt bei der Teilung
  ein Rest, bekommt zuerst die Mitte einen Schritt mehr, dann oben. Es gibt kein „1+“ (oben und Mitte der 1 heißen
  „1“), die 6 bleibt ungeteilt.
- **Zwischennoten:** Die Stufe jeder Note ab 2 wird in Hälften geteilt. Die obere Hälfte heißt „(Note − 1)-Note“
  („1-2“, „2-3“ …), die untere „Note“; bei ungerader Schrittzahl hat die obere Hälfte den kleineren Teil. Die 1 bleibt
  ungeteilt. Reihenfolge: 1, 1-2, 2, 2-3, 3, 3-4, 4, 4-5, 5, 5-6, 6.
- **Kommanoten:** Eine Nachkommastelle, in Zehnteln gerechnet. Innerhalb der Stufe der Note g wird über die Schritte
  linear verteilt: Der höchste Punktwert ergibt g − 0,5 (bei Note 1: 1,0), der niedrigste g + 0,4 (bei Note 6: 6,0),
  kaufmännisch gerundet. Eine Stufe aus einem einzigen Schritt ergibt genau g,0. Jede Kommanote rundet damit auf die
  ganze Note ihrer Stufe; die Tabelle hat eine Zeile je vorkommender Kommanote.

Kosten: Bei wenigen Schritten je Stufe kommen nicht alle Kommanoten vor (IHK, 40 Punkte, Schritt 0,5: 1,9 fehlt), und
in breiten Stufen teilen sich mehrere Punktwerte eine Kommanote. Der Notenspiegel zählt in jedem Format nach ganzer
Note; „1-2“ liegt am oberen Rand der 2 (wie 1,5) und zählt deshalb als 2.

### FR-21.4 — Notenspiegel ohne Namen, nicht gespeichert [MVP]

Der Notenspiegel zählt für eine einzelne Arbeit, wie oft jede Note vorkam, und zeigt Anzahl der Arbeiten,
Durchschnitt und den Anteil der Noten 5 und 6. Die Lehrkraft tippt die Anzahl je Note ein; Namen und Punktzahlen
einzelner Schülerinnen und Schüler gibt es nicht. Der Notenspiegel lebt nur im Speicher des offenen Blatts: Er wird
weder gespeichert noch geteilt noch exportiert, und beim Schließen des Blatts ist er weg. Auch das Feld „Punkte →
Note“ ist ein Rechner, der nichts behält. Geteilt wird nur die Schlüsseltabelle, nie der Notenspiegel – über „In
Dateien sichern“ wäre er sonst ein Export von Leistungsdaten.

Verworfen: „Notenspiegel je Klasse speichern“ [Later], die frühere FR-21.5 des Entwurfs. Eine gespeicherte Verteilung
je Klasse und Arbeit wäre eine Leistungsangabe zu einer Gruppe von höchstens dreißig Personen und damit nach der
Vorgabe von Andreas datenschutzrechtlich nicht vereinbar; auch ein aggregierter Notenspiegel kommt deshalb nicht auf
die Platte. Der Preis: Wer einen Notenspiegel später braucht, tippt ihn erneut ein.

### FR-22 — Sitzplan je Klasse [MVP]

Die Lehrkraft legt je Klasse eine Klassenliste mit Anzeigenamen an, zeichnet den Raumaufbau aus Reihen und Tischen und
legt Sitzregeln und Wünsche fest. Ein Generator erzeugt daraus einen Sitzplan, der alle Sitzregeln einhält und die
Wünsche so gut wie möglich erfüllt, oder sagt, welche Regel ihn verhindert. Der Sitzplan ist in der Stunde abrufbar und
lässt sich auf dem Zweitbildschirm zeigen. Wunsch von Andreas, 2026-12-08; Speichern der Namen gemäß ADR-0021
(Andreas, 2026-12-12), Einzelregeln delegiert. Hauptzweck nach der delegierten Annahme: eine Klasse schnell neu setzen
und in der Stunde nachsehen, wer wo sitzt, auch in der Vertretung (Q-58).

Die Klassenliste gilt je Klasse und Schuljahr: „8b“ ist im nächsten Schuljahr eine andere Gruppe. Klassen sind kein
eigener Datensatz, sondern der Klassenname aus dem Stundenplan (ADR-0005), normalisiert verglichen. Das Schuljahr ist
das eingerichtete, das den Tag enthält (FR-15.1); fehlt es, gilt ab August das laufende Kalenderjahr, davor das vorige.
Klassenliste, Sitzregeln und Sitzpläne sind kostenlos, das Zeigen auf dem Zweitbildschirm gehört zum Einmalkauf (FR-13).

### FR-22.1 — Klassenliste mit Anzeigenamen [MVP]

Im Bereich „Sitzpläne“ (UI-31) stehen die Klassen des Stundenplans im laufenden Schuljahr als Kacheln (UI-38), auch ohne
Personen; die Kachel zeigt den Sitzplan der Klasse verkleinert und ohne Namen. Die Seite der Klasse beginnt mit dem
Sitzplan, darunter stehen die Personen als Tabelle (UI-60). Je Klasse legt die Lehrkraft Personen an: Anzeigename (1 bis 40 Zeichen, Platzhalter „Vorname und Anfangsbuchstabe“) und
wahlweise Geschlecht (`female`, `male`, keine Angabe; einziger Zweck ist der Wunsch „Junge/Mädchen gemischt“). Mehrere
Namen lassen sich auf einmal einfügen, eine Zeile je Name; leere Zeilen und doppelte Zeilen der Eingabe entfallen.
Höchstens 35 Personen je Klassenliste. Vor der ersten Namenseingabe erscheint einmal ein Hinweis: Die Namen liegen am
Datenort, die Regelung der Schule gilt, Verweis auf den Hilfeartikel „Datenschutz“ (ADR-0021, E3).

Eine Person hat genau Anzeigename, wahlweise Geschlecht und ihre Reihenfolge – kein Notizfeld, kein Freitext, kein
Merkmal (siehe FR-22.7). Zwei Geräte, die ohne Verbindung dieselbe Person anlegen, erzeugen zwei Einträge; die
Lehrkraft löscht einen. Gelöscht wird eine Person samt ihrer Sitzregeln; auf Sitzplänen bleibt ihr Platz leer.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Beim Hinzufügen entfallen auch Namen, die schon in der Liste stehen,
mit einem Hinweis. Eine Person zu löschen fragt nach („samt Sitzregeln, ihr Platz bleibt leer“). Gleiche
Anzeigenamen zweier Personen: Q-77.

Geändert 2026-12-17 (UI-31, Andreas): Klassenliste, Sitzpläne und Sitzregeln haben einen eigenen Hauptbereich
„Sitzpläne“; der Eintrag unter „Einrichten“ entfällt. Ursprünglicher Wortlaut (bleibt stehen): „Unter ‚Einrichten ›
Klassen‘ stehen die Klassen des Stundenplans im laufenden Schuljahr, auch ohne Personen.“

Geändert 2026-12-30 (Rückmeldungen aus TestFlight, UI-38, delegiert): Kacheln statt Zeilen, Sitzplan vor den Namen, Löschen
einer Person auch im Blatt „Person bearbeiten“. Ursprünglicher Wortlaut (bleibt stehen): „Im Bereich ‚Sitzpläne‘ (UI-31)
stehen die Klassen des Stundenplans im laufenden Schuljahr, auch ohne Personen.“

Geändert 2027-01-02 (zwei Rückmeldungen aus TestFlight, UI-60, Einzelheiten delegiert): Name und Geschlecht ändert die Lehrkraft
direkt in der Zeile, neue Personen trägt sie in der leeren Zeile am Ende ein, mit Return eine nach der anderen. Gesichert wird beim
Verlassen des Felds. Ein leerer Name wird nicht gesichert, der bisherige kommt zurück; ein zu langer bleibt zum Kürzen stehen. Ein
Name, den es schon gibt, lässt sich nicht neu eintragen; beim Umbenennen ist er erlaubt, und beide Zeilen weisen darauf hin (Q-77).
Ändert ein anderes Gerät den Namen während der Eingabe, gilt das Getippte; eine dort gelöschte Person entsteht nicht neu. Eine ganze
Liste kommt über „Mehrere Namen …“ dazu (einfügen oder Datei, FR-22.9). Löschen steht je Zeile unter „…“, mit Rückfrage; das Blatt
„Person bearbeiten“ entfällt. Ursprünglicher Wortlaut (bleibt stehen): „darunter stehen die Namen mehrspaltig“.

### FR-22.2 — Raumaufbau aus Reihen und Tischen [MVP]

Der Raumaufbau ist ein Raster aus höchstens 10 Reihen und 14 Spalten, Reihe 1 vorne an der Tafel. Jede Zelle ist ein
Platz oder keiner. Plätze bilden Tische (FR-22.10); ohne Tischangaben, also in allen Plänen vor der Änderung vom
2026-12-15, bilden Plätze, die in einer Reihe lückenlos nebeneinander liegen, einen Tisch. Ein neuer Sitzplan
beginnt mit der Vorlage „Reihen“: vier Reihen aus je vier Doppeltischen mit Gängen dazwischen. Plätze werden im Editor
an- und ausgeschaltet; der Aufbau eines anderen Sitzplans der Klasse lässt sich übernehmen, ebenso eine Vorlage
(FR-22.10). Ein Sitzplan trägt Namen,
Raumnamen und Aufbau selbst, einen Raum als eigenen Datensatz gibt es nicht.

Ursprünglicher Wortlaut (bleibt stehen): „Plätze, die in einer Reihe lückenlos nebeneinander liegen, bilden einen
Tisch. Ein neuer Sitzplan beginnt mit vier Reihen aus je vier Doppeltischen mit Gängen dazwischen.“

### FR-22.3 — Sitzregeln und Wünsche [MVP]

Sitzregeln gelten für die Klasse, nicht für einen einzelnen Sitzplan („Max M. nicht neben Tom B.“ gilt auch beim
nächsten Neusetzen). Jede lässt sich ausschalten, ohne sie zu löschen. Sitzregeln (hart, ein Sitzplan hält sie immer
ein):

- **fester Platz:** eine Person sitzt immer auf einem bestimmten Platz;
- **vorne:** eine Person sitzt in den vorderen Reihen (FR-22.10; ohne Angabe die erste Reihe mit Platz; ursprünglicher
  Wortlaut: „in der ersten Reihe mit Platz“);
- **Einzelplatz:** die Plätze neben der Person bleiben frei;
- **nicht nebeneinander:** zwei Personen sitzen nicht „neben“ einander im Sinn von FR-22.10 (am selben Tisch oder
  ohne Gang aneinander; an den Seiten eines U auch übereinander); ursprünglicher Wortlaut: „zwei Personen sitzen nicht nebeneinander.“).

Wünsche (weich, so gut wie möglich): **Junge/Mädchen gemischt** (keine zwei Personen gleichen angegebenen Geschlechts
nebeneinander; ohne Angabe zählt nicht) und **möglichst vorne** (je weiter hinten, desto schlechter). Ein Wunsch bricht
nie eine Sitzregel. Bleibt ein Wunsch unerfüllt, sagt der Editor, wie oft („2 Tische sind nicht gemischt.“).

Unerfüllbares nennt den Grund statt „geht nicht“: zu wenige Plätze, mehr Personen „vorne“ als Plätze vorne („5 sollen
nach vorne, vorne sind 4 Plätze.“), mehr Einzelplätze als möglich, ein fester Platz, den es im Aufbau nicht gibt, zwei
Regeln, die sich direkt ausschließen, oder – nach vollständiger Suche – die Regeln, deren Weglassen einen Sitzplan
ergäbe. Sitzregeln haben keine Begründung und keinen Freitext.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Der Grund „unerfüllbar“ verschwindet, sobald sich Aufbau oder Regeln
ändern.

### FR-22.4 — Sitzplan erzeugen, tauschen, festhalten [MVP]

„Erzeugen“ berechnet einen neuen Sitzplan mit neuem Startwert; erneutes Erzeugen ergibt einen anderen, der dieselben
Regeln einhält. Gleicher Auftrag und gleicher Startwert ergeben auf jedem Gerät denselben Sitzplan. Ist der Auftrag
unerfüllbar, bleibt der bisherige Sitzplan stehen und der Grund erscheint. Von Hand lassen sich zwei Plätze tauschen
und Personen ohne Platz setzen; verletzt das eine Sitzregel, zeigt der Editor die Regel an, der Tausch bleibt (die
Lehrkraft entscheidet). „Festhalten“ legt für die Person auf einem Platz die Sitzregel „fester Platz“ an. Eine Klasse
kann mehrere Sitzpläne haben (etwa je Raum); aktuell ist der zuletzt aktivierte.

### FR-22.5 — Sitzplan in der Stunde ansehen [MVP]

Aus einer Unterrichtsstunde, deren Klasse eine Klassenliste hat, öffnet „Sitzplan“ den aktuellen Sitzplan der Klasse:
nur Anzeigenamen an Plätzen, keine Sitzregeln, kein Geschlecht. Ein Umschalter zeigt die Sicht der Klasse (um 180 Grad
gedreht); andere Sitzpläne der Klasse sind wählbar. Ohne Sitzplan steht eine ruhige Aussage mit dem Weg in den
Bereich „Sitzpläne“. Dasselbe Blatt öffnet auch ohne Stunde „Sitzplan ansehen“ auf der Seite einer Klasse im Bereich
„Sitzpläne“, sobald die Klasse einen Sitzplan und mindestens eine Person hat.

Geändert 2026-12-17 (UI-31, Andreas): Ansehen auch ohne Stunde; der Weg führt in den Bereich „Sitzpläne“. Ursprünglicher
Wortlaut (bleibt stehen): „Ohne Sitzplan steht eine ruhige Aussage mit dem Weg zu ‚Einrichten › Klassen‘.“

### FR-22.6 — Sitzplan auf dem Zweitbildschirm zeigen [MVP]

Nur auf ausdrücklichen Tipp („Am Smartboard zeigen“) zeigt der Zweitbildschirm den Sitzplan aus Sicht der Klasse: nur
Aufbau und Anzeigenamen, nie Regeln oder Geschlecht (ADR-0021, E4). Schließen führt zum Klassenbildschirm, „Dunkel“
merkt sich den Sitzplan als Rückweg. Gehört zum Klassenbildschirm und damit zum Einmalkauf (FR-13); ohne Kauf erscheint
das Kaufangebot.

Geändert 2026-12-16: Der Tipp ist nur eine Anfrage. Der Sitzplan erscheint erst, wenn ein Dialog bestätigt ist, der
Klasse und Sitzplan nennt und sagt, dass die Klasse die Namen sieht; „Abbrechen“ lässt den Bildschirm, wie er ist. Das
gilt für jedes Zeigen, auch für das erneute Wählen in Leiste, Regieansicht und Stundenbühne; gespeichert wird keine
Zustimmung. Nur mit verbundenem Zweitbildschirm (ADR-0024, Vorgabe von Andreas vom 2026-12-16).

Geändert 2026-12-16 (Review-Behebung, delegiert): Der gezeigte Sitzplan schließt von selbst, wenn die laufende
Unterrichtsstunde endet oder eine Stunde einer anderen Klasse beginnt: Der Zweitbildschirm geht zum Klassenbildschirm,
auch als Rückweg aus „Dunkel“, und eine offene Anfrage verfällt. Er bleibt von der Pause in die Stunde und in eine
weitere Stunde derselben Klasse ohne Pause; jedes neue Zeigen fragt wieder. „Zeigen“ im Dialog hebt „Dunkel“ auf.
Verworfen: bei jedem Stundenwechsel schließen – das schlösse den gerade bestätigten Plan, wenn die Lehrkraft ihn in der
Pause öffnet. Offen bleibt, dass der Plan seine Klasse nicht kennt (Q-83).

### FR-22.7 — Schutz der Namen [MVP]

Gemäß ADR-0021: Namen stehen nie in Protokollen, Geräteangaben, Widgets, Benachrichtigungen oder Kurzbefehlen. Solange
eine Oberfläche mit Namen sichtbar ist, bietet die Rückmeldung kein Fensterfoto an (FR-17.4). Sitzregeln und Geschlecht
erscheinen nur im Editor unter „Einrichten“, weil die Tagesansicht per Bildschirmspiegelung für die Klasse sichtbar sein
kann (Q-19). Keine Leistungs- oder Verhaltensangaben, kein Notizfeld je Person, keine Begründung an Regeln (Vorgabe von
Andreas, 2026-12-08). Gelöscht wird nie von selbst; ist das Schuljahr einer Klassenliste vorbei, bietet „Klassen“ das
Löschen an, und „Klassenliste löschen“ entfernt Personen, Regeln und Sitzpläne dieser Klasse.

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Löschen und Umbenennen einer Person, Löschen eines Sitzplans und
„Klassenliste löschen“ beenden die Anzeige auf dem Zweitbildschirm, wenn sie einen betroffenen Namen zeigt; eine
andere Anzeige bleibt. Scheitert das Löschen einer Klassenliste, meldet die App das.

Geändert 2027-01-02 (UI-60, delegiert): Das Geschlecht steht in der Klassenliste der Klassenseite (Bereich „Sitzpläne“, bis 2026-12-17
„Einrichten › Klassen“), vorher in einem Blatt je Person, jetzt in jeder Zeile. Solange das Gerät gespiegelt wird, blendet die App
es dort aus, weil die Klasse dann mitsieht. Sitzregeln stehen weiter nur im Editor; Tagesansicht, Blatt in der Stunde, Ausdruck und
Zweitbildschirm zeigen beides nie (ADR-0021).

Entschieden 2027-01-02 (Andreas): Das Geschlecht steht nicht dauerhaft in den Zeilen. Der Schalter „Geschlecht zeigen“ über der
Klassenliste blendet die Spalte ein; beim Öffnen der Seite ist er aus, gemerkt wird er nicht. Verworfen: immer sichtbar (ein Tipp
weniger, aber jeder Blick über die Schulter liest mit).

### FR-22.8 — Gruppentische, U-Form, Klassenliste ins nächste Schuljahr mitnehmen [Later]

Geändert 2026-12-15: Gruppentische und U-Form sind mit FR-22.10 geliefert; hier bleibt das Mitnehmen einer Klassenliste
ins nächste Schuljahr (mit neuem Klassennamen), das später kommt. Ursprünglicher Wortlaut (bleibt stehen): Gruppentische
und U-Form lassen sich im Raster zeichnen, aber „neben“ gilt nur waagerecht; ein eigenes Modell dafür, und das Mitnehmen
einer Klassenliste ins nächste Schuljahr (mit neuem Klassennamen), kommen später.

### FR-22.10 — Raumvorlagen und Tische [MVP]

Im Modus „Aufbau“ des Editors legt „Vorlage …“ den Raumaufbau in wenigen Tipps an, auf iPad und Mac gleich (Wunsch von
Andreas, 2026-12-15: „Aktuell gibt es 4 Reihen fest. Das muss definierbar sein.“). Vier Vorlagen mit einstellbaren
Zahlen: **Reihen** (Reihen, Tische je Reihe), **U-Form** (Tische hinten, Tische je Seite; die Öffnung zeigt zur Tafel),
**U mit Tischen im U** (wie U-Form, dazu Reihen innen und Tische je Innenreihe) und **Gruppen** (Anzahl Gruppen, Plätze
je Gruppe: 4 als 2 × 2 oder 6 als 2 Reihen × 3 Spalten). Die Tischart (Einzeltisch oder Doppeltisch; bei Gruppen ist die
Gruppe der Tisch) gilt für den ganzen Aufbau; an den Seiten des U stehen Doppeltische senkrecht, sonst wird nichts
gedreht. Das Blatt zeigt eine Vorschau und die Zahl der Plätze im Vergleich zur Klassenliste („32 Plätze für 28
Personen“); passt eine Vorlage nicht in 10 × 14, sagt es vorher, was höchstens geht, und die Zahlenfelder sind auf
passende Werte begrenzt. „Übernehmen“ ersetzt den Aufbau; hat der Plan eine Belegung, fragt es vorher, leert sie und
nennt, wie viele feste Plätze im neuen Aufbau keinen Platz mehr haben (die Sitzregeln bleiben, der Vorabcheck meldet
sie wie bisher). Danach lassen sich Plätze wie bisher an- und ausschalten; ein neuer Platz wird ein Einzeltisch, ein
ausgeschalteter Platz verlässt seinen Tisch, zerfällt der Tisch dabei, werden es zwei.

Tische sind echte Einheiten und bestimmen „neben“ und „vorne“. **Neben** sind zwei Plätze am selben Tisch, die
aneinander grenzen (an einem Gruppentisch alle Plätze der Gruppe), oder an verschiedenen Tischen, die ohne Gang
aneinander grenzen, in einer Richtung, die der Ausrichtung mindestens eines der Tische entspricht. In Reihen sind
damit links und rechts Nachbarn, vorne und hinten nicht; an den Seiten des U sind es die Plätze darüber und darunter;
in der Ecke des U sind der letzte Platz der hinteren Reihe und der erste der Seite Nachbarn. Zwei Einzeltische ohne
Gang sind Nachbarn (Andreas, 2026-12-15); wer Abstand braucht, schaltet Plätze aus. **Vorne** ist „vorne bis Reihe n“,
eine Angabe des Sitzplans; Vorlagen setzen sie (Reihen und Gruppen: vorderste Reihe mit Plätzen; U-Formen: aufgerundete
Hälfte der Seitenlänge, auch Innentische dort; bei „U mit Tischen im U“ zusätzlich die vorderste Innenreihe); ohne
Angabe gilt die erste Reihe mit Platz. „Möglichst vorne“ wertet den Abstand nach Reihen zur hintersten vorderen Reihe; in allen vorderen Reihen kostet ein
Platz nichts (geändert 2026-12-16; ursprünglicher Wortlaut: „wertet weiter den Abstand zur Tafel nach Reihen.“). Der
Vorabcheck „Einzelplatz“ rechnet mit einer oberen Schranke je zusammenhängender Nachbarschaft, sagt also nie fälschlich
„geht nicht“. Die Sicht der Klasse (um 180 Grad gedreht) ist reine Darstellung; „vorne“ und „neben“ gelten am
ungedrehten Aufbau. Gezeichnet werden Tische als zusammenhängende Flächen im Editor, im Blatt der Stunde und am
Zweitbildschirm; Plätze bleiben mindestens 44 pt groß. Das Datenformat wächst nur additiv (ADR-0020): `layoutText`
bleibt gültig und wird weiter geschrieben, die Tischangaben stehen in neuen optionalen Feldern; bestehende Pläne
verhalten sich unverändert. Aussehen von Vorlagenblatt und Tischflächen: Q-71.

### FR-22.11 — Sitzplan drucken [MVP]

Der Sitzplan lässt sich aus dem Editor und aus dem Blatt in der Stunde drucken, auf iPad und Mac über den Druckdialog
des Systems: „Drucken …“ im Editor druckt die Lehrersicht, im Blatt der Stunde die gerade gezeigte Sicht (Lehrersicht
oder Sicht der Klasse). Eine Seite A4 quer, Schwarz auf Weiß, mit Klasse, Namen des Sitzplans, Raum, Datum, Tafel,
Tischflächen und Anzeigenamen; ohne Sitzregeln und ohne Geschlecht (FR-22.7, ADR-0021). Wunsch von Andreas, 2026-12-15
(„ausdrucken“), Auslegung delegiert. Verworfen: nur „Teilen als PDF“ (ein Umweg zum Drucker) und der Druck mehrerer
Pläne auf einmal (kein genannter Bedarf). Der Ausdruck trägt Namen auf Papier; das ist Entscheidung der Lehrkraft und
liegt außerhalb der App (Q-19, ADR-0021).

### FR-22.9 — Namen aus einer Datei übernehmen [MVP]

„Namen hinzufügen“ übernimmt Namen auch aus einer Datei: Excel-Arbeitsmappe (`.xlsx`, erstes Blatt), CSV
(Trennzeichen Semikolon, Komma oder Tabulator) oder Textdatei (ein Name je Zeile), höchstens 5 MB. Die App schlägt
die Spalten für Vor- und Nachname anhand der Überschrift vor („Vorname“, „Nachname“, „Name“), die Lehrkraft kann sie
ändern, die Überschriftzeile ab- oder zuschalten und den Anzeigenamen wählen: „Vorname und Anfangsbuchstabe“
(Vorgabe, „Max M.“), „Vorname und Nachname“ oder „Nur Vorname“. Ohne Nachnamenspalte wird der Name in der Zelle
zerlegt („Max Mustermann“, „Mustermann, Max“). Eine Vorschau zeigt die Namen; „Übernehmen“ setzt sie in das
Eingabefeld von „Namen hinzufügen“, wo sie vor dem Hinzufügen noch geändert werden können. Danach gelten die Regeln von
FR-22.1 (leere und doppelte entfallen, 1 bis 40 Zeichen, höchstens 35 Personen).

Die Datei wird nur gelesen und nicht gespeichert; übernommen werden allein die Anzeigenamen, weitere Spalten (etwa
Geburtsdatum, Adresse) nie (ADR-0021, FR-22.7). Excel wird ohne Fremdbibliothek gelesen (eigener Leser über den
vorhandenen ZIP-Leser des Kern-Pakets).

Ergänzt 2026-12-16 (Review-Behebung, delegiert): Zwei Personen aus der Datei gelten nur dann als doppelt, wenn Vor- und
Nachname gleich sind, nicht schon bei gleichem Anzeigenamen. Eine Textdatei, deren erste Zeile „Nachname, Vorname“
ist (Komma mit Leerzeichen, keine Überschrift) und deren Zeilen höchstens ein solches Komma haben, wird als eine Spalte
gelesen und zerlegt.

Geändert 2027-01-02 (UI-60): Das Blatt „Namen hinzufügen“ öffnet der Knopf „Mehrere Namen …“ über der Klassenliste; das Plus in der
Leiste führt in die leere Zeile der Tabelle.

### FR-23 — Schnellzugriff [MVP]

Am iPad führt ein eigener Eintrag am Ende der Leiste mit höchstens zwei Tipps zu allem, was im Unterricht gerade
gebraucht wird, auch wenn es nicht am heutigen Tag hängt; ⌘K öffnet ihn mit dem Suchfeld. Geöffnet wird immer in
„Heute“ an der zugehörigen Unterrichtsstunde: Nach „Fertig“ steht man in dieser Stunde. Am Mac ändert sich nichts; die
Suche dort bleibt FR-3.7. Wunsch von Andreas, 2026-12-29; Aufbau und Einzelregeln delegiert (UI-34).

Geändert 2026-12-30: Den Schnellzugriff gibt es auch am Mac (FR-23.4); der Satz „Am Mac ändert sich nichts“ gilt nicht mehr.

Abschnitte ohne Inhalt fehlen. Neben FR-23.1 und FR-23.2 zeigt die Startseite je Klasse ihre laufende oder nächste
Unterrichtsstunde und Handgriffe: Arbeitszeit starten und stoppen, Klassenbildschirm zeigen, Sitzpläne, Einrichten.
Kaufsperren (FR-13) gelten unverändert.

### FR-23.1 — Laufende oder nächste Stunde [MVP]

Ganz oben steht die laufende, sonst die nächste stattfindende Unterrichtsstunde – heute, sonst am nächsten
Unterrichtstag – mit Klasse, Fach, Zeit und Thema. Darunter das erste Material betont, höchstens drei weitere, dazu
„Tafel“ und „Stunde zeigen“.

### FR-23.2 — Angeheftet und zuletzt geöffnet [MVP]

Je höchstens acht Materialien mit Name, Klasse, Fach und Tag. „Zuletzt geöffnet“ füllt sich von selbst mit Material, das am
iPad geöffnet wurde; Angeheftetes steht nur unter „Angeheftet“. Sind alle acht Plätze belegt, lässt sich kein neuntes
anheften, bis eines gelöst ist. Läuft eine Unterrichtsstunde, legt „In die laufende Stunde legen“ das Material samt
Lösung und ohne Stiftnotizen (wie FR-3.2) in diese Stunde und öffnet es dort.

Beides liegt nur auf diesem Gerät und besteht nur aus Kennungen von Zuordnungen, ohne Namen von Dateien oder Klassen
(NFR-2). Verworfen: im Datenort speichern und abgleichen – das bräuchte ein neues Datenformat für eine Bequemlichkeit.

### FR-23.3 — Suchen [MVP]

Die Suche findet Material (60 Tage zurück bis 28 Tage voraus), Unterrichtsstunden (heute bis 28 Tage voraus, nach
Klasse, Fach und Thema) und die Bereiche der App. Jedes eingegebene Wort muss am Anfang eines Worts im Titel oder in der
Zeile darunter stehen; Groß- und Kleinschreibung und Umlautpunkte zählen nicht („8b eng“ findet „8b · Englisch“).
Treffer im Titel stehen vor Treffern in der Zeile darunter, bei Gleichstand der nähere Tag. Je Gruppe höchstens acht.

### FR-23.4 — Schnellzugriff am Mac [MVP]

Am Mac öffnet ⌘K, der Knopf oben in der Seitenleiste oder „Darstellung › Schnellzugriff“ aus jedem Bereich eine Palette über
dem Fenster, die sich ganz mit der Tastatur bedienen lässt: tippen, mit ↑ und ↓ wählen, mit ↩ öffnen, mit Esc die Eingabe leeren und schließen.
Inhalt und Suche folgen FR-23.1 bis FR-23.3. Vorgewählt ist die erste Zeile; während einer Unterrichtsstunde mit Material
öffnen ⌘K und ↩ also ihr erstes Material. Die Suche findet zusätzlich die Handgriffe, etwa jede Tätigkeit der
Arbeitszeit. Angeheftetes und zuletzt Geöffnetes gelten je Gerät. Wunsch von Andreas, 2026-12-30; Aufbau delegiert (UI-40).

### FR-20.14 — Mitteilung, wenn ein anderes Gerät startet [MVP]

Auf Wunsch (Vorgabe aus, je Gerät) meldet ein ruhendes iPad oder iPhone, dass die Arbeitszeit auf einem anderen Gerät läuft. Ein Tipp
öffnet die App, und die Live-Aktivität erscheint. Grund: iOS lässt eine App im Hintergrund keine Live-Aktivität beginnen. Die Mitteilung
kommt einmal je Erfassung und nach einer Pause beim Fortsetzen wieder, ohne Ton, nennt weder Klasse noch Tätigkeit, entsteht auf dem Gerät und verschwindet mit Stopp oder Pause.
Sie hängt am Gerätesignal: Sie kann ausbleiben oder nach dem Stopp noch stehen, bis das nächste Signal kommt oder die App öffnet (RISK-22). Vom Nutzer (Andreas, 2026-12-30): „Am Handy gestartet auf dem iPad
sperrbildschirm kommt nichts“.

### FR-24 — Nutzungsdaten mit Zustimmung [Later]

Stimmt die Lehrkraft zu, zählt die App auf diesem Gerät, welche Funktionen sie einrichtet und wie oft benutzt und wo Fehler auftreten,
und sendet das einmal in der Woche in drei Stufen (1–2, 3–9, 10+) mit Geräteart und App-Version an den Rückmeldedienst. Ohne Zustimmung zählt, speichert und sendet sie nichts. Die Frage kommt einmal,
frühestens nach fünf Tagen mit verknüpftem Material oder erfasster Arbeitszeit, nie im Unterricht und nie bei verbundenem
Zweitbildschirm; „Nein danke“ und „Mitmachen“ sind gleich gestaltet, ein Nein wird nicht erneut gefragt. Namen, Klassen, Fächer, Dateinamen,
Notizen, Arbeitszeiten und Kennungen sind nie dabei. Gebaut, aber ausgeschaltet bis zur Freischaltung (Q-107). Wunsch von
Andreas, 2026-12-30 (Q-106); Einzelregeln delegiert (UI-45).

### FR-24.1 — Schalter und „Das wird gesendet“ [Later]

Unter „Einrichten“ schaltet ein Schalter die Nutzungsdaten ein und aus; Ausschalten löscht die Zähler auf dem Gerät und bricht ein
laufendes Senden ab. „Das wird gesendet“ zeigt jede Angabe einer Sendung und den Stand der laufenden und jeder noch nicht gesendeten Woche.

### FR-25 — Videos zeigen [MVP]

Ein Video aus der Ablage öffnet per Tipp in der App. Das Smartboard zeigt nur das Bild, bedient wird am iPad oder Mac: Abspielen,
Pause, zehn Sekunden vor und zurück, Ton aus. Es startet nie von selbst. Sieht die Klasse das Video nicht mehr (anderer Inhalt,
„Dunkel“, Verbindung getrennt), hält es an. Kann das Gerät ein Format nicht abspielen, sagt die App das und öffnet das Video in einer
anderen App. Vom Nutzer (Andreas, 2026-12-30): „Oft werden auch Videos als Material verwendet.“

### FR-25.1 — Ausschnitte eines Videos [MVP]

Zu einem Video legt die Lehrkraft beliebig viele Ausschnitte mit Anfang, Ende und Namen fest. Im Unterricht spielt ein Tipp den
Ausschnitt; an seinem Ende bleibt das Bild stehen. „Ganzes Video“ bleibt immer wählbar. Ausschnitte gehören zur Zuordnung: Sie
wandern beim Schieben und beim Übernehmen für die Parallelklasse mit, die Videodatei bleibt unverändert. Vom Nutzer: „Man will aber
nur bestimmte Ausschnitte oder ganze Videos zeigen.“

Geändert 2027-01-02: Die Reihenfolge der Ausschnitte bestimmt die Lehrkraft. Ein neuer reiht sich nach der Zeit ein; hat sie schon selbst
sortiert, kommt er ans Ende. Von selbst nacheinander laufen sie nicht (UI-46).

### FR-25.2 — Tonausgabe am Video [MVP]

Unter den Tasten steht, wo der Ton des Videos herauskommt, mit dem Namen, den das System nennt. Sieht die Klasse das Bild und bliebe der Ton
in den Lautsprechern von iPad oder Mac, warnt die Zeile schon vor dem Abspielen; das Abspielen hält sie nie auf. Ein Tipp öffnet die Auswahl
des Systems (iPad) oder die Toneinstellungen (Mac). Bei anderen Ausgängen, auch der Kopfhörerbuchse und Bluetooth, nennt die App nur den
Namen: Ob dort die Anlage des Raums hängt, kann sie nicht wissen. Vom Nutzer: „wird der Ton am iPad oder wo abgespielt?! iPad wäre schlecht“.

### FR-26 — YouTube und Videolinks zeigen [MVP]

Ein eingefügter Link steht wie Material an der Stunde. Führt er direkt auf eine Videodatei, gilt FR-25 samt Ausschnitten. YouTube läuft
im offiziellen Player mit denselben Ausschnitten; Werbung bleibt sichtbar, nichts wird heruntergeladen oder überdeckt. Vor dem ersten
YouTube-Video fragt die App einmal, weil dabei Daten an Google gehen. Vor dem Bau zu klären: Q-108.

Geändert 2027-01-02: Links an der Stunde und direkte Videolinks sind als FR-26.1 gebaut. Hier bleibt der YouTube-Player offen; Q-108 ist beantwortet, er kann gebaut werden.

Geändert 2027-01-02 (Player gebaut, Plan 43; Einzelheiten delegiert, UI-62, UI-63):

- **Frage:** Vor dem ersten YouTube-Video sagt die App auf dem Gerät, was Google dabei erfährt. Zur Wahl stehen „Erlauben“ und „In YouTube öffnen“. Vor
  „Erlauben“ geht keine Anfrage an Google. Die Erlaubnis gilt nur für dieses Gerät; „Einrichten“ nimmt sie zurück, auch bei offenem Video.
- **Prüfung:** Vor jedem Video fragt die App bei Google nach Länge, Freigabe zum Einbetten und dem Status „für Kinder“ (Q-108). Ohne Antwort läuft
  nichts. Die Antwort bleibt im Arbeitsspeicher, bis die App endet.
- **Abspielen:** Es beginnt nur auf Tipp. Mit Smartboard steht der Player dort und wird am iPad oder Mac bedient, ohne Smartboard steht er am Gerät.
  Über ihm liegt nichts von der App; ein laufender Timer steht am Smartboard darunter.
- **Ausschnitte** wie bei FR-25.1. Der Anfang kann bis zu zwei Sekunden früher liegen. Nennt der Link eine Startzeit (`t=90`), beginnt „Ganzes Video“ dort.
- **Anhalten:** Sieht niemand den Player mehr (Tafel, Klassenbildschirm, „Dunkel“, Smartboard getrennt oder angesteckt, am iPad die App im
  Hintergrund, am Mac die App ausgeblendet), hält er an und behält die Stelle. Ein minimiertes Fenster am Mac hält ihn nur an, wenn er am Gerät steht;
  am Smartboard läuft er für die Klasse weiter.
- **Geht es nicht,** nennt die App den Grund und bietet „In YouTube öffnen“ an: Einbetten gesperrt, Live-Übertragung, nicht erreichbar (gelöscht, privat,
  kein Netz oder im Schulnetz gesperrt). Die Klasse sieht davon nichts.
- **Werbung** kann kommen und bleibt sichtbar. Am Smartboard lässt sie sich nicht überspringen, weil die Schnittstelle dafür keinen Befehl hat.
- **Ohne Google-Schlüssel** im Bau (eigener Bau, CI) öffnen YouTube-Links weiter im Browser.

Verworfen: zwei Player, für Gerät und Smartboard (doppelte Werbung, laufen auseinander); Bilder vom Player am Gerät (eine Kopie des Inhalts); je Ausschnitt neu laden (kann jedes Mal
Werbung bringen); die Erlaubnis über iCloud abgleichen (die Daten gehen vom einzelnen Gerät aus).

**Stand 2027-01-02:** Der Player ist gebaut, aber noch nicht verteilt und noch an keinem echten Gerät abgenommen. Auch ein CI-Lauf steht aus: Der App-Teil ist
noch nie übersetzt worden. Verteilt wird erst nach der Abnahme am Smartboard (`docs/release/pruefliste.md`, Abschnitt 30).

### FR-26.1 — Links an der Stunde, Videolinks und Streams [MVP]

Über „Material hinzufügen“ › „Link einfügen“ hängt die Lehrkraft eine Internetadresse mit optionalem Namen an die Stunde. Links teilen sich
die Reihenfolge mit den Dateien und wandern beim Schieben, Weiterreichen und Übernehmen mit. Führt die Adresse direkt zu einer Videodatei (MP4,
M4V, MOV) oder einem Stream (HLS, `.m3u8`), gilt FR-25 samt Ausschnitten; nichts wird heruntergeladen oder behalten. Andere Links, auch
YouTube, öffnen im Browser, bis FR-26 und FR-27 gebaut sind. Angenommen wird nur `https` (`http` wird umgeschrieben) und keine Adresse mit
Zugangsdaten. Beim Einfügen ruft die App nichts ab. Live-Übertragungen ohne Ende zeigt sie nicht und sagt das.

Geändert 2027-01-02 (FR-26): YouTube-Links öffnen in der App statt im Browser. Websites öffnen bis FR-27 weiter im Browser.

### FR-27 — Websites zeigen [Later]

Die Lehrkraft öffnet eine Website an der Stunde oder spontan. Das Smartboard zeigt nur die Seite, bedient wird am iPad oder Mac.
„Anhalten“ friert das Smartboard ein, etwa für eine Anmeldung. Websitedaten bleiben auf dem Gerät und lassen sich löschen.

### FR-28 — „Zeigen“: spontan etwas auf das Smartboard bringen [Later]

Ein Knopf zeigt sofort ein Foto, eine Datei, einen Link oder die Zwischenablage (diese erst nach einer Vorschau am Gerät). Das Gezeigte
ist flüchtig; Links und Dateien aus dem Materialordner lassen sich zur Stunde hinzufügen.

### NFR-1 — Material sofort und aktuell verfügbar [MVP]

Im Unterricht öffnet das Material ohne spürbares Warten und ist der aktuelle Stand aus der Ablage
— auch bei unzuverlässigem Schulnetz. Vom Nutzer: „sollen aber sofort und aktuell verfügbar sein“.

### NFR-2 — Keine Daten auf Servern des Produkts [MVP]

**Geändert 2026-11-16 (ADR-0015):** Nutzerdaten – Stundenplan, Abweichungen, Zuordnungen, Material, Stiftnotizen,
Tafelbilder, Jahrespläne, Erscheinungsbild und Zugangsdaten – liegen weiterhin nie auf Servern des Produkts. Einzige
Ausnahme ist eine Rückmeldung (FR-17.3, FR-17.4), die die Lehrkraft ausdrücklich absendet: Sie geht an den
Rückmeldedienst des Betreibers (FR-18). Die App überträgt nie etwas von selbst dorthin. Verworfen: Rückmeldungen über
einen fremden Dienst (z. B. Sentry, UserVoice) – Daten bei einem Auftragsverarbeiter außerhalb der Kontrolle des
Betreibers; nur E-Mail – keine Übersicht, Anhänge verstreut. Ursprünglicher Wortlaut (bleibt stehen):


Stundenplan, Zuordnungen und Material liegen ausschließlich bei der Lehrkraft (Gerät, eigene Ablage,
eigenes Apple-Konto) — das Produkt betreibt keine eigenen Server für Nutzerdaten.

**Ergänzt 2026-12-12 (ADR-0023):** Der Ferienabruf (FR-7.1) fragt auf Tipp der Lehrkraft einen fremden Dienst
(OpenHolidays API) nach den Ferien eines Bundeslands und Schuljahrs. Dabei gehen Land, Bundesland und Zeitraum hinaus,
keine Nutzerdaten; der Dienst sieht die IP-Adresse. Er ist kein Server des Produkts.

**Ergänzt 2026-12-30 (ADR-0027):** Das Gerätesignal läuft über die private iCloud-Datenbank der Lehrkraft und enthält nur
einen Zeitpunkt. Die Entwickler können es nicht lesen.

**Ergänzt 2026-12-30 (ADR-0029):** Zweite Ausnahme sind Nutzungsdaten (FR-24), nur nach Zustimmung und beim Dienst nur als Summen. Der
Satz „Die App überträgt nie etwas von selbst dorthin“ gilt dann nur noch ohne Zustimmung. Bis zur Freischaltung (Q-107) gilt er für
alle; kein ausgelieferter Bau sendet Nutzungsdaten.

**Ergänzt 2027-01-01 (ADR-0033 `proposed`, ADR-0034):** Dritte Ausnahme sind Vertrags- und Lizenzdaten der Schulen: Schule, Ansprechperson,
Rechnungsempfänger, Lizenz und Rechnungen, später Zugangscodes mit freiwilliger Bezeichnung und Zugänge zum Schulportal. Die Schul-App (FR-13.5)
überträgt zusätzlich nur Code, zufällige Gerätekennung und Geräteart; gespeichert wird dazu das Datum der letzten Erneuerung, das weder Schule
noch Betreiber in der Oberfläche sehen. Unterrichtsdaten, Klassenlisten und Arbeitszeiten gehen nie dorthin. Für Frontstage selbst ändert sich nichts.
Ergänzt 2027-01-01 (FR-18.8): Rechnungen und Zahlungserinnerungen verlassen den Dienst nur auf Knopfdruck des Betreibers, per E-Mail an den
Rechnungsempfänger oder als Download; die verschlüsselte Sicherung geht in einen Ordner, den der Betreiber bestimmt.

**Ergänzt 2027-01-02 (FR-26.1):** Spielt die Lehrkraft ein Video aus dem Internet ab, verbindet sich ihr Gerät direkt mit dessen Anbieter; der sieht
wie bei jeder Website die IP-Adresse. Das geschieht nur beim Öffnen, nie beim Einfügen oder Bereithalten.

**Ergänzt 2027-01-02 (FR-26):** YouTube läuft erst nach „Erlauben“. Dann verbindet sich das Gerät direkt mit Google: für die Abfrage zum Video und für den
Player. Google erfährt die IP-Adresse, das Video und dass es mit Frontstage läuft; Klassen, Namen und Stundenplan gehen nicht mit. Cookies und
Zwischenspeicher des Players liegen nur im Arbeitsspeicher und enden mit dem Video. Über Server des Produkts läuft nichts davon.

Ergänzt 2027-01-01 (FR-18.9): Zu den Vertragsdaten gehören auch Schulanfragen, die eine Schule selbst über die Website schickt. Sie liegen
verschlüsselt im Dienst. Daten aus der App sind nicht darunter.

### FR-29 — Daten verschlüsseln [MVP]

Unter „Einrichten“ schaltet die Lehrkraft am iPad oder Mac die Verschlüsselung ein. Die App sagt zuerst, dass alle Geräte aktuell sein
müssen, zeigt den Wiederherstellungscode zum Drucken und Teilen und lässt zwei seiner Gruppen abtippen; erst dann legt sie den Schlüssel
an und stellt den Bestand um. Bis dahin steht auf „Heute“ eine Zeile mit dem Hinweis, außer im Unterricht und bei verbundenem Bildschirm;
„Später“ blendet sie für den Tag aus. Der Code lässt sich jederzeit wieder zeigen. Ausschalten geht nicht: Es legte alles wieder lesbar ab.
Vorgabe von Andreas (NFR-5), Ablauf delegiert (UI-47).

### FR-29.1 — Schlüssel auf weiteren Geräten [MVP]

Andere Geräte bekommen den Schlüssel über den iCloud-Schlüsselbund, über „Gerät koppeln“ oder durch Eingabe des Wiederherstellungscodes.
Fehlt er, steht statt der Bereiche die Eingabe, und die App verändert nichts; „Einrichten“ bleibt erreichbar. Ein vertippter oder fremder
Code wird abgelehnt und nicht gespeichert.

### NFR-3 — Unabhängig vom Ablage-Anbieter [MVP]

Das Produkt funktioniert mit jeder Ablage, die das Tablet einbindet, nicht nur mit OneDrive.

### NFR-4 — Zugangsdaten zu Schulsystemen nur auf dem Gerät [MVP]

Zugangsdaten für eine Stundenplan-Quelle (z. B. Schulmanager) werden nur im sicheren Speicher des
Geräts gehalten und nie an Dritte außer der Quelle selbst übertragen.

Ergänzt 2026-12-16: Solange keine Stundenplan-Quelle mit Zugangsdaten angeboten wird (ADR-0016), gibt es nichts zu
speichern; die Vorgabe und AK-20 gelten wieder, sobald eine angeboten wird.

### NFR-5 — Sensible Daten überall verschlüsselt [MVP]

Die App verschlüsselt sensible Daten selbst, bevor sie sie speichert, gleich an welchem Ort: auf dem Gerät, in iCloud, in OneDrive und beim
Rückmeldedienst. Vom Nutzer (Andreas, 2026-12-31): „sensible daten muss die app egal wo sie die daten abspeichert verschlüsseln!“
Weg und Ausnahmen: ADR-0031 (Q-109), Form: ADR-0032. Gebaut für v0.1.13. Geräteablagen sind immer verschlüsselt, der Datenbestand erst,
wenn die Lehrkraft es einschaltet (FR-29); bis dahin ist der Datenordner in OneDrive lesbar.

## Lieferstufen

- **MVP:** FR-1, FR-1.1, FR-1.3, FR-3, FR-3.1 bis FR-3.6, FR-3.8, FR-3.9, FR-4, FR-4.1 bis FR-4.4, FR-5, FR-5.1, FR-6, FR-6.1, FR-6.2, FR-6.3, FR-7, FR-8, FR-8.1,
  FR-9, FR-11, FR-11.1 bis FR-11.11, FR-12, FR-12.1 bis FR-12.7, FR-13, NFR-1 bis NFR-5, FR-1.2, FR-14, FR-14.1, FR-15, FR-15.1 bis FR-15.6, FR-16, FR-16.1, FR-16.2, FR-17, FR-17.1 bis FR-17.5, FR-18, FR-18.1, FR-18.2, FR-19, FR-19.1, FR-20, FR-20.1 bis FR-20.14, FR-6.4 bis FR-6.7, FR-21, FR-21.1 bis FR-21.4, FR-7.1, FR-22, FR-22.1 bis FR-22.7, FR-22.9, FR-22.10, FR-22.11, FR-19.2, FR-19.3, FR-19.4, FR-19.5, FR-23, FR-23.1 bis FR-23.4, FR-25, FR-25.1, FR-25.2, FR-26, FR-26.1, FR-29, FR-29.1, FR-18.5 bis FR-18.10 (geprüfte Zahl: 135). FR-2 und FR-5.1 bestätigt (Q-3, Q-4); FR-2 am 2026-11-20 zurückgestellt (ADR-0016).
- **Later:** FR-2, FR-2.1, FR-2.2, FR-3.7, FR-10, FR-13.1, FR-13.2, FR-6.8, FR-22.8, FR-18.3, FR-18.4, FR-24, FR-24.1 (die letzten vier gebaut, nicht freigeschaltet; Q-107), FR-27, FR-28, FR-13.3 bis FR-13.5.

## Out of Scope

- Ersatz für PowerPoint beim Bearbeiten — Folien, Animationen, Übergänge und Videos bleiben PowerPoints Sache; die Anzeige
  zeigt Präsentationen aus OneDrive selbst (FR-6.4). Keynote wird nicht ersetzt. Geändert 2026-12-16; ursprünglicher
  Wortlaut (bleibt stehen): „Ersatz für PowerPoint/Keynote beim Präsentieren — die Lehrkraft präsentiert und zeichnet
  darin weiter.“
- Die Tafel als Notiz-App: Textfelder, Formen und frei eingefügte Bilder gibt es nicht — die Tafel bleibt Stift auf Seite, ergänzt um Kamera, Vorlage und Abdecken (Q-24).
- Eigene Cloud-Ablage für Material — Material bleibt in der Ablage der Lehrkraft (NFR-2).
- Schüler-, Eltern- und Verwaltungsfunktionen. Ausnahme: Anzeigenamen für den Sitzplan (FR-22, ADR-0021).
  Ergänzt 2027-01-01: Schulen verwalten ihre Zugangscodes (FR-13.3); Unterrichtsfunktionen für die Schulverwaltung wie Vertretungsplan oder
  gemeinsame Pläne bleiben ausgeschlossen.
- Buchhaltung: Ausgaben, EÜR, Steuererklärung und Bankanbindung; ebenso Online-Bezahlung und Selbstregistrierung von Schulen (FR-18.8).
  Geändert 2027-01-01 (FR-18.9): Eine Schule kann über die Website unverbindlich anfragen. Ausgeschlossen bleiben Online-Bezahlung und ein Konto oder
  Zugang, den sich eine Schule selbst anlegt.
- Geteilte Tablets mit mehreren Lehrkräften (An- und Abmelden je Person) — das Tablet ist persönlich (Q-13); siehe ADR-0002.
- Android-Tablets und Windows, vorerst — siehe ADR-0001.
- Speichern von Noten oder Leistungen einzelner Schülerinnen und Schüler — datenschutzrechtlich ausgeschlossen (Andreas, 2026-12-08). Auch Notenspiegel werden nicht gespeichert (FR-21.4). Gilt unabhängig vom Sitzplan.

## Kennzahlen

- Q-12 (noch offen): Ohne eigene Server gibt es keine Nutzungsmessung; woran Erfolg gemessen wird, ist ungeklärt.
- Ergänzt 2026-12-30: Mit FR-24 lässt sich nach der Freischaltung messen, welche Funktionen benutzt werden. Welche Zahl Erfolg bedeutet,
  bleibt offen.

## Risiken

### RISK-1 — Inoffizielle Schulmanager-Anbindung bricht oder ist unzulässig

Schulmanager Online hat keine offizielle Schnittstelle; inoffizielle Bibliotheken warnen selbst vor
Risiken und vor häufigen Abfragen. Umgang: Import nur auf ausdrücklichen Wunsch der Lehrkraft und
selten — einmal je Morgen und auf Knopfdruck, nicht dauernd (ADR-0004) —, von Hand gepflegter
Stundenplan bleibt immer möglich (FR-1), parallel den Anbieter nach einer offiziellen Partnerschaft
fragen. Ob die inoffizielle Schnittstelle für Lehrerkonten Stundenplan und Vertretungen liefert, ist
ungeprüft (Q-16). Ergänzt 2026-11-13: Für den Import wird kein Geld verlangt (FR-13.1), damit ein
Ausfall keine bezahlte Funktion trifft. Ergänzt 2026-11-20: Weil die Zulässigkeit (Recht, Datenschutz)
ungeklärt ist, ist die Anbindung abgeschaltet und nicht mehr erreichbar; der Baustein bleibt im Code,
Zugangsdaten werden vom Gerät gelöscht (ADR-0016). Das Risiko ruht, bis die Anbindung wieder eingeschaltet wird.

### RISK-7 — Schulen können den Einmalkauf nicht sammelweise kaufen

In-App-Käufe lassen sich laut Apple nicht über den Sammelkauf in Apple School Manager erwerben und
verteilen. Kauft eine Schule für ihr Kollegium, erreicht sie die Freischaltung aus FR-13 so nicht.
Umgang: Zielgruppe sind zunächst Lehrkräfte mit eigenem Tablet (Q-13), die selbst kaufen; fragen
Schulen, folgt die Schulversion (FR-13.2).

Geändert 2027-01-01: Schulen kaufen eine Schullizenz direkt beim Betreiber, per Rechnung, und nutzen eine eigene App (FR-13.2, ADR-0033). Das Risiko
bleibt, bis Apple geantwortet hat (Q-114, RISK-27).

Ergänzt 2027-01-01: Für Abos bietet Apple inzwischen Mehrplatzlizenzen an, auch über Apple School Manager (gesehen in App Store Connect).
Sie sind bei Jahres- und Monatsabo abgeschaltet (Andreas), damit Schulen die Schullizenz mit Staffel nehmen. Der Einmalkauf bleibt Einzelkauf.

### RISK-9 — Abgleich über einen Ordner in der Ablage ist langsamer und anbieterabhängig

**Geändert 2026-11-14 (ADR-0012):** Statt vom Verhalten einzelner Ablage-Anbieter hängt der zweite
Datenort jetzt an Microsoft: Abgleich nur mit Netz und gültiger Microsoft-Anmeldung auf jedem Gerät;
die Berechtigung `Files.ReadWrite` kann ein Schulträger für Nutzerzustimmung sperren (Q-34); ob die
Änderungsabfrage (Delta) auf dem App-Ordner bei Schulkonten geht, ist am Gerät zu prüfen (Q-33, Rückfall:
Ordner auflisten). Umgang: Stand des Abgleichs sichtbar machen, offline lokal weiterarbeiten, früh mit
einem privaten und einem Schulkonto am Gerät prüfen. Ursprünglicher Wortlaut (überholt):

Mit dem Datenort „Ordner in der Ablage“ (FR-14, ADR-0010) bestimmt der Ablage-Anbieter, wann eine am
Mac vorbereitete Zuordnung auf dem iPad ankommt; manche Anbieter laden Dateien erst beim Öffnen und
erzeugen bei gleichzeitigem Schreiben Konfliktkopien. Umgang: eine Datei je Datensatz, Konfliktkopien
erkennen und zusammenführen, Stand des Abgleichs sichtbar machen; früh mit OneDrive, Google Drive und
iCloud Drive am Gerät prüfen.

### RISK-8 — Der Name „Pult“ ist als Software-Marke bereits in Gebrauch

Die Pult GmbH vertreibt unter „PULT“ Software für Arbeitsplatz- und Besuchermanagement, mit Apps im App
Store (u. a. „PULT Visitors Kiosk“, iPad) und rund 180 Bewertungen auf einem Vergleichsportal (Stand
2026-11-13). Software gehört zu derselben Markenklasse (9, ggf. 42) wie dieses Produkt; ob die Pult GmbH
eine eingetragene Marke hält, ist nicht geprüft – die Register DPMA und EUIPO ließen sich nicht
automatisch abfragen. Folge bei einer Kollision: Umbenennen nach dem Start, mit Verlust von
App-Store-Auftritt und Bekanntheit. Umgang: vor jedem öffentlichen Auftritt (TestFlight-Einladungen
außerhalb des eigenen Kreises, App-Store-Eintrag) Register prüfen; bis dahin bleibt „Pult“
Arbeitsname (Q-29).

Ergänzt 2026-11-13: Umgang gewählt – der Name ist gewechselt auf „Frontstage“ (Q-1). Für den neuen
Namen gilt dasselbe Risiko in anderer Form: „Frontstage“ ist ein allgemeines englisches Wort, das
Firmen außerhalb der Schule nutzen; eine Lehrer-App dieses Namens fand die Websuche nicht. Ob es als
Marke in Klasse 9 oder 42 eingetragen ist, ist ungeprüft (Q-31).

### RISK-2 — Öffnen aus der Ablage ohne AutoSpeichern

Öffnet PowerPoint eine Datei, die über die Dateien-App eines Ablage-Anbieters kommt, möglicherweise
nicht als Cloud-Dokument, landen Notizen erst verzögert in der Ablage. Umgang: früh auf einem echten
iPad prüfen; für OneDrive greift FR-5.1.

### RISK-3 — Schulnetz unzuverlässig

Im Schulnetz brechen Verbindungen ab (beobachtet beim Ausgangsfall). Umgang: NFR-1; wie Material
vorab verfügbar gemacht wird, entscheidet eine tiefere Ebene.

### RISK-4 — Verteilung nur über Apple

Eine Tablet-App lässt sich dauerhaft nur über ein Apple-Entwicklerkonto (TestFlight/App Store)
verteilen. Umgang: Konto vor dem ersten Test mit Lehrkräften einrichten.

### RISK-5 — Präsentieren in fremden Apps liegt außerhalb des Produkts

Öffnet Material in einer anderen App (PowerPoint, Word), bestimmt allein diese, was der Bildschirm im
Klassenraum zeigt – das Produkt ist dann im Hintergrund. Ob PowerPoint auf dem Tablet über AirPlay
Folie und Referentenansicht trennt und Zeichnungen dabei auf dem Bildschirm erscheinen, ist ungeprüft
(Q-22). Beim Wechsel zwischen dem Produkt und der anderen App kann der Bildschirm kurz das Tablet-Bild
zeigen. Umgang: früh mit echtem Tablet und Apple TV prüfen; FR-6.2 sagt nur zu, was das Produkt selbst
anzeigt.

### RISK-6 — Die erste Version wächst über den Kern hinaus

Mit Klassenbildschirm und Tafel (FR-11, FR-12 samt Unterpunkten) kamen am 2026-11-13 elf Anforderungen
in den MVP, auf ausdrücklichen Wunsch („später gleich mit aufnehmen“). Der Kern – Material ohne Suchen
öffnen – wird dadurch später fertig, und die Tafel kann zur Notiz-App auswachsen, die das Produkt nicht
sein will (Q-24). Umgang: Der Umsetzungsplan baut den Kern zuerst (Stundenplan, Zuordnen, Tagesansicht,
Öffnen) und Klassenbildschirm und Tafel danach, sodass ein Test mit Lehrkräften nicht auf sie warten
muss.

### RISK-10 — Jahrespläne wachsen über die Jahre und belasten den Abgleich

Jahrespläne werden nie gelöscht, damit der Rückblick (FR-15.3) funktioniert. Bei vier Fach-Jahrgang-
Kombinationen mit je rund 40 Unterrichtswochen kommen jährlich etwa 160 Planwochen und einige Dutzend
Leistungsnachweise dazu, nach zehn Jahren rund 2 000 Datensätze. Beim Datenort OneDrive ist jeder davon
eine eigene Datei; ein neu gekoppeltes Gerät lädt sie alle beim ersten Abgleich (RISK-9), und das
Zusammenführen nach dem Abgleich lädt bisher alle Datensätze vollständig. Dazu kommt, dass ein zweites
Gerät mit einer älteren App-Version die neuen Datensatzarten nicht kennt und sie nicht anzeigt. Umgang:
nur leere Planwochen gar nicht speichern; Zusammenführen der Jahrespläne getrennt vom übrigen Bestand;
beim ersten Abgleich den Fortschritt zeigen; vor dem Start beide Geräte auf dieselbe App-Version bringen.
Ab etwa 5 000 Datensätzen messen, wie lange ein erster Abgleich dauert.

### RISK-11 — Rückmeldungen tragen Schul- und Personendaten zu den Entwicklern

Ein Bildschirmfoto der Tagesansicht zeigt Klassen, Fächer und Dateinamen, ein Foto aus der Mediathek kann
Schülerinnen und Schüler zeigen, und der Text kann Namen enthalten. Mit der Rückmeldung (FR-17.3, FR-17.4)
landen diese Daten im Postfach der Entwickler – außerhalb des Geräts der Lehrkraft. Umgang: Die App
verschickt nichts von selbst; die Lehrkraft sieht die vollständige Mail vor dem Senden; das Fensterfoto
wird nur angeboten und erst auf ihren Tipp beigelegt, jedes Bild ist entfernbar, Schwärzen deckt vollständig ab, ein Hinweis erinnert daran; Geräteangaben
sind voreingestellt aus und enthalten nie Namen oder Inhalte. Eingehende Rückmeldungen sind
personenbezogene Daten: Die Datenschutzerklärung muss den Weg nennen, das Postfach wird nur dafür genutzt
und regelmäßig geleert (Q-42).

Geändert 2026-11-16 (ADR-0015): Rückmeldungen landen bevorzugt im Rückmeldedienst (FR-18) statt im Postfach; der
Umgang gilt dort entsprechend, mit Zustimmung vor dem ersten Senden (FR-17.3), automatischer Löschung nach zwölf
Monaten und Löschung auf Anfrage (FR-18.2).

Ergänzt 2026-12-12 (FR-22.7, ADR-0021): Solange eine Oberfläche mit Namen von Schülerinnen und Schülern sichtbar ist
(Klassenliste, Sitzplan-Editor, Sitzplan in der Stunde), bietet die Rückmeldung kein Fensterfoto an.

Ergänzt 2026-12-16: Sicherungskopien des Dienstes enthalten gelöschte Rückmeldungen weiter; die Frist dafür ist offen
(Q-82).

Ergänzt 2027-01-01: In der täglichen Sicherung des Dienstes (FR-18.8) bleiben sie bis zu 30 Tage, ohne Bilder. Für Abzüge von Hand ist die Frist
weiter offen (Q-82).

### RISK-12 — Betrieb eines eigenen Dienstes

Mit dem Rückmeldedienst (FR-18) betreibt das Produkt erstmals einen Server: Er kann ausfallen, braucht
Sicherheitsupdates (Basis-Image, Python-Pakete), ist aus dem Netz erreichbar (Spam, Überflutung, Angriffe auf die
Verwaltungsseite) und macht den Betreiber zum Verantwortlichen nach DSGVO (Verzeichnis der Verarbeitung, Auskunft,
Löschung, Datenschutzerklärung, Auftragsverarbeitung mit dem Hoster). Der App-Schlüssel ist aus der App auslesbar und
schützt nur schwach. Umgang: Ein Ausfall bricht nichts – die App fällt auf Mail und Teilen zurück und behält den
Entwurf; ein Container, keine weiteren Dienste; Begrenzung je Adresse und Größenlimits; Verwaltungsseite nur mit
Passwort, sicheren Cookies, CSRF-Schutz und begrenzten Anmeldeversuchen; Image regelmäßig neu bauen; tägliche Sicherung
des Volumes; App Attest als spätere Stufe (ADR-0015). Domain `frontstage.grathwohl.dev` (bis 2026-12-02 `teach.grathwohl.dev`), eigener Server mit Cloudflare Tunnel (Q-43).

Ergänzt 2026-12-30: Mit Nutzungsdaten (FR-24) kommt eine zweite, laufende Verarbeitung dazu. Umgang: nur mit Einwilligung, nur Summen,
eigene Begrenzung, damit sie keine Rückmeldung verdrängt; Checkliste vor der Freischaltung in `docs/release/nutzungsdaten-texte.md`.

Ergänzt 2027-01-01: Mit Schulen und Rechnungen (FR-18.5, FR-18.8) liegen Kundendaten im Dienst. Umgang: verschlüsselt abgelegt, zweiter Faktor
vor der ersten Schule (FR-18.7). Mit der Schul-App (FR-13.5) hängt erstmals eine bezahlte Funktion am Dienst; eine Störung überbrückt sie bis zu 30 Tage.

Ergänzt 2027-01-01 (FR-18.8): Der Dienst sichert seine Datenbank selbst, verschlüsselt und täglich. Drei Kosten: Geht der `DATA_KEY` verloren, sind
Bestand und Sicherungen unlesbar. Gelöschte Daten bleiben bis zu 30 Tage in den Sicherungen. Wer E-Mails verschicken will, muss dem Dienst einen Weg
ins Internet öffnen, den er bisher nicht hat; ohne das bleibt Herunterladen. Ob der Ordner der Sicherung auf einem zweiten Gerät liegt, kann der
Dienst nicht prüfen.

### RISK-13 — Unterrichtszeit früherer Wochen folgt dem heutigen Stundenplan

Unterrichtsstunden werden berechnet, nicht gespeichert (Architektur, Datenmodell). Ändert sich der Stundenplan im
Schuljahr, rechnet die Auswertung auch frühere Wochen mit dem neuen. Umgang: hinnehmbar für einen persönlichen
Überblick; die Auswertung nennt die Unterrichtszeit als berechnet; wer es genau braucht, schaltet das Zählen ab und
trägt Unterricht von Hand ein (FR-20.3). Ein gespeicherter Wochenstand wäre die spätere Abhilfe.

### RISK-14 — Umwandlung und Zurückschreiben hängen an Microsoft

Die Folien-Fassung (FR-6.4) entsteht bei Microsoft; die Dokumentation nennt eine Grenze von 2 MB, Berichte zeigen
größere Dateien, aber auch Abbrüche nach etwa 30–45 s und ab etwa 100 Folien. Das Zurückschreiben (FR-6.6) ändert die
Datei der Lehrkraft. Umgang: Scheitert die Umwandlung, öffnet PowerPoint wie bisher; Fassungen werden morgens
bereitgehalten; Zurückschreiben nur auf Tipp, nur Hinzufügen, mit Prüfung auf zwischenzeitliche Änderung (eTag) und
Ersatzbild wie PowerPoint selbst; geprüft in PowerPoint für das Web am 2026-12-01, am Mac und iPad noch zu bestätigen.

Bekannte, bewusst getragene Kosten des Übernehmens (Abschlussprüfung 2026-12-02): Hat ein anderes Gerät dieselbe
Unterrichtsstunde geöffnet, kann es übernommene Striche beim nächsten Schreiben seiner Notizen wieder in die Stunde
tragen – sie erscheinen dann doppelt (in der Präsentation und als Notiz), gehen aber nicht verloren. Geht die Antwort
auf den letzten Teil des Hochladens verloren, meldet die App einen Fehler, obwohl die Datei schon geschrieben ist; ein
erneutes Übernehmen fügt die Freihand dann ein zweites Mal ein. Beides lässt sich in PowerPoint löschen; die
Versionsgeschichte von OneDrive bleibt das Sicherheitsnetz.

Geändert 2026-12-29 (direktes Speichern, ADR-0026): Das doppelte Einfügen nach verlorener Antwort ist behoben – die App
erkennt dieselbe Freihand an der Folie wieder. Bleibt ein Rest: Kommen zwischen Abbruch und Wiederholung neue Striche auf
dieselbe Folie, gilt die Freihand als andere und die älteren stehen doppelt. Zugleich schreibt die App häufiger, und die
Warnung vor der am Mac offenen Präsentation steht nur noch in der einmaligen Frage und in der Hilfe; Konfliktkopien und das
Zurücktragen durch ein zweites Gerät werden dadurch wahrscheinlicher.

Präsentation am Mac noch offen (Prüfnotiz 2026-12-03): Über Graph lässt sich eine offene PowerPoint-Sitzung nicht
erkennen. Bei Schulkonten lehnt OneDrive den Upload laut Berichten mit 423 ab (die App ändert dann nichts); bei
persönlichen Konten ist das unbelegt. `If-Match` schützt nur Stände, die PowerPoint schon hochgeladen hat – nicht
Änderungen, die am Mac offline warten. Lädt die App in diesem Fall hoch, meldet PowerPoint am Mac beim Wiederverbinden
einen Konflikt oder es entsteht eine Kopie mit dem Computernamen. Umgang: Die Bestätigung des Übernehmens sagt jedes
Mal, die Präsentation in PowerPoint zuerst zu schließen (FR-6.6, UI-20); eine Sperre nach dem Änderungszeitpunkt wurde
verworfen (verfehlt „seit gestern offen, nichts geändert“ und sperrt kurz nach dem Schließen). Am Gerät zu prüfen
(AK-84): Schulkonto und persönliches Konto mit am Mac offener Präsentation; Mac offline mit ungespeicherter Änderung.

### RISK-15 — Dienstliche Daten auf privaten Geräten

Stundenplan, Klassen, Leistungsnachweise, Tafel- und Kamerabilder sind dienstliche, teils personenbezogene Daten. Viele
Länder verlangen für ihre Verarbeitung auf privaten Geräten eine Genehmigung der Schulleitung oder eine
Dienstvereinbarung; iCloud ist ein US-Anbieter, Dienst-iPads stehen oft unter MDM. Für die Lehrkraft ist das der
häufigste Einwand vor der Installation, und das Produkt sagt dazu bisher nichts. Umgang: ein Hilfeartikel
„Datenschutz an der Schule“ mit Hinweis auf Genehmigung bzw. Dienstvereinbarung, OneDrive des Schulträgers als
Datenort benennen, ein Muster-Infotext für die Schulleitung. Keine Rechtsberatung; die Lage je Land ist nicht geprüft
(Q-10). Aus dem Review vom 2026-12-03. Ergänzt 2026-12-12: Mit dem Sitzplan (FR-22, ADR-0021) kommen Anzeigenamen
von Schülerinnen und Schülern dazu; der Hilfeartikel „Datenschutz“ nennt das, und vor der ersten Namenseingabe
erscheint ein Hinweis (RISK-18).

### RISK-16 — Datenformat nach dem ersten Production-Deploy nur noch erweiterbar

Das CloudKit-Schema lässt sich nach dem Deploy in die Production-Umgebung nur noch erweitern, und das Format des
Datenordners (ADR-0012) kennt bisher nur Version 1. Ohne Versionsplan für das SwiftData-Schema und ohne Regel, wie ein
älteres Gerät Datensätze eines neueren liest und zurückschreibt, kann eine spätere Modelländerung Daten auf einem der
beiden Wege verlieren oder den Start verhindern (heute endet ein nicht zu öffnender Datenspeicher in einem Absturz bei
jedem Start). Umgang: vor dem ersten TestFlight-Lauf mit Production-Schema einen Versionsplan festlegen (ADR), nur
additive optionale Felder, unbekannte Felder im Datenordner beim Zurückschreiben erhalten, ein Test „alte Version
liest neuen Datensatz“ und ein Wiederherstellungsweg statt Absturz. Umgesetzt mit Teilplan 19 (ADR-0020). Seit 2026-12-30 ist das Schema in Production, die Grenze gilt also ab jetzt. Aus dem Review vom 2026-12-03. Grenzen des Umgesetzten (Abschlussprüfung Teilplan 19): Das Kappen von Zeitstempeln wirkt nur beim Lesen fremder Dateien; ein Gerät mit falscher Uhr hat im eigenen Buch `updatedAt` in der Zukunft, übernimmt deshalb lange keine fremden Änderungen an diesen Datensätzen und überschreibt sie bei seiner nächsten Änderung. Gekappt wird auf `now`, das nie vor `dirtySince` und vor dem Zeitpunkt der letzten lokalen Änderung liegt (ergänzt 2026-12-16), sodass eine Datei mit Zukunftsdatum eine ausstehende lokale Änderung schlägt. Hinnehmbar bis zum Pilot; zeigt er falsch gehende Uhren, wird Option 3 aus ADR-0020 (Versionsnummer je Datensatz) wieder aufgegriffen. Außerdem bleiben nur Schlüssel der obersten Ebene von `payload` erhalten (siehe `docs/ARCHITECTURE.md`, Datenformat erweitern).

### RISK-17 — Zuordnungen früherer Tage folgen dem heutigen Stundenplan

Wie RISK-13, aber für Material und Notizen: Unterrichtsstunden werden aus dem einen aktiven Stundenplan berechnet; die
gespeicherten Gültigkeitszeiträume des Stundenplans gehen in keine Berechnung ein. Ändert sich der Plan im Halbjahr,
können Zuordnungen und Stiftnotizen vergangener Tage keiner berechneten Stunde mehr entsprechen. Befund aus dem Lesen
des Codes, nicht am Gerät belegt. Umgang: vergangene Tage nach dem damals gültigen Plan rechnen oder betroffene
Zuordnungen bei einer Planänderung ausdrücklich umschlüsseln; bis dahin bekannt und hinnehmbar, weil der Pilot im
laufenden Halbjahr beginnt. Aus dem Review vom 2026-12-03.

### RISK-18 — Namen Minderjähriger in der App

Mit dem Sitzplan (FR-22) speichert die App erstmals Personendaten Minderjähriger: Anzeigenamen, wahlweise Geschlecht und
Sitzregeln, abgeglichen über iCloud bzw. OneDrive (ADR-0021). Umgang gemäß ADR-0021: so wenig wie möglich (kein
Nachname-Feld, kein Notizfeld, keine Begründung an Regeln), Hinweis vor der ersten Namenseingabe, Löschangebot nach dem
Schuljahr, Namen nie in Protokollen, Geräteangaben, Widgets oder Rückmeldungen (kein Fensterfoto auf Oberflächen mit
Namen), Regeln nur im Editor, Geschlecht nur in der Klassenliste nach „Geschlecht zeigen“ und dort nie im gespiegelten Bild (FR-22.7). Restrisiko: Die Tagesansicht kann per Bildschirmspiegelung für die Klasse
sichtbar sein (Q-19; für das Blatt „Sitzplan“ Q-72), und ein Sitzplan auf dem Smartboard kann fotografiert werden; beides
liegt bei der Lehrkraft. Den Sitzplan zeigt der Zweitbildschirm erst nach Bestätigung im Dialog (ADR-0024). Ob
eine Schule Namen auf privaten Geräten und am gewählten Datenort zulässt, regelt die Schule, nicht die App (RISK-15).

### RISK-19 — Direkt gewähltes OneDrive-Material hängt an Graph und der Zustimmung

Direkt gewähltes Material (FR-3.5) erreicht die App nur über Microsoft Graph. Schulmandanten können die Zustimmung zu
`Files.ReadWrite` per Richtlinie sperren; dann bleiben Stiftnotizen nur in den App-Daten. Ohne Netz und ohne vorher
bereitgehaltene Fassung öffnet ein PDF nicht, und iPadOS darf den Zwischenspeicher bei Platzmangel leeren. Schreiben
zwei Geräte binnen Sekunden in dieselbe Notiz-Datei einer Stunde, kann ein Stand den anderen überschreiben (der Abgleich
liest vor dem Schreiben neu, sperrt aber nicht). Umgang: Bereithalten beim Zuordnen und beim Öffnen der App, „älterer
Stand“ nie still zeigen, Ersatz in den App-Daten; am Gerät mit Schulkonto prüfen (AK-101, AK-102).

### RISK-20 — Ferien hängen an einem fremden Dienst
Die Ferien kommen live aus der OpenHolidays API (ADR-0023), einem kleinen offenen Datenprojekt ohne Zusage zu
Verfügbarkeit oder Ratenbegrenzung; die Daten pflegt eine Gemeinschaft, ihre Herkunft je Land ist nicht geprüft
(`docs/research/ferien-quellen.md`). Der Dienst kann ausfallen, seine Schnittstelle ändern oder eingestellt werden,
und ein Termin kann falsch sein. Umgang: Abruf nur auf Tipp, Vorschau vor jedem Übernehmen, kein Teilübernehmen bei
Fehlern oder leerer Antwort, übernommene Zeiträume bleiben bei einem Ausfall stehen, jeder Zeitraum lässt sich
entfernen und von Hand eintragen (FR-7). Kern-Tests halten das Antwortformat fest. Bricht der Dienst dauerhaft weg,
ist der Rückweg die verworfene Option „mitgeliefert“ aus ADR-0023 (dieselben Rohdaten, ODbL).

### RISK-21 — Klassenlisten auf dem iPhone

Mit dem Datenort iCloud liegt der ganze Datenbestand auch auf dem iPhone, also auch die Anzeigenamen der Klassenlisten
(RISK-18), obwohl die App dort nichts davon zeigt. Ein Telefon geht eher verloren als ein iPad und wird öfter
herumgereicht. Umgang: „Einrichten“ sagt es am iPhone und nennt OneDrive als Ausweg, denn damit lädt das iPhone keine
Klassenliste (ADR-0025, E2), und was vorher über iCloud kam, entfernt die App beim nächsten Start; die Daten schützt die Gerätesperre von iOS. Restrisiko: Ob die Schule Namen auf einem privaten
Telefon zulässt, regelt die Schule (RISK-15).

### RISK-22 — Der Sofort-Abgleich hängt an Apple und Microsoft

Ruhende Geräte erfahren von einer Änderung nur durch eine stille Mitteilung aus iCloud (FR-20.1). Apple sichert sie nicht zu:
Stromsparmodus, eine von Hand beendete App oder eine andere Apple-ID verhindern sie. Bei offener App fragt Frontstage
OneDrive alle fünf Sekunden; sehr viele gleichzeitig offene Geräte einer Schule könnte Microsoft drosseln. Umgang: Vor
einem Stopp aus Widget oder Siri holt die App den aktuellen Stand; beim Öffnen gleicht sie immer ab; bei Drosselung wartet
sie so lange, wie Microsoft verlangt (ADR-0027). Restrisiko: Ein Widget oder die Mitteilung (FR-20.14) zeigt eine gestoppte Erfassung noch
eine Weile als laufend. Die gespeicherten Zeiten stimmen trotzdem.

### RISK-23 — Nutzungsdaten einer kleinen Testgruppe

Senden nur wenige Geräte, lässt sich aus Summen auf Einzelne schließen, und die Zahlen sagen wenig über alle Lehrkräfte. Der auslesbare
App-Schlüssel erlaubt zudem erfundene Sendungen. Umgang: Freischaltung erst ab etwa 20 Geräten (Q-107), nichts unter fünf Geräten
anzeigen, Zahlen als Hinweis und nicht als Beweis lesen.

### RISK-24 — Große Videos

Ein Video ist oft hundertmal so groß wie ein Arbeitsblatt. Liegt es noch in der Cloud, reicht das Schulnetz kurz vor der Stunde
womöglich nicht. Umgang: Bereithalten lädt auch Videos, die Kachel zeigt den Stand, ohne Datei sagt die Anzeige, woran es liegt.

Ergänzt 2027-01-02: Videos aus dem Internet (FR-26.1) lassen sich nicht bereithalten, und Schulnetze sperren manche Anbieter. Umgang: Hinweis beim
Einfügen, klare Meldung beim Öffnen; wer sicher gehen will, legt die Datei in die Ablage.

### RISK-25 — Verlorener Schlüssel

Mit NFR-5 sind die Daten ohne Schlüssel unlesbar, auch für uns. Gehen alle Geräte verloren und fehlt der Wiederherstellungscode, ist der
Bestand weg. Umgang (ADR-0031): Schlüssel über iCloud-Schlüsselbund und Koppeln auf jedem Gerät, Code beim Einschalten, Umstellung
erst auf Tipp.

### RISK-26 — Gerät mit älterer Version nach der Umstellung

Ein Gerät mit einer Version vor 0.1.13 zeigt umgestellte Daten nicht mehr und kann Änderungen verlieren. Umgang: Hinweis vor dem
Einschalten; was es noch lesbar schreibt, übernimmt und verschlüsselt ein aktuelles Gerät (ADR-0032, F5).

### RISK-27 — Apple lehnt die Schul-App ab

Zugangscodes könnten als Lizenzschlüssel gelten (Richtlinie 3.1.1), eine zweite App als Doppelung (4.3(a)). Eine Antwort auf die Anfrage ist keine
Zusage für die spätere Prüfung. Umgang: eigene App, damit eine Ablehnung den Einzelverkauf nicht trifft; Codes, Schulportal und Schul-App erst nach
der Antwort bauen (Q-114). Verwaltung und Rechnungen bleiben auch bei einem Nein brauchbar. Nächste Möglichkeit: Custom App über Apple School Manager.

### RISK-28 — Rechnungen liegen allein beim Betreiber

Unveränderbarkeit, Archiv über acht Jahre, Sicherung und Verfahrensbeschreibung trägt kein fremdes Programm (ADR-0034). Fehler bei Steuerart oder
Format treffen jede Rechnung. Umgang: keine echte Rechnung, bevor Steuerart und Gewerbe geklärt sind, der Steuerberater ein Muster gesehen hat und
eine Rücksicherung nachgewiesen ist (Q-116); Formate gegen den offiziellen Validator prüfen.

Geändert 2027-01-01 (FR-18.8 gebaut): Die Datenbank weist Ändern und vorzeitiges Löschen ab, und ohne frische Sicherung stellt der Dienst nichts aus.
Die Formate prüft ein eigener CI-Lauf an erfundenen Musterbelegen. Es bleibt: Wer vollen Zugriff auf Server und Datenbankdatei hat, kann den Schutz
entfernen; eine Prüfsumme je Datei macht nur eine veränderte Datei kenntlich. Nach einer Rücksicherung fehlen Belege, Zahlungen und Protokolleinträge,
die nach der Sicherung entstanden; der Betreiber bewahrt deshalb alle PDF auf, trägt Zahlungen nach dem Kontoauszug nach und nennt die letzte Nummer,
damit keine doppelt vergeben wird. Offen vor der ersten echten Rechnung: Q-116, das Muster beim Steuerberater und eine Rücksicherung im echten Betrieb
(`docs/release/pruefliste.md`, Abschnitt 22).

### RISK-29 — Massenanfragen füllen den Platz für Schulanfragen

Das Formular ist öffentlich und ohne Konto. Mit vielen Absenderadressen lassen sich die 200 offenen Anfragen in wenigen Stunden füllen; danach
weist der Dienst echte Schulen ab. Umgang: Grenzen je Absender und über alle, verstecktes Feld, die Übersicht meldet „voll“, der Betreiber lehnt ab
oder schaltet das Formular aus. Ein Werkzeug zum Löschen vieler Anfragen auf einmal gibt es nicht; es kommt erst bei Bedarf. Ein einzelner Absender
blockiert das Formular nicht mehr (20 Versuche je Minute). Senden sehr viele zugleich, weist der Dienst einzelne Schulen mit der Bitte ab, es gleich
noch einmal zu versuchen, und meldet „alle Plätze belegt“ im Log.

### RISK-30 — Die Löschfrist angenommener Schulen hängt am Betreiber

Die Datenschutzseite sagt Löschung spätestens sechs Monate nach dem letzten Kontakt zu. Für Anfragen erledigt das der Dienst, für angenommene Schulen
ohne Bestellung und für verwaiste Rechnungsempfänger nur der Betreiber, ebenso für die Mails im Postfach (Prüfliste, Abschnitt 23). Umgang: Die Übersicht meldet Schulen und Empfänger; wer sie lange nicht ansieht, bricht die
Zusage. Dasselbe gilt für Belege nach Ablauf der Aufbewahrung (FR-18.8).

### RISK-31 — Ein fremder oder verlorener Zugang zur Verwaltung

Jedes weitere Konto ist ein weiterer Weg zu Kundendaten und Rechnungen. Wer einen Einladungslink zuerst öffnet, bekommt das Konto; die Adresse steht
außerdem bei Cloudflare, durch dessen Tunnel sie läuft. Umgang: Der Link gilt kurz und einmal, der zweite Faktor ist Pflicht, wichtige Schritte verlangen das
Passwort, und die Liste der Konten zeigt, wer angenommen hat. Umgekehrt sperrt sich ein einziger Inhaber leicht aus: Ein zweiter Inhaber ist empfohlen, sonst
hilft nur der Befehl am Server. Eine Rücksicherung bringt alte Passwörter und einen seither gesperrten Inhaber zurück; der Befehl weist darauf hin, prüfen
muss der Betreiber.

Ergänzt 2027-01-02: Wer ein Passwort kennt, kann Codes raten. Je Versuch gelten drei von einer Million Codes, mit 30 Versuchen je Stunde also rund 0,2 % am Tag,
6 % im Monat und 55 % im Jahr, wenn niemand eingreift. Von einem einzigen Absender sind es 0,07 % am Tag. Umgang: Der Hinweis erscheint nach drei
Versuchen, ein neues Passwort beendet das Raten. Wer von mindestens drei Anschlüssen rät, kann die Obergrenze füllen und damit eine neue Anmeldung bis zu eine
Stunde verhindern; laufende Sitzungen nicht. Die Zähler liegen im Speicher und beginnen nach einem Neustart neu.

### RISK-32 — YouTube ändert Regeln oder Player

FR-26 hängt an einem fremden Player und an Regeln, die Google allein festlegt. Zum zweiten Bildschirm und zum Steuern von einem anderen Gerät aus sagen sie
bisher nichts; eine spätere Auslegung könnte das verbieten. Jede Änderung am Player kann das Abspielen von einem Tag auf den anderen stören. Umgang: nur
dokumentierte Parameter und Befehle, nichts über dem Player, und wenn etwas fehlt, bleibt „In YouTube öffnen“. Wer sicher gehen will, legt das Video als
Datei in die Ablage. Regeln und Quellen: `docs/research/2027-01-02-youtube-regeln.md`.

### RISK-33 — Werbung vor der Klasse

YouTube kann vor oder in einem Video Werbung zeigen, deren Inhalt weder die App noch die Lehrkraft bestimmt. Am Smartboard lässt sie sich nicht
überspringen. Umgang: Die App lädt je Video nur einmal, auch bei mehreren Ausschnitten; „Dunkel“ hält Bild und Ton an; die Hilfe nennt es. Wie oft und wie
lange Werbung kommt, zeigt erst die Abnahme (AK-264). Davon hängt ab, ob es einen Weg braucht, den Player zum Überspringen ans Gerät zu holen.

### RISK-34 — Der Google-Schlüssel lässt sich aus der App lesen

Der Schlüssel für die Abfrage bei Google steckt in jeder ausgelieferten App. Er ist auf die App und auf die YouTube Data API beschränkt, aber die Kennung
der App ist öffentlich und lässt sich in einer Anfrage nachahmen. Wer das tut, verbraucht die Abfragen des Tages; dann laufen in Frontstage bis zum
nächsten Tag keine YouTube-Videos. Persönliche Daten sind über ihn nicht zu erreichen. Umgang: Beschränkung am Schlüssel, nie im Repository oder in
Logs, bei Missbrauch ein neuer Schlüssel mit der nächsten Fassung; die App bietet so lange „In YouTube öffnen“ an.

## Open Questions

- ~~Q-1~~: Wie heißt das Produkt? „Tagesmappe“ ist Arbeitstitel. → answered 2026-11-13: „Pult“ – das Lehrerpult, an dem alles für die Stunde bereitliegt und von dem aus gesteuert wird, was die Klasse sieht. „Tagesmappe“ bleibt Name des Repositorys. Markenrecherche (DPMA, App Store) steht aus (Q-29). → changed 2026-11-13: „Frontstage“ – was vorne vor der Klasse passiert. „Pult“ verworfen, weil „PULT“ als Software-Marke in Gebrauch ist (RISK-8); dazwischen geprüft und verworfen: Stundenlicht, Klassenlicht, Katheder, Doppelstunde, Stundenbühne, Stundenregie, Klassenregie, Klassenblick, Tafelrand, Taktgeber, Lessonstage, Lectern, Teachdeck (Classcue und Classcast vergeben).
- ~~Q-2~~: Wird nur am Mac vorbereitet, oder auch am Tablet? Hat jede Lehrkraft einen Mac? → answered 2026-11-13: beides — Vorbereiten geht am Mac und am Tablet; ein Mac ist nicht Voraussetzung (FR-3 angepasst).
- ~~Q-3~~: Gehört der Schulmanager-Import (FR-2) in den MVP oder kommt er danach? → answered 2026-11-13: in den MVP („alles gleich hinein“), trotz RISK-1.
- ~~Q-4~~: Gehört die OneDrive-Anbindung mit AutoSpeichern (FR-5.1) in den MVP? → answered 2026-11-13: ja, MVP.
- ~~Q-5~~: Wie werden A/B-Wochen, Ferien, Feiertage, Ausfall und Vertretungen behandelt? → answered 2026-11-13: Vorschlag angenommen — zwei Wochenvarianten im Wechsel (FR-1.1); unterrichtsfreie Tage von Hand, später aus Ferienkalender (FR-7, FR-7.1); Ausfall je Unterrichtsstunde mit Weiterreichen des Materials (FR-8); Vertretungsstunde frei anlegen (FR-9).
- ~~Q-6~~: Wie viel Material hat eine Unterrichtsstunde, und zählt die Reihenfolge? → answered 2026-11-13: mehrere, in festgelegter Reihenfolge (FR-3.1).
- ~~Q-7~~: Soll Material für Parallelklassen (z. B. 8a und 8b) oder für die Folgewoche einfach wiederverwendet werden können? → answered 2026-11-13: ja — Zuordnung für Parallelklasse übernehmen (FR-3.2), in die nächste Stunde schieben (FR-3.3), nie Dateien kopieren (FR-3.4).
- ~~Q-8~~: Soll das Produkt Daten nach außen anbieten (z. B. Kalender-Abo, lesbare Plan-Datei), damit andere Apps sie nutzen? → answered 2026-11-13: später als Kalender-Abo (FR-10, Later); in der ersten Version nichts nach außen.
- ~~Q-9~~: Geschäftsmodell — kostenlos, Einmalkauf oder Abo? (bestimmt u. a. App-Store-Auftritt) → answered 2026-11-13: Kern kostenlos, Klassenbildschirm und Tafel per Einmalkauf, kein Abo; Schulmanager-Import immer kostenlos; Schulversion später (FR-13 bis FR-13.2). Verworfen: Abo (keine laufenden Kosten zu decken, Lehrkräfte zahlen privat), Testzeit mit Kauf für alles (keine dauerhafte Gratisfassung, die sich im Kollegium herumspricht). Andreas antwortete „Modelle finde ich gut“; die Wahl zwischen den beiden Einmalkauf-Varianten ist damit als Zustimmung zur empfohlenen gelesen. Geändert 2027-01-01: Jahres- und Monatsabo kommen neben den Einmalkauf (ADR-0035, Entscheidung von Andreas).
- ~~Q-29~~: Ist „Pult“ als Name frei – Markenregister (DPMA, EUIPO) in Klasse 9 (Software) und App-Store-Suche? Bis zur Prüfung ist der Name nur intern festgelegt. Stand 2026-11-13 nach Websuche: App Store und Web zeigen eine etablierte Software-Marke „PULT“ der Pult GmbH (Arbeitsplatz- und Besuchermanagement, eigene iPad-App) sowie zwei weitere Apps mit „Pult“ im Namen (TV-Fernbedienung, Mac-Fernsteuerung); siehe RISK-8. Nicht geprüft: die Register selbst – DPMAregister und EUIPO eSearch lassen sich nur von Hand abfragen (Suchbegriff „PULT“, Klassen 9 und 42, auch ähnliche Schreibweisen). Offen bleibt: Registerprüfung von Hand, und ob ein unterscheidungskräftiger Zusatz („Pult für den Unterricht“) oder ein anderer Name nötig ist. → answered 2026-11-13: nicht verwendet – Name gewechselt auf „Frontstage“ (Q-1); Prüfung für den neuen Namen: Q-31.
- Q-31: Ist „Frontstage“ als Marke frei – DPMAregister, EUIPO eSearch und WIPO Global Brand Database, Klassen 9 und 42, auch ähnliche Schreibweisen („Front Stage“, „FrontStage“)? Websuche 2026-11-13: keine Lehrer-App dieses Namens, aber allgemeines Wort, das Firmen außerhalb der Schule nutzen. Bis zur Registerprüfung ist der Name nur intern festgelegt. Stand 2026-11-14: Register (DPMA, EUIPO/TMview, WIPO, USPTO) ließen sich nicht automatisch abfragen; im App Store gibt es mindestens drei Apps „Frontstage“/„FrontStage“ (Festival, Tickets, Telefonie); Risiko mittel bis hoch bis zur amtlichen Recherche — `docs/research/2026-11-14-markenpruefung-frontstage.md`.
- ~~Q-30~~: Was kostet der Einmalkauf? Vorschlag: 14,99–19,99 €; zum Vergleich ein Lehrer-Planer im App Store für 9,99 € einmalig. → answered 2026-11-13: Spanne 14,99–19,99 € bestätigt; der genaue Preis wird beim Anlegen des App-Store-Eintrags gewählt. → geändert 2027-01-01: Einmalkauf 29,99 €, dazu Jahresabo 11,99 € und Monatsabo 1,99 € (ADR-0035).
- Q-10: Zielmarkt — nur deutschsprachige Schulen, oder international?
- ~~Q-11~~: Gehören Android-Tablets und Windows dazu? → answered 2026-11-13: vorerst nein — Andreas stimmte einer nativen Apple-App für iPad und Mac zu, mit der Folge, dass Android-Tablets vorerst wegfallen (wird als ADR festgehalten).
- Q-12: Woran wird Erfolg gemessen, ohne eigene Server? Stand 2026-12-16: Der Rückmeldedienst (ADR-0015) ist ein eigener Server, misst aber keine Nutzung; die Frage bleibt.
- Q-16: Liefert die inoffizielle Schulmanager-Schnittstelle für Lehrerkonten den Stundenplan und die Vertretungen? (Bisher nur für Eltern-/Schülerkonten belegt; Prüfung mit einem echten Lehrerkonto nötig.) → referred to docs/adr/0004-schulmanager-als-austauschbarer-importbaustein.md Stand 2026-11-13: Andreas stellt sein eigenes Lehrerkonto für die Prüfung bereit (erste Aufgabe von Teilplan 05; Zugangsdaten nur lokal).
- ~~Q-13~~: Ist das Tablet persönlich, oder teilen sich Lehrkräfte Geräte? (Wer gilt dann als handelnde Person?) → answered 2026-11-13: persönlich — ein Tablet gehört einer Lehrkraft; handelnde Person ist immer die Besitzerin bzw. der Besitzer des Geräts. Keine Mehrbenutzer-Anmeldung auf einem Gerät.
- ~~Q-20~~: Woran hängt eine Stiftnotiz – an der Datei (jede Unterrichtsstunde sieht dieselben Notizen) oder an der Zuordnung (jede Unterrichtsstunde hat eigene)? → answered 2026-11-13: an der Zuordnung, je Unterrichtsstunde (FR-6.1).
- Q-22: Wie verhält sich PowerPoint auf dem Tablet über AirPlay – zeigt es die Folie auf dem Bildschirm im Klassenraum und eine Referentenansicht auf dem Tablet, erscheinen Zeichnungen auf der Folie dort sofort, und was sieht die Klasse beim Wechsel zwischen dem Produkt und PowerPoint? (Prüfung mit echtem Tablet und Apple TV nötig; siehe RISK-5.)
- ~~Q-23~~: Ist die Tafel flüchtig, oder gehört das Tafelbild zur Unterrichtsstunde und bleibt erhalten? → answered 2026-11-13: gehört zur Unterrichtsstunde und bleibt (FR-12.2).
- ~~Q-24~~: Bleibt die Tafel bei „Stift auf Seite“ (Vorschlag, um keine Notiz-App zu bauen), oder gehören Textfelder, Formen oder eingefügte Bilder dazu? Bis zur Antwort enthält FR-12 nur Stift, Radierer und Farben. Andreas am 2026-11-13: „think out of the box“ – Vorschlag daraufhin, in den Mockups gezeigt und noch nicht bestätigt: keine Textfelder und Formen, stattdessen drei Dinge, die nur dieses Produkt kann: (a) Kamera des Tablets als Dokumentenkamera – Heft, Buchseite oder Versuch live zeigen, Standbild einfrieren und darauf schreiben; (b) Tafelhintergrund aus der Ablage oder aus dem Material der Stunde – eigene Vorlagen oder ein vergrößerter Ausschnitt einer Seite; (c) Abdecken und Aufdecken – einen Teil der Tafel verdecken und schrittweise freigeben. → answered 2026-11-13: „super Idee“ – alle drei, ohne Textfelder und Formen (FR-12.5 bis FR-12.7, Out of Scope).
- ~~Q-25~~: Was zeigt der Klassenbildschirm, wenn gerade keine Unterrichtsstunde läuft (Pause, vor der ersten Stunde, Ausfall)? Andreas am 2026-11-13: „think out of the box“ – Vorschlag daraufhin, in den Mockups gezeigt und noch nicht bestätigt: Der Klassenbildschirm folgt dem Verlauf der Stunde. Vor Beginn: „Gleich: <Klasse> <Fach>“ mit Countdown bis zum Beginn und dem, was bereitzulegen ist. Während der Stunde: wie FR-11. In den letzten Minuten: die Hausaufgabe groß. Kommt heute keine Unterrichtsstunde mehr: nur Uhrzeit und Datum. Dafür würde der Hinweis aus FR-11.1 in „Bereitlegen“ und „Hausaufgabe“ geteilt. → answered 2026-11-13: ja, aber ohne Countdown bis zum Beginn („finde ich unnötig“) (FR-11.7, FR-11.1 geändert).
- ~~Q-26~~: Ist der Timer (FR-11.2) nur auf dem Klassenbildschirm zu sehen, oder läuft er sichtbar weiter, während Material oder Tafel gezeigt wird? Gibt er am Ende ein Signal? → answered 2026-11-13: ja zu beidem – läuft sichtbar weiter und gibt am Ende ein Signal (FR-11.2 ergänzt).
- ~~Q-27~~: Heißt der Ruhezustand des Zweitbildschirms „Klassenbildschirm“? („Tafel“ ist bestätigt; dieser Name ist Arbeitsbegriff.) → answered 2026-11-13: ja, „Klassenbildschirm“ (Glossar angepasst).
- ~~Q-28~~: Andreas am 2026-11-13: „In der App muss man die AirPlay-Verbindung starten können.“ Befund aus Apples Doku und Entwicklerforen (gelesen 2026-11-13): Eine App kann die Bildschirmverbindung zu einem Apple TV nicht selbst starten; das geht nur über das Kontrollzentrum des Systems („Bildschirmsynchronisierung“). Die AirPlay-Auswahl, die Apps einbauen dürfen (`AVRoutePickerView`), leitet nur Ton und Video weiter und liefert keinen Zweitbildschirm. Was soll stattdessen gelten – (a) die App erkennt die Verbindung sofort und führt bei fehlender Verbindung mit einer kurzen Anleitung dorthin (zwei Handgriffe im Kontrollzentrum), (b) zusätzlich Kabelverbindung empfehlen, die ohne Handgriff steht, (c) technisch untersuchen, ob sich der Zweitbildschirm-Inhalt als Videostrom über die einbaubare AirPlay-Auswahl senden lässt (unbelegt, mit Verzögerung beim Schreiben zu rechnen)? Bis zur Antwort entsteht keine Anforderung. → answered 2026-11-13: (a) und (b) – erkennen, hinführen und Kabel empfehlen (FR-11.6); (c) wird nicht verfolgt.
- ~~Q-35~~: Gehört die Jahresplanung (FR-15 bis FR-15.6) zum kostenlosen Kern oder zum Einmalkauf (FR-13)? Bis zur Antwort ist sie kostenlos und hinter keiner Freischaltung gebaut; eine spätere Freischaltung braucht nur eine Abfrage an der Stelle „Freischaltung“. → answered 2026-11-14: kostenlos, Teil des Kerns; verkauft werden weiter Klassenbildschirm, Timer, Arbeitsform und Tafel (Andreas).
- ~~Q-36~~: Reichen Notizen für Klassen, die vom Jahresplan abweichen (z. B. 8b eine Woche hinter 8a), oder soll eine Klasse ihren Stand im Jahresplan versetzen können, sodass ihr in Vorbereiten das Thema einer anderen Planwoche vorgeschlagen wird? Bis zur Antwort: nur Notizen (ADR-0013), vorgeschlagen wird immer das Thema der Kalenderwoche. → answered 2026-11-14: Notizen reichen; kein Versatz je Klasse (Andreas). Vorgeschlagen wird weiter das Thema der Kalenderwoche.
- Q-40: Was passiert, wenn eine Lehrkraft eine Akzentfarbe wählt, die einer Signalfarbe gleicht (Rot wie „Entfällt“, Orange wie „nicht verfügbar“, Gelb wie „jetzt, gezeigt“)? Bis zur Antwort: zulässig, Signale bleiben über Symbol und Wort unterscheidbar (DESIGN.md, „Zustände nicht allein am Farbton“); ein Hinweis in der Vorschau wäre möglich.
- Q-42: An welche E-Mail-Adresse gehen Rückmeldungen (FR-17.3), wer liest sie, und wie lange werden sie aufbewahrt (Datenschutzerklärung, RISK-11)? Bis zur Antwort: Die Adresse kommt aus der Build-Einstellung `FEEDBACK_EMAIL` (in CI aus einem Secret); im Repo steht nur der Platzhalter `feedback@example.com`, und ohne echte Adresse bietet die App nur Teilen und „Text kopieren“ (ADR-0014).
- ~~Q-43~~: Unter welcher Domain und bei welchem Hoster laufen Rückmeldedienst und Startseite (FR-18, FR-19), und wer betreibt den Reverse-Proxy mit TLS? Bis zur Antwort: Platzhalter `frontstage.example.com`; die App bekommt die Adresse über `FEEDBACK_URL` aus einem CI-Secret. → answered 2026-11-16: `teach.grathwohl.dev` auf dem eigenen Server des Betreibers, als git-verwalteter Dockhand-Stack (Compose `server/deploy/docker-compose.yml`, Branch main), öffentlich nur über einen Cloudflare Tunnel (TLS bei Cloudflare, keine offenen Ports); `NOINDEX` bis Q-44. → changed 2026-12-02: Hauptadresse `frontstage.grathwohl.dev` (Wunsch von Andreas), `teach.grathwohl.dev` zeigt übergangsweise auf denselben Tunnel. → changed 2026-12-02: DNS-Eintrag `teach.grathwohl.dev` entfernt (Wunsch von Andreas); einzige Adresse ist `frontstage.grathwohl.dev`.
- Q-44: Wie lauten Impressum und Datenschutzerklärung (FR-19.1) – Anbieter, Anschrift, Verantwortlicher, Hoster als Auftragsverarbeiter? Bis zur Antwort: als Platzhalter erkennbare Texte, vor dem ersten öffentlichen Aufruf von einem Menschen zu ersetzen. Stand 2026-12-02: Texte ausformuliert; offen bleiben (a) die Anbieterangaben, die Andreas als Variablen des Stacks setzt (`LEGAL_NAME`, `LEGAL_ADDRESS`, `LEGAL_EMAIL`), und (b) seine Durchsicht der Texte – besonders der Aussagen zu Cloudflare (Data Privacy Framework), zum selbst betriebenen Server und zur Streitbeilegung. Ergänzt 2027-01-01 (FR-18.9): Dazu kommen die Abschnitte zu Schulanfragen, Bestellungen und Sicherungen. Er liest sie in der Vorschau der Einstellungen (auch ohne `DATA_KEY` erreichbar), und zwar vor der ersten Schule, vor `BACKUP_DIR` und vor dem Einschalten des Formulars: Der Abschnitt zu Bestellungen steht öffentlich, sobald eine Schule gespeichert ist, der zu Sicherungen, sobald `DATA_KEY` und `BACKUP_DIR` gesetzt sind. Ergänzt 2027-01-02: Andreas hat die Datenschutzerklärung durchgesehen („Datenschutz passt so weit“). Offen sind noch das Impressum und die Freigabe für Suchmaschinen (`NOINDEX`).
- Q-45: Reichen zwölf Monate Aufbewahrung für Rückmeldungen (FR-18.2), oder kürzer (z. B. sechs Monate nach „erledigt“)? Bis zur Antwort: zwölf Monate ab Eingang, einstellbar über `RETENTION_DAYS` (Vorgabe 365).
- Q-50: Läuft der A/B-Rhythmus (FR-1.1) in den Ferien weiter, oder zählen nur Unterrichtswochen bzw. beginnt er nach den Ferien neu? Bis zur Antwort: kalendarisch durchgehend, korrigierbar über die Bezugswoche; ein Schalter „Ferienwochen zählen nicht“ wäre die naheliegende Erweiterung. Aus dem Review vom 2026-12-03.
- Q-51: Ist die Arbeitszeit (FR-20) zahlungswürdiger als Klassenbildschirm, Timer und Arbeitsform – gehört sie in den Einmalkauf (FR-13)? Bis zur Antwort: kostenlos wie bisher; entschieden wird mit den Rückmeldungen aus dem Pilot. Aus dem Review vom 2026-12-03.
- Q-52: Welche fünf bis zehn Lehrkräfte außerhalb des Entwicklers testen die erste TestFlight-Version, und an welchen Geräten (eigenes iPad mit Apple TV, Dienst-iPad unter MDM, Kabel)? Bis zur Antwort: kein Pilot, nur Eigentest. Aus dem Review vom 2026-12-03.
- ~~Q-53~~: Wie übernimmt ein Gerät nach dem Update auf eine neue Schemaversion Zusatzfelder, die es jetzt kennt? Bis zur Antwort: Mit der ersten neuen Version (V2) werden beim Versionswechsel alle Buch-Einträge mit Zusatzfeldern zwangsweise neu gelesen und Zusatzfelder verworfen, die das Modell jetzt kennt (ADR-0020, Abschlussprüfung Teilplan 19). → answered 2026-12-12: Zusatzfelder werden beim ersten Abgleich nach dem Versionswechsel lokal in den Datensatz übernommen, lokale Werte gewinnen (Teilplan 20, Task 4)
- Q-54: Entsprechen `linear` und `passMark` (FR-21.1) dem, was Andreas vom Vorbild erwartet? „linear“ heißt je nach Quelle „Note = 6 − 5 × Anteil“ oder „mit Bestehensgrenze (Knick)“; das Vorbild ließ sich ohne Browser nicht prüfen. Bis zur Antwort: beide Schemata, Vorgabe IHK.
- Q-58: Wofür nutzen Lehrkräfte den Sitzplan vor allem – neu setzen und in der Stunde nachsehen (auch in der Vertretung), oder Namen einer neuen Klasse lernen? Bis zur Antwort gilt die delegierte Annahme „neu setzen und nachsehen“: erstellen unter „Einrichten › Klassen“, ansehen aus der Unterrichtsstunde, zeigen auf dem Zweitbildschirm (FR-22). Stimmt sie nicht, ändern sich Editor und Ansicht, nicht der Generator. Stand 2026-12-17: Erstellen und Ansehen liegen jetzt auch ohne Stunde im eigenen Bereich „Sitzpläne“ (UI-31, Andreas: „nicht so versteckt“); der Hauptzweck selbst ist weiter offen.
- Q-55: Lädt ein Gerät am Datenort iCloud nach dem Update Werte nach, die ein neueres Gerät vorher in Felder geschrieben hat, die es noch nicht kannte? Nicht belegt. Bis zur Antwort: Prüfung mit zwei Geräten vor dem ersten Release, das V2 an Geräte mit V1 verteilt.
- Q-60: Soll die OneDrive-Auswahl (FR-3.5) auch „Mit mir geteilt“ und Teams- oder SharePoint-Bibliotheken zeigen? Bis zur Antwort: nur das eigene OneDrive.
- Q-61: Soll ein Mac mit OneDrive-Client direkt gewähltes Material aus dem lokalen OneDrive-Ordner lesen, wenn dieser freigegeben ist (offline auch ohne Bereithalten)? Bis zur Antwort: immer über Graph und den Zwischenspeicher.
- ~~Q-62~~: Aus welcher Quelle kommen die Ferientermine (FR-7.1)? Zur Wahl stehen KMK-Dateien, OpenHolidays, mitgelieferte Daten oder eigene Pflege; Vergleich und Empfehlung in `docs/research/ferien-quellen.md`. Die Entscheidung ist one-way (Datenmodell, Abruf) und liegt beim Produktinhaber. → answered 2026-12-12: live aus der OpenHolidays API je Bundesland und Schuljahr, übernommene Zeiträume mit Herkunft (Andreas, gegen die Empfehlung „mitgeliefert“; ADR-0023)
- Q-63: Wie lange bewahrt der Betreiber der OpenHolidays API die Serverprotokolle (IP-Adresse, Zeitpunkt, Anfrage) auf? Seine Datenschutzerklärung nennt die Protokollierung, aber keine Frist. Bis zur Antwort: Abruf nur auf Tipp, Hinweis im Blatt, in der Hilfe und in der Datenschutzerklärung, dass Bundesland und Schuljahr an den Dienst gehen.
- ~~Q-68~~: Soll der Mac im Unterricht den Beamer bespielen – Klassenbildschirm, Timer und Arbeitsform wie am iPad (FR-11), gesteuert aus der Stundenbühne? Bis zur Antwort zeigt die Stundenbühne keine Bedienung für den Zweitbildschirm (FR-4.2). → answered 2026-12-13: Ja (Andreas). Neu FR-11.9; FR-4.2 zeigt die Bedienung.
- Q-72: Spiegelt das iPad seinen Bildschirm (kein zweiter Bildschirm), sieht die Klasse das Blatt „Sitzplan“ in der Stunde selbst – mit Namen und ohne Dialog (ADR-0024). Soll das Blatt bei Spiegelung warnen oder die Namen ausblenden? Bis zur Antwort zeigt es die Namen wie bisher; die Spiegelung liegt bei der Lehrkraft (RISK-18).
- Q-73: Darf die Lehrkraft bei erkannter Spiegelung Lösung und Sprechernotizen trotzdem einblenden? FR-6.3, FR-6.7 und AK-69 sagen „ausgeblendet, mit Warnung“; UI-17 und der Code bieten am iPad und Mac „Trotzdem zeigen“. — Empfehlung: FR-6.3 und FR-6.7 um „Trotzdem zeigen“ ergänzen (nicht jede erkannte Spiegelung ist für die Klasse sichtbar; die Lehrkraft entscheidet je Öffnen).
- Q-74: FR-4.1 sagt, ein Klick auf eine offene Stunde öffnet sie in Vorbereiten; gebaut ist, dass er die Stundenbühne öffnet und „In der Woche öffnen“ nach Vorbereiten führt, ohne die Stunde aufzuschlagen. — Empfehlung: den Sprung zur Stunde in Vorbereiten nachbauen; FR-4.1 bleibt.
- ~~Q-75~~: Eine unbekannte Dateiart in `MaterialLinkPayload.solution` macht den ganzen Datensatz für ältere App-Versionen unlesbar. — Empfehlung: `MaterialFileKind` tolerant lesen und neue Arten in ein neues Feld auf oberster Ebene schreiben (Datenformat, one-way, ADR-0020). → answered 2026-12-30: Tolerant gelesen, und die neue Art „Video“ steht im Datenformat weiter als `other`; beim Lesen bestimmt sie die Dateiendung. So bleiben Datensätze für ältere Versionen lesbar, ohne neues Feld (ADR-0030).
- Q-76: `Blatt.pdf` und `Blatt.png` im selben Ordner erhalten für dieselbe Stunde denselben Notiz-PDF-Namen (Lücke in ADR-0011). — Empfehlung: bei gleichem Grundnamen die Dateiendung in den Namen aufnehmen, als Ergänzung zu ADR-0011 (Dateien der Lehrkraft, one-way).
- Q-77: Zwei Personen mit gleichem Anzeigenamen (etwa zweimal „Max M.“ aus dem Import) werden beim Hinzufügen wieder zu einer, wenn die Lehrkraft keine ändert (FR-22.1, AK-92). — Empfehlung: nur diese Namen beim Import länger abkürzen und im Eingabefeld zeigen.
- Q-78: Zurück von iCloud auf OneDrive setzt auf den Stand des Datenordners zurück; in iCloud Geändertes geht verloren, Gelöschtes kehrt zurück. — Empfehlung: beim Wiederbeitritt nach Änderungszeitpunkt entscheiden und vor dem Zurückholen Gelöschtem fragen (Ergänzung zu ADR-0012).
- Q-79: Der Wechsel auf iCloud holt zurück, was ein anderes Gerät dort inzwischen gelöscht hat; angesagt wird nur, dass Änderungen OneDrive nicht erreicht haben. — Empfehlung: beim Wechsel auch das Zurückkehren ansagen; Löschmarken für iCloud erst später (Modelländerung, one-way).
- Q-80: Legen zwei Geräte ohne Verbindung Klassenliste, Sitzregel oder Sitzplan an, entstehen Doppelte ohne Regel zum Zusammenführen. — Empfehlung: je Modell einen fachlichen Schlüssel festlegen (Klassenliste: Klasse und Schuljahr; Sitzplan: dazu der Raum) und zusammenführen wie beim Erscheinungsbild.
- Q-81: Darf eine Wiederholung mit derselben Entwurfskennung fehlende Bilder nachtragen? — Empfehlung: ja, nur wenn Dateien fehlen, die Wiederholung alle Bilder bringt und die Rückmeldung höchstens 24 Stunden alt ist; geänderter Text wird nicht übernommen.
- Q-82: Wie lange werden Sicherungen des Rückmeldedienstes aufbewahrt, und was sagt der Datenschutztext dazu? Dazu: Er sagt „IP-Adresse höchstens einen Tag“, real sind es bis etwa 25 Stunden. — Empfehlung: höchstens 30 Tage, im Datenschutztext genannt, sobald die Sicherung so eingerichtet ist; „höchstens etwa einen Tag“. Ergänzt 2027-01-01 (FR-18.8): Die tägliche Sicherung des Dienstes behält 30 Tage mit Sicherung. Offen bleiben die Frist für Abzüge von Hand und der Datenschutztext, der die Sicherungen noch nicht nennt. Ergänzt 2027-01-01 (FR-18.9): Der Datenschutztext nennt die Sicherungen jetzt, sobald `DATA_KEY` und `BACKUP_DIR` gesetzt sind (30 Tage, an denen gesichert wurde). Offen bleibt die Frist für Abzüge von Hand.
- Q-83: Der Sitzplan am Zweitbildschirm kennt seine Klasse nicht; zeigt die Lehrkraft in der Pause den Plan einer anderen als der folgenden Klasse, greift das Schließen beim Stundenbeginn (FR-22.6) nur über die laufende Stunde. — Empfehlung: die Anfrage gibt die Klasse mit, und der Plan schließt, sobald eine andere Klasse beginnt.
- Q-84: Soll sich ein ganzer Jahresplan löschen lassen? Dafür fehlt die Funktion im Datenspeicher. — Empfehlung: ja, mit Rückfrage, die Wochen und Leistungsnachweise nennt.
- Q-85: Das Widget „Heute“ zählt beendete Unterrichtsstunden erst, wenn die App läuft. — Empfehlung: der Schnappschuss trägt die Endzeiten der heutigen Stunden, das Widget legt je Ende einen Zeitleisten-Eintrag an.
- Q-86: Bei Bildmaterial bestimmt iPad die Seitengröße aus Pixeln, der Mac aus der Auflösungsangabe; Stiftnotizen könnten am Mac verschoben liegen (plausibel, nicht am Gerät belegt). — Empfehlung: am Gerät mit einem 300-dpi-Bild prüfen und die Seitengröße auf beiden aus den Pixelmaßen ableiten (berührt Notiz-Dateien).
- Q-87: Schreiben zwei Geräte auf verschiedenen Seiten, fehlen im Notiz-PDF des zuletzt schließenden Geräts die Seiten des anderen, weil es aus dem lokalen Stand entsteht. — Empfehlung: das Notiz-PDF aus dem zusammengeführten Stand der Notiz-Datei erzeugen (Dateien der Lehrkraft).
- Q-105: Sollen „Frei“ und Korrekturstapel zwischen den Geräten abgeglichen werden und auch am iPad erscheinen? Bisher liegen beide nur auf dem iPhone. — Empfehlung: erst die Erfahrung der Testerinnen abwarten; dann als neue Modelle nach ADR-0020, mit dem CloudKit-Schritt aus `docs/release/README.md`.
- ~~Q-106~~: Soll die App mit Zustimmung zusammengefasste Nutzungszahlen an den Rückmeldedienst senden (berührt NFR-2, Q-12)? Vorschlag vom 2026-12-30: `docs/superpowers/specs/2026-12-30-nutzungsdaten-design.md`. Bis zur Antwort von Andreas: nichts wird gemessen oder gesendet. → answered 2026-12-30: ja; das Versprechen darf sich ändern, Dienst und App werden vorbereitet, die Texte prüft Claude (keine Rechtsberatung). FR-18.3, FR-18.4, FR-24, ADR-0029.
- Q-107: Wann werden die Nutzungsdaten freigeschaltet? — Empfehlung: ab etwa 20 Geräten im Test und erst, wenn die Checkliste in `docs/release/nutzungsdaten-texte.md` abgearbeitet ist; Voraussetzung ist Q-44 (Anbieterangaben). Bis dahin ist die Funktion in jedem ausgelieferten Bau aus.
- ~~Q-108~~: Wie erfüllt die App YouTubes Pflicht, für jedes eingebettete Video den Status „für Kinder“ abzufragen, ohne Google-Schlüssel und ohne eigenen Server (FR-26)? Bis zur Antwort wird FR-26 für YouTube nicht gebaut; Rückfall: YouTube öffnet als Website (FR-27) ohne Ausschnitte. — Geprüft 2027-01-02 (`docs/research/2027-01-02-youtube-regeln.md`): Der Status lässt sich nur über die YouTube Data API abfragen; ohne Google-Schlüssel geht es nicht. Zu entscheiden: eigenes Google-Projekt mit einem auf die App beschränkten Schlüssel oder der Rückfall. → answered 2027-01-02: eigenes Google-Projekt (Andreas). Projekt „Frontstage“ mit der YouTube Data API v3 und einem Schlüssel, beschränkt auf diese API und die Bundle-ID der App. Die App fragt selbst bei Google, ohne eigenen Server. Der Schlüssel steht nie im Repository, sondern als Secret `YOUTUBE_API_KEY` im Environment `release`.
- ~~Q-109~~: Gilt der Weg aus ADR-0031 (alle Inhalte verschlüsseln, Wiederherstellungscode, Material und lesbares Notizen-PDF ausgenommen)? → answered 2026-12-31: ja, beides (Andreas).
- Q-110: Wie fängt eine Lehrkraft neu an, wenn Schlüssel und Code verloren sind? Bisher bleibt die App bei der Codeeingabe stehen, auch ein Wechsel des Datenorts ist gesperrt. — Empfehlung: „Daten löschen und neu beginnen“ mit doppelter Bestätigung, erst wenn die Testerinnen es brauchen.
- Q-111: Sollen vorhandene Notiz-Dateien neben dem Material nach dem Einschalten im Hintergrund verschlüsselt werden? Bisher bleiben sie lesbar, bis jemand in ihnen schreibt (ADR-0032). — Empfehlung: ja, als eigener Durchgang über alle Zuordnungen in der Version nach 0.1.13.
- Q-112: Soll es einen Datenort „nur auf diesem Gerät“ geben, ohne Abgleich über eine Cloud (FR-14)? Das Kultusministerium Baden-Württemberg hält Cloud-Speicherung von Schülerdaten bei den meisten Anbietern auch verschlüsselt für unzulässig; die Klassenliste ist dort so voraussichtlich nicht genehmigungsfähig (`docs/research/2027-01-01-freigabe-an-schulen.md`). — Empfehlung: ja, zuerst nur für die Klassenliste samt Sitzplan; eigene ADR, weil es den Datenort berührt. Bis dahin empfiehlt `/schule/` den Einsatz ohne Klassenliste.
- Q-113: Soll die Verschlüsselung (FR-29) vor der ersten Klassenliste Pflicht sein? Bisher ist sie freiwillig und standardmäßig aus. — Empfehlung: ja, beim Anlegen der ersten Klassenliste verlangen, für alles andere freiwillig lassen; das verkürzt die Prüfung in der Schule.
- Q-114: Nimmt Apple eine eigene App für Schulen mit Zugangscode an (Richtlinien 3.1.3(c), 3.1.1, 4.3(a)), und auf welchem Vertriebsweg (nicht gelistet, Custom App oder öffentlich)? Angefragt am 2027-01-01, noch keine Antwort (`docs/release/apple-anfrage-schulversion.md`). Bis dahin bleibt ADR-0033 `proposed`, und FR-13.3 bis FR-13.5 werden nicht gebaut. — Empfehlung: nicht gelistete App, falls Apple das genehmigt, sonst öffentlich gelistet; bei einem Nein Custom App über Apple School Manager prüfen.
- Q-115: Wie kommt die Schul-App auf den Mac? Richtlinie 2.4.5(vi) verbietet im Mac App Store Lizenzabfragen beim Start. — Empfehlung: die Mac-Fassung für Schulen außerhalb des Mac App Store anbieten (Developer ID, notarisiert), iPad und iPhone über den App Store; Kosten: eigener Weg für Updates am Mac. Entschieden wird nach der Antwort zu Q-114.
- Q-116: Welche Steuerart gilt für den Verkauf an Schulen (Kleinunternehmer nach § 19 UStG oder Regelbesteuerung), und welche Gewerbeanmeldung ist nötig? Die Umsatzgrenzen gelten über alle Tätigkeiten zusammen. — Empfehlung: vor der ersten echten Rechnung mit dem Steuerberater klären und ihm ein Muster zeigen; Vorgabe beim Einrichten ist Kleinunternehmer.
- Q-117: Braucht es für Bezeichnungen der Zugangscodes und Zugänge zum Schulportal einen Vertrag zur Auftragsverarbeitung, und mit welchem Wortlaut? — Empfehlung: davon ausgehen und ihn prüfen lassen, bevor FR-13.3 gebaut wird; ohne eingetragenes Vertragsdatum keine Einladung ins Schulportal.
- Q-118: Brauchen Lizenzen Zeiträume, damit eine kürzere oder längere Anschlusslizenz erst zu ihrem Beginn gilt? Bisher hat eine Schule genau eine Lizenz; ein angenommener Auftrag mit späterem Beginn ersetzt Zahl und Ende sofort, die Verwaltung warnt nur davor (FR-18.8). — Empfehlung: ja, vor den Zugangscodes (Schulmodus, Teil C) entscheiden, weil dort die Zahl der Codes durchgesetzt wird; eigene ADR.
- ~~Q-120~~: Ändern sich mit dem YouTube-Player (FR-26) die Datenschutzangaben im App Store, und wenn ja, wie? Apple verlangt Angaben auch für Daten, die über eine Webansicht erhoben werden, außer beim freien Surfen, und zählt das Verhalten eingebundener Dritter mit. Welche Datenarten zutreffen und ob Googles Werbung als Tracking gilt, ist nicht eindeutig belegt (`docs/research/2027-01-02-youtube-regeln.md`). Bis zur Antwort bleiben die Angaben, wie sie sind, und keine Fassung mit dem Player geht an die externe Gruppe oder in den Store. → answered 2027-01-02: Ja. Dazu kommen Produktinteraktion, Werbedaten (Zweck Werbung Dritter) und ungefährer Standort, nicht mit der Identität verknüpft, kein Tracking (`docs/release/README.md`, Abschnitt 8). Dass YouTube freiwillig ist, befreit nach Apples Regeln nicht. „Kein Tracking“ entfällt im Store-Text, weil Google den Datenschutzmodus nur für Websites beschreibt. Verworfen: Angaben unverändert lassen (Apple könnte die Fassung ablehnen). Kosten: Im Store stehen mehr Datenarten, auch für Lehrkräfte ohne YouTube. In App Store Connect eingetragen wird erst mit der Fassung, die an Externe geht.

## Abnahmekriterien

- AK-1 (FR-1): Aufbau: leerer Stundenplan. Handlung: Eintrag „Di, 2. Stunde, 8b, Englisch“ anlegen. Ergebnis: Die Tagesansicht jedes Dienstags zeigt in der 2. Stunde „8b Englisch“.
- AK-2 (FR-1.1): Aufbau: A-Woche Mo 1. Stunde 7a, B-Woche Mo 1. Stunde 9c; Woche vom 16.11. ist A-Woche. Handlung: Tagesansichten Mo 16.11. und Mo 23.11. öffnen. Ergebnis: 16.11. zeigt 7a, 23.11. zeigt 9c.
- AK-42 (FR-1.2): Aufbau: Stundenplan mit Di 2. Stunde 8b, Zeitraster leer. Handlung: 2. Stunde auf 8:35–9:20 setzen; Klassenbildschirm am Di um 8:40 ansehen. Ergebnis: Er zeigt „bis 9:20“; die Tagesansicht zeigt die Zeit an der 2. Stunde.
- AK-66 (FR-1.3): Aufbau: Stundenplan mit Mo 1. und 2. Stunde 8b Englisch und Mo 3. Stunde 9c Deutsch. Handlung: auf das leere Feld Mo 4. Stunde tippen, „9“ in Klasse tippen, Vorschlag „9c“ tippen, Vorschlag „Deutsch“ tippen, „Sichern und nächste“. Ergebnis: Mo 4. Stunde 9c Deutsch ist gesichert; das Blatt bleibt offen, steht auf Mo 5. Stunde, Klasse 9c und Fach Deutsch sind vorbelegt; ohne Tipp auf einen Sichern-Knopf wird nichts gesichert.
- AK-67 (FR-1.3): Aufbau: Mo 2. Stunde 8b Englisch, Mi 2. Stunde 9c Deutsch. Handlung: Mo 2. Stunde öffnen, unter „Auf andere Tage übernehmen“ Di, Mi und Do wählen, „Übernehmen“. Ergebnis: Di und Do 2. Stunde zeigen 8b Englisch; Mi bleibt 9c Deutsch, das Blatt nennt Mi als schon belegt.
- AK-68 (FR-1.3): Aufbau: leerer Stundenplan, Schultag. Handlung: Tagesansicht öffnen. Ergebnis: „Noch kein Stundenplan“ mit Knopf „Stundenplan einrichten“, der nach Einrichten führt; an einem Ferientag steht weiter der Ferienname.
- AK-69 (FR-6.3): Aufbau: Ordner mit „AB Bruchrechnen.pdf“ (3 Seiten) und „AB Bruchrechnen – Lösung.pdf“ (2 Seiten); das Blatt ist Di 10.11. 8b Mathe zugeordnet; iPad per Kabel mit einem Bildschirm verbunden. Handlung: an der Kachel „Lösung hinzufügen …“, Vorschlag „Verwenden“; das Blatt öffnen, auf Seite 2 und 3 blättern; „Seiten koppeln“ aus, in der Lösung auf Seite 1; das Material in die nächste Stunde schieben und dort öffnen; Bildschirm trennen und das Tablet-Bild per Bildschirmsynchronisierung spiegeln. Ergebnis: Der Vorschlag nennt die Lösungsdatei; die Kachel zeigt „mit Lösung“; am Tablet stehen Blatt und Lösung nebeneinander, die Lösung folgt auf Seite 2 und bleibt bei Seite 3 auf ihrer letzten Seite; ungekoppelt bleibt das Blatt auf Seite 3; der verbundene Bildschirm und das Vorschaubild zeigen zu keinem Zeitpunkt die Lösung; in der nächsten Stunde ist die Lösung wieder da; beim Spiegeln ist die Lösung ausgeblendet und die Warnung steht da; die Ablage enthält keine Kopie der Dateien.
- AK-3 (FR-2): Aufbau: Schulmanager-Testkonto mit Stundenplan (3 Einträge). Handlung: Import auslösen. Ergebnis: Die 3 Einträge stehen im Stundenplan; ein vorher von Hand angelegter Eintrag geht dabei nicht stillschweigend verloren.
- AK-21 (FR-2.2): Aufbau: Schulmanager-Testkonto; für heute ist dort seit gestern Abend eine Vertretung „3. Stunde 6c“ eingetragen; Tablet war über Nacht gesperrt. Handlung: Tablet um 7:30 Uhr entsperren und Tagesansicht öffnen. Ergebnis: Die Vertretung steht in der 3. Stunde, spätestens wenige Sekunden nach dem Öffnen; die Ansicht zeigt, von wann der Stand ist.
- AK-4 (FR-3): Aufbau: Stundenplan mit „Di 2. Stunde 8b“, eine Präsentation in der Ablage. Handlung: am Mac die Präsentation der Unterrichtsstunde am kommenden Dienstag zuordnen. Ergebnis: Am Tablet zeigt die Tagesansicht dieses Dienstags die Präsentation in der 2. Stunde.
- AK-5 (FR-3, Tablet): wie AK-4, Zuordnung aber am Tablet. Ergebnis: am Mac sichtbar.
- AK-6 (FR-3.1): Aufbau: Unterrichtsstunde mit Präsentation, Arbeitsblatt, Lösung. Handlung: Lösung an Position 1 ziehen. Ergebnis: Tagesansicht zeigt Lösung, Präsentation, Arbeitsblatt.
- AK-7 (FR-3.2): Aufbau: Di 2. Stunde 8a mit 2 Materialien, Mi 3. Stunde 8b ohne. Handlung: „Für 8b übernehmen“, in der Liste der kommenden 8b-Stunden Mi 3. Stunde wählen. Ergebnis: Mi 3. Stunde 8b hat dieselben 2 Materialien; in der Ablage liegen keine neuen Dateien.
- AK-8 (FR-3.3): Aufbau: Di 8b mit Material X, nächste 8b-Stunde Do. Handlung: X „in die nächste Stunde“. Ergebnis: X steht am Do, nicht mehr am Di.
- AK-9 (FR-3.4): Aufbau: Material zugeordnet, übernommen und geschoben. Handlung: Datei in der Ablage am Mac ändern. Ergebnis: Jede Unterrichtsstunde mit dieser Zuordnung öffnet den geänderten Stand; Dateianzahl in der Ablage unverändert.
- AK-10 (FR-4): Aufbau: Dienstag mit 5 Unterrichtsstunden, davon 3 mit Material. Handlung: Tagesansicht öffnen. Ergebnis: alle 5 Unterrichtsstunden in zeitlicher Reihenfolge, mit Klasse, Fach und Material, ohne Scrollen auf einem 11"-Tablet.
- AK-11 (FR-5): Aufbau: PowerPoint-Datei in iCloud Drive zugeordnet, PowerPoint installiert. Handlung: in der Tagesansicht antippen. Ergebnis: Die Datei öffnet in PowerPoint und lässt sich dort bearbeiten; die Änderung steht danach in der Ablage.
- AK-12 (FR-5.1): Aufbau: PowerPoint-Datei in OneDrive, Lehrkraft mit Microsoft 365 angemeldet. Handlung: antippen, auf einer Folie zeichnen. Ergebnis: PowerPoint zeigt AutoSpeichern an; die Zeichnung ist binnen einer Minute am Mac in derselben Datei sichtbar.
- AK-13 (FR-6): Aufbau: PDF zugeordnet. Handlung: antippen, mit dem Stift auf Seite 1 schreiben, schließen, erneut öffnen. Ergebnis: Die Notiz ist noch da. Neben dem PDF liegen der Ordner `<Name>.frontstage-notizen` und `<Name> – Notizen <Klasse> <Datum>.pdf` mit der Notiz; das Original ist unverändert (ADR-0011).
- AK-22 (FR-6.1): Aufbau: ein PDF ist Di 8a zugeordnet und per „Für 8b übernehmen“ auch Mi 8b; nächste 8a-Stunde ist Do. Handlung: am Di in der 8a auf Seite 1 schreiben; am Mi in der 8b öffnen; dann das Material von Di 8a „in die nächste Stunde“ schieben und am Do öffnen. Ergebnis: Mi 8b zeigt das PDF ohne Notiz; Do 8a zeigt die Notiz vom Di; die Datei in der Ablage ist unverändert.
- AK-23 (FR-6.2): Aufbau: Tablet per AirPlay mit einem Apple TV verbunden, ein PDF zugeordnet. Handlung: Tagesansicht öffnen; PDF antippen; mit dem Stift auf Seite 1 schreiben; PDF schließen. Ergebnis: Solange die Tagesansicht zu sehen ist, zeigt der Bildschirm am Apple TV sie nicht; nach dem Antippen zeigt er die PDF-Seite im Vollbild ohne Bedienelemente; die Stiftnotiz erscheint dort; nach dem Schließen ist die Tagesansicht weiterhin nur auf dem Tablet. Ohne Apple TV lässt sich derselbe Ablauf auf dem Tablet allein ausführen.
- AK-24 (FR-11): Aufbau: Tablet mit Apple TV verbunden, Di 2. Stunde 8b Englisch läuft (8:35–9:20), kein Material und keine Tafel offen. Handlung: Tagesansicht öffnen. Ergebnis: Der Zweitbildschirm zeigt „8b“, „Englisch“, die Uhrzeit und das Stundenende 9:20 – und weder andere Klassen noch Dateinamen.
- AK-25 (FR-11.1): Aufbau: wie AK-24. Handlung: für die Unterrichtsstunde Thema „Unit 4 – Wortschatz“ und Bereitlegen „Buch, Heft“ eintragen; danach Bereitlegen leeren. Ergebnis: Der Klassenbildschirm zeigt erst beides, danach nur das Thema und keine leere Zeile.
- AK-36 (FR-11.7): Aufbau: Di 2. Stunde 8b Englisch 8:35–9:20 mit Bereitlegen „Buch, Heft“ und Hausaufgabe „Workbook S. 34“; danach an diesem Tag nur noch ein Ausfall; Tablet verbunden. Handlung: Klassenbildschirm um 8:31, 8:40, 9:16 und 9:30 ansehen. Ergebnis: 8:31 „Gleich: 8b Englisch“ und „Buch, Heft“, ohne Countdown; 8:40 Klasse, Fach, Thema, Bereitlegen; 9:16 die Hausaufgabe groß; 9:30 nur Uhrzeit und Datum.
- AK-37 (FR-12.5): Aufbau: Tafel offen, Tablet verbunden. Handlung: Kamera wählen, ein Heft unter das Tablet halten, „Standbild“ tippen, auf das Bild schreiben. Ergebnis: Der Zweitbildschirm zeigt erst das Livebild, dann das Standbild mit dem Geschriebenen; das Standbild ist eine neue Seite des Tafelbilds und nach einem Neustart noch da.
- AK-38 (FR-12.6): Aufbau: Unterrichtsstunde mit einem zugeordneten PDF. Handlung: in der Tafel „Vorlage“ wählen, Seite 1 des PDFs nehmen und einen Ausschnitt um Aufgabe 2 ziehen. Ergebnis: Eine neue Tafelseite zeigt den Ausschnitt vergrößert als Hintergrund und lässt sich beschreiben; das PDF in der Ablage ist unverändert.
- AK-39 (FR-12.7): Aufbau: Tafelseite mit drei Zeilen, Tablet verbunden. Handlung: Abdecken wählen, die Abdeckung bis unter Zeile 1 ziehen, dann bis unter Zeile 2. Ergebnis: Der Zweitbildschirm zeigt erst nur Zeile 1, dann Zeile 1 und 2; am Tablet sind alle drei Zeilen durch die Abdeckung hindurch erkennbar.
- AK-40 (FR-13): Aufbau: frisch geladene App, kein Kauf. Handlung: Stundenplan anlegen, Material zuordnen, öffnen, mit Apple TV verbunden ein PDF zeigen; dann Tafel und Klassenbildschirm antippen; Einmalkauf ausführen; App auf einem zweiten Gerät mit derselben Apple-ID öffnen. Ergebnis: Ohne Kauf funktioniert alles bis einschließlich PDF am Zweitbildschirm; Tafel und Klassenbildschirm zeigen ein Kaufangebot statt der Funktion; nach dem Kauf sind beide auf beiden Geräten frei, ohne erneute Zahlung und ohne Ablaufdatum. Geändert 2027-01-01: „ohne Ablaufdatum“ gilt für den Einmalkauf; Abos prüft AK-199.
- AK-43 (FR-14): Aufbau: iPad und Mac ohne iCloud-Anmeldung, auf beiden dasselbe Microsoft-Konto verfügbar. Handlung: auf beiden Geräten beim Einrichten Datenort „OneDrive“ wählen und mit diesem Konto anmelden (am zweiten Gerät auch per Koppeln, FR-14.1); am Mac einen Stundenplan-Eintrag anlegen und Material zuordnen; am iPad mit dem Stift eine Notiz auf ein PDF schreiben. Ergebnis: Eintrag und Zuordnung erscheinen am iPad, die Stiftnotiz am Mac, sobald beide Geräte online abgeglichen haben; das Material selbst ist unverändert; im Datenordner (`Apps/Frontstage` in OneDrive) liegen nur Dateien der App. (Geändert 2026-11-14, ADR-0012; vorher: gemeinsamer OneDrive-Ordner über die Dateien-App, Datenort „Ordner in der Ablage“.)
- AK-44 (FR-14.1): Aufbau: Mac mit Datenort OneDrive und Daten (Stundenplan, Zuordnungen); iPad frisch installiert. Handlung: am Mac in Einrichten „Gerät koppeln“ öffnen; am iPad in Einrichten „Mit anderem Gerät koppeln“ wählen, den QR-Code scannen, mit demselben Microsoft-Konto anmelden und bestätigen. Ergebnis: Das iPad nutzt denselben Datenordner, die Daten vom Mac erscheinen dort; ist am Mac iCloud gewählt, stellt das iPad nach dem Scannen auf iCloud um. Ein QR-Code eines anderen Microsoft-Kontos wird mit einem Hinweis abgelehnt, ohne Daten zu ändern.
- AK-41 (FR-13.1): Aufbau: kein Kauf. Handlung: Stundenplan-Quelle Schulmanager Online einrichten und importieren. Ergebnis: Der Import funktioniert ohne Kauf; die App bezeichnet die Anbindung als inoffiziell und ohne Gewähr.
- AK-26 (FR-11.2): Aufbau: wie AK-24. Handlung: Timer auf 5 Minuten stellen und starten; nach 1 Minute anhalten; beenden. Ergebnis: Der Klassenbildschirm zählt von 5:00 herunter, bleibt beim Anhalten bei 4:00 stehen und zeigt nach dem Beenden keinen Timer mehr. Wird währenddessen ein PDF oder die Tafel gezeigt, bleibt die Restzeit auf dem Zweitbildschirm sichtbar; läuft der Timer ab, gibt es ein sichtbares und hörbares Signal.
- AK-27 (FR-11.3): Aufbau: wie AK-24. Handlung: „Partnerarbeit“ wählen; Auswahl aufheben. Ergebnis: Der Klassenbildschirm zeigt Symbol und Wort „Partnerarbeit“, danach keine Arbeitsform.
- AK-28 (FR-11.4): Aufbau: Zweitbildschirm zeigt ein PDF. Handlung: „Dunkel“ tippen; erneut tippen. Ergebnis: Der Zweitbildschirm ist schwarz, danach zeigt er wieder dieselbe PDF-Seite; das Tablet zeigt die ganze Zeit das PDF.
- AK-29 (FR-11.5): Aufbau: Tablet mit Apple TV verbunden, ein PDF zugeordnet. Handlung: nacheinander Klassenbildschirm, Material, Tafel und Dunkel wählen. Ergebnis: Der Zweitbildschirm wechselt jeweils; das Vorschaubild am Tablet zeigt jedes Mal dasselbe wie der Zweitbildschirm.
- AK-35 (FR-11.6): Aufbau: Tablet nicht verbunden, Tagesansicht offen. Handlung: „So verbinden“ antippen, den Schritten folgen und im Kontrollzentrum das Apple TV wählen; später die Verbindung trennen; danach ein Kabel zum Bildschirm anstecken. Ergebnis: Die Anleitung nennt die Schritte zur Bildschirmsynchronisierung und die Kabelverbindung; wenige Sekunden nach dem Verbinden zeigt das Tablet den verbundenen Bildschirm an und der Zweitbildschirm den Klassenbildschirm, ohne weiteren Handgriff in der App; nach dem Trennen zeigt das Tablet „nicht verbunden“; mit dem Kabel gilt dasselbe wie mit AirPlay.
- AK-30 (FR-12): Aufbau: Tagesansicht, Unterrichtsstunde läuft. Handlung: Tafel mit einem Tipp öffnen, mit dem Stift ein Wort schreiben, einen Strich radieren. Ergebnis: Der Zweitbildschirm zeigt die Seite mit dem Geschriebenen ohne Bedienelemente; ohne Apple TV geht dasselbe am Tablet allein.
- AK-31 (FR-12.1): Aufbau: Tafel offen, Seite 1 beschrieben. Handlung: Seite hinzufügen, Hintergrund „kariert“ wählen, zurückblättern. Ergebnis: Seite 2 ist kariert und leer, Seite 1 zeigt unverändert das Geschriebene.
- AK-32 (FR-12.2): Aufbau: Di 2. Stunde 8b, Tafel mit zwei beschriebenen Seiten. Handlung: App beenden, am nächsten Tag die Unterrichtsstunde vom Dienstag aufrufen und die Tafel öffnen; danach das Tafelbild löschen. Ergebnis: Beide Seiten sind noch da; nach dem Löschen ist die Tafel dieser Unterrichtsstunde leer.
- AK-33 (FR-12.3): Aufbau: Di 8b Englisch mit Tafelbild; nächste 8b-Englisch-Stunde ist Mi; dazwischen Di 6. Stunde 8a Englisch mit eigenem Tafelbild. Handlung: am Mi in der 8b „letztes Tafelbild“ aufrufen. Ergebnis: Es erscheint das Tafelbild der 8b vom Dienstag, nicht das der 8a.
- AK-34 (FR-12.4): Aufbau: Tafelbild mit zwei Seiten. Handlung: als PDF sichern und einen Ordner wählen. Ergebnis: Dort liegt ein PDF mit zwei Seiten samt Hintergrund; das Tafelbild im Produkt ist unverändert.
- AK-14 (FR-7): Aufbau: Herbstferien 2.–6.11. eingetragen, Material am 3.11. zugeordnet. Handlung: Tagesansicht 3.11. öffnen. Ergebnis: keine Unterrichtsstunden; das Material ist nicht verloren und lässt sich einer anderen Unterrichtsstunde zuordnen.
- AK-15 (FR-8): Aufbau: Di 8b mit Material, nächste 8b-Stunde Do. Handlung: Di als Ausfall markieren, Material weiterreichen. Ergebnis: Di als Ausfall erkennbar, Material am Do.
- AK-16 (FR-9): Handlung: Vertretungsstunde „Mi 4. Stunde 6c Mathe“ anlegen, Material zuordnen. Ergebnis: erscheint in der Tagesansicht am Mittwoch, nur an diesem Datum.
- AK-17 (NFR-1): Aufbau: Material des Tages wurde morgens im WLAN geöffnet bzw. bereitgehalten; danach WLAN aus. Handlung: Material antippen. Ergebnis: es öffnet in unter 3 Sekunden.
- AK-18 (NFR-2): Aufbau: Netzwerkmitschnitt während Einrichten, Vorbereiten und Unterricht. Ergebnis: keine Verbindung zu Servern des Produkts; nur Ablage-Anbieter, Apple, Microsoft (bei FR-5.1) und Schulmanager (bei FR-2). Geändert 2026-11-16 (ADR-0015): außer beim ausdrücklichen Senden einer Rückmeldung (FR-17.3) – dann genau eine Verbindung zum Rückmeldedienst. Geändert 2026-12-16 (FR-7.1, ADR-0023): beim Übernehmen der Ferien zusätzlich die OpenHolidays API. Geändert 2027-01-02 (FR-26.1, FR-26): beim Abspielen eines Videolinks zusätzlich dessen Anbieter, bei YouTube erst nach „Erlauben“ Google und die Adressen, von denen der Player lädt.
- AK-19 (NFR-3): Aufbau: je ein Material aus iCloud Drive, OneDrive und Google Drive. Handlung: zuordnen und öffnen. Ergebnis: alle drei öffnen.
- AK-20 (NFR-4): Aufbau: Schulmanager-Import eingerichtet. Handlung: Gerätespeicher und Ablage nach dem Passwort durchsuchen. Ergebnis: nur im sicheren Speicher des Geräts (Schlüsselbund) gefunden. Ruht seit 2026-12-16, solange der Schulmanager-Import abgeschaltet ist (ADR-0016).
- AK-45 (FR-15): Aufbau: Stundenplan mit „Di 2. Stunde 8a Englisch“ und „Do 3. Stunde 8b Englisch“; Schuljahr 2026/27 eingerichtet. Handlung: Jahresplan „Englisch, Jahrgang 8, 2026/27“ anlegen und in Woche 1 das Thema „Unit 1 – Back to school“ eintragen; App beenden und neu öffnen; am zweiten Gerät öffnen. Ergebnis: Es gibt genau einen Jahresplan für Englisch 8 – er gilt für 8a und 8b; das Thema steht nach dem Neustart und nach dem Abgleich auf dem zweiten Gerät in Woche 1. Eine Klasse „EF“ im Stundenplan erscheint in Einrichten ohne Jahrgang und lässt sich auf 11 setzen. Geändert 2026-12-16: Der Klassenname wird beim Eintrag unter „Jahrgang von Hand“ kleingeschrieben verglichen („ef“).
- AK-46 (FR-15.1): Aufbau: unterrichtsfreie Zeiträume Herbstferien 2.–6.11.2026 und Weihnachtsferien 23.12.2026–9.1.2027. Handlung: Schuljahr 2026/27 mit erstem Schultag Mo 14.9.2026, Beginn des zweiten Halbjahrs Mo 1.2.2027 und letztem Schultag Mi 28.7.2027 anlegen; Jahresplan öffnen. Ergebnis: 43 Unterrichtswochen, 17 im ersten und 26 im zweiten Halbjahr; Woche 1 ist die KW 38 (14.9.2026); KW 45, KW 53 und KW 1 fehlen; KW 52 (Unterricht am 21. und 22.12.) ist Woche 14; Woche 18 ist die erste des zweiten Halbjahrs (KW 5, 1.2.2027).
- AK-47 (FR-15.2): Aufbau: Jahresplan Englisch 8, 2026/27 wie AK-46. Handlung: in Woche 8 (KW 46) Thema „Unit 2 – Past tense“, Klassenarbeit „KA 1“ am Di 10.11.2026, Test „Vokabeltest Unit 2“ ohne Tag und die Notiz „8b: Hörverstehen nachholen“ eintragen; Jahresnotiz „Lektüre im 2. Halbjahr“; danach den Herbstferien den 9.–13.11.2026 hinzufügen. Ergebnis: Alle Einträge stehen erst in Woche 8; nach der Ferienänderung ist KW 46 keine Unterrichtswoche mehr, Thema, Notiz und beide Leistungsnachweise stehen unter „nicht zugeordnet“ und lassen sich der neuen Woche 8 zuweisen; die Jahresnotiz bleibt.
- AK-48 (FR-15.3): Aufbau: Jahrespläne Englisch 8 für 2024/25 und 2025/26 und Englisch 7 für 2025/26, je mit Themen. Handlung: Jahresplan Englisch 8, 2026/27 öffnen und „Frühere Jahre“ wählen; dann beide früheren nebeneinander zeigen. Ergebnis: Die Liste zeigt 2025/26 und 2024/25 (neuestes zuerst), nicht Englisch 7; nebeneinander stehen die Themen Woche für Woche auf gleicher Zeile; dort lässt sich nichts bearbeiten.
- AK-49 (FR-15.4): Aufbau: Jahresplan Englisch 8, 2025/26 (erster Schultag Mo 15.9.2025, zweites Halbjahr ab 2.2.2026, letzter Schultag Mi 29.7.2026, Herbstferien 27.–31.10.2025; 45 Unterrichtswochen) mit Thema in jeder Woche, Klassenarbeit „KA 1“ am Di 11.11.2025 (Woche 8); Jahresplan 2026/27 wie AK-46, in Woche 2 schon das Thema „Projekt Schulfest“. Handlung: im Jahresplan 2026/27 „Vorjahresplan übernehmen“ mit 2025/26. Ergebnis: Woche 1 hat das Thema der Vorjahreswoche 1; „KA 1“ steht am Di 10.11.2026 in Woche 8; Woche 2 behält „Projekt Schulfest“; unter „nicht zugeordnet“ stehen das Thema der Vorjahreswoche 2 und die Einträge der Vorjahreswochen 44 und 45; der Jahresplan 2025/26 ist unverändert.
- AK-50 (FR-15.5): Aufbau: Jahresplan Englisch 8, 2026/27 mit Thema „Unit 2 – Past tense“ in Woche 8 (KW 46); Unterrichtsstunden Di 10.11.2026 8a Englisch (ohne Thema) und Di 10.11.2026 7a Englisch. Handlung: Vorbereiten öffnen, die Stunde der 8a wählen, den Vorschlag antippen; dann die Stunde der 7a wählen. Ergebnis: Bei 8a erscheint „Unit 2 – Past tense“ als Vorschlag und steht nach dem Tipp als Thema der Stunde (auch auf dem Klassenbildschirm); ohne Tipp bleibt das Thema leer; bei 7a erscheint kein Vorschlag.
- AK-51 (FR-15.6): Aufbau: wie AK-47 (Klassenarbeit „KA 1“ am Di 10.11.2026, Test „Vokabeltest Unit 2“ ohne Tag in KW 46); Stunden Di 10.11. 8a Englisch, Do 12.11. 8b Englisch, Di 10.11. 8a Mathe. Handlung: Tagesansicht Di 10.11. und Do 12.11. öffnen; Vorbereiten für die Woche ab 9.11. öffnen. Ergebnis: Di 8a Englisch zeigt „Klassenarbeit: KA 1“ und „diese Woche: Test Vokabeltest Unit 2“; Do 8b Englisch zeigt nur den Test-Hinweis; 8a Mathe zeigt nichts; Vorbereiten zeigt beide Leistungsnachweise bei der Woche.
- AK-52 (FR-16): Aufbau: frische Installation, iPad im hellen Modus. Handlung: Einrichten › Erscheinungsbild öffnen, ohne Kauf „kühl“ wählen; nach dem Kauf „kühl“ wählen. Ergebnis: Voreingestellt ist warm mit Standardakzent; ohne Kauf erscheint statt der Auswahl das Kaufangebot und die App bleibt warm; nach dem Kauf ist die App kühl, auch auf dem zweiten Gerät nach dem Abgleich.
- AK-53 (FR-16.1): Aufbau: Kauf vorhanden, Grundton warm. Handlung: als Akzentfarbe ein helles Gelb (#FFF3A0) wählen. Ergebnis: Die Vorschau zeigt eine abgedunkelte Fassung; Material-Namen auf ihrer Tönung haben hell und dunkel mindestens 4,5:1; „Entfällt“ und „Material nicht verfügbar“ behalten ihre Farbe.
- AK-54 (FR-16.2): Aufbau: Kauf vorhanden, iPad im hellen Modus. Handlung: in der App „Dunkel“ wählen. Ergebnis: Die App erscheint dunkel, andere Apps bleiben hell; mit „Wie das System“ folgt sie wieder dem iPad.
- AK-55 (FR-17): Aufbau: kein Kauf, iPad im Flugmodus. Handlung: in der Tagesansicht das Fragezeichen antippen; im Hilfecenter den Artikel „Tafel“ öffnen; „Rückmeldung geben“ antippen. Ergebnis: Beide Artikel erscheinen ohne Netz und ohne Kaufangebot; die Rückmeldung lässt sich ohne Kauf schreiben.
- AK-56 (FR-17.1): Aufbau: frische Installation, VoiceOver an. Handlung: auf Heute, Vorbereiten, Jahresplan und Einrichten sowie in Einrichten › Datenort, Ablage und Stundenplan-Quelle jeweils das Fragezeichen ansteuern und antippen. Ergebnis: VoiceOver sagt jeweils „Hilfe zu <Thema>“; jeder Knopf öffnet den Artikel zu genau diesem Bereich, mit verwandten Themen und „Rückmeldung geben“. Geändert 2026-12-16 (ADR-0016): ohne „Stundenplan-Quelle“, solange der Eintrag nicht angeboten wird.
- AK-57 (FR-17.2): Aufbau: Mac. Handlung: Menü Hilfe › Frontstage-Hilfe (⌘?); nacheinander „AirPlay“, „ferien“, „ubernehmen“ und „xyz“ suchen. Ergebnis: Das Hilfecenter öffnet sich; „AirPlay“ zeigt „Smartboard verbinden“ als ersten Treffer, „ferien“ zeigt „Ferien und Feiertage“ als ersten Treffer, „ubernehmen“ findet „Vorbereiten“ (Für Klasse übernehmen) und „Jahresplan“ (Vorjahresplan übernehmen); „xyz“ zeigt „Keine Treffer“.
- AK-58 (FR-17.3): Aufbau: Mail-Konto eingerichtet, Empfangsadresse hinterlegt. Handlung: Rückmeldung öffnen, „Hinweis“ wählen, „Tafel speichert nicht“ schreiben; App beenden und neu öffnen; Rückmeldung erneut öffnen, Geräteangaben einschalten, Senden. Ergebnis: Nach dem Neustart steht der Entwurf noch da; das Mail-Fenster zeigt die Empfangsadresse, den Betreff „Frontstage – Hinweis: Tafel speichert nicht“, den Text und Geräteangaben ohne Gerätenamen; nach dem Senden ist der Entwurf leer. Ohne Mail-Konto stehen „Teilen“ und „Text kopieren“ statt „Senden“ zur Wahl. Geändert 2026-11-16 (ADR-0015): Mit hinterlegtem Rückmeldedienst wird hochgeladen statt gemailt – vor dem ersten Senden erscheint einmal der Hinweis mit Link zur Datenschutzseite; nach „Zustimmen und senden“ zeigt die App den Fortschritt und danach eine Kennung; die Rückmeldung erscheint auf der Verwaltungsseite mit Text und Geräteangaben; ist der Dienst nicht erreichbar, bleibt der Entwurf, und die App bietet „Erneut versuchen“ sowie Mail bzw. Teilen an.
- AK-59 (FR-17.4): Aufbau: Tagesansicht mit der Stunde „8b Englisch“. Handlung: Fragezeichen › „Rückmeldung geben“; „Beilegen“ tippen; das erste Bild öffnen, „8b“ schwärzen und einen Pfeil zeichnen; aus der Mediathek Fotos hinzufügen, bis es nicht mehr geht; eines entfernen. Ergebnis: Das erste Bild zeigt die Tagesansicht ohne Hilfefenster; im gesendeten Bild ist „8b“ vollständig schwarz und der Pfeil sichtbar; mehr als fünf Bilder lassen sich nicht hinzufügen; das entfernte Bild fehlt in der Mail.
- AK-61 (FR-18): Aufbau: laufender Container mit leerem Volume. Handlung: per Skript eine gültige Rückmeldung mit zwei Bildern senden; eine ohne App-Schlüssel; eine mit sechs Bildern; eine mit einem 9-MB-Bild; elf Rückmeldungen in einer Minute von derselben Adresse; den Container neu starten. Ergebnis: Die gültige wird mit Kennung bestätigt und ist nach dem Neustart samt Bildern noch da; ohne Schlüssel 401, sechs Bilder und 9 MB 413; die elfte Einsendung 429 mit Angabe, wann es wieder geht; in der Datenbank steht keine IP-Adresse. Ergänzt 2026-12-16: „dieselbe Adresse“ ist eine IPv4-Adresse oder ein IPv6-/64-Präfix; nach 200 gespeicherten Rückmeldungen in einer Stunde wird auch von neuen Absendern keine angenommen.
- AK-62 (FR-18.1): Aufbau: Dienst mit fünf Rückmeldungen (drei Hinweise, zwei Ideen, eine mit Bild). Handlung: Verwaltungsseite ohne Anmeldung öffnen; mit falschem, dann richtigem Passwort anmelden; nach „Hinweis“ filtern; die mit Bild öffnen, Stand „in Arbeit“ und eine Notiz setzen; als CSV ausführen; eine Rückmeldung löschen; abmelden. Ergebnis: Ohne Anmeldung nur die Anmeldeseite; falsches Passwort abgelehnt; der Filter zeigt drei; das Bild erscheint mit Zeichnung und Schwärzung; Stand und Notiz bleiben nach Neuladen; die CSV hat eine Kopfzeile und fünf Zeilen; nach dem Löschen fehlt die Rückmeldung samt Bilddatei im Volume; nach dem Abmelden führt die Liste zur Anmeldung. Ergänzt 2026-12-16: Nach 8 Stunden oder einem Neustart des Dienstes führt jede Seite zur Anmeldung.
- AK-63 (FR-18.2): Aufbau: Dienst mit `RETENTION_DAYS=365`, eine Rückmeldung vom 2025-11-15 und eine vom 2026-11-15. Handlung: Aufräumlauf am 2026-11-16 auslösen. Ergebnis: Die ältere ist samt Bildern gelöscht, die jüngere bleibt.
- AK-64 (FR-19): Aufbau: Startseite im Browser bei 390 px und 1440 px Breite. Handlung: von oben nach unten scrollen. Ergebnis: Der erste Bildschirm sagt, was Frontstage ist und für wen (App, Lehrkräfte, iPad, Smartboard); es gibt „Was ist Frontstage?“, drei Schritte und „Das brauchst du“. Ein Schultag ist in mindestens fünf Stationen erkennbar (Morgen, Smartboard, Tafel, Vorplanen, Erscheinungsbild), jeweils mit einer Darstellung der App; Kostenlos und Einmalkauf sind benannt; der Ladeknopf ist da; nirgends steht ein Personenname; die Seite lädt nichts von fremden Servern (auch keine Schriften) und setzt kein Cookie; keine waagerechte Scrollleiste. Ergänzt 2026-12-17: Dazu kommen die Abschnitte Sitzplan und Arbeitszeit und ein Verweis auf die Anleitung; im Sitzplan stehen nur erfundene Anzeigenamen (ersetzt dort „nirgends steht ein Personenname“). Ergänzt 2027-01-01: Die Darstellungen sind echte Bildschirmfotos mit Beschreibung; Bilder unterhalb des ersten Bildschirms laden erst beim Scrollen. Geändert 2027-01-01: Kostenlos, Abo und Einmalkauf sind benannt, ohne Eurobetrag.
- AK-65 (FR-19.1): Aufbau: Startseite und App mit hinterlegtem Rückmeldedienst. Handlung: Impressum und Datenschutz öffnen; in der App vor dem ersten Senden den Link „Datenschutz“ antippen. Ergebnis: Beide Seiten sind erreichbar; die Datenschutzseite nennt Zweck, Inhalt, die Frist von zwölf Monaten und den Weg zur Löschung; der Link aus der App führt dorthin. Sind `LEGAL_NAME`, `LEGAL_ADDRESS` und `LEGAL_EMAIL` gesetzt, stehen sie auf beiden Seiten und der Hinweis „Entwurf“ fehlt; sonst steht er da.
- AK-60 (FR-17.5): Aufbau: frische Installation. Handlung: Tagesansicht öffnen, den Kurz-Tipp schließen, App neu starten; im Hilfecenter „Kurz-Tipps erneut zeigen“, App neu starten; danach „Kurz-Tipps zeigen“ ausschalten und die Tagesansicht erneut öffnen. Ergebnis: Der Tipp erscheint beim ersten Öffnen, nach dem Schließen nicht wieder; nach dem Zurücksetzen und Neustart erscheint er erneut; ausgeschaltet erscheint kein Tipp.

- AK-70 (FR-20, FR-20.1): Aufbau: iPad und Mac mit demselben Datenort, beide online. Handlung: am iPad mit Klasse 8b „Korrektur starten“; nach dem Abgleich am Mac die Arbeitszeit öffnen, „Wechseln zu Vor- und Nachbereitung“, später am iPad „Stoppen“. Ergebnis: Der Mac zeigt die laufende Korrektur 8b mit derselben Beginnzeit; nach dem Wechsel zeigen beide Geräte die Vorbereitung als laufend und die Korrektur mit Ende = Wechselzeit; nach dem Stopp läuft auf keinem Gerät etwas; es gibt genau zwei Einträge.
- AK-71 (FR-20.1): Aufbau: beide Geräte offline. Handlung: am iPad um 15:00 „Korrektur starten“, am Mac um 15:10 „Konferenzen starten“; beide wieder online. Ergebnis: Auf beiden Geräten läuft nur die Konferenz; die Korrektur endet um 15:10. Läuft eine Erfassung seit über 10 Stunden, steht „vergessen?“ mit „Ende festlegen …“ da.
- AK-72 (FR-20.2): Aufbau: keine Einträge. Handlung: „Nachtragen“: Korrektur, gestern, 20:00, Dauer 1 h 30 min, 9c, Notiz „KA 1“; danach den Eintrag öffnen, Ende auf 19:00 setzen. Ergebnis: Der Eintrag steht gestern 20:00–21:30 mit Tagessumme 1 h 30 min; das Ende 19:00 lässt sich nicht sichern; Löschen entfernt ihn auf beiden Geräten.
- AK-73 (FR-20.3): Aufbau: Stundenplan Mo 1. und 2. Stunde 8b (8:00–8:45, 8:50–9:35), Mo 3. Stunde 9c ohne Zeit; am Montag fällt die 2. Stunde aus, dazu eine Vertretungsstunde 4. Stunde 6c ohne Zeit. Handlung: Auswertung dieser Woche öffnen. Ergebnis: Montag zeigt Unterrichtszeit 2 h 15 min (45 + 45 + 45 Minuten); die Tätigkeit Unterricht steht nicht zum Starten bereit; nach dem Abschalten zählt Montag 0 Minuten Unterricht und Unterricht lässt sich starten.
- AK-74 (FR-20.4): Aufbau: Wochensoll 41 h, 40 freie Arbeitstage, Schuljahr 2026/27 ab Mo 14.9.2026 mit 39 Unterrichtswochen. Handlung: Auswertung „Schuljahr“ öffnen. Ergebnis: Jahressoll = 41/5 × (261 − 40) = 1.812,2 h; „in Schulwochen“ = 1.812,2 h ÷ 39 ≈ 46,5 h je Woche; das Jahreskonto ist Ist minus anteiliges Soll bis heute; ohne Schuljahr steht stattdessen der Hinweis mit dem Weg nach Einrichten.
- AK-75 (FR-20.5): Aufbau: in einer Woche Einträge Mo 19:00–21:00 Korrektur 9c, Sa 10:00–12:00 Vorbereitung 8b, dazu 10 Unterrichtsstunden. Handlung: Auswertung „Woche“. Ergebnis: Verlauf mit Balken je Tag, gestapelt nach Tätigkeit, mit Soll-Linie; „Wann“ zeigt Mo 19–21 und Sa 10–12; Anteil abends und am Wochenende je 2 h im Verhältnis zur Summe; „Für wen“ nennt 9c und 8b mit Unterricht und Einträgen; Vor- und Nachbereitung je Unterrichtsstunde = 4 h ÷ 10 = 24 min.
- AK-77 (FR-20.7): Aufbau: iPad und Mac mit demselben Datenort, Widget „Arbeitszeit“ (mittel) auf beiden, Live-Aktivität erlaubt. Handlung: am iPad-Widget „Korrektur“ antippen; App nicht öffnen; nach dem Abgleich am Mac-Widget „Stoppen“ (am Mac ein Link, der Frontstage nach vorn holt); danach per Siri am iPad „Arbeitszeit heute“. Ergebnis: Das iPad-Widget zeigt die laufende Korrektur mit zählender Dauer, auf dem Sperrbildschirm steht die Live-Aktivität; das Mac-Widget zeigt sie nach dem Abgleich; nach dem Stopp läuft auf keinem Gerät etwas, die Live-Aktivität endet spätestens mit dem nächsten Abgleich am iPad; Siri nennt die Minuten von heute; am iPad wurde die App nie in den Vordergrund geholt, am Mac kommt sie mit dem Stopp nach vorn (macOS 26 ohne `LiveActivityIntent`, ADR-0018).
- AK-78 (FR-20.8): Aufbau: Mac, nichts läuft. Handlung: Menü Arbeitszeit › Starten › Korrektur; ⌥⌘. drücken; ⌥⌘N drücken; die Uhr in der Menüleiste öffnen und „Konferenzen und Besprechungen“ starten. Ergebnis: Die Menüleiste zeigt die laufende Dauer; ⌥⌘. stoppt; ⌥⌘N öffnet das Blatt Nachtragen im Bereich Arbeitszeit; „Stoppen“ ist ohne laufende Erfassung ausgegraut.
- AK-79 (FR-20.9): Aufbau: drei Einträge am Mac. Handlung: einen auswählen, Entf drücken, ⌘Z; am iPad einen per Wischen löschen und im Hinweis „Rückgängig“ tippen. Ergebnis: Der Eintrag verschwindet ohne Rückfrage und ist nach ⌘Z bzw. „Rückgängig“ mit gleichen Angaben wieder da, auch auf dem anderen Gerät.
- AK-76 (FR-20.6): Aufbau: wie AK-75. Handlung: „Als CSV teilen“ und in Numbers öffnen. Ergebnis: Kopfzeile Datum;Beginn;Ende;Stunden;Tätigkeit;Klasse;Fach;Notiz;Herkunft und je Eintrag und Unterrichtsstunde eine Zeile; Stunden mit Komma („2,00“); Umlaute korrekt.
- AK-80 (FR-6.4): Aufbau: Präsentation „Unit 2.pptx“ (12 Folien, Folie 5 ausgeblendet) in einem freigegebenen OneDrive-Ordner, der Stunde Di 8b Englisch zugeordnet; Microsoft-Konto angemeldet; Zweitbildschirm verbunden. Handlung: Kachel antippen; am Mac in PowerPoint Folie 3 ändern und sichern; am Tablet die Anzeige schließen und wieder öffnen; Flugmodus an, erneut öffnen. Ergebnis: Die Präsentation erscheint in der Anzeige mit 11 Folien, der Zweitbildschirm zeigt die aktuelle Folie; nach der Änderung zeigt Folie 3 den neuen Stand; im Flugmodus erscheint die letzte Fassung mit „Stand von …“; ohne Microsoft-Konto öffnet sie in PowerPoint.
- AK-81 (FR-6.5): Aufbau: wie AK-80, auf Folie 4 und 7 mit dem Stift geschrieben. Handlung: am Mac vor Folie 4 eine neue Folie einfügen und Folie 7 löschen; am Tablet erneut öffnen. Ergebnis: Die Notiz von Folie 4 steht auf derselben Folie (jetzt Position 5); die Anzeige sagt „1 Notiz gehört zu einer Folie, die es nicht mehr gibt“; nichts ist verloren.
- AK-82 (FR-6.6): Aufbau: wie AK-80, auf Folie 2 rot geschrieben. Handlung: „Diese Folie in die Präsentation übernehmen“, bestätigen; die Datei in PowerPoint am Mac öffnen; danach die Stunde der 8a öffnen. Ergebnis: Die Striche sind in PowerPoint an derselben Stelle als Freihand, rot, auswählbar; die Datei öffnet ohne Reparaturdialog; in der Stunde der 8b sind die Striche nicht doppelt; die 8a sieht sie als Teil der Folie. War die Datei zwischendurch am Mac geändert, bleibt diese Änderung erhalten.
- AK-83 (FR-6.7): Aufbau: Folie 2 mit Sprechernotiz „Frage nach dem Wochenende“; Zweitbildschirm verbunden. Handlung: „Notizen“ einblenden; Bildschirm trennen und spiegeln. Ergebnis: Die Notiz steht am Tablet neben der Folie, nie am Zweitbildschirm; beim Spiegeln ist sie ausgeblendet mit Warnung.
- AK-84 (FR-6.6): Aufbau: wie AK-82, die Präsentation „Praesentation_8b.pptx“ ist zusätzlich in PowerPoint am Mac geöffnet (AutoSpeichern an); einmal mit Schulkonto, einmal mit persönlichem Konto. Handlung: „Diese Folie in die Präsentation übernehmen“ antippen und die Bestätigung lesen; bestätigen; danach am Mac weiterarbeiten. Zweiter Durchgang: Mac offline, dort Folie 3 ändern, am Tablet übernehmen, Mac wieder online. Ergebnis: Die Bestätigung sagt vor dem Schreiben, die Präsentation in PowerPoint zuerst zu schließen. Lehnt OneDrive ab, meldet die App „gesperrt“ und an der Datei ist nichts geändert. Was PowerPoint am Mac in beiden Durchgängen zeigt (Neu laden, Konfliktdialog, Kopie), steht im Prüfprotokoll und in RISK-14.
- AK-85 (FR-21, FR-21.1): Aufbau: Leistungsnachweis mit Schema IHK, 40 Punkte, Schritt 0,5. Handlung: Schlüsseltabelle ansehen; Schritt auf 1 stellen. Ergebnis: Note 1 ab 37, 2 ab 32,5, 3 ab 27, 4 ab 20, 5 ab 12, 6 darunter; mit Schritt 1 beginnt die 2 bei 33.
- AK-86 (FR-21.4): Aufbau: Blatt des Notenschlüssels offen. Handlung: im Notenspiegel 3 / 5 / 8 / 5 / 3 / 0 für die Noten 1 bis 6 eintragen; Blatt schließen und wieder öffnen. Ergebnis: 24 Arbeiten, Durchschnitt 3,00, Anteil der Noten 5 und 6: 12,5 Prozent; nach dem Wiederöffnen ist der Notenspiegel leer, und nirgends sind Notenzahlen gespeichert.
- AK-87 (FR-21.3): Aufbau: Schema IHK, 40 Punkte, Schritt 0,5. Handlung: Notenformat nacheinander auf „Kommanoten“, „Zwischennoten“ und „Tendenzen“ stellen. Ergebnis: Kommanoten: 40 Punkte 1,0; 37 Punkte 1,4; 36,5 Punkte 1,5; 32,5 Punkte 2,4; 20 Punkte 4,4; 0 Punkte 6,0. Zwischennoten: 35 bis 36,5 Punkte 1-2; 32,5 bis 34,5 Punkte 2. Tendenzen: 35,5 bis 36,5 Punkte 2+.
- AK-88 (FR-22.3, FR-22.4): Aufbau: Klasse 8b mit 8 Personen, Raumaufbau zwei Reihen mit je zwei Doppeltischen; Sitzregeln „Max M.“ und „Tom B.“ nicht nebeneinander, „Lena K.“ vorne. Handlung: „Erzeugen“; danach erneut „Erzeugen“. Ergebnis: Lena sitzt in der ersten Reihe, Max und Tom an verschiedenen Tischen; der zweite Sitzplan ist ein anderer, dieselben Regeln gelten.
- AK-89 (FR-22.3): Aufbau: Klasse 8b mit 8 Personen, Raumaufbau zwei Reihen mit je vier Plätzen, fünf Personen mit Sitzregel „vorne“. Handlung: „Erzeugen“. Ergebnis: Meldung „5 sollen nach vorne, vorne sind 4 Plätze.“; kein neuer Sitzplan, der bisherige bleibt.
- AK-90 (FR-22.5, FR-22.6, FR-22.7): Aufbau: Klasse 8b mit aktuellem Sitzplan und Sitzregeln; Zweitbildschirm verbunden. Handlung: in der Stunde der 8b „Sitzplan“ öffnen; „Sicht der Klasse“; „Am Smartboard zeigen“; ohne Kauf wiederholen. Ergebnis: Namen an Plätzen, keine Regeln, kein Geschlecht; die Sicht der Klasse ist um 180 Grad gedreht; der Zweitbildschirm zeigt den Plan aus Sicht der Klasse mit nur Namen; ohne Kauf erscheint das Kaufangebot; solange der Sitzplan offen ist, bietet die Rückmeldung kein Fensterfoto an. Geändert 2026-12-16 (ADR-0024): „Am Smartboard zeigen“ fragt im Dialog; der Plan erscheint erst nach „Zeigen“.
- AK-91 (FR-22.7): Aufbau: Klassenliste 8b aus dem Schuljahr 2025/26 mit Sitzregeln und Sitzplan; heute liegt im Schuljahr 2026/27. Handlung: „Einrichten › Klassen“ öffnen, unter „Vergangene Schuljahre“ „Klassenliste löschen“ und bestätigen. Ergebnis: Das Löschen wird angeboten; danach sind Personen, Regeln und Sitzpläne dieser Klasse auf allen Geräten weg; die 8b des laufenden Schuljahrs ist unberührt. Geändert 2026-12-17 (UI-31): Handlung beginnt im Bereich „Sitzpläne“ statt unter „Einrichten › Klassen“.
- AK-92 (FR-22.1, FR-22.2): Aufbau: Stundenplan mit 8b und 9c, keine Klassenliste. Handlung: „Einrichten › Klassen“, 8b, „Max M.“, Leerzeile, „Lena K.“ und noch einmal „Max M.“ als Text einfügen; einen Sitzplan anlegen und im Raster einen Platz ausschalten. Ergebnis: „Klassen“ zeigt 8b und 9c mit 0 Personen; vor der ersten Eingabe erscheint einmal der Hinweis zum Datenschutz; übernommen sind 2 Personen in der Reihenfolge der Eingabe; der neue Sitzplan hat vier Reihen mit je vier Doppeltischen, der ausgeschaltete Platz ist danach keiner mehr. Ergänzt 2026-12-16: Erneutes Hinzufügen von „Max M.“ legt niemanden an und sagt, dass der Name schon in der Liste steht. Geändert 2026-12-17 (UI-31): Handlung beginnt im Bereich „Sitzpläne“ statt unter „Einrichten › Klassen“; die Übersicht mit 8b und 9c heißt „Sitzpläne“ statt „Klassen“.
- AK-93 (FR-22.4): Aufbau: wie AK-88 nach dem ersten „Erzeugen“. Handlung: Max auf den Platz neben Tom tauschen; danach Lena „festhalten“ und „Erzeugen“. Ergebnis: Nach dem Tausch zeigt der Editor die verletzte Regel „Max M. nicht neben Tom B.“, der Tausch bleibt; nach dem Festhalten gibt es die Regel „fester Platz“ für Lena, und im neuen Sitzplan sitzt sie auf demselben Platz.
- AK-105 (FR-7.1): Aufbau: Bundesland Sachsen, Jahr 2026. Handlung: gesetzliche Feiertage des Jahres ansehen (nach dem Anschluss der Berechnung an die Oberfläche). Ergebnis: Neujahr 1.1., Karfreitag 3.4., Ostermontag 6.4., 1. Mai, Himmelfahrt 14.5., Pfingstmontag 25.5., 3.10., Reformationstag 31.10., Buß- und Bettag 18.11., 25. und 26.12.; kein Fronleichnam und kein Allerheiligen. Mit Thüringen statt Sachsen: Weltkindertag 20.9. statt Buß- und Bettag. (Bis zum Anschluss prüfen dies die Tests im Kern.)
- AK-100 (FR-3.5): Aufbau: iPad bei Microsoft angemeldet, kein Ordner freigegeben; in OneDrive liegen `Englisch/Unit 3.pptx` und `Englisch/Vokabeltest 8b.pdf`. Handlung: beide über „Material hinzufügen › Aus OneDrive“ der 2. Stunde 8b zuordnen und in der Tagesansicht öffnen. Ergebnis: Die Präsentation öffnet in der Anzeige oder in PowerPoint, das PDF in der Anzeige. Am zweiten Gerät nach der Anmeldung ebenso, ohne Ordnerfreigabe.
- AK-101 (FR-3.5, NFR-1): Aufbau: ein direkt gewähltes PDF in der Stunde von morgen. Handlung: App mit Netz öffnen, dann Flugmodus einschalten und das PDF öffnen. Ergebnis: Es öffnet in der Anzeige. Wird die Datei geändert, während das Gerät offline ist, und war das Gerät zuvor mit dem neuen Stand verbunden, zeigt die Kachel „älterer Stand“ und nicht still den alten.
- AK-143 (FR-3.5, FR-6.1): Aufbau: direkt gewähltes PDF, auf dem iPad schon einmal mit Notizen geöffnet und heruntergeladen. Handlung: Flugmodus, öffnen, weiterschreiben, „Fertig“, Flugmodus aus, App öffnen. Ergebnis: Die alten Notizen sind auch ohne Netz zu sehen; mit Netz stehen alte und neue Striche in OneDrive.
- AK-102 (FR-3.5, FR-6.1): Handlung: auf ein direkt gewähltes PDF mit dem Stift schreiben und die Anzeige schließen. Ergebnis: Neben der Datei liegen in OneDrive `Vokabeltest 8b.frontstage-notizen/` und `Vokabeltest 8b – Notizen 8b <Datum>.pdf`; das zweite Gerät zeigt die Notizen. Ohne Zustimmung zu `Files.ReadWrite` bleiben die Notizen in der App erhalten.
- AK-103 (FR-3.5): Handlung: in Einrichten bei Microsoft abmelden. Ergebnis: Die Rückfrage nennt das direkt gewählte Material; danach bleiben die Zuordnungen, das Material ist „nicht verfügbar“ mit Hinweis auf die Anmeldung, der Zwischenspeicher ist leer. Nach erneuter Anmeldung öffnet es wieder.
- AK-104 (FR-3.5, FR-3.4): Handlung: `Vokabeltest 8b.pdf` in OneDrive in einen anderen Ordner verschieben und umbenennen. Ergebnis: Die Zuordnung öffnet die Datei weiter und zeigt den neuen Namen; in OneDrive ist keine Kopie entstanden.
- AK-106 (FR-7.1): Aufbau: keine unterrichtsfreien Zeiträume, Netz an. Handlung: Einrichten › Unterrichtsfrei › Ferien übernehmen, Bundesland Sachsen, Schuljahr 2026/27, Gesetzliche Feiertage an; Übernehmen. Ergebnis: Die Vorschau zeigt vor dem Übernehmen Herbst-, Weihnachts-, Winter-, Oster- und Sommerferien mit Datum und den Buß- und Bettag 18.11.2026, aber keinen Feiertag am Wochenende und keinen in den Ferien; nach dem Übernehmen stehen dieselben Zeiträume in der Liste, je mit „Übernommen“, und die Tagesansicht zeigt an diesen Tagen keine Unterrichtsstunden. Blatt und Hilfe nennen „OpenHolidays API“ und „ODbL“.
- AK-107 (FR-7.1): Aufbau: wie nach AK-106, dazu von Hand „Studientag“ am 9.11.2026; einem Tag in den übernommenen Herbstferien ist Material zugeordnet. Handlung: erneut übernehmen, jetzt mit Thüringen. Ergebnis: Die Vorschau nennt die sächsischen Ferien unter „Wird ersetzt“ und den Studientag nirgends; danach stehen die Thüringer Ferien und Feiertage in der Liste (der Weltkindertag 20.9.2026 fehlt, er ist ein Sonntag), der Studientag unverändert, und das Material ist nicht verloren (als Stunde oder als Material ohne Stunde).
- AK-108 (FR-7.1): Aufbau: Flugmodus. Handlung: Ferien übernehmen, Bundesland wählen. Ergebnis: Das Blatt meldet, dass die Ferien sich nicht laden ließen, bietet „Erneut versuchen“ und nennt die Handeingabe; „Übernehmen“ ist gesperrt, und an der Liste hat sich nichts geändert. Ein Zeitraum lässt sich weiter von Hand anlegen.
- AK-109 (FR-7.1): Aufbau: Netz an. Handlung: Bundesland Mecklenburg-Vorpommern, Schuljahr 2026/27; Schulart wechseln. Ergebnis: Das Blatt bietet „Schulart“ an, vorgewählt „Allgemeinbildende Schulen“; mit „Berufliche Schulen“ ändern sich die Termine der Vorschau. Bei Schleswig-Holstein erscheinen nur die Ferien des Landes, nicht die abweichenden Termine einzelner Inseln.
- AK-110 (FR-4.1): Aufbau: Mac, Montag 10:12; 9c Englisch läuft von 9:50 bis 10:35 mit drei Materialien, danach 10a Physik. Handlung: Frontstage öffnen. Ergebnis: „Heute“ zeigt die Übersicht mit „9c Englisch“, „noch 23 Min.“ und den drei Materialien in Reihenfolge; ein Klick auf die große Kachel öffnet die Stundenbühne.
- AK-111 (FR-4.2): Aufbau: wie AK-110. Handlung: in der Stundenbühne das zweite Material anklicken. Ergebnis: Es öffnet wie aus der Tagesansicht; der Zeitstrahl zeigt die Uhrzeit in der Stunde von 9c, darunter steht „Danach: 10a Physik“.
- AK-112 (FR-3.6, FR-3.4): Aufbau: Mac, Woche mit 24 Unterrichtsstunden, 3 davon ohne Material. Handlung: Vorbereiten öffnen und `Brüche Domino.pdf` aus dem Materialregal auf „8b Mathe, Dienstag 3. Stunde“ ziehen. Ergebnis: Die Karte zählt ein Material mehr, ist nicht mehr als offen markiert, der Fuß nennt „22 von 24 vorbereitet“; in der Ablage entsteht keine Kopie.
- AK-113 (FR-3.6, FR-7): Aufbau: unterrichtsfreier Zeitraum „Weihnachtsferien“ ab Freitag. Handlung: Vorbereiten für diese Woche öffnen. Ergebnis: Freitag zeigt eine Fläche „Weihnachtsferien“ statt Karten; die Übersicht nennt den Abstand bis zu diesem Zeitraum.
- AK-114 (FR-4.3): Aufbau: Mac, Uhr in der Menüleiste an. Handlung: um 10:12 auf die Menüleiste schauen, dann um 10:40 in der Pause. Ergebnis: Um 10:12 steht dort „9c · 23 Min.“, das Menü öffnet die Stundenbühne; in der Pause zeigt sie nur die Arbeitszeit wie bisher.
- AK-115 (FR-4.4): Aufbau: iPad quer, Montag 10:12, 9c Englisch läuft mit drei Materialien, kein Bildschirm verbunden. Handlung: die Stunde öffnen. Ergebnis: Oben steht der Tag als Zeitstrahl mit der Uhrzeit in der Stunde von 9c, darunter „noch 23 Min.“ und die drei Materialien als Vorschaubilder in Reihenfolge; die Leiste unten zeigt alle Knöpfe, kein Wort bricht um.
- AK-116 (FR-11.8): Aufbau: wie AK-115. Handlung: Apple TV per Bildschirmsynchronisierung verbinden, später trennen. Ergebnis: Ohne weiteren Handgriff zeigt das iPad links groß den Klassenbildschirm und rechts Restzeit, Timer, Arbeitsform, Sitzplan und „Danach“; nach dem Trennen steht wieder die Stundenbühne aus AK-115. Geändert 2026-12-31 (UI-49): Neben dem Bild stehen „Klasse“ und „Dunkel“, darunter Tafel, Material und „Material hinzufügen“. Geändert 2026-12-31 (UI-51): Oben eine schmale Zeile zur Stunde, darunter links das große Bild mit „Tafel“, „Klasse“ und „Dunkel“, rechts Timer, Arbeitsform und Sitzplan; Material als Liste, „Danach“ entfällt. Geändert 2026-12-31 (UI-52): Oben eine Zeile zur Stunde, darunter das Bild fast über die ganze Fläche, dann „Klasse“, „Tafel“, „Material“, „Dunkel“ und eine Zeile mit Timer, Sitzplan und Arbeitsform; Bereichsleiste ausgeblendet.
- AK-117 (FR-11.9, FR-4.2): Aufbau: Mac mit zweitem Bildschirm per Kabel, Montag 10:12, 9c Englisch läuft. Handlung: die Stundenbühne öffnen, „Material“ wählen, dann „Dunkel“, dann den Bildschirm abziehen. Ergebnis: Der zweite Bildschirm zeigt erst den Klassenbildschirm von 9c, dann das erste Material, dann Schwarz, nie ein Bedienelement; die Stundenbühne zeigt dasselbe im Vorschaubild; nach dem Abziehen meldet sie „Kein Bildschirm verbunden“.
- AK-118 (FR-11.8): Aufbau: iPad quer, Apple TV per Bildschirmsynchronisierung verbunden, 9c Englisch läuft mit `Vokabeln Unit 3.pdf`. Handlung: in der Regieansicht das Material antippen, mit dem Stift ein Wort unterstreichen, „Fertig“. Ergebnis: Das Material steht links groß in der Regieansicht statt bildschirmfüllend, rechts bleiben Restzeit, Timer und Arbeitsform; der Strich erscheint sofort auch am Apple TV; nach „Fertig“ steht dort wieder das Live-Bild und am Apple TV der Klassenbildschirm. Geändert 2026-12-31 (UI-49): Das Material öffnet bildschirmfüllend; der Strich erscheint sofort am Apple TV; nach „Fertig“ steht die Regieansicht wieder da. Geändert 2026-12-31 (UI-52): Das Material steht im Bild der Regieansicht; „Klasse“ statt „Fertig“ schließt es, und am Apple TV steht wieder der Klassenbildschirm.
- AK-119 (FR-11.9): Aufbau: Mac, Apple TV per Bildschirmsynchronisierung gespiegelt. Handlung: die Stundenbühne öffnen, „So verbinden“ wählen, den Schritten folgen. Ergebnis: Die Stundenbühne meldet „Bildschirm wird gespiegelt“ statt Bedienung; nach „Als separaten Bildschirm verwenden“ zeigt das Apple TV den Klassenbildschirm von 9c und die Stundenbühne die Bedienung mit Vorschaubild.
- AK-120 (FR-22.9): Aufbau: Klasse 8b ohne Personen, eine Excel-Datei mit den Spalten „Nachname“, „Vorname“, „Geburtsdatum“ und drei erfundenen Personen. Handlung: „Mehrere Namen …“, „Aus Datei …“, die Datei wählen, „Übernehmen“, „Hinzufügen“. Ergebnis: Vorgeschlagen sind Vorname und Nachname aus den richtigen Spalten, die Vorschau zeigt „Max M.“ usw.; nach „Übernehmen“ stehen drei Zeilen im Eingabefeld, nach „Hinzufügen“ drei Personen in der Klassenliste, kein Geburtsdatum irgendwo. Dasselbe mit einer CSV- und einer Textdatei.
- AK-121 (FR-22.10, FR-22.3): Aufbau: Klasse 8b mit 12 Personen, Sitzregel „Max M.“ und „Tom B.“ nicht nebeneinander, Sitzplan mit einer bestehenden Belegung. Handlung: „Einrichten › Klassen“ › 8b › Sitzplan › „Aufbau“ › „Vorlage …“ › „U-Form“ mit Doppeltischen, 3 Tischen hinten und 3 je Seite › „Übernehmen“ (Rückfrage bestätigen); danach „Belegung“ › „Erzeugen“. Ergebnis: Das Blatt zeigte vorher die Zahl der Plätze und die Vorschau; nach der Rückfrage ist die Belegung leer; der Raum zeigt ein U aus zusammenhängenden Tischflächen mit senkrechten Seiten, die Öffnung zur Tafel; Max und Tom sitzen weder am selben Tisch noch übereinander oder nebeneinander an der Seite des U; ein anderer Sitzplan der Klasse mit altem Aufbau ist unverändert. Geändert 2026-12-17 (UI-31): Handlung beginnt im Bereich „Sitzpläne“ statt unter „Einrichten › Klassen“.
- AK-122 (FR-22.11): Aufbau: wie AK-121 nach „Erzeugen“; ein Drucker oder „Als PDF sichern“ im Druckdialog. Handlung: im Editor „Drucken …“; dann in der Stunde der 8b „Sitzplan“ › „Sicht der Klasse“ › „Drucken …“. Ergebnis: Der Druckdialog des Systems erscheint, die Vorschau ist nicht leer; eine Seite A4 quer, Schwarz auf Weiß, mit Klasse, Plan, Raum, Datum, Tafel, Tischflächen und Anzeigenamen; keine Sitzregeln, kein Geschlecht; aus dem Editor in Lehrersicht, aus dem Blatt in der gezeigten Sicht.
- AK-123 (FR-22.6): Aufbau: wie AK-90, Zweitbildschirm verbunden. Handlung: im Blatt „Sitzplan“ „Am Smartboard zeigen“, im Dialog „Abbrechen“; noch einmal und „Zeigen“; dann in der Leiste (iPad) bzw. der Bedienung der Stundenbühne (Mac) „Klasse“ und wieder „Sitzplan“; danach den Bildschirm abstecken, während der Dialog offen ist. Ergebnis: Vor jedem Zeigen erscheint der Dialog mit Klasse und Sitzplan und dem Hinweis, dass die Klasse die Namen sieht; nach „Abbrechen“ zeigt der Zweitbildschirm unverändert den Klassenbildschirm; erst „Zeigen“ bringt den Sitzplan; das erneute Wählen fragt wieder; nach dem Abstecken erscheint nichts. Ohne verbundenen Bildschirm gibt es keinen Dialog und keinen Sitzplan. Ergänzt 2026-12-16: Bei gezeigtem Sitzplan die laufende Stunde enden lassen – der Zweitbildschirm zeigt den Klassenbildschirm; in eine Doppelstunde derselben Klasse ohne Pause bleibt der Plan stehen.
- AK-124 (FR-22.5, FR-22.1): Aufbau: Stundenplan mit 8b und 9c; 8b mit Klassenliste und aktuellem Sitzplan, 9c ohne Personen; keine Stunde läuft. Handlung: den Bereich „Sitzpläne“ öffnen (am Mac auch mit ⌘5), 8b, „Sitzplan ansehen“, „Sicht der Klasse“, „Fertig“; dann 9c öffnen; dann „Einrichten“ öffnen (am Mac ⌘6). Ergebnis: Leiste bzw. Seitenleiste zeigen sechs Bereiche, „Sitzpläne“ direkt vor „Einrichten“; das Blatt zeigt den aktuellen Sitzplan der 8b wie in der Stunde (AK-90), die Sicht der Klasse ist gedreht; bei der 9c gibt es „Sitzplan ansehen“ nicht; unter „Einrichten“ steht kein Eintrag „Klassen“.
- AK-125 (FR-19.2): Aufbau: Startseite im Browser bei 390 px und 1440 px Breite. Handlung: „Anleitung“ wählen, die Übersicht und jede Themenseite öffnen, auf der Seite „Klassenliste und Sitzplan“ den Schritten folgen und über „Weiter“ blättern; `/anleitung/gibt-es-nicht/` aufrufen. Ergebnis: Übersicht und sieben Themenseiten sind erreichbar und verweisen aufeinander und auf die Startseite; die Sitzplan-Seite führt von „Namen hinzufügen“ über „Neuer Sitzplan“, „Erzeugen“, „Aufbau“ und „Sitzregeln“ bis „Als aktuellen Sitzplan nutzen“, „Am Smartboard zeigen“ und „Drucken“; jede Beispielansicht ist als solche bezeichnet und hat eine Beschreibung; Klassen nur 8b, 9c und andere erfundene, Namen nur erfundene Anzeigenamen; nichts wird von fremden Servern geladen, kein Cookie; keine waagerechte Scrollleiste; die unbekannte Adresse meldet 404.
- AK-126 (FR-19.3): Aufbau: Dienst einmal ohne `TESTFLIGHT_URL`, einmal mit einem öffentlichen TestFlight-Link, einmal mit einer anderen Adresse. Handlung: die Startseite öffnen und zum Abschnitt am Ende gehen. Ergebnis: Ohne Link und mit der anderen Adresse steht „Bald im App Store“, und die Seite enthält keinen Verweis zu TestFlight; mit dem Link heißen die Knöpfe „Jetzt testen“, der Abschnitt nennt drei Schritte, sein Knopf führt zu genau diesem Link, und der Satz „Die Anmeldung läuft bei Apple, nicht bei uns“ steht da; die Seite hat in keinem Fall ein Formular.
- AK-127 (FR-20.10): Aufbau: iPad und iPhone mit demselben Datenort, Stundenplan mit Unterricht heute um 8:00, 8:50 und 11:45, Uhrzeit nach 14 Uhr, keine Einträge heute. Handlung: am iPhone „Heute“ öffnen, bei 9:35–11:45 einen Vorschlag antippen, „Rückgängig“, noch einmal antippen; die Lücke nach der letzten Stunde mit „Frei“ schließen. Ergebnis: Der Rückblick zeigt Unterricht und genau zwei Lücken; nach dem Tipp steht der Eintrag nach dem Abgleich auch am iPad; „Rückgängig“ nimmt ihn zurück; danach steht „Keine offene Lücke“.
- AK-128 (FR-20.10, ADR-0025): Aufbau: iPad mit Datenort OneDrive, Klassenliste, Sitzplan und Material; iPhone frisch installiert. Handlung: am iPhone denselben Datenordner koppeln, eine Zeit eintragen, „Einrichten“ ansehen. Ergebnis: Stundenplan und Arbeitszeit sind da, „Einrichten“ sagt, dass Material, Klassenlisten und Sitzpläne nicht geladen werden; am iPad fehlt danach nichts, und die Zeit vom iPhone ist da.
- AK-129 (FR-20.11): Aufbau: iPhone mit Stundenplan. Handlung: „Neuer Stapel“, 8b, 28 Hefte, „Korrektur starten“, nach einigen Minuten „Heft fertig“ in der App und einmal in der Live-Aktivität; am iPad stoppen. Ergebnis: Der Stapel steht bei 2 von 28 Heften und nennt eine Restzeit; am iPad läuft „Korrektur“ für die 8b und lässt sich stoppen; der Stapel zählt danach keine Zeit weiter.
- AK-130 (FR-20.12): Aufbau: iPhone, Umschalter „Arbeitszeit“ im Kontrollzentrum und auf der Aktionstaste, „Abends erinnern“ an mit einer Uhrzeit in wenigen Minuten, heute Unterricht mit offener Lücke. Handlung: bei geschlossener App umschalten, noch einmal umschalten; auf die Mitteilung warten und sie antippen. Ergebnis: Die Erfassung startet und stoppt, ohne dass die App aufgeht; die Mitteilung nennt weder Klasse noch Tätigkeit und öffnet „Heute“.
- AK-131 (FR-23, FR-23.1): Aufbau: iPad quer, Dienstag 8:40, 8b Englisch läuft mit `Vokabeln Unit 4.pdf`. Handlung: im Bereich „Sitzpläne“ den letzten Eintrag der Leiste antippen, das erste Material antippen, „Fertig“. Ergebnis: Der Schnellzugriff zeigt oben 8b Englisch mit der Restzeit und dem Material im Akzentrahmen; das Material öffnet sich in der Anzeige wie aus „Heute“; nach „Fertig“ steht „Heute“ mit der 8b auf der Stundenbühne. Um 13:30 nach der letzten Stunde steht oben „Als Nächstes“ mit der ersten Stunde des nächsten Unterrichtstags.
- AK-132 (FR-23.2): Aufbau: wie AK-131, am iPad wurden zwei Materialien geöffnet. Handlung: Schnellzugriff öffnen, an einem Material „…“ (oder gedrückt halten), „Anheften“; die App beenden und neu öffnen. Ergebnis: Beide standen unter „Zuletzt geöffnet“, das jüngste zuerst; das angeheftete steht danach nur unter „Angeheftet“, auch nach dem Neustart; am Mac und auf einem zweiten iPad erscheint nichts davon.
- AK-133 (FR-23.2): Aufbau: Dienstag 8:40, 8b Englisch läuft; ein Material der 9c mit Lösung und Stiftnotizen steht unter „Zuletzt geöffnet“. Handlung: „…“, „In die laufende Stunde legen“. Ergebnis: Das Material öffnet sich in „Heute“ an der Stunde der 8b, mit Lösung, ohne die Stiftnotizen der 9c; an der Stunde der 9c ist es unverändert. In einer Pause fehlt der Befehl.
- AK-134 (FR-23, FR-23.3): Aufbau: iPad mit Tastatur, 8b hat Englisch, 9c Deutsch, je mit Material. Handlung: im Bereich „Heute“ ⌘K, „8b eng“ tippen, die erste Stunde antippen; danach „sitz“ suchen und den Treffer antippen. Ergebnis: ⌘K öffnet den Schnellzugriff mit Schreibmarke im Suchfeld; „8b eng“ zeigt nur Material und Stunden der 8b in Englisch; der Tipp zeigt diese Stunde in „Heute“; „sitz“ führt in den Bereich „Sitzpläne“.
- AK-135 (FR-3, FR-15.2): Aufbau: iPad quer, Dienstag 8:40, 8b Englisch läuft, Jahrespläne Deutsch 9 und Englisch 8. Handlung: „Vorbereiten“ öffnen, eine Woche weiter blättern, eine andere Stunde wählen, den Bereich verlassen und zurückkehren; „Jahresplan“ öffnen; dasselbe hochkant im schmalen Fenster. Ergebnis: Gewählt ist erst die 8b, nach dem Blättern die erste Stunde der neuen Woche; die selbst gewählte Stunde bleibt gewählt; der Jahresplan zeigt Englisch 8. Im schmalen Fenster steht jeweils zuerst die Liste. ‹ „Diese Woche“ › steht immer sichtbar über der Liste.
- AK-136 (FR-4.4): Aufbau: iPad quer, 8b hatte vergangenen Dienstag Englisch mit `Vokabeln Unit 4.pdf` und Stiftnotizen. Handlung: die heutige Stunde 8b Englisch öffnen, unter „Letzte Stunde“ das Material antippen, „Fertig“. Ergebnis: Die Fläche der Stunde reicht auch bei wenig Inhalt bis zur Smartboard-Leiste; das Material öffnet sich mit den damaligen Stiftnotizen; danach steht wieder die heutige Stunde.
- AK-140 (FR-6.6): Aufbau: Präsentation „Praesentation_8b.pptx“ in OneDrive, am Mac geschlossen; auf dem iPad noch nie direkt gespeichert. Handlung: auf Folie 2 schreiben, „Fertig“, „Direkt speichern“; die Datei am Mac öffnen; danach auf Folie 3 schreiben und „Fertig“. Ergebnis: Die Frage erscheint nur beim ersten Mal; „Fertig“ schließt sofort; „Heute“ meldet „gespeichert“; in PowerPoint stehen die Striche an derselben Stelle, in der Stunde nicht mehr.
- AK-141 (FR-6.6): Aufbau: wie AK-140, direktes Speichern an, Flugmodus. Handlung: schreiben, „Fertig“, App beenden, Flugmodus aus, App öffnen. Ergebnis: Die Kachel sagt „Striche noch nicht in PowerPoint“; mit Netz speichert die App von selbst, jeder Strich steht genau einmal in der Datei.
- AK-142 (FR-6.6): Aufbau: wie AK-140, direktes Speichern an. Handlung: schreiben und das iPad sperren, ohne „Fertig“; nach einer Minute die Datei am Mac öffnen. Danach das iPad entsperren und weiterschreiben. Ergebnis: Die Striche stehen in PowerPoint; auf dem iPad geht es auf derselben Folie weiter.
- AK-144 (FR-20.10): Aufbau: iPhone mit Stundenplan. Handlung: in „Heute“ zweimal nach rechts und einmal nach links wischen, dabei über einer Kachel beginnen; in „Auswertung“ nach rechts wischen, „Einträge“ öffnen und vom linken Rand zurückwischen. Ergebnis: Tag und Wochenleiste wechseln gemeinsam, keine Lücke wird dabei beantwortet, senkrechtes Scrollen wechselt keinen Tag; die Auswertung zeigt die Woche davor; „Einträge“ schließt sich.
- AK-145 (FR-20.1): Aufbau: iPhone, iPad und Mac mit demselben Datenort OneDrive, Frontstage überall offen. Handlung: am iPhone „Korrektur“ starten; am Mac „Ändern …“, Beginn 10 Minuten früher, Klasse 8b; am iPad „Stoppen“. Ergebnis: Jede Handlung erscheint innerhalb von 10 Sekunden auf den beiden anderen Geräten; am Ende steht genau ein Eintrag mit dem geänderten Beginn.
- AK-146 (FR-20.1): Aufbau: wie AK-145, dieselbe Apple-ID, iPad gesperrt mit Widget „Arbeitszeit“. Handlung: am iPhone starten, eine Minute warten, stoppen; danach am iPad im Widget tippen. Ergebnis: Das Widget zieht ohne Öffnen der App nach; war es noch veraltet, ändert der Tipp das Ende vom iPhone nicht.
- AK-147 (FR-14): Aufbau: iPhone mit Microsoft Authenticator, Frontstage neu installiert, Konto noch nicht verbunden. Handlung: Einrichten › Datenort › OneDrive. Ergebnis: Microsoft fragt genau einmal, kein Fehler, danach steht OneDrive als Datenort.
- AK-148 (FR-22.1): Aufbau: Klasse 8b mit zwölf erfundenen Namen und zwei Sitzplänen, einer davon aktuell; Klasse 9c ohne Namen. Handlung: „Sitzpläne“ öffnen, 8b wählen; am iPad quer und hochkant, am Mac in schmalem und breitem Fenster. Ergebnis: Die Kachel der 8b zeigt den aktuellen Sitzplan verkleinert und ohne Namen, die der 9c „Noch keine Namen“. Auf der Seite der 8b ist der Sitzplan ohne Scrollen zu sehen, darunter der zweite als Kachel und die Personen als Tabelle; „…“ in der Zeile bietet „Löschen“ mit Rückfrage. Geändert 2027-01-02: Tabelle statt Namen in Spalten und Blatt der Person (UI-60).
- AK-149 (FR-15.2): Aufbau: Mac mit Jahresplan der 8b. Handlung: eine Woche öffnen, Thema und mehrzeilige Notizen eintragen, einen Leistungsnachweis anlegen; danach „Einrichten“ öffnen und das Fenster breit ziehen. Ergebnis: Kein Feld und keine Beschriftung ist abgeschnitten; „Einrichten“ zeigt gruppierte Zeilen in einer mittigen Spalte, der Grundton füllt das Fenster.
- AK-150 (FR-23.4): Aufbau: Mac, Dienstag 8:40, 8b Englisch läuft mit `Vokabeln Unit 4.pdf`; Bereich „Jahresplan“. Handlung: ⌘K, dann ↩. Ergebnis: Die Palette erscheint mit der Schreibmarke im Suchfeld, das Material ist vorgewählt und öffnet sich in „Heute“; nach „Fertig“ steht die Bühne der 8b da.
- AK-151 (FR-23.4): Aufbau: wie AK-150, keine Erfassung läuft. Handlung: ⌘K, „arbeitszeit“ tippen, mit ↓ eine Tätigkeit wählen, ↩. Ergebnis: Die Uhr läuft mit dieser Tätigkeit, die Palette ist zu. Ein zweites ⌘K bietet „stoppen“ an; Esc schließt ohne Wirkung.
- AK-152 (FR-23.4): Aufbau: Mac mit zwei Fenstern. Handlung: im vorderen ⌘K, „8b eng“, ↩. Ergebnis: Nur das vordere Fenster zeigt die Stunde. Über einem geöffneten Blatt bleibt ⌘K ohne Wirkung.
- AK-153 (FR-4.1): Aufbau: Mac, kleinstes Fenster, laufende Stunde mit vier Materialien, sieben offene Stunden. Handlung: „Heute“ öffnen. Ergebnis: „Klasse · Fach“ steht in einer Zeile, keine Kachel überdeckt eine andere, fünf offene Stunden mit Tag und Stunde sind lesbar, dazu „und 2 weitere“.
- AK-156 (FR-20.13): Aufbau: iPad und iPhone mit demselben Datenort, Korrektur für die 8b läuft seit 14:05. Handlung: am iPad um 14:50 **Pausieren**, am iPhone um 15:05 **Fortsetzen**, um 15:20 **Stoppen**. Ergebnis: In der Pause steht die Uhr auf beiden Geräten bei 0:45 und zeigt „Pausiert seit 14:50“; danach zählt sie weiter und nennt 15 Minuten Pause. „Einträge“ zeigt 14:05–14:50 mit „Danach Pause 14:50–15:05 (15 Min.)“ und 15:05–15:20; der Tag zählt eine Stunde.
- AK-157 (FR-20.13): Aufbau: iPhone gesperrt, Korrektur läuft, Live-Aktivität sichtbar. Handlung: in der Live-Aktivität pausieren, eine Minute warten, dort fortsetzen; erneut pausieren und stoppen. Ergebnis: Die Live-Aktivität bleibt in der Pause stehen und zeigt „Pausiert seit …“; nach dem Stoppen verschwindet sie. Der Kurzbefehl „Arbeitszeit umschalten“ setzt eine Pause fort, statt neu zu starten.
- AK-158 (FR-18.3): Aufbau: laufender Dienst. Handlung: dieselbe Wochensendung zweimal schicken, dann eine mit unbekanntem Zählernamen, eine mit einer Woche in der Zukunft und eine ohne App-Schlüssel. Ergebnis: Die erste zählt genau einmal; bei der zweiten zählt alles außer dem unbekannten Namen, der nirgends gespeichert ist; Zukunft 422, ohne Schlüssel 401. In der Datenbank steht weder die Nummer der Sendung noch eine IP-Adresse.
- AK-159 (FR-18.4): Aufbau: zwölf iPads und drei Macs haben für eine Woche gesendet. Handlung: „Nutzung“ für „iPad und Mac“, „iPad“ und „Mac“ ansehen, als CSV ausführen. Ergebnis: „Mac“ ist leer („zu wenige Geräte“); aus Gesamt und iPad lässt sich der Mac-Wert nicht errechnen; die CSV hat dieselben Lücken.
- AK-160 (FR-24): Aufbau: freigeschalteter Bau, neues Gerät, an fünf Tagen Material verknüpft. Handlung: App in einer laufenden Stunde öffnen, danach in einer Pause; „Nein danke“; App neu starten. Ergebnis: In der Stunde keine Frage, in der Pause einmal; danach nie wieder; auf dem Gerät liegt kein Zähler. Beide Knöpfe sind auch bei größter Schrift ohne Scrollen zu sehen.
- AK-161 (FR-24.1): Aufbau: freigeschalteter Bau, Zustimmung erteilt, Tafel dreimal geöffnet. Handlung: „Einrichten › Das wird gesendet“ ansehen; Schalter aus; wieder ansehen. Ergebnis: „Tafel geöffnet: 3–9-mal“; nach dem Ausschalten keine Zählerstände mehr, in der Folgewoche geht nichts hinaus.
- AK-162 (FR-25): Aufbau: iPad mit Smartboard, MP4 an der laufenden Stunde. Handlung: Kachel antippen, **Abspielen**, nach zehn Sekunden „Dunkel“, wieder einschalten, **Abspielen**, **Fertig**. Ergebnis: Vor dem Tipp auf **Abspielen** läuft nichts; das Smartboard zeigt nur das Bild, ohne Knöpfe; bei „Dunkel“ verstummt der Ton; danach geht es an derselben Stelle weiter; nach **Fertig** steht der Klassenbildschirm da.
- AK-163 (FR-25): Aufbau: eine Datei, die das Gerät nicht abspielen kann (etwa MKV). Handlung: Kachel antippen. Ergebnis: Die App nennt den Grund und übergibt das Video an eine andere App; findet sich keine, bleibt „In anderer App öffnen“ stehen.
- AK-164 (FR-25.1): Aufbau: Video mit den Ausschnitten „Aufbau“ (0:05–0:12) und „Messung“ (0:20–0:23). Handlung: „Messung“ antippen, das Ende abwarten, **Abspielen**. Ergebnis: Es beginnt bei 0:20, bleibt bei 0:23 stehen und beginnt beim zweiten Mal wieder bei 0:20.
- AK-165 (FR-25.1): Aufbau: Video mit zwei Ausschnitten an der 8b. Handlung: für die Parallelklasse übernehmen, dort einen Ausschnitt entfernen, am zweiten Gerät öffnen. Ergebnis: Die 8b behält beide, die Parallelklasse hat einen; das zweite Gerät zeigt dasselbe; die Videodatei ist unverändert.
- AK-166 (FR-20.14): Aufbau: iPad gesperrt, Frontstage dort im Hintergrund, Schalter „Start auf anderem Gerät melden“ an, iPhone mit derselben Apple-ID und demselben Datenort. Handlung: am iPhone „Korrektur“ für die 8b starten; Mitteilung am iPad antippen; iPad sperren; am iPhone stoppen. Ergebnis: Das iPad zeigt einmal „Arbeitszeit läuft“ ohne Klasse und Tätigkeit; nach dem Antippen steht die laufende Zeit auf dem Sperrbildschirm und die Mitteilung ist weg; nach dem Stoppen verschwindet auch die laufende Zeit. Ohne Schalter kommt keine Mitteilung.
- AK-167 (FR-29): Aufbau: iPad und Mac mit v0.1.13, Bestand mit Klassenliste der 8b. Handlung: am iPad „Daten verschlüsseln …“, Code sichern, zwei Gruppen abtippen. Ergebnis: Die Umstellung läuft durch, alles ist wie vorher zu sehen; der Hinweis auf „Heute“ ist weg.
- AK-168 (FR-29): Aufbau: wie AK-167. Handlung: eine Gruppe falsch abtippen; danach abbrechen. Ergebnis: Meldung am Feld; nach dem Abbrechen ist die Verschlüsselung aus und nichts verändert.
- AK-169 (FR-29.1): Aufbau: verschlüsselter Bestand, zweites Gerät ohne iCloud-Schlüsselbund. Handlung: App öffnen, falschen Code eingeben, dann den richtigen. Ergebnis: Zuerst die Eingabe statt der Bereiche und eine Meldung; dann sind alle Daten da.
- AK-170 (FR-29.1): Aufbau: wie AK-169. Handlung: das zweite Gerät mit dem ersten koppeln; mit einem Code, der älter als fünf Minuten ist, wiederholen. Ergebnis: Gekoppelt samt Schlüssel; der alte Code wird als abgelaufen abgelehnt.
- AK-171 (NFR-5): Aufbau: Datenort OneDrive, eingeschaltet, Klassenliste mit dem erfundenen Namen „Mia Muster“. Handlung: im Browser unter `Apps/Frontstage` mehrere Dateien öffnen und nach dem Namen suchen. Ergebnis: kein Treffer.
- AK-172 (FR-29): Aufbau: Bestand mit vielen Tafelbildern. Handlung: App während der Umstellung beenden und neu öffnen. Ergebnis: Alles ist lesbar, der Rest wird von selbst umgestellt.
- AK-181 (FR-4.4, FR-12): Aufbau: iPad ohne Bildschirm, 9c Englisch läuft, Tafelbild mit zwei Seiten. Handlung: in „Heute“ auf der Leiste „Tafel“ antippen, einen Strich schreiben, „Fertig“. Ergebnis: Die Tafel von 9c öffnet mit einem Tipp als Vollbild; danach zeigt die Kachel „Tafel“ das Tafelbild samt neuem Strich und „2 Seiten“.
- AK-182 (FR-4.4, FR-11.8): Aufbau: wie AK-115. Handlung: „Material hinzufügen“ antippen und `Vokabeln Unit 3.pdf` wählen, einmal in der Stundenbühne, einmal in der Regieansicht. Ergebnis: Die Kachel steht sofort bei der Stunde; unter „Vorbereiten“ ist dasselbe Material zugeordnet. Geändert 2026-12-31 (UI-51): In der Regieansicht erst die Materialliste aufklappen; dort steht eine Zeile statt der Kachel. Geändert 2026-12-31 (UI-52): In der Regieansicht öffnet die Taste „Material“ die Liste, dort steht auch „Material hinzufügen“.
- AK-183 (FR-11.2): Aufbau: Zweitbildschirm verbunden. Handlung: 5 Minuten starten, „+1 Min.“ antippen; einen Timer ablaufen lassen, dann „+1 Min.“. Ergebnis: Die Restzeit springt um eine Minute hoch, auf beiden Bildschirmen gleich; der abgelaufene Timer läuft mit einer Minute wieder los.
- AK-184 (FR-11.3): Aufbau: Pause, Zweitbildschirm verbunden. Handlung: „Partnerarbeit“ wählen. Ergebnis: Der Klassenbildschirm zeigt Symbol und Wort, obwohl keine Stunde läuft.
- AK-185 (FR-11, FR-11.2): Aufbau: Beamer mit 1920 × 1080, Timer läuft. Handlung: Klassenbildschirm und Vorschau am iPad vergleichen. Ergebnis: Beide zeigen dieselbe Aufteilung; Restzeit, Klasse und Arbeitsform sind aus der letzten Reihe lesbar.
- AK-186 (FR-11.8, UI-49): Aufbau: Regieansicht, iPad quer und hochkant. Handlung: Klasse, Dunkel, Tafel, Material, Timer, Arbeitsform, Sitzplan und nächste Stunde aufrufen. Ergebnis: Jede Funktion ist mit einem Tipp erreichbar und beschriftet; kein Wort bricht im Wort um. Geändert 2026-12-31 (UI-51): ohne nächste Stunde; Material nach dem Aufklappen der Liste. Im Querformat steht alles ohne Scrollen da, solange die Liste zu ist. Geändert 2026-12-31 (UI-52): Material nach dem Tipp auf seine Taste; im Hochformat stehen Timer und Arbeitsform in zwei Zeilen.
- AK-187 (FR-11.10): Aufbau: iPad mit Apple TV als Zweitbildschirm, Klassenbildschirm sichtbar. Handlung: zu Safari wechseln, zurück zu Frontstage, dann das Kontrollzentrum öffnen und schließen; mit Material wiederholen. Ergebnis: Am Apple TV erscheint von Frontstage nie „Heute“ oder das Vorschaubild; zurück in der App ist das iPad nach höchstens zwei Sekunden wieder bedienbar.
- AK-188 (FR-11.8, FR-12, UI-51): Aufbau: iPad mit Zweitbildschirm, freigeschaltet, Timer läuft. Handlung: Tafel öffnen und schreiben, die Smartboard-Leiste einblenden, „Fertig“; dasselbe mit einem PDF. Ergebnis: Beim Öffnen steht keine Leiste neben oder unter der Schreibfläche, die Restzeit steht oben; der Knopf holt die Leiste, und die Striche bleiben an ihrer Stelle. Geändert 2026-12-31 (UI-52): gilt ohne Zweitbildschirm; mit Zweitbildschirm gilt AK-190 und AK-191.
- AK-189 (FR-13, UI-51): Aufbau: iPad mit Zweitbildschirm, ohne Kauf. Handlung: Regieansicht ansehen, „Timer“ und „Klasse“ antippen. Ergebnis: Timer, Arbeitsform, Tafel und Klasse tragen ein kleines Schloss; beide Tipps öffnen das Angebot; „Dunkel“ und Material gehen weiter. Geändert 2026-12-31 (UI-52): Der Sitzplan bleibt ohne Kauf erreichbar.
- AK-190 (FR-11.8, UI-52): Aufbau: iPad mit Zweitbildschirm, freigeschaltet, 8b Mathematik läuft mit einem PDF. Handlung: nacheinander „Tafel“, „Material“ mit dem PDF, „Klasse“ und „Dunkel“ antippen, dazwischen je einen Strich schreiben. Ergebnis: Das Bild steht immer an derselben Stelle; der Zweitbildschirm zeigt jedes Mal dasselbe; beim erneuten Öffnen sind alle Striche da.
- AK-191 (FR-11.8, FR-12, UI-52): Aufbau: wie AK-190, Tafel offen. Handlung: mit Blau und Rot schreiben, Marker, Radierer, „Zurück“, blättern, Timer starten. Ergebnis: Jedes Werkzeug wirkt sofort und ist als gewählt zu erkennen; „Zurück“ nimmt nur Striche der gezeigten Seite zurück; der Timer läuft, ohne dass die Tafel schließt.
- AK-192 (FR-11.8, UI-52): Aufbau: wie AK-190, Tafel offen. Handlung: über das Ende der Stunde hinaus schreiben, dann das Kabel ziehen, dann wieder anstecken. Ergebnis: Tafel und Striche bleiben stehen; oben steht „nicht verbunden“; nach dem Anstecken zeigt der Zweitbildschirm wieder die Tafel.
- AK-193 (FR-11.8, UI-52): Aufbau: wie AK-190. Handlung: „Heute“ antippen, zu „Vorbereiten“ und zurück, dann „Regieansicht“. Ergebnis: Alle Bereiche sind erreichbar, der Zweitbildschirm zeigt den Klassenbildschirm, die Regieansicht steht wieder da. War die Tafel offen, ist sie gesichert und geschlossen.
- AK-194 (FR-19.4): Aufbau: Startseite im Browser bei 390 px und 1440 px Breite. Handlung: im Fuß oder bei „Daten“ die Seite für Schulen öffnen, Datenblatt und Vorlagen laden und öffnen. Ergebnis: Das Datenblatt ist ein PDF mit zwei Seiten, die Vorlagen sind eine Word-Datei mit Anschreiben, Verzeichnis-Entwurf und Checkliste mit hervorgehobenen Stellen zum Ausfüllen; die Seite sagt, dass die Schulleitung entscheidet und dass es kein Prüfsiegel gibt; nichts wird von fremden Servern geladen.
- AK-195 (FR-18.5): Aufbau: Dienst mit eingerichtetem zweiten Faktor, Datum 2027-01-01. Handlung: „Musterschule“ anlegen, den Rechnungsempfänger „Schulträger Musterstadt“ anlegen und auch einer zweiten Schule zuordnen, eine Lizenz über 40 Codes eintragen, das vorgeschlagene Ende übernehmen; die Anschrift des Empfängers ändern; die Schule sperren und entsperren. Ergebnis: Das Ende ist der 31.07.2027; die neue Anschrift steht bei beiden Schulen; der Zustand wechselt auf „gesperrt“ und zurück. In der Datenbankdatei ist weder Name noch Anschrift lesbar.
- AK-196 (FR-18.5): Aufbau: Musterschule mit Lizenz vom 01.08.2026 bis 31.07.2027. Handlung: den Zustand am 31.07., 01.08., 30.08. und 31.08.2027 ansehen (Uhrzeit in Berlin). Ergebnis: gültig, Nachlauf, Nachlauf, abgelaufen; gewechselt wird um Mitternacht in Berlin.
- AK-197 (FR-18.6): Aufbau: am 2027-01-01 eine Lizenz, die am 31.01. endet, eine, die am 01.02. endet (beide Schulen mit Rechnungsempfänger und Vertrag), eine gesperrte Schule und zwei neue Rückmeldungen. Handlung: anmelden, die Rückmeldungen aus der Übersicht öffnen. Ergebnis: Die Übersicht erscheint zuerst und nennt nur die erste Lizenz und „2 neue Rückmeldungen“; der Verweis zeigt genau diese zwei.
- AK-198 (FR-18.7): Aufbau: Dienst ohne zweiten Faktor. Handlung: eine Schule anlegen wollen; den Faktor einrichten; abmelden; mit Passwort und Einmalcode anmelden; denselben Code erneut benutzen; einen Wiederherstellungscode zweimal benutzen. Ergebnis: Vor dem Einrichten führt das Anlegen zu den Einstellungen; nur mit dem Passwort bleibt die Verwaltung zu; der zweite Gebrauch wird jeweils abgelehnt.
- AK-199 (FR-13): Aufbau: App aus dem App Store oder Sandbox, kein Kauf. Handlung: „Einrichten › Kauf › Angebote ansehen“ öffnen; Monatsabo abschließen; Tafelbild zeichnen; „Abo verwalten“ antippen und kündigen; Ablauf abwarten; später den Einmalkauf ausführen. Ergebnis: Das Angebot nennt Jahresabo, Monatsabo und Einmalkauf mit Preis und Zeitraum sowie Verlängerung, Nutzungsbedingungen und Datenschutz; nach dem Abschluss ist alles frei; nach dem Ablauf sind Tafel und Klassenbildschirm gesperrt, alles Kostenlose geht weiter; nach dem Einmalkauf ist das Tafelbild wieder da.
- AK-200 (FR-13): Aufbau: laufendes Abo, Zweitbildschirm verbunden. Handlung: Das Abo läuft ab, während der Klassenbildschirm gezeigt wird; die App verlassen und wieder öffnen; dann den Zweitbildschirm trennen. Ergebnis: Solange der Zweitbildschirm verbunden ist, bleibt alles frei, höchstens zwölf Stunden; nach dem Trennen ist gesperrt.
- AK-205 (FR-18.8): Aufbau: Dienst mit Absender, zweitem Faktor und frischer Sicherung, Steuerart Kleinunternehmer, „Musterschule“ mit Rechnungsempfänger „Schulträger Musterstadt“. Handlung: einen Auftrag über 40 Codes anlegen, das Angebot erstellen und herunterladen, annehmen, die Rechnung ausstellen und dabei doppelt klicken, verschicken oder den Versand vermerken, nach Ablauf der Frist erinnern, die Zahlung in zwei Teilen eintragen, den Zeitraum als ZIP herunterladen. Ergebnis: Das Angebot lautet auf 316,00 €; mit dem Annehmen stehen 40 Codes in der Lizenz; es entsteht genau eine Rechnung mit der nächsten Nummer; die Erinnerung nennt den offenen Betrag und keine Gebühr; am Ende steht „bezahlt“; das ZIP enthält dieselben Dateien wie die Rechnung. Tests: `test_the_whole_way` (`tests/test_invoice_flow.py`) geht den Weg über die Seiten der Verwaltung, mit Versandvermerk statt E-Mail und ohne Angebot; die übrigen decken einzelne Abschnitte: `test_from_school_to_paid`, `test_double_click_issues_once`, `test_only_what_the_page_showed_is_issued`, `test_quote_is_issued_and_downloaded`, `test_confirm_shows_and_enters_the_license`, `test_issue_then_send_then_pay`, `test_reminder`, `test_csv`, `test_zip_holds_everything_as_issued`.
- AK-206 (FR-18.8): Aufbau: eine ausgestellte Rechnung. Handlung: Absender und Empfänger ändern und die Rechnung erneut herunterladen; in der Datenbank versuchen, Rechnung, Zahlung oder Protokoll zu ändern, zu ersetzen oder zu löschen; zwei Aufträge gleichzeitig ausstellen; das Erzeugen der Dateien scheitern lassen. Ergebnis: Die Dateien sind Byte für Byte gleich; die Datenbank weist jeden Versuch ab; die Nummern folgen lückenlos aufeinander, ein Fehlschlag verbraucht keine; eine veränderte Datei wird gemeldet statt ausgeliefert. Tests: `test_issue_freezes_everything`, `test_database_refuses_changes`, `test_unpaid_invoice_cannot_be_replaced`, `test_changed_file_is_reported`, `test_retention_is_enforced_by_the_database`, `test_two_orders_at_once_get_consecutive_numbers`, `test_failed_rendering_rolls_everything_back`, `test_files_stay_as_issued`, `test_running_retention_blocks_deleting`.
- AK-207 (FR-18.8): Aufbau: eine bezahlte Rechnung. Handlung: stornieren, dabei doppelt klicken; dann neu ausstellen. Ergebnis: Es entsteht genau eine Stornorechnung mit Bezug auf die Rechnung; die Lizenz ist unverändert; das Eingegangene steht als „zu erstatten“ da; die Seite bietet an, den Auftrag zu ändern, neu auszustellen, zurückzunehmen oder die Schule zu sperren; die neue Rechnung hat eine neue Nummer. Tests: `test_cancel`, `test_double_click_cancels_once`, `test_paid_then_cancelled_shows_the_refund`, `test_new_invoice_after_the_cancellation_is_linked`, `test_cancel_reopens_the_order`.
- AK-208 (FR-18.8): Aufbau: zwei Schulen, eine mit berechneten 5 Codes, eine mit 30. Handlung: bei der ersten 5, bei der zweiten 10 Codes mit demselben Ende nachbestellen und annehmen. Ergebnis: Die Nachbestellungen kosten 0,00 € und 59,00 €; die Codes kommen genau einmal zur Lizenz dazu, Beginn und Ende bleiben. Ist die Rechnung mit dem angerechneten Zuschlag storniert, weist die Verwaltung darauf hin. Tests: `test_second_order_costs_the_difference`, `test_reorder_within_the_minimum_is_free`, `test_only_the_paid_surcharge_is_credited`, `test_additional_codes_are_added_once_to_the_running_license`, `test_accepted_credit_without_its_surcharge_is_named`, `test_cancelled_surcharge_names_invoices_that_credit_it`.
- AK-209 (FR-18.8, FR-18.6): Aufbau: angenommener Auftrag, `BACKUP_DIR` leer oder die letzte Sicherung älter als zwei Tage. Handlung: die Rechnung ausstellen wollen, „Vorschau“ öffnen, die Übersicht ansehen. Ergebnis: Es entsteht keine Rechnung, die Seite nennt den Grund mit Verweis zu den Einstellungen; die Vorschau geht; die Übersicht nennt die fehlende Sicherung. Tests: `test_nothing_is_issued_without_a_backup`, `test_overview_asks_for_the_backup_only_with_orders`, `test_backup_section_explains_the_setup`; zur Vorschau `test_without_recipient_the_primary_action_leads_there` (öffnet sie für einen angenommenen Auftrag ohne eingerichtete Sicherung).
- AK-210 (FR-18.8): Aufbau: eine Sicherung mit einer ausgestellten Rechnung. Handlung: in einen leeren Ordner zurückspielen, mit `--last-number RE-2027-0012`; wiederholen mit falschem Schlüssel, mit abgeschnittener Datei und in einen Ordner, in dem schon eine Datenbank liegt. Ergebnis: Rechnung und Dateien sind unverändert da, der Nummernkreis steht auf mindestens 12; die drei anderen Versuche brechen mit Meldung ab und verändern nichts. Tests: `test_backup_and_restore_keep_the_invoice`, `test_last_number_raises_but_never_lowers`, `test_wrong_key`, `test_truncated_file`, `test_target_with_a_database_is_left_alone`. Die Rücksicherung im echten Betrieb belegt erst die Prüfliste, Abschnitt 22.
- AK-211 (FR-18.8, FR-18.6): Aufbau: Steuerart Kleinunternehmer. Handlung: Zahlungen und „Umsatz außerhalb“ so eintragen, dass zusammen erst 20.000 €, dann mehr als 25.000 € und zuletzt mehr als 100.000 € erreicht sind; ins nächste Jahr wechseln; auf Regelbesteuerung umstellen. Ergebnis: Ab genau 80 % steht der Hinweis auf den Steuerberater in der Übersicht, je erreichter Grenze einzeln; im neuen Jahr erinnert sie an die überschrittene Vorjahresgrenze; mit Regelbesteuerung entfällt er. Unter 80 % steht der Umsatz des Jahres ohne Hinweis in der Übersicht, sobald es eine Rechnung gibt (ergänzt 2027-01-01). Tests: `test_revenue_hint_at_exactly_eighty_percent`, `test_every_revenue_limit_is_named`, `test_last_years_revenue_ends_the_small_business_rule`, `test_revenue_hint_ends_with_standard_taxation`, `test_revenue_counts_money_by_its_day`, `test_overview_always_shows_this_years_revenue`.
- AK-212 (FR-18.8, FR-18.6): Aufbau: ein Auftrag mit ausgestellter, teilweise bezahlter Rechnung. Handlung: stornieren, den Auftrag ändern und speichern, wieder annehmen, neu ausstellen, die Erstattung mit Minus eintragen. Ergebnis: Die Codes bleiben durchgehend in der Lizenz; von Storno bis zur neuen Rechnung steht der Auftrag in „Zu erledigen“ und unter „Noch nicht ausgestellt“, als Entwurf mit Hinweis auf seiner Seite; der Betrag „zu erstatten“ steht in „Zu erledigen“, bis er eingetragen ist. Tests: `test_changed_order_with_valid_codes_stays_to_do`, `test_orders_with_codes_but_no_invoice_are_found_in_every_state`, `test_overview_names_refunds_after_a_cancellation`, `test_the_whole_way`.
- AK-213 (FR-18.8): Aufbau: eine Rechnung aus 2027, bezahlt teils 2027, teils 2028, eine Zahlung 2028 wieder erstattet. Handlung: für jedes Jahr die Liste der Zahlungen und das ZIP herunterladen. Ergebnis: Jede Bewegung steht in dem Jahr, in dem sie einging, Erstattungen mit Minus; die Summe ist „Eingegangen“ dieses Jahres; 2028 geht auch ohne eigene Rechnung. Tests: `test_payments_by_the_day_they_came_in`, `test_refunded_payments_stay_visible_and_sums_match`, `test_payment_on_a_damaged_invoice_is_not_left_out`, `test_the_whole_way`.
- AK-214 (FR-18.9): Aufbau: Dienst ohne und mit `DATA_KEY`, Formular nie eingeschaltet. Handlung: `/schule/anfrage/` aufrufen; ohne zweiten Faktor und ohne Häkchen einschalten wollen; die Vorschau lesen; mit beidem einschalten; ein Formular öffnen, dann ausschalten und senden; eine Sicherung mit eingeschaltetem Formular zurückspielen. Ergebnis: Die Vorschau ist auch ohne `DATA_KEY` verlinkt; anfangs 404 mit lesbarer Seite und `/schule/` ohne Verweis; ohne Faktor oder Häkchen bleibt es aus; eingeschaltet verweist `/schule/` auf das Formular; nach dem Ausschalten wird nichts gespeichert; nach dem Zurückspielen ist es aus. Tests: `test_closed_by_default`, `test_without_data_key_there_are_no_requests`, `test_without_data_key`, `test_restore_switches_the_request_form_off`, `test_switching_on_needs_the_second_factor`, `test_switching_on_needs_the_tick`, `test_preview_shows_every_section_inside_the_admin_policy`, `test_school_page_links_the_form`, `test_switched_off_while_the_form_is_open`.
- AK-215 (FR-18.9): Aufbau: Formular eingeschaltet. Handlung: „Musterschule“ mit 40 Lehrkräften senden, doppelt klicken, neu laden; einmal mit fehlenden und unbrauchbaren Angaben senden. Ergebnis: Genau eine Anfrage, verschlüsselt; die Wiederholung zählt nicht gegen die Grenze für Gespeichertes und öffnet höchstens einen Datensatz; Fehler stehen am Feld, die Eingaben bleiben stehen; der Rechnungsempfänger darf fehlen. Tests: `test_sending_stores_exactly_one`, `test_sending_again_stores_nothing_new_and_does_not_count`, `test_double_click_uses_one_slot`, `test_repeated_submit_opens_at_most_one_record`, `test_errors_stand_at_the_field_and_inputs_stay`, `test_billing_party_may_stay_open`, `test_round_trip_and_nothing_readable_on_disk`.
- AK-216 (FR-18.9): Aufbau: Formular eingeschaltet. Handlung: Das versteckte Feld ausfüllen; 100 Anfragen von einem Absender und mehr als 50 in einer Stunde von vielen senden; dieselbe Anfrage mehr als 20-mal in einer Minute wiederholen; bei 200 offenen senden; von einer fremden Website und mit zu großem Inhalt senden. Ergebnis: Nichts davon wird über die Grenzen hinaus gespeichert, die Seite erklärt es höflich; keine Antwort setzt ein Cookie; Logs nennen nichts aus einer Anfrage. Tests: `test_filled_trap_field_looks_sent_but_stores_nothing`, `test_trap_logs_at_most_one_line_per_minute`, `test_hundred_requests_from_one_sender`, `test_twenty_attempts_a_minute_per_sender`, `test_busy_places_are_logged_once_a_minute`, `test_ten_a_day_per_sender`, `test_fifty_an_hour_from_all_senders`, `test_full_storage_is_explained_and_does_not_count`, `test_foreign_pages_cannot_send`, `test_body_limits`, `test_no_public_answer_sets_a_cookie_or_runs_inline_code`, `test_logs_name_no_content`.
- AK-217 (FR-18.9): Aufbau: Offene Anfragen, darunter zwei mit gleichem Namen und eine beschädigte. Handlung: Eine annehmen, dabei doppelt klicken, und einen Auftrag beginnen; eine ablehnen; die beschädigte öffnen. Ergebnis: Genau eine Schule und ein Rechnungsempfänger, die Anfrage ist weg, der Auftrag ist mit der angefragten Zahl vorbelegt; ohne Anschrift entsteht kein Empfänger; Ablehnen löscht erst nach Bestätigung; gleiche Namen sind genannt; die beschädigte lässt sich nur ablehnen. Tests: `test_from_the_form_to_an_order_with_40_codes`, `test_accept_creates_school_and_billing_party`, `test_second_click_leads_to_the_created_school`, `test_two_concurrent_accepts_create_one_school`, `test_without_address_the_next_step_is_the_billing_party`, `test_reject_needs_confirmation_and_deletes`, `test_rejecting_removes_content_from_the_wal`, `test_same_names_are_named_with_links`, `test_damaged_request_can_only_be_rejected`.
- AK-218 (FR-18.9, FR-18.6): Aufbau: Eine Anfrage und eine angenommene Schule ohne Bestellung. Handlung: Die Uhr bis 30 Tage vor Ablauf, auf den letzten Tag und darüber hinaus stellen; „Heute Kontakt gehabt“ drücken; Aufträge in den verschiedenen Ständen anlegen; das Löschen der Rückmeldungen scheitern lassen. Ergebnis: Die Anfrage ist am Tag nach Ablauf der sechs Monate gelöscht, auch aus dem WAL und auch dann, wenn ein anderer Schritt des Aufräumens scheitert; die Schule bleibt und steht in „Zu erledigen“; ein Kontakt verschiebt die Frist; nur angenommener Auftrag, Beleg oder Lizenz beendet den Hinweis. Tests: `test_expires_the_day_after_six_months`, `test_contact_postpones_deletion_of_this_request_only`, `test_daily_run_deletes_expired_requests_also_from_the_wal`, `test_purge_command_deletes_expired_requests`, `test_daily_run_deletes_requests_although_another_step_fails`, `test_purge_command_goes_on_after_an_error_and_reports_it`, `test_notice_on_the_border_days`, `test_contact_with_an_accepted_school_moves_the_notice`, `test_only_a_real_order_ends_the_notice`, `test_an_issued_document_counts_as_order`.
- AK-219 (FR-18.9, FR-18.5): Aufbau: Angenommene Schulen ohne Bestellung mit Rechnungsempfänger. Handlung: Eine Schule löschen, mit und ohne Häkchen; dasselbe mit einem geteilten und mit einem älteren Empfänger. Ergebnis: Das Mitlöschen wird nur angeboten, wenn der Empfänger zu keiner anderen Schule gehört, bei einem älteren ohne Häkchen; ein zurückgebliebener steht in „Zu erledigen“, bis er gelöscht oder zugeordnet ist. Tests: `test_deleting_offers_the_billing_party`, `test_party_stays_without_tick`, `test_shared_party_is_not_offered_and_survives`, `test_older_party_is_offered_without_tick_and_without_origin`, `test_leftover_party_is_a_task_until_it_is_gone`, `test_leftovers_need_the_form_and_never_include_used_parties`.
- AK-220 (FR-18.9, FR-19.1): Aufbau: Dienst in allen Kombinationen aus Formular an oder aus, gespeicherten Angaben, `DATA_KEY` und `BACKUP_DIR`. Handlung: Die Datenschutzseite aufrufen; die erste Schule anlegen. Ergebnis: Sie zeigt genau die Abschnitte der laufenden Funktionen; `DATA_KEY` ohne gespeicherte Daten ändert nichts, mit der ersten Schule erscheint der Abschnitt zu Bestellungen, und die Seiten davor weisen darauf hin; Angaben aus Anfragen ohne Bestellung halten den Abschnitt auch nach dem Ausschalten; von Hand angelegte Schulen nicht. Tests: `test_sections_follow_what_runs`, `test_data_key_alone_changes_nothing_in_public`, `test_order_section_appears_with_the_first_record`, `test_first_school_points_to_the_privacy_text`, `test_changing_pages_are_not_kept_by_caches`, `test_every_combination_is_true`, `test_privacy_page_covers_requests`, `test_section_stays_while_requests_are_stored`, `test_section_stays_for_accepted_schools_without_order`, `test_schools_entered_by_hand_do_not_show_the_section`.
- AK-221 (FR-18.10): Aufbau: Dienst ohne Konto, einmal mit und einmal ohne zweiten Faktor und `DATA_KEY`. Handlung: Das erste Konto anlegen; danach mit dem alten Passwort anmelden. Ergebnis: Es entsteht genau ein Inhaber, auch bei zwei gleichzeitigen Versuchen; altes Passwort, alter Faktor und alte Sitzungen gelten nicht mehr. Ohne `DATA_KEY` erklärt die Seite, was fehlt, und ändert nichts. Ohne Konto führen alle Seiten zu diesem einen Schritt; gab es den alten Faktor, sagt die Seite, dass sein Eintrag in der App gelöscht werden kann. Tests: `test_switch_from_the_shared_password`, `test_switch_needs_the_old_code_when_there_is_one`, `test_switch_without_data_key_explains_and_changes_nothing`, `test_two_first_accounts_at_once_give_one`, `test_old_session_ends_when_someone_else_switches`, `test_every_way_to_the_factor_leads_to_the_account`, `test_switch_says_what_happens_to_the_old_entry`.
- AK-222 (FR-18.10): Aufbau: Zwei Konten, eines gesperrt. Handlung: Mit richtigen und falschen Angaben anmelden, Codes wiederholen, abmelden, den Dienst neu starten. Ergebnis: Immer wird der Code verlangt, jeder gilt einmal; unbekannte und gesperrte Adressen führen zur selben Meldung wie ein falsches Passwort; falsche Codes sperren nur das eine Konto; Abmelden beendet nur die eigenen Sitzungen, ein Neustart keine. Wer das Passwort kennt, sperrt die Person weder von einem anderen Anschluss noch in der laufenden Sitzung aus; über alle Absender sind 30 falsche Codes je Stunde möglich; ab drei erscheint der Hinweis. Eine überlastete Passwortprüfung zählt nicht als Fehlversuch. Tests: `test_login_always_asks_for_the_code`, `test_one_message_and_one_check_for_everything`, `test_wrong_codes_lock_only_this_account`, `test_same_code_in_two_browsers_at_once`, `test_logout_ends_all_sessions_of_this_person`, `test_session_survives_a_restart`, `test_stranger_with_the_password_locks_nobody_out`, `test_sender_is_limited_to_ten_wrong_codes_an_hour`, `test_guessing_from_many_senders_is_capped_per_account`, `test_wrong_codes_after_the_right_password_are_shown`, `test_own_typing_errors_can_be_dismissed`, `test_busy_attempts_do_not_count`, `test_short_wait_for_a_free_slot`.
- AK-223 (FR-18.10): Aufbau: Ein Konto je Rolle. Handlung: Als Mitarbeit jede Seite für Inhaber direkt aufrufen und absenden. Ergebnis: Der Dienst lehnt ab, mit einer Seite in Alltagssprache; die Seiten zeigen keinen Weg dorthin. Jede Adresse der Verwaltung ist einer Rolle zugeordnet. Tests: `test_every_route_is_classified`, `test_deleting_and_settings_are_for_owners`, `test_staff_is_refused_on_every_owner_route`, `test_staff_sees_no_way_to_settings_or_deleting`.
- AK-224 (FR-18.10): Aufbau: Ein Inhaber. Handlung: Jemanden einladen, den Link annehmen, ihn erneut, gleichzeitig und nach 48 Stunden öffnen; eine vergebene Adresse in anderer Schreibweise einladen. Ergebnis: Ein Link ergibt ein Konto; ungültig, abgelaufen und benutzt sehen gleich aus; die vergebene Adresse wird abgelehnt; der Link steht weder im Zugriffslog noch lesbar in der Datenbank. Tests: `test_invitation_from_link_to_login`, `test_every_dead_link_looks_the_same`, `test_link_used_twice_at_once_makes_one_account`, `test_link_expires_after_48_hours`, `test_address_is_unique_in_any_spelling`, `test_access_log_never_shows_a_token`, `test_nothing_readable_is_stored`.
- AK-225 (FR-18.10): Aufbau: Zwei Inhaber und eine Mitarbeit, alle angemeldet. Handlung: Sperren, Rolle ändern, löschen, zurücksetzen; beide Inhaber stufen sich gleichzeitig herab; in „Mein Konto“ Passwort und Telefon wechseln. Ergebnis: Die Sitzung der betroffenen Person endet mit ihrer nächsten Anfrage; ein Inhaber bleibt immer; wichtige Schritte verlangen das eigene Passwort; beim Zurücksetzen gilt der alte Zugang bis zum Abschluss. Nach einem neuen Passwort, einem neuen Telefon oder dem Zurücksetzen gilt kein Link mehr, den die Person erstellt hat oder der für sie gilt. Ändert eine überholte Sitzung das Konto, wird nichts gespeichert und sie landet bei der Anmeldung. Ohne gültige Rolle ändert sich keine. Tests: `test_blocking_ends_the_session_in_the_middle_of_work`, `test_two_owners_cannot_demote_each_other`, `test_last_owner_stays`, `test_serious_changes_need_the_own_password`, `test_reset_keeps_the_old_access_until_it_is_finished`, `test_changing_the_own_password`, `test_new_phone_with_a_recovery_code`, `test_new_access_ends_every_open_link_of_this_person`, `test_open_reset_is_shown_and_can_be_withdrawn`, `test_old_session_cannot_overwrite_a_finished_reset`, `test_account_gone_during_the_own_change`, `test_role_must_be_named`, `test_unknown_change_or_account`.
- AK-226 (FR-18.10): Aufbau: Konten mit Rechnungen und einer Sicherung. Handlung: Eine Rechnung ausstellen und ihr Konto löschen; den Notfallbefehl aufrufen; die Sicherung zurückspielen. Ergebnis: Der Verlauf nennt die Person, später „gelöschtes Konto“; der Befehl gibt einen Link für genau einen Inhaber aus; nach der Rücksicherung ist die Mitarbeit gesperrt, und kein offener Link gilt. Ein Inhaber mit unlesbarem Namen kommt über den Befehl wieder hinein und gibt Name und Adresse neu ein. Tests: `test_invoice_history_names_the_person`, `test_settings_history_names_the_person`, `test_emergency_link_for_the_only_owner`, `test_emergency_link_asks_which_owner`, `test_old_command_points_to_the_new_one`, `test_restore_blocks_staff_and_open_links`, `test_damaged_owner_gets_a_new_name_and_address`, `test_damaged_owner_cannot_take_a_used_address`.
- AK-227 (FR-19.5): Aufbau: Dienst mit ausgeschalteten, dann mit eingeschalteten Anfragen; die Staffel ändern; die Datenbank sperren. Handlung: jeweils die Startseite öffnen. Ergebnis: Ausgeschaltet fehlen Abschnitt und Karte, der übrige Inhalt ist gleich; eingeschaltet steht „ab 4,90 € netto je Lehrkraft und Schuljahr“ mit dem Preis der ersten zehn Lehrkräfte, „ab der 61.“ und dem Mindestbetrag; nach der Änderung stimmen Betrag und Grenzen; bei einem einzigen Preis fehlt das „ab“; ohne lesbare Staffel fehlt nur der Preis, ohne Datenbank der ganze Abschnitt. Tests: `test_start_page_links_the_form_only_while_open`, `test_start_page_explains_the_offer_for_schools`, `test_start_page_price_follows_the_settings`, `test_start_page_without_readable_prices`, `test_start_page_works_without_database`, `test_start_page_without_data_key`.
- AK-228 (FR-19.5): Aufbau: Startseite mit eingeschalteten Anfragen im Browser, 320, 390, 820 und 1440 px breit, hell und dunkel. Handlung: eine Minute warten, ohne zu scrollen; scrollen; zum Abschnitt, zu „Testen“ und zum Fuß gehen; mit der Tabulatortaste durch die Seite gehen; mit Escape und nach dem Neuladen mit dem Knopf schließen; JavaScript abschalten. Ergebnis: Die Karte kommt erst nach 30 Sekunden und einer Bildschirmhöhe, fehlt an den drei Stellen, verdeckt nie das Element mit Fokus, bleibt nach dem Schließen weg; im Browser ist nichts gespeichert, es gibt keinen Aufruf fremder Server und kein Querscrollen; ohne JavaScript ist sie nicht zu sehen. Tests: `test_note_for_schools_waits_for_the_script`, `test_script_stores_and_sends_nothing`; das Verhalten im Browser von Hand (Prüfliste, Abschnitt 23).
- AK-229 (FR-19.5): Aufbau: `werbung/flyer-schulen-a5.pdf`, auf A5 gedruckt. Handlung: lesen, den QR-Code mit dem Telefon scannen. Ergebnis: Der Code öffnet `/schule/`; auf dem Blatt stehen kein Preis und keine Zulassung, aber dass die Fassung für Schulen in Vorbereitung ist.
- AK-230 (FR-3.8, NFR-1): Aufbau: bei Microsoft angemeldet; in den nächsten 7 Tagen ein PDF, ein Bild und eine Präsentation, direkt aus OneDrive gewählt. Handlung: App mit WLAN öffnen, in Einrichten › Ablage auf „Alles geladen“ warten, Flugmodus, alle drei öffnen. Ergebnis: Alle drei erscheinen in der Anzeige.
- AK-231 (FR-3.8): Aufbau: wie AK-230, alles geladen. Handlung: das PDF am Rechner ändern und speichern; am iPad zur App zurückkehren. Ergebnis: Ohne weiteren Tipp lädt die neue Version; nach Flugmodus öffnet sie. Bleibt die App vorne, geschieht das spätestens nach 15 Minuten.
- AK-232 (FR-3.8): Aufbau: Material in der übernächsten Woche, Zeitraum 7 Tage. Handlung: in Vorbereiten dorthin blättern, „Woche vorladen“. Ergebnis: Der Stand zählt hoch bis „Alles geladen, geprüft um …“; ein Word-Dokument direkt aus OneDrive steht als „Nur mit Internet: 1“ und zählt nicht mit.
- AK-233 (FR-3.8): Aufbau: eine Datei in OneDrive gelöscht, Zeitraum auf 14 Tage gestellt. Handlung: Einrichten › Ablage ansehen, App beenden und neu öffnen. Ergebnis: Die Datei steht dort mit Namen und „nicht verfügbar“; der Zeitraum ist noch 14 Tage, auf dem zweiten Gerät unverändert.
- AK-234 (FR-26.1): Aufbau: eine Stunde mit einem Arbeitsblatt. Handlung: je einen Link auf ein MP4, ein YouTube-Video und eine Website einfügen, den zweiten nach vorn ziehen, alles weiterreichen, am zweiten Gerät öffnen. Ergebnis: Reihenfolge, Namen und Ausschnitte stimmen auf beiden Geräten; dieselbe Adresse steht nur einmal an der Stunde; das MP4 öffnet in der Anzeige, die beiden anderen im Browser. Tests: `DataStoreWebLinkTests`, `opensLinks`. Geändert 2027-01-02 (FR-26): Auch das YouTube-Video öffnet in der Anzeige (AK-257), nur die Website im Browser.
- AK-235 (FR-26.1): Aufbau: Smartboard verbunden, Link auf ein MP4 und auf einen HLS-Stream. Handlung: öffnen, abspielen, einen Ausschnitt setzen und antippen. Ergebnis: wie AK-162 und AK-164; das Smartboard zeigt nur das Bild, auch beim Stream im richtigen Format.
- AK-236 (FR-26.1): Handlung: einen Videolink ohne Netz öffnen; eine Adresse, hinter der kein Video liegt; eine Live-Übertragung; „Blatt“, `ftp://example.com` und `https://name:wort@example.com` einfügen. Ergebnis: drei verschiedene Meldungen, jeweils mit „Im Browser öffnen“, und der Browser öffnet nie von selbst; die drei Eingaben lassen sich nicht sichern. Tests: `VideoSourceTests`, `WebLinkTests`.
- AK-237 (FR-25.1): Aufbau: Video mit den Ausschnitten „Aufbau“ (0:05) und „Messung“ (0:20). Handlung: „Messung“ nach oben, „Fertig“, neu öffnen; einen Ausschnitt ab 0:10 hinzufügen; am zweiten Gerät öffnen. Ergebnis: Die Knöpfe stehen als „Messung“, „Aufbau“, der neue dahinter, auf beiden Geräten gleich. Tests: `storing`, `adding`.
- AK-238 (FR-25.2): Aufbau: iPad mit Smartboard, Ton auf „iPad“ gestellt. Handlung: MP4 öffnen, in der Zeile unter den Tasten das Apple TV wählen, abspielen. Ergebnis: Die Warnung steht schon vor dem Abspielen; nach der Wahl steht dort der Name des Ausgangs, und der Ton kommt im Raum. Test: `missesRoom`.
- AK-239 (FR-25.2): Aufbau: Mac mit Beamer. Handlung: den Ton zwischen Mac und Beamer umstellen, das Video stumm schalten, den Beamer trennen. Ergebnis: Die Zeile folgt binnen zwei Sekunden; stumm oder ohne Beamer warnt sie nicht.
- AK-240 (FR-3.9): Aufbau: Mac, bei Microsoft angemeldet, OneDrive synchronisiert, `Übungen/Brüche 8b.pdf` liegt in OneDrive, kein freigegebener Ordner. Handlung: die Datei aus dem Finder auf die Karte der 8b ziehen; auf einer zweiten Stunde dieselbe Datei aus dem Materialregal; am iPad öffnen. Ergebnis: kein Hinweis auf eine fehlende Freigabe; beide Zuordnungen verhalten sich gleich; am iPad öffnet sie ohne Ordnerfreigabe; in OneDrive ist keine Kopie entstanden. Tests: `PickedOneDriveFileTests`, `finderFileBecomesDirectReference`.
- AK-241 (FR-3.9): Handlung: eine Datei aus einem freigegebenen Ordner außerhalb von OneDrive ziehen; eine OneDrive-Datei ohne Netz; eine, die OneDrive noch nicht hochgeladen hat; eine aus einer freigegebenen Bibliothek. Ergebnis: wie vor der Änderung – Verweis über die Freigabe oder der Hinweis „in keinem freigegebenen Ordner“; nie ein Verweis auf eine andere Datei. Test: `finderFileFallsBack`.
- AK-242 (FR-8.1): Aufbau: Di 8b mit Arbeitsblatt (mit Stiftnotiz und Lösung), Link, Thema und Tafelbild; Do 8b leer. Handlung: am Mac die Karte vom Di auf den Do ziehen, im Hinweis „Rückgängig“, noch einmal ziehen, ⌘Z. Ergebnis: Am Do steht alles in gleicher Reihenfolge, Notiz inbegriffen, der Di ist leer; danach jeweils wieder wie zuvor; der Stundenplan ist unverändert. Tests: `DataStorePreparationMoveTests`.
- AK-243 (FR-8.1): Aufbau: wie AK-242, dazu Mi 9c Mathe mit eigenem Material und Thema, Fr 8b als Ausfall. Handlung: Di auf Mi ziehen, rückgängig; Di auf Fr ziehen. Ergebnis: Di und Mi tauschen vollständig und wieder zurück; am Fr kommt ein Hinweis, und nichts ändert sich.
- AK-244 (FR-8.1): Handlung: am iPad eine Stunde gedrückt halten, „Vorbereitung verschieben …“, eine Stunde der nächsten Woche wählen; am Mac dasselbe mit VoiceOver über die Aktionen der Karte. Ergebnis: Vorbereitete Stunden sind in der Liste als Tausch gekennzeichnet; die Vorbereitung steht an der gewählten Stunde, VoiceOver sagt es an.
- AK-250 (FR-22.1): Aufbau: Klasse 9c ohne Personen, Hinweis zum Datenschutz schon bestätigt. Handlung: am iPad und am Mac in die leere Zeile tippen, „Max M.“, Return, „Lena K.“, Return, noch einmal „Max M.“, Return; danach das Feld leeren und es verlassen. Ergebnis: zwei Personen in der Reihenfolge der Eingabe, ohne zwischendurch ein Feld anzutippen; beim dritten Namen sagt die Zeile, dass es ihn schon gibt, und behält ihn zum Ändern. Tests: `enterAppendsOneByOne`, `enterStopsAtLimit`.
- AK-251 (FR-22.1): Aufbau: Klasse 8b mit 35 erfundenen Namen. Handlung: „Geschlecht zeigen“ einschalten und bei zehn Personen hintereinander das Geschlecht setzen; einen Namen ändern und mit Return, mit einem Tipp in ein anderes Feld und mit „Zurück“ verlassen; einen Namen leeren; einen auf 41 Zeichen verlängern; am iPad in einem halb so breiten Fenster und mit der größten Schrift wiederholen. Ergebnis: ein Tipp je Geschlecht (im schmalen Fenster ein Menü), kein Blatt, kein spürbares Warten; jede Änderung ist gesichert; der geleerte Name kommt mit Hinweis zurück, der zu lange bleibt mit „Noch nicht gesichert“ stehen. Statt der leeren Zeile steht, dass die Liste voll ist. Tests: `StudentNameEntryTests`, `unchangedIsNotWritten`, `failedSaveIsReported`.
- AK-252 (FR-22.1): Aufbau: dieselbe Klasse auf zwei Geräten offen. Handlung: auf Gerät A einen Namen ändern, ohne das Feld zu verlassen; auf Gerät B dieselbe Person anders nennen und ihr Geschlecht setzen; A verlässt das Feld. Danach auf B eine Person löschen, deren Name auf A gerade geändert wird. Ergebnis: Es gilt der Name von A und das Geschlecht von B; die gelöschte Person kommt nicht wieder. Tests: `remoteChangeKeepsOwnInput`, `editsKeepRemoteChanges`, `editsDoNotReviveRemovedStudent`.
- AK-253 (FR-22.7): Handlung: die Klassenseite öffnen, „Geschlecht zeigen“ einschalten und das iPad über AirPlay spiegeln, am Mac den Bildschirm synchronisieren; die Spiegelung beenden; die Seite verlassen und wieder öffnen. Ergebnis: Beim Öffnen stehen nur Namen da. Solange gespiegelt wird, fehlt die Spalte „Geschlecht“, und ein Satz unter der Tabelle sagt warum; danach ist sie wieder da.
- AK-254 (FR-11.11): Aufbau: Mac an der Dockingstation mit zweitem Monitor, Einstellung „Nur im Unterricht“, Montag 9c Englisch 10:00 bis 10:45, danach nichts. Handlung: Frontstage um 9:30 öffnen und bis 11:00 offen lassen. Ergebnis: Bis 9:45 zeigt der zweite Monitor den Schreibtisch, dann den Klassenbildschirm mit „Gleich:“, ab 10:55 wieder den Schreibtisch. An einem freien Tag und bei Ausfall der Stunde bleibt er frei. Tests: `ClassScreenPresenceTests`.
- AK-255 (FR-11.11): Aufbau: wie AK-254, 14:00 Uhr. Handlung: ⇧⌘K drücken, noch einmal drücken; danach in der Unterrichtszeit ein PDF am zweiten Monitor öffnen und die Stunde um 15 Minuten überziehen, dann „Klassenbildschirm ausblenden“. Ergebnis: Der Klassenbildschirm erscheint und verschwindet; das PDF bleibt nach 10:55 stehen und geht erst mit „Ausblenden“ weg.
- AK-256 (FR-11.11): Handlung: in Einrichten › „Zweiter Bildschirm“ erst „Immer“, dann „Nur auf Knopfdruck“ wählen, jeweils außerhalb des Unterrichts; Frontstage neu starten. Ergebnis: Bei „Immer“ erscheint der Klassenbildschirm sofort, bei „Nur auf Knopfdruck“ verschwindet er und bleibt auch im Unterricht weg, bis ihn die Lehrkraft zeigt; die Wahl übersteht den Neustart.
- AK-257 (FR-26): Aufbau: frisch installierte App, YouTube-Link an der Stunde. Handlung: Kachel antippen, „In YouTube öffnen“; zurück, „Erlauben“; bei offenem Video die Erlaubnis in einem zweiten Fenster unter „Einrichten“ zurücknehmen. Ergebnis: Vor „Erlauben“ geht nichts an Google; die Frage steht nur am Gerät; nach dem Zurücknehmen schließt der Player, und die Frage steht wieder da. Ein zweites Gerät fragt selbst. Tests: `YouTubeConsentTests`, `testYouTubeConsent`.
- AK-258 (FR-26): Aufbau: iPad mit Smartboard, Erlaubnis erteilt. Handlung: YouTube-Link öffnen, „Abspielen“. Ergebnis: Vor dem Tipp läuft nichts; dann spielt das Smartboard mit Ton, ohne Fehler 153; am iPad steht „Das Video läuft am Smartboard“, darunter die Tasten; die Zeile zur Tonausgabe stimmt (FR-25.2). Dasselbe am Mac mit zweitem Bildschirm.
- AK-259 (FR-26, FR-25.1): Aufbau: YouTube-Video mit den Ausschnitten „Aufbau“ (0:20) und „Messung“ (1:30), Link mit `t=90`. Handlung: „Messung“, noch während er läuft „Aufbau“, das Ende abwarten, dann „Ganzes Video“. Ergebnis: Jeder Ausschnitt beginnt höchstens zwei Sekunden zu früh und bleibt am Ende stehen; „Ganzes Video“ beginnt bei 1:30. Tests: `YouTubeTimelineTests`, `YouTubePlaybackModelTests`.
- AK-260 (FR-26): Aufbau: YouTube-Video läuft am Smartboard. Handlung: nacheinander „Dunkel“, Tafel, Smartboard trennen, wieder verbinden, „Fertig“, jeweils auch während einer Werbung. Ergebnis: Bild und Ton enden jedes Mal sofort; nach dem Verbinden steht das Video am Smartboard still an derselben Stelle. Am Mac zusätzlich: ⌘H hält immer an; das Fenster minimieren hält nur ohne Smartboard und im Blatt „Ausschnitte“ an. Tests: `coveredPlayerPausesWithoutDisplay`, `hidingPausesPlayer`, `newestHostKeepsPlayer`.
- AK-261 (FR-26): Aufbau: „Dunkel“ ist gewählt. Handlung: ein YouTube-Video öffnen, je einmal am Mac, am iPad ohne Smartboard und in der Regieansicht. Ergebnis: Am Mac und am iPad ohne Smartboard endet „Dunkel“, und das Video steht still da; in der Regieansicht bleibt es dunkel, bis die Lehrkraft „Material“ wählt. Nirgends bleibt eine schwarze Fläche ohne Ausweg. Tests: `openingLeavesDark`, `unpluggingLeavesDark`.
- AK-262 (FR-26, FR-11.2): Aufbau: YouTube-Video am Smartboard, mit Kauf. Handlung: Timer starten, ablaufen lassen, schließen. Ergebnis: Die Restzeit steht in einem Streifen unter dem Video; das Bild wird kleiner, und nichts liegt davor. Ohne Kauf läuft das Video ohne Streifen. Tests: `timerBelowYouTube`, `youTubeWithoutUnlock`.
- AK-263 (FR-26): Handlung: je einen Link auf ein gelöschtes oder privates, ein zum Einbetten gesperrtes und ein Live-Video öffnen; dazu ein gewöhnliches in einem Netz, das YouTube sperrt. Ergebnis: je ein passender Satz mit „In YouTube öffnen“, ohne Antwort spätestens nach gut einer halben Minute (15 Sekunden für die Abfrage, 20 für den Player); das Smartboard zeigt nie YouTubes Fehlerbild. Tests: `YouTubeVideoStatusTests`, `YouTubePlaybackModelTests`.
- AK-264 (FR-26): Aufbau: Schulnetz, Smartboard, drei Videos mit je zwei Ausschnitten. Handlung: alle Ausschnitte zeigen; danach ein Video ohne Smartboard. Ergebnis: Festgehalten ist, wie oft und wie lange Werbung kam und ob der zweite Ausschnitt neue brachte; am Gerät lässt sie sich überspringen; der Player verlangt keine Anmeldung.
- AK-265 (FR-26, FR-25.1): Handlung: bei laufendem YouTube-Video „Ausschnitte“ öffnen, Anfang und Ende setzen, am iPad den Namen tippen, „Fertig“. Ergebnis: Das Video hinter dem Blatt hält an; das Blatt spielt nur am Gerät; nimmt die Tastatur den Platz, hält das Video an und die Liste bleibt bedienbar; die Ausschnitte stehen danach auf beiden Geräten.
- AK-266 (FR-26): Aufbau: Bau ohne Google-Schlüssel. Handlung: YouTube-Link einfügen und öffnen, „Einrichten“ ansehen. Ergebnis: Das Blatt sagt, dass der Link im Browser öffnet, und so ist es; der Abschnitt „YouTube“ fehlt. Test: `opensLinks`.

## Changes

- 2026-11-13: PRD new — Entwurf aus dem Gespräch vom 2026-11-13
- 2026-11-13: Nutzerschaft changed — Tablet ist persönlich (Q-13); Out of Scope um geteilte Tablets ergänzt
- 2026-11-13: FR-3 changed — Vorbereiten auch am Tablet, Mac nicht Voraussetzung (Q-2); Nutzerschaft entsprechend
- 2026-11-13: FR-1.1, FR-7, FR-7.1, FR-8, FR-9 new — Abweichungen vom Stundenplan (Q-5); Glossar um Wochenvariante, unterrichtsfreier Tag, Ausfall, Vertretungsstunde ergänzt
- 2026-11-13: Lieferstufen changed — FR-2 und FR-5.1 als MVP bestätigt (Q-3, Q-4)
- 2026-11-13: FR-2.2 new — Vertretungen aus Schulmanager müssen morgens da sein (Q-15); AK-21, RISK-1 und Lieferstufen (20) angepasst; Q-16 neu
- 2026-11-13: Out of Scope changed — Verweise auf ADR-0001 (Android/Windows) und ADR-0002 (geteilte Tablets) statt „wird ADR“
- 2026-11-13: PRD status ready — freigegeben von Andreas; offen bleiben Q-1, Q-9, Q-10, Q-12 (blockieren die ADR-Ebene nicht)
- 2026-11-13: Abnahmekriterien new — AK-1 bis AK-20 für alle 19 MVP-Anforderungen
- 2026-11-13: FR-10 new — Kalender-Abo als spätere Schnittstelle nach außen (Q-8)
- 2026-11-13: FR-3.1 bis FR-3.4 new — Material je Stunde und Wiederverwenden (Q-6, Q-7); Glossar um Zuordnung ergänzt
- 2026-11-13: FR-6.1 new — Stiftnotizen gehören zur Zuordnung, je Unterrichtsstunde (Q-20, ADR-0006); Glossar um Stiftnotiz ergänzt; AK-22, Lieferstufen (21) und Abdeckung angepasst
- 2026-11-13: FR-6.2 new — Zweitbildschirm zeigt nur das Material, nie die Tagesansicht (Wunsch von Andreas zu AirPlay); Glossar um Zweitbildschirm ergänzt; AK-23, RISK-5, Q-22, Lieferstufen (22) und Abdeckung angepasst
- 2026-11-13: FR-11, FR-11.1 bis FR-11.5, FR-12, FR-12.1 bis FR-12.4 new — Klassenbildschirm und Tafel, alles im MVP auf Wunsch von Andreas (Q-21, Q-23); Glossar um Klassenbildschirm, Tafel, Tafelbild ergänzt; AK-24 bis AK-34, RISK-6, Q-24 bis Q-27, Lieferstufen (33), Nutzerschaft und Abdeckung angepasst
- 2026-11-13: FR-6.2 changed — Zweitbildschirm zeigt neben Material auch Tafel und Klassenbildschirm (FR-11, FR-12)
- 2026-11-13: FR-11.2 changed — Timer läuft über Material und Tafel sichtbar weiter und gibt ein Signal (Q-26); Glossar: Klassenbildschirm als Name bestätigt (Q-27); Q-24 und Q-25 um Vorschläge ergänzt, weiter offen
- 2026-11-13: Q-28 new — Wunsch, die AirPlay-Verbindung in der App zu starten; so nicht möglich, Alternativen zur Entscheidung
- 2026-11-13: FR-11.6 new — Verbindung erkennen, zum Verbinden hinführen, Kabel empfehlen (Q-28); AK-35, Lieferstufen (34) und Abdeckung angepasst
- 2026-11-13: FR-11.7, FR-12.5 bis FR-12.7 new — Klassenbildschirm im Verlauf der Stunde ohne Countdown (Q-25); Dokumentenkamera, Vorlage, Abdecken (Q-24); FR-11.1 changed — Hinweis geteilt in Bereitlegen und Hausaufgabe; AK-25 changed, AK-36 bis AK-39 new; Out of Scope um Notiz-App-Funktionen ergänzt; Lieferstufen (38) und Abdeckung angepasst
- 2026-11-13: Produktname „Pult“ (Q-1), Titel angepasst; Q-29 new (Markenprüfung)
- 2026-11-13: FR-13, FR-13.1 new, FR-13.2 new [Later] — Geschäftsmodell (Q-9); RISK-1 ergänzt, RISK-7 new; AK-40, AK-41, Q-30 new; Lieferstufen (40) und Abdeckung angepasst
- 2026-11-13: Q-30 answered (14,99–19,99 €); Q-29 um Rechercheergebnis ergänzt, weiter offen; RISK-8 new — „PULT“ als Software-Marke der Pult GmbH in Gebrauch
- 2026-11-13: Produktname „Frontstage“ statt „Pult“ (Q-1 changed, Q-29 answered); RISK-8 ergänzt; Q-31 new (Markenprüfung Frontstage)
- 2026-11-13: Glossar changed — Spalte „Im Code“ mit dem englischen Bezeichner je Begriff (ADR-0009)
- 2026-11-13: Glossar changed — Stand, Arbeitsform, Vorlage, Standbild, Bereithalten, Neu verknüpfen ergänzt (beim Planen gefunden)
- 2026-11-13: FR-3.2 changed — Zielstunde wählt die Lehrkraft; FR-3.3 präzisiert — gleiche Klasse und gleiches Fach (gilt für FR-8); FR-13 changed — Thema/Bereitlegen/Hausaufgabe eintragen und Dunkel kostenlos
- 2026-11-13: AK-7 changed (Zielstunde wählen); Glossar: Vorlage und Standbild auf `BoardBackground.image` korrigiert, Timer, Abdecken, Kaufangebot, Zustand des Materials, Übergabe ergänzt
- 2026-11-13: FR-1.2 new — Zeitraster, abgeleitet aus FR-11 und FR-11.7 (Lücke beim Plan-Cold-Start-Check gefunden); Glossar um Zeitraster ergänzt; AK-42, Lieferstufen (41) und Abdeckung angepasst
- 2026-11-13: FR-1.2 bestätigt von Andreas
- 2026-11-14: FR-14 new — Datenort wählbar, iCloud oder Ordner in der Ablage (ADR-0010 löst ADR-0002 ab); AK-43, RISK-9, Glossar Datenort und Datenordner; Lieferstufen (42)
- 2026-11-14: FR-14 changed — Datenort iCloud oder OneDrive direkt über Microsoft Graph (ADR-0012 löst ADR-0010 ab); Nextcloud und Google Drive aktuell nicht; AK-43, RISK-9, Glossar Datenort (`oneDrive` statt `folder`) und Datenordner (Ordner der App in OneDrive) angepasst
- 2026-11-14: FR-14.1 new — Geräte per QR-Code koppeln; AK-44, Glossar Koppeln (`pairing`); Lieferstufen (43)
- 2026-11-14: Verworfen (FR-14.1): eigener Server mit Website und Konto zum Koppeln oder Abgleichen – von Andreas abgelehnt, NFR-2 bleibt
- 2026-11-14: FR-6.1 changed — Stiftnotizen neben dem Dokument als Notiz-Datei und lesbares PDF (ADR-0011 löst ADR-0006 ab); FR-3.4 präzisiert (abgeleitete Dateien); AK-13 ergänzt; Glossar Notiz-Datei, Notiz-PDF
- 2026-11-14: FR-15, FR-15.1 bis FR-15.6 new — Jahresplanung je Fach, Jahrgang und Schuljahr (Wunsch von Andreas, ADR-0013); Glossar um Schuljahr, Halbjahr, Unterrichtswoche, Jahrgang, Jahresplan, Planwoche, Leistungsnachweis ergänzt; Nutzerschaft, Ablauf (Schritt 6), AK-45 bis AK-51, RISK-10, Q-35, Q-36, Lieferstufen (50) und Abdeckung angepasst
- 2026-11-14: Verworfen (FR-15): ein Jahresplan je Klasse – feiner, aber doppelte Arbeit für Parallelklassen und kein Vergleich über die Jahre, weil Klassennamen jährlich wechseln
- 2026-11-14: Q-35, Q-36 answered — Jahresplanung bleibt kostenlos, abweichende Klassen nur über Notizen (Andreas); Q-31 changed — Stand der Websuche, Prüfnotiz in docs/research/
- 2026-11-15: FR-16, FR-16.1, FR-16.2 new — Erscheinungsbild anpassbar (Wunsch von Andreas): Grundton, freie Akzentfarbe mit Kontrastschutz, Hell/Dunkel in der App; FR-13 changed (Anpassung außerhalb des Standards im Kauf); Glossar um Erscheinungsbild, Grundton, Akzentfarbe, Hell/Dunkel ergänzt; AK-52 bis AK-54, Q-40, Lieferstufen (53) und Abdeckung angepasst
- 2026-11-16: FR-17, FR-17.1 bis FR-17.5 new — In-App-Hilfe mit Hilfeknöpfen, Hilfecenter, Rückmeldung per E-Mail mit Bildschirmfotos und Zeichnung, Kurz-Tipps (Wunsch von Andreas, ADR-0014); FR-13 changed (Hilfe und Rückmeldung immer kostenlos); Glossar um Hilfethema, Hilfeartikel, Hilfeknopf, Hilfecenter, Rückmeldung, Bildschirmfoto, Kurz-Tipp ergänzt; AK-55 bis AK-60, RISK-11, Q-42, Lieferstufen (59) und Abdeckung angepasst
- 2026-11-16: NFR-2 changed — Ausnahme für ausdrücklich gesendete Rückmeldungen (ADR-0015); FR-17, FR-17.3 changed — Hochladen zum Rückmeldedienst mit Zustimmung, Mail/Teilen als Rückfall; AK-58 changed; FR-18, FR-18.1, FR-18.2, FR-19, FR-19.1 new — Rückmeldedienst im Container, Verwaltungsseite, Aufbewahrung, Startseite, Impressum und Datenschutz (Wunsch von Andreas); Glossar um Rückmeldedienst, Verwaltungsseite, Bearbeitungsstand, Startseite ergänzt; AK-61 bis AK-65, RISK-11 changed, RISK-12 new, Q-43 bis Q-45 new, Lieferstufen (64) und Abdeckung angepasst
- 2026-11-16: Verworfen (FR-19): Schriften von Google Fonts laden – überträgt die IP-Adresse jedes Besuchers an Google ohne Einwilligung (LG München I, 20.01.2022, 3 O 17493/20); stattdessen Schriften mit freier Lizenz auf dem eigenen Server
- 2026-11-16: Verworfen (NFR-2, FR-18): fremder Dienst für Rückmeldungen (Sentry, UserVoice – Auftragsverarbeiter außerhalb der Kontrolle), nur E-Mail (keine Übersicht); Node/TypeScript statt Python, je Teil ein eigener Container, Postgres statt SQLite – siehe ADR-0015
- 2026-11-16: Verworfen (FR-17.3): eigenes Web-Formular bzw. eigener Endpunkt (Server, widerspricht NFR-2), GitHub-Issues (Zugangsschlüssel in der App), nur TestFlight-Feedback (gibt es im App Store nicht), App-Store-Bewertungen (öffentlich, ohne Bildschirmfotos) – siehe ADR-0014
- 2026-11-16: Q-43 answered — teach.grathwohl.dev, Dockhand-Git-Stack, Cloudflare Tunnel
- 2026-11-16: Glossar „Rückmeldung“ changed — Hochladen zum Rückmeldedienst zuerst, Mail/Teilen als Rückfall (ADR-0015)
- 2026-11-20: FR-2, FR-2.2, FR-13.1 changed — [MVP] → [Later]: Schulmanager-Anbindung abgeschaltet wegen ungeklärter Zulässigkeit (Recht, Datenschutz), Baustein bleibt im Code (ADR-0016); RISK-1 ergänzt; Lieferstufen (61) angepasst
- 2026-11-20: Verworfen (FR-2): Code löschen (Andreas: „nicht löschen“), Ausschluss per `#if` (verrottet unbemerkt), Schalter in den Einstellungen oder per Fernkonfiguration (Funktion bliebe erreichbar, Fernkonfiguration bräuchte einen Server) – siehe ADR-0016
- 2026-11-20: FR-1.3 new — Stundenplan zügig von Hand eintragen: Vorschläge für Klasse und Fach, „Sichern und nächste“; AK-66, Lieferstufen (62) und Abdeckung angepasst
- 2026-11-20: Verworfen (FR-1.3): Schnelleingabe direkt im Raster per Palette (neue Bedienform, am Mac heikel), Autovervollständigen des Systems (an `TextField` nicht für iPad und Mac gleich) – siehe Design-Dokument
- 2026-11-20: FR-1.3 changed — Stunde auf andere Tage übernehmen, Hinweis „Noch kein Stundenplan“ in der Tagesansicht; AK-67, AK-68 new, Abdeckung angepasst
- 2026-11-20: Verworfen (FR-1.3): Kopieren überschreibt belegte Felder (ein Tipp dürfte keine fremde Stunde still ersetzen); eigener Einrichtungsassistent als Blatt (doppelter Weg neben Einrichten; der vorhandene Sprung `showSetup` reicht)
- 2026-11-22: FR-6.3 new — Lösung neben dem Blatt, nur am Tablet, nie am Zweitbildschirm (Wunsch von Andreas); Glossar um Lösung ergänzt; FR-13 changed (Lösung kostenlos); AK-69, Lieferstufen (63) und Abdeckung angepasst
- 2026-11-22: Verworfen (FR-6.3): Lösung nur über den Dateinamen finden (ohne Treffer kein Weg), zwei Materialien derselben Stunde nebeneinander (Lösung stünde als Material in der Stunde und könnte aufs Smartboard), Split View des Systems mit einer zweiten App (die App im Vordergrund bestimmt den Zweitbildschirm) – siehe Design-Dokument
- 2026-11-30: FR-20, FR-20.1 bis FR-20.6 new, FR-20.7 new [Later] — Arbeitszeit erfassen und auswerten (Wunsch von Andreas, Einzelregeln delegiert, ADR-0017); Glossar um Arbeitszeit, Arbeitszeit-Eintrag, Tätigkeit, laufende Erfassung, Unterrichtszeit, Wochensoll, Jahreskonto, Auswertung ergänzt; Nutzerschaft, Ablauf (Schritt 7), AK-70 bis AK-76, RISK-13, Lieferstufen (70) und Abdeckung angepasst; kostenlos (FR-13: Kern kostenlos)
- 2026-11-30: Verworfen (FR-20.1): laufende Erfassung nur je Gerät (Stopp am anderen Gerät unmöglich), Live-Kanal zwischen den Geräten oder Server (beide Geräte müssten gleichzeitig erreichbar sein; NFR-2); Unterricht von Hand erfassen (doppelte Arbeit, der Stundenplan kennt ihn) – siehe ADR-0017 und Design-Dokument
- 2026-11-30: FR-20.7 changed [Later] → [MVP] — Widget, Live-Aktivität, Kurzbefehle (Wunsch von Andreas: „bauen“, ADR-0018); FR-20.8, FR-20.9 new — Mac-Menü, Tastenkürzel und Menüleisten-Uhr, Löschen mit Rückgängig; FR-20.2 changed (Löschen ohne Rückfrage, rückgängig); Glossar um Schnappschuss der Arbeitszeit; AK-77 bis AK-79, Lieferstufen (73) und Abdeckung angepasst
- 2026-11-30: AK-77 changed — am Mac holt „Stoppen“ im Widget Frontstage nach vorn (Widget-Knöpfe sind dort Links, macOS 26 kennt `LiveActivityIntent` nicht; im kleinen Mac-Widget stoppt ein Tipp auf die ganze Fläche); bisher „die App wurde nie in den Vordergrund geholt“ für beide Geräte, gilt jetzt nur am iPad. FR-20.1 changed — Wortlaut „Wechseln zu“ ohne Auslassungspunkte (öffnet ein Menü, HIG)
- 2026-11-30: Verworfen (FR-20.7): Speicherdatei in eine App-Gruppe verlegen und aus dem Widget schreiben (zwei Schreiber an der gespiegelten Datei), Befehls-Eingang in der App-Gruppe (das andere Gerät erführe den Stopp erst beim nächsten App-Start), Steuerelement im Kontrollzentrum (vorerst, unzuverlässige Ausführung berichtet) – siehe ADR-0018
- 2026-12-01: FR-6.4 bis FR-6.7 new, FR-6.8 new [Later] — Präsentationen in der Anzeige mit Stift, Notizen an der Folie, Übernehmen in die Präsentation, Sprechernotizen (Wunsch von Andreas, ADR-0019); FR-3.4 präzisiert (Folien-Fassung nur im Zwischenspeicher, Übernehmen ändert das Original auf Tipp); Glossar um Folie, Folien-Fassung, Sprechernotiz, In die Präsentation übernehmen; AK-80 bis AK-83, RISK-14, Lieferstufen (77) und Abdeckung angepasst
- 2026-12-01: Verworfen (FR-6.4): eigener PowerPoint-Darsteller/-Editor (Format zu groß, Teil-Editor verändert Folien still; kein Swift-Baustein ohne Server), PowerPoint für das Web eingebettet (nur online, Anmeldung bei Schulkonten unsicher; bleibt Option für Bearbeiten), Export durch die Lehrkraft (passt nicht zum laufenden Verfeinern), Striche immer direkt in die Datei (jede Klasse sähe sie) – siehe ADR-0019
- 2026-12-02: RISK-14 changed — zwei bekannte Kosten des Übernehmens ergänzt (anderes Gerät mit derselben Stunde kann übernommene Striche zurück in die Stunde schreiben; verlorene Antwort auf den letzten Hochlade-Teil führt beim Wiederholen zu doppelter Freihand), aus der Abschlussprüfung von Teilplan 17
- 2026-12-02: Q-43 changed, RISK-12 changed — Startseite und Rückmeldedienst unter `frontstage.grathwohl.dev` (Wunsch von Andreas); `teach.grathwohl.dev` übergangsweise weiter erreichbar
- 2026-12-02: FR-19, FR-19.1, AK-64, AK-65, Q-44 changed — Startseite erklärt sich selbst (was die App ist, drei Schritte, was man braucht) vor dem Schultag, Wunsch von Andreas: „Die Website muss selbst erklärend sein. Für nicht Techniker“; Rechtstexte auf aktuellem Stand, Anbieterangaben kommen aus der Umgebung des Dienstes statt aus dem öffentlichen Repository
- 2026-12-02: Q-43 changed — `teach.grathwohl.dev` abgeschaltet (DNS-Eintrag entfernt, Wunsch von Andreas)
- 2026-12-03: RISK-15, RISK-16, RISK-17 new; Q-50, Q-51, Q-52 new — aus dem Review mit fünf unabhängigen Gutachten (Produkt, Architektur, Code, Gestaltung, Datenschutz/Sicherheit), Beschlüsse in `docs/sessions/2026-12-03.md`
- 2026-12-04: FR-17.4, RISK-11, AK-59 changed — Fensterfoto wird nur angeboten und erst auf Tipp beigelegt (Review 2026-12-03, delegiert: die Lehrkraft kann nicht für Daten Dritter auf dem Bild einwilligen)
- 2026-12-04: RISK-16 changed — Umgang umgesetzt (ADR-0020 accepted, Teilplan 19)
- 2026-12-04: Q-53 new — Übernahme von Zusatzfeldern nach Schemawechsel (Abschlussprüfung Teilplan 19)
- 2026-12-04: RISK-16 changed — Grenze des Kappens benannt (Gerät mit falscher Uhr selbst)
- 2026-12-12: FR-6.6 changed, RISK-14 changed, AK-84 new — Übernehmen warnt in der Bestätigung jedes Mal, die Präsentation in PowerPoint zuerst zu schließen (Konfliktkopien bei am Mac offener Präsentation, Prüfnotiz 2026-12-03; Entscheidung von Andreas, Variante „immer warnen“); Abdeckung angepasst
- 2026-12-12: Verworfen (FR-6.6): Übernehmen sperren, wenn die Datei in den letzten Minuten geändert wurde (verfehlt eine seit Stunden offene, unveränderte Präsentation und sperrt kurz nach dem Schließen am Mac); schärfere Warnung nur bei jungem Änderungszeitpunkt (Andreas wählte die einfache Variante); offene Sitzung über Graph erkennen (kein Endpunkt dafür, Prüfnotiz)
- 2026-12-12: FR-21 new — Notenschlüssel am Leistungsnachweis, kostenlos (Wunsch von Andreas, Einzelregeln delegiert, Teilplan 20); Glossar um Notenschlüssel, Schema, Notenformat, Notenstufe, Notenspiegel ergänzt
- 2026-12-12: FR-21.1 new — Schemata `ihk`, `linear`, `passMark`, `custom`, `upperSecondary`, Punkteschritt und Rundung
- 2026-12-12: FR-21.2 new — Schlüssel am Leistungsnachweis, wandert mit FR-15.4; FR-13 changed (Notenschlüssel kostenlos)
- 2026-12-12: FR-21.3 new — Notenformat: ganze Noten, Tendenzen, Zwischennoten, Kommanoten (Wunsch von Andreas)
- 2026-12-12: FR-21.4 new — Notenspiegel ohne Namen, nur im Speicher; Verworfen: Notenspiegel je Klasse speichern (Leistungsdaten zu Personen, datenschutzrechtlich nicht vereinbar, Andreas) und Teilen des Notenspiegels (wäre ein Export von Leistungsdaten)
- 2026-12-12: Out of Scope changed — Speichern von Noten oder Leistungen einzelner Schülerinnen und Schüler ausgeschlossen (Andreas, 2026-12-08)
- 2026-12-12: Q-53 answered — Zusatzfelder werden beim ersten Abgleich nach dem Versionswechsel lokal übernommen, lokale Werte gewinnen (Teilplan 20, Task 4)
- 2026-12-12: Q-54, Q-55 new — Schemata `linear` und `passMark` gegen das Vorbild; Nachladen von Feldern über iCloud nach dem Update
- 2026-12-12: FR-21.2 Abdeckung ergänzt (Tests statt AK); Ablauf Schritt 6 nennt den Notenschlüssel
- 2026-12-12: AK-85 bis AK-87 new — Schlüssel, Notenspiegel, Notenformat; Lieferstufen (82) und Abdeckung angepasst (AK-84 war bereits für FR-6.6 vergeben)
- 2026-12-12: Verworfen (FR-21): `Decimal` in Kern und Datenformat (Gleitkomma im JSON, Foundation unter Windows weicht ab; stattdessen Viertelpunkte und Hundertstel Prozent als ganze Zahlen), eigenes Feld für die Bestehensgrenze (sie ist die vierte Grenze), eigener Datensatz „Notenschlüssel“ mit Verweis (zusätzliche Abgleichslogik ohne Nutzen), verschachtelter Typ für den Schlüssel (ADR-0020), eine einzige Formel Note = 6 − 5 × Anteil für alle Kommanoten (widerspräche den Grenzen von IHK und Bestehensgrenze)
- 2026-12-12: FR-13 changed — TestFlight-Fassung schaltet alles ohne Kauf frei (Andreas: Sperre in TestFlight stört; Umsetzung delegiert); Verworfen: Sandbox-Kauf durch Testende (braucht Vertrag und angelegten In-App-Kauf, sonst bleibt alles gesperrt), Freischaltung per Schalter oder Code in der App (umgehbar in der App-Store-Fassung)
- 2026-12-12: FR-3.5 new — OneDrive-Material direkt wählen, ohne Ordnerfreigabe (ADR-0022, Andreas); Lieferstufen (83), Ablauf und Abdeckung angepasst, AK folgen mit dem Teilplan
- 2026-12-12: FR-7.1 changed, Glossar Bundesland und gesetzlicher Feiertag new, AK-105 new, Q-62 new — Feiertage werden je Bundesland berechnet (Kern, `PublicHoliday`); Quelle der Ferien offen, siehe docs/research/ferien-quellen.md
- 2026-12-12: FR-3.5 changed — präzisiert mit Teilplan 22 (Auswahl in der App mit Ordnern und Suche, Bereithalten über Graph im Zwischenspeicher, Öffnen ohne Kopie, Stiftnotizen über Graph mit `Files.ReadWrite`, Abmelden behält Zuordnungen und leert den Zwischenspeicher; Entscheidungen delegiert); AK-100 bis AK-104 new, RISK-19 new, Q-60 und Q-61 new
- 2026-12-12: Verworfen (FR-3.5): Liste „zuletzt verwendet“ über Graph (`/me/drive/recent` abgekündigt, liefert seit November 2026 nichts), Kopie an eine andere App übergeben (Änderungen landeten in der Kopie; stattdessen OneDrive-Webadresse), Zuordnungen beim Abmelden entfernen (unumkehrbar), Zwischenspeicher beim Abmelden behalten (Dateien eines abgemeldeten Kontos blieben lesbar), Zustimmung zum Schreiben bei jeder Notiz interaktiv erfragen (Unterbrechung im Unterricht)
- 2026-12-12: Q-62 answered — Ferien live aus der OpenHolidays API (ADR-0023, Andreas); Verworfen: mitgelieferte Daten (Empfehlung der Prüfnotiz; kurzer Vorlauf, jährliches App-Update), KMK-Dateien (keine Schnittstelle, Lizenz nicht belegt), ferien-api.de (Ratenbegrenzung, Datenlizenz unklar), Länder-ICS (16 Formate)
- 2026-12-12: FR-7.1 changed [Later] → [MVP] — Übernehmen mit Bundesland, Schuljahr und Vorschau; übernommene Zeiträume gekennzeichnet, erneutes Übernehmen ersetzt nur sie (Andreas); Feiertage gleich mit (delegiert); Lieferstufen (84) angepasst
- 2026-12-12: Glossar Ferienkalender und übernommener Zeitraum new; NFR-2 changed (Ferienabruf bei einem fremden Dienst, keine Nutzerdaten); RISK-20 new; Q-63 new; AK-106 bis AK-109 new, Abdeckung angepasst
- 2026-12-12: FR-22, FR-22.1 bis FR-22.7 new, FR-22.8 new [Later] — Sitzplan je Klasse mit Klassenliste, Raumaufbau, Sitzregeln, Wünschen, Generator, Ansicht in der Stunde und auf dem Zweitbildschirm (Wunsch von Andreas, Teilplan 21; Namen gemäß ADR-0021, von Andreas am 2026-12-12 angenommen, E1 bis E4 ja; Einzelregeln delegiert); Glossar um Klassenliste, Schülerin/Schüler, Anzeigename, Sitzplan, Raumaufbau, Platz, Tisch, neben, vorne, Einzelplatz, Sitzregel, Wunsch, Erzeugen ergänzt; Ablauf Schritt 1 ergänzt
- 2026-12-12: FR-13 changed — Klassenliste und Sitzplan kostenlos, Zeigen auf dem Zweitbildschirm im Einmalkauf
- 2026-12-12: Out of Scope changed — Ausnahme: Anzeigenamen für den Sitzplan (FR-22, ADR-0021)
- 2026-12-12: RISK-18 new — Namen Minderjähriger in der App; RISK-15 und RISK-11 ergänzt (Namen am Datenort, kein Fensterfoto auf Oberflächen mit Namen)
- 2026-12-12: AK-88 bis AK-93 new — Sitzplan; Q-58 new — Hauptzweck des Sitzplans (delegierte Annahme); Lieferstufen (90, Later plus FR-22.8) und Abdeckung angepasst
- 2026-12-12: Verworfen (FR-22): Raum als eigener Datensatz mit Verweis (hängende Verweise, ein geänderter Raum verschöbe alte Sitzpläne), freie Platzierung statt Raster („neben“ wäre nicht eindeutig), Notizfeld je Person und Begründung an Sitzregeln (Noten, Einschätzungen und Gesundheitsangaben rutschten unbemerkt hinein, Vorgabe vom 2026-12-08), Schalter „aktiv“ am Sitzplan (nach dem Abgleich zweier Geräte gäbe es zwei), automatisches Zusammenführen doppelter Personen (bei gleichen Vornamen falsch), sechster Bereich „Klassen“ (sähe nach Schülerverwaltung aus), Zufallstausch mit fester Rundenzahl und fremder Solver für den Generator
- 2026-12-12: Lieferstufen (92) — Sitzplan (FR-22) mit OneDrive direkt (FR-3.5) und Ferien (FR-7.1, jetzt [MVP]) zusammengeführt; FR-7.1 nicht mehr unter [Later]
- 2026-12-12: FR-19.1 changed — Datenschutzerklärung der Startseite nennt die Klassenlisten mit den Namen für den Sitzplan bei den Daten, die nur am Datenort liegen (Teilplan 21, Task 11; delegiert). FR-22.7 umgesetzt: kein Fensterfoto auch, solange der Sitzplan am Smartboard steht (Vorschaubild der Smartboard-Leiste)
- 2026-12-13: FR-3.6, FR-3.7, FR-4.1 bis FR-4.3 new — eigene Mac-Oberfläche (Übersicht, Stundenbühne, Wochenraster mit Materialregal, Stunde in der Menüleiste; Suche als Later), Wunsch von Andreas nach Mockup mit drei Richtungen; Glossar um Übersicht, Stundenbühne, Wochenraster, Materialregal; AK-110 bis AK-114, Q-68, Lieferstufen (96) und Abdeckung angepasst
- 2026-12-13: AK-113 changed — unterrichtsfreie Zeiträume gelten nur ganztägig (`NonTeachingPeriod`), das Mockup zeigte einen halben Freitag
- 2026-12-13: FR-4.4, FR-11.8 new — iPad: Stundenbühne und Regieansicht bei verbundenem Zweitbildschirm (UI-30), gewählt von Andreas am iPad-Mockup; Glossar um Regieansicht, Stundenbühne gilt auch am iPad; AK-115, AK-116, Lieferstufen (98) und Abdeckung angepasst
- 2026-12-13: Q-68 answered — der Mac bespielt den Beamer (Andreas); FR-11.9 new, FR-4.2 changed (Bedienung des Zweitbildschirms in der Stundenbühne); AK-117, Lieferstufen (99) und Abdeckung angepasst
- 2026-12-13: FR-11.8 changed — Q-69 mit Ja: Material und Tafel öffnen in der Regieansicht, Stift im Live-Bild; AK-118 new
- 2026-12-13: FR-11.9 changed — AirPlay als Hauptweg (Andreas): Spiegelung am Mac wird erkannt und zu „Als separaten Bildschirm verwenden“ geführt; AK-119 new
- 2026-12-14: FR-22.9 new [MVP] — Namen aus Excel, CSV oder Textdatei (Wunsch von Andreas; Weg „eigener `.xlsx`-Leser plus CSV und Text“ von Andreas gewählt, verworfen: nur CSV/Text (Umweg über „Speichern unter“) und CoreXLSX (drei Fremdpakete für eine Namensliste)); AK-120 new; Lieferstufen (100) und Abdeckung angepasst
- 2026-12-15: FR-22.10 new — Raumvorlagen (Reihen, U-Form, U mit Tischen im U, Gruppen) und Tische als echte Einheiten, die „neben“ und „vorne“ bestimmen; Wunsch von Andreas („Aktuell gibt es 4 Reihen fest. Das muss definierbar sein.“); Ansatz Raster mit Tischen und Vorlagen, Bearbeitung auch am Mac (Andreas); Glossar um Tischart, Einzeltisch, Doppeltisch, Gruppentisch, Vorlage, Ausrichtung new, Tisch, neben, vorne, Einzelplatz changed
- 2026-12-15: FR-22.2 changed — Plätze bilden Tische (FR-22.10); der lückenlose waagerechte Lauf gilt nur noch ohne Tischangaben; ein neuer Sitzplan beginnt mit der Vorlage „Reihen“; der ursprüngliche Wortlaut bleibt stehen
- 2026-12-15: FR-22.3 changed — „vorne“, „nicht nebeneinander“ und „neben“ gelten im Sinn von FR-22.10 (vordere Reihen, Tischnachbarn auch senkrecht an den Seiten des U); der ursprüngliche Wortlaut von „vorne“ und „nicht nebeneinander“ bleibt stehen
- 2026-12-15: FR-22.8 changed — Gruppentische und U-Form geliefert (FR-22.10), übrig bleibt das Mitnehmen der Klassenliste ins nächste Schuljahr [Later]; Wortlaut bleibt stehen
- 2026-12-15: FR-22.11 new — Sitzplan drucken (A4 quer, Schwarz auf Weiß, Systemdruckdialog, Editor und Blatt in der Stunde); Wunsch „ausdrucken“ von Andreas, Auslegung delegiert; Verworfen: nur „Teilen als PDF“, Druck mehrerer Pläne; Glossar Drucken new
- 2026-12-15: AK-121, AK-122 new — Vorlage U-Form mit Doppeltischen und Regel „nicht nebeneinander“; Drucken; Lieferstufen (101) angepasst. Nummern vor FR-22.9 und AK-120 (PR #78) bewusst übersprungen
- 2026-12-15: Verworfen (FR-22.10): freie Platzierung mit Koordinaten (eigenes Raummodell, Zieh-Editor für zwei Plattformen, Drehen nicht gebraucht); nur Vorlagen ohne Tischmodell (an den Seiten des U gäbe es weiter keine Nachbarn, Sitzregeln dort wirkungslos); Einzeltische immer mit Abstand (kostet die Hälfte der Breite) und ein Schalter in der Vorlage (Bedienung ohne genannten Bedarf); größere Raster als 10 × 14 (ältere App-Versionen lehnten sie ab und verlören den Plan, ADR-0020)
- 2026-12-16: FR-22.6 changed — Sitzplan erst nach Bestätigung im Dialog, bei jedem Zeigen, nur mit verbundenem Zweitbildschirm (ADR-0024, Vorgabe von Andreas); Verworfen: Dialog je Aufrufstelle, gespeicherte Zustimmung
- 2026-12-16: AK-123 new — Dialog vor jedem Zeigen des Sitzplans, Abbrechen, erneutes Wählen, Abstecken
- 2026-12-16: Q-72 new — Blatt „Sitzplan“ bei Bildschirmspiegelung
- 2026-12-16: RISK-18 changed — Verweis auf ADR-0024 und Q-72
- 2026-12-16: FR-1.3, FR-3, FR-3.6, FR-6.3, FR-7, FR-8, FR-13, FR-14, FR-15.1, FR-15.2, FR-17.1, FR-17.3, FR-17.4, FR-18, FR-18.1, FR-20.3, FR-20.4, FR-20.6, FR-20.7, FR-22.1, FR-22.3, FR-22.7, FR-22.9, NFR-4 changed — Rückfluss der Behebung nach dem Review vom 2026-12-16 (Sitzungsnotiz)
- 2026-12-16: FR-22.6 changed — der gezeigte Sitzplan schließt, wenn die laufende Stunde endet oder eine andere Klasse beginnt; Verworfen: bei jedem Stundenwechsel schließen
- 2026-12-16: FR-22.10 changed — „möglichst vorne“ misst zur hintersten vorderen Reihe
- 2026-12-16: AK-18, AK-20, AK-45, AK-56, AK-61, AK-62, AK-90, AK-92, AK-123 changed — an ADR-0016, ADR-0023, ADR-0024 und die Review-Behebung angeglichen
- 2026-12-16: Out of Scope changed — PowerPoint wird beim Bearbeiten nicht ersetzt; das Präsentieren übernimmt FR-6.4
- 2026-12-16: Glossar changed — Schlüssel der Unterrichtsstunde, Stundenangaben, Klasse, Fach, Abweichung, Ordnerfreigabe, Tafelseite new; Spalte „Im Code“ an den Code angeglichen (Material, unterrichtsfreier Tag, Ausfall, Vertretungsstunde, Tafelbild); „Vorlage“ heißt „Vorlage (Tafelhintergrund)“; Zweitbildschirm (Oberfläche: „Smartboard“), Anzeigename, Stand präzisiert. Verworfen: Oberfläche auf „Zweitbildschirm“ umstellen (die Lehrkraft kennt das Gerät als Smartboard)
- 2026-12-16: RISK-11, RISK-16 changed — Sicherungskopien; Zeitpunkt der letzten lokalen Änderung
- 2026-12-16: Q-73 bis Q-87 new — Fragen aus Review und Behebung
- 2026-12-17: FR-22.1 changed — Klassenliste, Sitzpläne und Sitzregeln im eigenen Hauptbereich „Sitzpläne“ statt unter „Einrichten › Klassen“ (UI-31; Andreas: Sitzpläne „nicht so versteckt“). Löst die Festlegung „kein sechster Bereich“ vom 2026-12-12 ab; der Grund dafür (ein Bereich „Klassen“ sähe nach Schülerverwaltung aus) bleibt durch den Namen „Sitzpläne“ gewahrt
- 2026-12-17: FR-22.5 changed — Sitzplan ansehen auch ohne Stunde („Sitzplan ansehen“ in der Liste einer Klasse); die Aussage ohne Sitzplan nennt den Bereich „Sitzpläne“
- 2026-12-17: AK-91, AK-92, AK-121 changed — Handlung beginnt im Bereich „Sitzpläne“; AK-124 new — sechs Bereiche, „Sitzplan ansehen“ ohne Stunde, kein „Klassen“ unter „Einrichten“
- 2026-12-17: Q-58 changed — Stand ergänzt: Erstellen und Ansehen im eigenen Bereich; der Hauptzweck bleibt offen
- 2026-12-17: FR-19 changed — Darstellungen an den Stand der App angeglichen (Zeitstrahl und Bühne, Wochenraster), Abschnitte Sitzplan und Arbeitszeit, Verweis auf die Anleitung (Andreas: „die landingpage ist nun veraltet“; Umsetzung delegiert)
- 2026-12-17: FR-19.2 new — Anleitung unter `/anleitung/` mit nachgebauten Beispielansichten (Andreas: „anleitungs/wiki seiten. mit screenshots, können auch nur exemplarisch sein“; Zuschnitt delegiert); Verworfen: Bildschirmfotos aus dem CI-Lauf (zeigen Testdaten und Stellen wie „Material nicht verfügbar“, kein Foto vom Sitzplan, altern mit jeder Version), Seiten von Hand ohne Generator (Gerüst und Themenliste achtmal zu pflegen), Seiten erst beim Ausliefern aus Vorlagen bauen (mehr Code im Dienst, nichts davon braucht Laufzeitdaten)
- 2026-12-17: FR-19.3 new — Einladung zum Testen über einen öffentlichen TestFlight-Link aus `TESTFLIGHT_URL` (Andreas: „wäre cool wenn man sich hier für testflight registrieren könnte“; Umsetzung delegiert); Verworfen: eigenes Anmeldeformular mit E-Mail-Adresse (erhebt personenbezogene Daten, braucht Einwilligung, Datenschutztext, Aufbewahrung und Löschweg, und die Einladung müsste danach trotzdem von Hand über App Store Connect gehen)
- 2026-12-17: AK-64 changed — Abschnitte Sitzplan und Arbeitszeit, Verweis auf die Anleitung, erfundene Anzeigenamen im Sitzplan; AK-125, AK-126 new
- 2026-12-17: Glossar changed — Anleitung new
- 2026-12-29: FR-20.10, FR-20.11, FR-20.12 new [MVP] — iPhone mit Tagesrückblick, Korrekturstapel, Umschalter im Kontrollzentrum und Erinnerung (Wunsch von Andreas, ADR-0025; Einzelregeln delegiert); FR-20.7 changed (iPhone, Dynamic Island); Glossar um Tagesrückblick, Lücke, Korrekturstapel und Abgleich-Umfang ergänzt; Nutzerschaft, Lieferstufen (107) und Abdeckung angepasst; AK-127 bis AK-130, RISK-21, Q-105 new
- 2026-12-29: FR-20.10 changed — der Rückblick zeigt den Tag als Band mit seiner Arbeitszeit und fragt nach einer Lücke auf einmal (UI-33)
- 2026-12-29: Verworfen (FR-20.10): zweite App nur für Arbeitszeit, iPad-Oberfläche auf iPhone-Größe, Ankunft und Weggang per Standort erkennen, „Frei“ und Stapel als abgeglichene Modelle (vorerst, Q-105) — Gründe in ADR-0025
- 2026-12-29: FR-23, FR-23.1 bis FR-23.3 new [MVP] — Schnellzugriff am iPad mit Suche, Angeheftetem und zuletzt Geöffnetem (Wunsch von Andreas, Einzelregeln delegiert, UI-34); Glossar um Schnellzugriff und Angeheftet, Lieferstufen (111) und Abdeckung angepasst; AK-131 bis AK-134 new. Verworfen: eigene Anzeige im Schnellzugriff (zweiter Gastgeber für Zweitbildschirm und Zoom), schwebendes Blatt über jedem Bereich, Verlauf im Datenort
- 2026-12-29: FR-3, FR-4.4 changed — Vorauswahl in Vorbereiten und Jahresplan, „Letzte Stunde“ auf der Stundenbühne am iPad (UI-35, delegiert); AK-135, AK-136 new
- 2026-12-29: FR-6.6 changed, FR-3.4 changed, RISK-14 changed, AK-140 bis AK-142 new — neue Striche beim Schließen direkt in die Präsentation speichern (Vorgabe von Andreas, ADR-0026; Einzelregeln delegiert); Glossar „In die Präsentation übernehmen“ ergänzt
- 2026-12-29: AK-143 new (FR-3.5) — Notizen neben direkt gewähltem Material auch ohne Netz zeigen und schreiben; dabei behoben: Die Anzeige behandelte diese Notizen ohne Graph, „Übernehmen“ war dort immer gesperrt
- 2026-12-29: Verworfen (FR-6.6): nach jedem Strich speichern, ohne Frage für alle einschalten, beim Knopf bleiben und erinnern — Gründe in ADR-0026
- 2026-12-29: FR-20.10 changed, AK-144 new — am iPhone durch Tage und Zeiträume wischen, Orte als Seiten mit Zurückwischen (Wunsch von Andreas, UI-37)
- 2026-12-30: FR-20.1 changed, AK-145, AK-146, RISK-22 new — laufende Erfassung innerhalb von Sekunden auf allen Geräten sichtbar, stoppbar und änderbar (Auftrag von Andreas, ADR-0027; Weg delegiert); Glossar Gerätesignal new; NFR-2 ergänzt
- 2026-12-30: FR-14 changed, AK-147 new — OneDrive verbinden fragt bei Microsoft nur noch einmal (Rückmeldung zu v0.1.9)
- 2026-12-30: Verworfen (FR-20.1): eigener Server, Änderungsmeldungen von Graph, lokales Netz, iCloud-Schlüsselwertspeicher — Gründe in ADR-0027
- 2026-12-30: FR-22.1 changed, FR-22.5 changed, AK-148, AK-149 new — fünf Rückmeldungen aus TestFlight zu Sitzplänen, „Einrichten“ und Wochen-Dialog (UI-38, UI-39, Form delegiert)
- 2026-12-30: FR-23.4 new [MVP], AK-150 bis AK-152 new — Schnellzugriff am Mac (Wunsch von Andreas, Aufbau delegiert, UI-40); FR-3.7 changed: darin aufgegangen; FR-23 changed; Glossar Schnellzugriff, Lieferstufen (112)
- 2026-12-30: FR-4.1 changed, AK-153 new — Übersicht mit „Jetzt“ über die ganze Breite (UI-41, delegiert)
- 2026-12-30: RISK-16 changed — CloudKit-Schema nach Production übertragen (Freigabe durch Andreas)
- 2026-12-30: FR-20.13 new [MVP], AK-156, AK-157 new — Arbeitszeit pausieren und fortsetzen (Wunsch von Andreas, Weg delegiert, ADR-0028, UI-44); Glossar Pause; Lieferstufen (113)
- 2026-12-30: Q-106 new — Nutzungsdaten mit Zustimmung (Wunsch von Andreas), Vorschlag liegt vor
- 2026-12-30: FR-18.3, FR-18.4, FR-24, FR-24.1 new [Later], NFR-2 und RISK-12 changed, RISK-23 new, AK-158 bis AK-161 new, Q-106 answered, Q-107 new — Nutzungsdaten mit Zustimmung vorbereitet, nicht freigeschaltet (Entscheidung von Andreas, Einzelregeln delegiert, ADR-0029, UI-45); Glossar Nutzungsdaten, Nutzungszähler, Zustimmung. Verworfen: nur Apples Zahlen, fremder Statistikdienst
- 2026-12-30: FR-25, FR-25.1 new [MVP], FR-26, FR-27, FR-28 new [Later], FR-13 changed, RISK-24 new, Q-75 answered, Q-108 new, AK-162 bis AK-165 new — Videos mit Ausschnitten, YouTube, Websites und „Zeigen“ (Entwurf von Andreas angenommen, ADR-0030, UI-46); Glossar Ausschnitt; Lieferstufen (115). AK für FR-26 bis FR-28 entstehen mit ihrem Bau
- 2026-12-30: FR-20.14 new [MVP], AK-166 new — Mitteilung bei einem Start auf einem anderen Gerät (Wunsch von Andreas, Einzelheiten delegiert); Lieferstufen (116). Verworfen: Live-Aktivität über einen eigenen Server beginnen (NFR-2)
- 2026-12-31: NFR-5 new [MVP], RISK-25 new, Q-109 new — Vorgabe von Andreas: sensible Daten überall verschlüsseln; Weg als Vorschlag in ADR-0031
- 2026-12-31: FR-11.10 new [MVP] — keine Bedienung vor der Klasse beim Wechsel zwischen Apps (Frage von Andreas, Weg delegiert); Lieferstufen (117)
- 2026-12-31: FR-4.4, FR-11.2, FR-11.3, FR-11.8, FR-12 changed — Rückmeldungen zu 0.1.10 (UI-49, UI-50); Material und Tafel öffnen wieder bildschirmfüllend, das löst Q-69 vom 2026-12-13 ab; AK-116, AK-118 changed, AK-181 bis AK-187 new
- 2026-12-31: Glossar changed — Regieansicht: Das Bild der Klasse ist nicht mehr der größte Teil (UI-49)
- 2026-12-31: FR-11.8, FR-12, FR-13 changed, Glossar Regieansicht changed — Schreiben ohne Leisten, großes Bild, Materialliste, Schloss (Auftrag von Andreas, UI-51); AK-116, AK-182, AK-186 changed, AK-188, AK-189 new
- 2026-12-31: FR-11.8, FR-12, FR-13 changed, Glossar Regieansicht changed — Tafel und Material im Bild der Klasse, feste Aufteilung, Stifte (Variante C, gewählt von Andreas, UI-52); AK-116, AK-118, AK-182, AK-186, AK-188, AK-189 changed, AK-190 bis AK-193 new
- 2026-12-31: FR-29, FR-29.1 new [MVP], NFR-5 changed, RISK-26 new, AK-167 bis AK-172 new, Glossar Verschlüsselung und Wiederherstellungscode — Verschlüsselung gebaut (Vorgabe von Andreas, Form delegiert, ADR-0032, UI-47); Lieferstufen (119)
- 2026-12-31: Q-110, Q-111 new — offen nach der Prüfung der Verschlüsselung: Neubeginn ohne Schlüssel, ältere Notiz-Dateien (ADR-0032)
- 2027-01-01: FR-19.4 new [MVP], AK-194, Q-112, Q-113 new, FR-19, AK-64 changed — Freigabepaket für Schulen und echte Bildschirmfotos (Auftrag von Andreas, Form delegiert); Lieferstufen (120). Verworfen: mit einer „Zulassung“ oder „DSGVO-konform“ werben (es gibt keine zuständige Stelle, entscheidend ist die Schule)
- 2027-01-01: FR-13.2 changed — Schullizenz mit Zugangscodes und eigener App statt bezahlter Fassung über Apple School Manager (Entwurf von Andreas abgenommen, ADR-0033 `proposed` bis zur Antwort von Apple)
- 2027-01-01: FR-13.3, FR-13.4, FR-13.5 new [Later] — Schulportal, Funktionsfreigabe (Ergänzung von Andreas), Schul-App; AK entstehen mit ihrem Bau
- 2027-01-01: FR-18.6, AK-197 changed — die Übersicht nennt auch abgelaufene Lizenzen und Schulen mit fehlenden Angaben; vorher fiel eine Schule nach dem Nachlauf still heraus (zwei Design-Prüfer unabhängig; delegiert)
- 2027-01-01: FR-18.5, FR-18.6, FR-18.7 new [MVP], FR-18.1 changed, AK-195 bis AK-198 new — Schulen und Lizenzen, Übersicht, zweiter Faktor (Auftrag von Andreas); Abdeckung angepasst; Lieferstufen (124), nachgezählt: bisher waren es 121 statt 120, und FR-3.7 fehlte in der Liste „Later“
- 2027-01-01: FR-18.8 new [Later], RISK-28 new — Rechnungen in der eigenen Verwaltung (Entscheidung von Andreas, ADR-0034). Verworfen: Rechnungsprogramm mit Status in der Verwaltung (zweites Programm, doppelte Eingabe)
- 2027-01-01: NFR-2 changed — dritte Ausnahme: Vertrags- und Lizenzdaten der Schulen; RISK-7, RISK-12 changed, RISK-27 new
- 2027-01-01: Nutzerschaft und Out of Scope changed — Schulen als Kunden, weiter ohne Unterrichtsfunktionen, keine Buchhaltung; Glossar Schule, Rechnungsempfänger, Schullizenz, Zugangscode, Schulverwaltung (Zugang), Schulportal, Funktionsfreigabe new, Verwaltungsseite changed
- 2027-01-01: FR-18.8 changed — gestaffelte Jahreslizenz mit Preisen (Entscheidung von Andreas), Verfahrensbeschreibung ergänzt. Verworfen: ein Stufenpreis für alle Codes (31 Codes wären billiger als 30)
- 2027-01-01: FR-13.2, FR-13.3, Glossar Schullizenz und Funktionsfreigabe changed — „Kauf“ statt „Einmalkauf“, weil Lehrkräfte auch ein Abo bekommen (Andreas); Hinweis auf ein privates Abo am Zettel
- 2027-01-01: Q-114 bis Q-117 new — Antwort von Apple, Vertrieb am Mac, Steuerart und Gewerbe, Vertrag zur Auftragsverarbeitung
- 2027-01-01: FR-13 changed, Q-9 und Q-30 changed, Glossar Kaufangebot changed, Abo und Einmalkauf new, AK-199 und AK-200 new, AK-40 und AK-64 changed — Jahresabo und Monatsabo neben dem Einmalkauf (Entscheidung von Andreas, ADR-0035)
- 2027-01-01: RISK-7 changed — Apple erlaubt Mehrplatzlizenzen für Abos; für Frontstage abgeschaltet, Schulen nehmen die Schullizenz (Andreas).
- 2027-01-01: FR-18.8 changed [Later] → [MVP], FR-18.2, FR-18.5, FR-18.6 changed, NFR-2, RISK-11, RISK-12, RISK-28, Q-82 changed, AK-205 bis AK-211 new — Rechnungen gebaut (ADR-0034), Einzelregeln delegiert; Abdeckung angepasst; Lieferstufen (125). Neu gegenüber dem Entwurf: Nachbestellung zur Differenz, keine Rechnung ohne frische Sicherung, XRechnung immer statt auf Wunsch, Umsatz auf der Seite „Rechnungen“. Verworfen: jede Nachbestellung für sich staffeln (zwei kleine Bestellungen kosten mehr als eine große); Lizenz beim Ablehnen stehen lassen; Steuerart rückwirkend umstellen. Q-116 bleibt offen
- 2027-01-01: FR-18.6, FR-18.8, AK-211 changed, AK-212, AK-213, Q-118 new — Endprüfung der Rechnungen (delegiert): Aufträge mit gültigen Codes ohne Rechnung und offene Erstattungen in „Zu erledigen“, Umsatz immer in der Übersicht, Liste der Zahlungen, Warnung ohne Zustimmung zur E-Rechnung und vor vorzeitig gekürzten Codes, Belege über 0,00 € ohne Zahlungsaufforderung. Verworfen: Versand ohne Zustimmung sperren (eine Zustimmung kann auch anders vorliegen); Regel der Anschlusslizenz jetzt ändern (Q-118)
- 2027-01-01: FR-18.5, FR-18.7, FR-18.8, RISK-28, AK-205, AK-206, AK-209 changed — Beschreibung an den Code angeglichen: ein später endender Auftrag ersetzt die Zahl der Codes (Q-118), Löschen ohne Protokoll, ausgeschalteter zweiter Faktor, Verluste bei einer Rücksicherung; AK-206 ohne „Preisstaffel“, weil kein Test es belegt
- 2027-01-01: FR-18.9 new [MVP], AK-214 bis AK-220, RISK-29, RISK-30 new, FR-18.2, FR-18.5 bis FR-18.7, FR-19.1, FR-19.4, NFR-2, Q-44, Q-82, Glossar Schulanfrage, Nutzerschaft changed — Anfragen von Schulen (Auftrag von Andreas, Einzelregeln delegiert); Nicht-Ziel „keine Selbstregistrierung“ für die Anfrage abgelöst; Lieferstufen (126). Verworfen: Konto für die Schule, automatische Bestätigung per E-Mail, angenommene Schulen ohne Bestellung automatisch löschen
- 2027-01-01: FR-18.9, FR-18.2, FR-19.1, RISK-29, RISK-30, Q-44, AK-214 bis AK-218, AK-220 changed — Endprüfung: 20 Sendeversuche je Minute und Absender (einer allein konnte das Formular blockieren); Abschnitt zu Bestellungen erst mit gespeicherten Daten statt schon mit `DATA_KEY`; Rücksicherung schaltet das Formular aus; Vorschau ohne `DATA_KEY`; Mails im Postfach; Aufräumen in einzelnen Schritten
- 2027-01-02: FR-19.4 changed — Knopf auf `/schule/` und Verweis auf der Startseite zur Schulanfrage, solange sie eingeschaltet ist (Andreas: „Ich finde aber keine Navigation auf der Website zur Anfrage“). Verworfen: Verweis auf die Verwaltung (nutzt Besuchern nichts)
- 2027-01-02: FR-18.10 new [MVP], AK-221 bis AK-226, RISK-31 new, Glossar Konto (Verwaltung), Inhaber, Mitarbeit new, FR-18.1, FR-18.7, Nutzerschaft changed — eigene Konten mit zwei Rollen für die Verwaltung (Plan 36, ADR-0036; Freigabe Andreas 2027-01-02, Einzelheiten delegiert). Verworfen: freie Rechte je Person, Faktor freiwillig, Passwörter vergeben, Mailversand
- 2027-01-02: FR-19.5 new [MVP], AK-227 bis AK-229 new — Abschnitt mit Preis, Hinweiskarte und Flyer für Schulen (Freigabe von Andreas, Einzelheiten delegiert); Abdeckung angepasst; Lieferstufen (128, mit FR-18.10). Verworfen: Pop-up, fester Preis im Text, Merken des Schließens im Browser
- 2027-01-02: Q-44 changed — Datenschutzerklärung von Andreas durchgesehen; Impressum und Suchmaschinen offen
- 2027-01-02: FR-18.10, AK-221, AK-222, AK-225, AK-226, RISK-31 changed — Befunde einer unabhängigen Sicherheitsprüfung: offene Links, Aussperren durch falsche Codes, beschädigter Inhaber, gleichzeitige Änderungen; erstes Konto als einziger Schritt beim Einrichten
- 2027-01-02: FR-3.8 new [MVP], AK-230 bis AK-233 new, Glossar Bereithalten, NFR-1 (Abdeckung) changed — Material vorladen mit Zeitraum, Knopf und Abgleich (Idee 4S36REKB, Freigabe von Andreas; Einzelheiten delegiert, Plan 40); Lieferstufen (129, nachgezählt). Verworfen: eigener dauerhafter Speicher (zweite Kopie außerhalb der Ablage), Laden im Hintergrund (kein zugesagter Zeitpunkt), Word und Excel vorladen (öffnen in einer anderen App, dort nur als Kopie)
- 2027-01-02: FR-26.1 new [MVP], AK-234 bis AK-236 new, FR-26, NFR-2, RISK-24, Q-108 changed, Glossar Link new — Links an der Stunde, Videolinks und Streams (Auftrag von Andreas, Einzelheiten delegiert, Plan 38); Lieferstufen (130 mit FR-3.8, gezählt an den Überschriften). Verworfen: Art des Links speichern, Titel der Seite beim Einfügen abrufen, Videos herunterladen
- 2027-01-02: FR-25.2 new [MVP], FR-25.1 changed, AK-237 bis AK-239, Glossar Tonausgabe new — Tonausgabe am Video und eigene Reihenfolge der Ausschnitte (Auftrag von Andreas, Einzelheiten delegiert); Lieferstufen (131, gezählt an den Überschriften). Verworfen: Abspielen sperren, solange der Ton am Gerät bliebe (an der Kopfhörerbuchse oder ohne Anlage im Raum falsch); Ausgang selbst umschalten (am iPad lässt das System das nicht zu); Reihenfolge als eigenes Feld (`VideoClip` ist verschachtelt, ADR-0020)
- 2027-01-02: FR-3.9 new [MVP], FR-3.6 changed, AK-240, AK-241 new — Finder-Dateien aus OneDrive wie aus dem Materialregal (Rückmeldung BPKXSJ9R, Einzelheiten delegiert, Plan 41). Verworfen: Suche nach dem Namen in ganz OneDrive (kann die falsche Datei treffen), bestehende Zuordnungen umstellen
- 2027-01-02: FR-8.1 new [MVP], AK-242 bis AK-244, Glossar Vorbereitung new — Vorbereitung verschieben oder tauschen (Idee 7HJN6A6Z, Einzelheiten delegiert, Plan 41); Lieferstufen (133, gezählt an den Überschriften). Verworfen: am belegten Ziel zusammenlegen (nicht rückgängig zu machen) oder überschreiben (Verlust)
- 2027-01-02: FR-22.1, FR-22.7, FR-22.9, RISK-18, AK-120, AK-148 changed, AK-250 bis AK-253 new — Klassenliste als Tabelle: in der Zeile ändern und hinzufügen (zwei Rückmeldungen aus TestFlight, UI-60, Einzelheiten delegiert, Plan 42); Lieferstufen unverändert. Verworfen: `Table` von SwiftUI (rollt für sich, zeigt schmal am iPad nur die erste Spalte), jeden Tastendruck sichern (jedes Mal Klassenliste und Sitzpläne neu lesen), doppelte Namen beim Umbenennen ablehnen (zwei Personen dürfen gleich heißen)
- 2027-01-02: FR-11.11 new [MVP], FR-11.6, FR-11.9 changed, AK-254 bis AK-256 new — zweiter Bildschirm am Mac bleibt außerhalb des Unterrichts frei, mit Einstellung und Knopf (Auftrag von Andreas, Form delegiert, UI-61); Lieferstufen (134). Verworfen: bei jedem Verbinden fragen (die Frage käme im Klassenraum im falschen Moment und an der Dockingstation jeden Tag), nur eine Einstellung (müsste zweimal am Tag umgestellt werden)
- 2027-01-02: Q-108 answered, FR-26 changed — eigenes Google-Projekt mit beschränktem Schlüssel (Andreas). Verworfen: YouTube dauerhaft nur als Website, weil dort Ausschnitte fehlen
- 2027-01-02: FR-26 changed [Later] → [MVP], AK-257 bis AK-266, RISK-32 bis RISK-34, Q-120, Glossar YouTube-Player und Erlaubnis (YouTube) new, FR-13, FR-18.3, FR-19.1, FR-26.1, NFR-2, AK-18, AK-234, Glossar Ausschnitt changed — YouTube-Player gebaut, noch nicht verteilt und nicht abgenommen (Frage und Absatz der Datenschutzerklärung freigegeben, Einzelheiten delegiert, Plan 43); Abdeckung angepasst; Lieferstufen (135 mit dem Stand von v0.1.16, gezählt an den Überschriften). Verworfen: zwei Player, Bilder vom Player am Gerät, Neuladen je Ausschnitt, Erlaubnis über iCloud
- 2027-01-02: Q-120 answered — mit YouTube drei Angaben mehr im App-Datenschutz, „kein Tracking“ aus dem Store-Text gestrichen (Entscheidung des Auftraggebers)
- 2027-01-02: FR-26, AK-260 changed — Player hält am Mac auch bei ⌘H und beim Minimieren an, am Smartboard läuft er beim Minimieren weiter (Schlussprüfung Plan 43, delegiert)

## Anhang A — Abdeckung

| Phase | Anforderungen |
|---|---|
| 1 Stundenplan einrichten | FR-1, FR-1.1, FR-1.2, FR-1.3, FR-2, FR-2.1, FR-7, FR-7.1 |
| 1 Einrichten (Verschlüsselung) | FR-29, FR-29.1 |
| 2 Vorbereiten | FR-3, FR-3.1 bis FR-3.6, FR-3.8, FR-3.9, FR-8, FR-8.1, FR-9 |
| 3 Tagesansicht | FR-4, FR-4.4, FR-2.2, FR-23, FR-23.1 bis FR-23.4 |
| 2 Vorbereiten (Thema und Hinweis) | FR-11.1 |
| 4 Öffnen und präsentieren | FR-5, FR-5.1, FR-6, FR-6.1, FR-6.2, FR-6.3, FR-6.4 bis FR-6.8, FR-11, FR-11.1 bis FR-11.11, FR-12, FR-12.1 bis FR-12.7, FR-25, FR-25.1, FR-25.2, FR-26, FR-26.1, FR-27, FR-28 |
| 5 Änderungen in der Ablage | FR-5.1, NFR-1 |
| 6 Vorplanen | FR-15, FR-15.1 bis FR-15.4 |
| 2 Vorbereiten (Wochenthema, Leistungsnachweise) | FR-15.5, FR-15.6 |
| 3 Tagesansicht (Leistungsnachweise) | FR-15.6 |
| 7 Arbeitszeit | FR-20, FR-20.1 bis FR-20.14 |
| 6 Vorplanen (Notenschlüssel) | FR-21, FR-21.1 bis FR-21.4 |
| 1 Einrichten (Klassenliste und Sitzplan) | FR-22, FR-22.1 bis FR-22.4, FR-22.7, FR-22.8, FR-22.9, FR-22.10 |
| 4 Öffnen und präsentieren (Sitzplan) | FR-22.5, FR-22.6, FR-22.11 |

FR-10 gehört zu keiner Ablaufphase (Ausgabe nach außen, neben dem Ablauf). FR-13 bis FR-13.5 ebenfalls
nicht (Geschäftsmodell, quer zu allen Phasen), ebenso FR-17 bis FR-17.5 (Hilfe und Rückmeldung, in jeder
Phase erreichbar), FR-24, FR-24.1 (Nutzungsdaten, neben dem Ablauf) und FR-18 bis FR-19.5 (Rückmeldedienst, Verwaltung, Startseite, Anleitung, Freigabepaket und Angebot für Schulen liegen außerhalb der App).

| Anforderung | Abnahmekriterium |
|---|---|
| FR-1 | AK-1 |
| FR-1.1 | AK-2 |
| FR-1.2 | AK-42 |
| FR-1.3 | AK-66, AK-67, AK-68 |
| FR-2 | AK-3 |
| FR-2.2 | AK-21 |
| FR-3 | AK-4, AK-5, AK-135 |
| FR-3.1 | AK-6 |
| FR-3.2 | AK-7 |
| FR-3.3 | AK-8 |
| FR-3.4 | AK-9 |
| FR-3.5 | AK-100, AK-101, AK-102, AK-103, AK-104, AK-143 |
| FR-3.6 | AK-112, AK-113 |
| FR-3.7 | – (in FR-23.4) |
| FR-3.8 | AK-230 bis AK-233 |
| FR-3.9 | AK-240, AK-241 |
| FR-4 | AK-10 |
| FR-4.1 | AK-110, AK-113, AK-153 |
| FR-4.2 | AK-111, AK-117 |
| FR-4.3 | AK-114 |
| FR-4.4 | AK-115, AK-136, AK-181, AK-182 |
| FR-5 | AK-11 |
| FR-5.1 | AK-12 |
| FR-6 | AK-13 |
| FR-6.1 | AK-22 |
| FR-6.2 | AK-23 |
| FR-6.3 | AK-69 |
| FR-6.4 | AK-80 |
| FR-6.5 | AK-81 |
| FR-6.6 | AK-82, AK-84, AK-140 bis AK-142 |
| FR-6.7 | AK-83 |
| FR-11 | AK-24, AK-185 |
| FR-11.1 | AK-25 |
| FR-11.2 | AK-26, AK-183, AK-185 |
| FR-11.3 | AK-27, AK-184 |
| FR-11.4 | AK-28 |
| FR-11.5 | AK-29 |
| FR-11.6 | AK-35 |
| FR-12 | AK-30, AK-181, AK-188, AK-191 |
| FR-12.1 | AK-31 |
| FR-12.2 | AK-32 |
| FR-12.3 | AK-33 |
| FR-12.4 | AK-34 |
| FR-11.7 | AK-36 |
| FR-11.8 | AK-116, AK-118, AK-182, AK-186, AK-188, AK-190, AK-191, AK-192, AK-193 |
| FR-11.9 | AK-117, AK-119 |
| FR-11.10 | AK-187 |
| FR-11.11 | AK-254, AK-255, AK-256 |
| FR-12.5 | AK-37 |
| FR-12.6 | AK-38 |
| FR-12.7 | AK-39 |
| FR-13 | AK-40, AK-189, AK-199, AK-200 |
| FR-13.1 | AK-41 |
| FR-13.2 | kein AK ([Later]) |
| FR-13.3 | kein AK ([Later]) |
| FR-13.4 | kein AK ([Later]) |
| FR-13.5 | kein AK ([Later]) |
| FR-14 | AK-43, AK-147 |
| FR-14.1 | AK-44 |
| FR-15 | AK-45 |
| FR-15.1 | AK-46 |
| FR-15.2 | AK-47, AK-135, AK-149 |
| FR-15.3 | AK-48 |
| FR-15.4 | AK-49 |
| FR-15.5 | AK-50 |
| FR-15.6 | AK-51 |
| FR-16 | AK-52 |
| FR-16.1 | AK-53 |
| FR-16.2 | AK-54 |
| FR-17 | AK-55 |
| FR-17.1 | AK-56 |
| FR-17.2 | AK-57 |
| FR-17.3 | AK-58 |
| FR-17.4 | AK-59 |
| FR-17.5 | AK-60 |
| FR-18 | AK-61 |
| FR-18.1 | AK-62 |
| FR-18.2 | AK-63 |
| FR-18.3 | AK-158 |
| FR-18.4 | AK-159 |
| FR-18.5 | AK-195, AK-196, AK-219 |
| FR-18.6 | AK-197, AK-209, AK-211, AK-212, AK-218 |
| FR-18.7 | AK-198 |
| FR-18.8 | AK-205 bis AK-213 |
| FR-18.9 | AK-214 bis AK-220 |
| FR-18.10 | AK-221 bis AK-226 |
| FR-19 | AK-64 |
| FR-19.1 | AK-65, AK-220 |
| FR-19.2 | AK-125 |
| FR-19.3 | AK-126 |
| FR-19.4 | AK-194 |
| FR-19.5 | AK-227 bis AK-229 |
| FR-20 | AK-70 |
| FR-20.1 | AK-70, AK-71, AK-145, AK-146 |
| FR-20.2 | AK-72 |
| FR-20.3 | AK-73 |
| FR-20.4 | AK-74 |
| FR-20.5 | AK-75 |
| FR-20.6 | AK-76 |
| FR-20.7 | AK-77 |
| FR-20.8 | AK-78 |
| FR-20.9 | AK-79 |
| FR-20.10 | AK-127, AK-128, AK-144 |
| FR-20.11 | AK-129 |
| FR-20.12 | AK-130 |
| FR-20.13 | AK-156, AK-157 |
| FR-20.14 | AK-166 |
| FR-21 | AK-85 |
| FR-21.1 | AK-85 |
| FR-21.2 | kein AK; Tests `copierCarriesGradingKey`, `mergerTransfersGradingKey` (Kern), `mergeTransfersGradingKey`, `saveAssessmentKeepsGradingKey` (App, CI) |
| FR-21.3 | AK-87 |
| FR-21.4 | AK-86 |
| FR-22 | AK-88 |
| FR-22.1 | AK-92, AK-148, AK-250 bis AK-252 |
| FR-22.2 | AK-92 |
| FR-22.3 | AK-88, AK-89, AK-121 |
| FR-22.4 | AK-88, AK-93 |
| FR-22.5 | AK-90, AK-124 |
| FR-22.6 | AK-90, AK-123 |
| FR-22.7 | AK-90, AK-91, AK-253 |
| FR-22.8 | kein AK ([Later]) |
| FR-22.9 | AK-120 |
| FR-22.10 | AK-121 |
| FR-22.11 | AK-122 |
| FR-23 | AK-131, AK-134 |
| FR-23.1 | AK-131 |
| FR-23.2 | AK-132, AK-133 |
| FR-23.3 | AK-134 |
| FR-23.4 | AK-150 bis AK-152 |
| FR-24 | AK-160 |
| FR-24.1 | AK-161 |
| FR-25 | AK-162, AK-163 |
| FR-25.1 | AK-164, AK-165, AK-237 |
| FR-25.2 | AK-238, AK-239 |
| FR-26 | AK-257 bis AK-266 |
| FR-26.1 | AK-234, AK-235, AK-236 |
| FR-7 | AK-14 |
| FR-7.1 | AK-105, AK-106, AK-107, AK-108, AK-109 |
| FR-8 | AK-15 |
| FR-8.1 | AK-242, AK-243, AK-244 |
| FR-9 | AK-16 |
| NFR-1 | AK-17, AK-230 |
| NFR-2 | AK-18 |
| NFR-3 | AK-19 |
| NFR-4 | AK-20 |
