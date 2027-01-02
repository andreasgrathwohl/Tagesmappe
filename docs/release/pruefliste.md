# Prüfliste vor jedem Release

Von Hand am Gerät abhaken, bevor ein Build aus TestFlight an andere geht. Grundlage sind die Abnahmekriterien im
PRD (`AK-n` in Klammern), ergänzt um Punkte, die früher schon einmal kaputt waren.

**So nutzen:** Für jeden Release die Liste in ein GitHub-Issue „Prüfung vX.Y.Z“ kopieren – dort lassen sich die
Kästchen anklicken. Was nicht geht, bekommt eine Zeile darunter: `❌ <was passiert ist>`. Was nicht prüfbar war
(kein Apple TV zur Hand usw.): `– nicht geprüft`, nicht abhaken.

Kennzeichen: **[iPad]**, **[Mac]**, **[beide]** (auf beiden Geräten prüfen), **[iPhone]** (nur Arbeitszeit, ADR-0025). `›` heißt „dann antippen/anklicken“.
Beispiele nutzen nur erfundene Daten (Klassen `8b`, `9c`, Namen wie „Max M.“) – keine echten Klassenlisten.

---

## 0. Vorbereitung (einmal je Prüfung)

- [ ] [beide] TestFlight-Build installiert, Versionsnummer notiert: ________
- [ ] [beide] Dieselbe Apple-ID, gleicher Datenort (Einrichten › Datenort)
- [ ] Testdaten: Ordner mit einem PDF (3 Seiten), dazu „… – Lösung.pdf“ (2 Seiten), einer `.pptx` (mind. 5 Folien,
      eine mit Sprechernotiz), einer Excel-, CSV- und Textdatei mit drei erfundenen Namen
- [ ] Bildschirm zum Spiegeln da? Apple TV ☐ / Kabel (USB-C auf HDMI) ☐ / keiner ☐

## 1. Start und Navigation

- [ ] [beide] Frische Installation starten › ohne Stundenplan öffnet **Einrichten**
- [ ] [iPad] Tab-Leiste oben zeigt Heute, Vorbereiten, Jahresplan, Arbeitszeit, Sitzpläne, Einrichten (im Hochformat
      teils im Überlauf); jeder Tab öffnet
- [ ] [Mac] Seitenleiste zeigt dieselben sechs Bereiche; ⌘1 … ⌘6 wechseln (⌘5 Sitzpläne, ⌘6 Einrichten), Haken im Menü
      **Darstellung**
- [ ] [Mac] **Frisch gestartete App › einmal „Heute“ anklicken** › kein Hänger (Fehler aus v0.1.2)
- [ ] [Mac] **Arbeitszeit starten** › Menüleiste zeigt Uhr mit „0:00“ › eine Minute warten › „0:01“; dabei durch alle
      Bereiche klicken › App reagiert sofort (Hänger aus v0.1.2)
- [ ] [Mac] Mit echten Daten, Arbeitszeit **aus**: frisch starten, je zweimal durch alle Bereiche und durch alle
      Einrichten-Punkte klicken › jeder Wechsel unter einer Sekunde (Hänger aus v0.1.2, Spindump)
- [ ] [Mac] **Vorbereiten › Stunde öffnen und offen lassen** › fünfmal reihum Arbeitszeit, Heute, Vorbereiten anklicken ›
      **kein Absturz** (Fehler aus v0.1.10); danach führt der Zurück-Knopf zum Wochenraster
- [ ] [Mac] ⌘T, ⌘←, ⌘→ in Heute und Vorbereiten; in Jahresplan ausgegraut
- [ ] [beide] App beenden und neu öffnen › letzter Stand ist da, nichts doppelt

## 2. Einrichten

### Stundenplan (AK-1, AK-2, AK-66, AK-67, AK-68)
- [ ] [beide] Heute ohne Stundenplan › „Noch kein Stundenplan“ › **Stundenplan einrichten** führt nach Einrichten
- [ ] [beide] Einrichten › Stundenplan › leeres Feld Di 2. Stunde › Klasse `8b`, Fach Englisch › **Sichern** ›
      Heute zeigt dienstags „8b Englisch“
- [ ] [beide] Feld Mo 4. › „9“ tippen › Vorschlag `9c` › Vorschlag Fach › **Sichern und nächste** › Blatt bleibt
      offen auf Mo 5., Klasse und Fach vorbelegt
- [ ] [Mac] Im Eintrag Return drücken › sichert (Standardaktion)
- [ ] [beide] Eintrag öffnen › „Auf andere Tage übernehmen“ Di, Mi, Do › **Übernehmen** › belegter Tag wird
      genannt und nicht überschrieben
- [ ] [beide] „Wochenrhythmus“ › A-/B-Woche › Einträge nur für A bzw. B › Tagesansichten zweier Wochen zeigen
      jeweils die richtige Klasse
- [ ] [beide] Eintrag › **Stunde löschen** › Rückfrage › weg

### Zeitraster (AK-42)
- [ ] [beide] Einrichten › Zeitraster › 2. Stunde 8:35–9:20 › Heute zeigt die Zeit an der Stunde
- [ ] [beide] **Stunde hinzufügen** / **Letzte Stunde entfernen** wirken

### Unterrichtsfrei (AK-14, AK-106–108)
- [ ] [beide] **Zeitraum hinzufügen** (+) › „Herbstferien“, Von/Bis › **Speichern** › Heute zeigt an diesen
      Tagen keine Stunden, nur den Namen
- [ ] [beide] **Ferien übernehmen** › Bundesland, Schuljahr, Gesetzliche Feiertage an › Vorschau zeigt Ferien
      mit Datum, keine Feiertage am Wochenende › **Übernehmen** › Einträge mit „Übernommen“
- [ ] [beide] Erneut übernehmen mit anderem Bundesland › Vorschau nennt „Wird ersetzt“; von Hand angelegte
      Zeiträume bleiben
- [ ] [beide] Flugmodus › Ferien übernehmen › Fehlermeldung, **Erneut versuchen**, „Übernehmen“ gesperrt
- [ ] [beide] Blatt nennt „OpenHolidays API“ und „ODbL“

### Schuljahre
- [ ] [beide] Einrichten › Schuljahre › **Schuljahr hinzufügen** › erster Schultag, 2. Halbjahr, letzter
      Schultag › **Speichern**; Bearbeiten und Entfernen gehen

### Klassen und Namen (AK-92, AK-120, AK-91)
- [ ] [beide] Sitzpläne › Klassen aus dem Stundenplan stehen da, je „0 Personen“; unter **Einrichten** gibt es keinen
      Eintrag „Klassen“ mehr (AK-124)
- [ ] [beide] Klasse öffnen › **Namen hinzufügen** (+) › Datenschutzhinweis erscheint einmal › **Verstanden**
- [ ] [beide] **Mehrere Zeilen** eintippen (Return macht neue Zeile, schließt das Blatt nicht – Fehler aus v0.1.2)
      › **Hinzufügen** › Personen in Eingabereihenfolge, Leerzeilen und Doppelte ignoriert
- [ ] [beide] **Mehrere Namen …** › **Aus Datei …** › Excel-Datei › Spalten Vorname/Nachname richtig vorgeschlagen,
      Vorschau „Max M.“ › **Übernehmen** › Zeilen im Eingabefeld › **Hinzufügen** › kein Geburtsdatum irgendwo
- [ ] [beide] Dasselbe mit CSV und mit Textdatei
- [ ] [beide] „Erste Zeile ist Überschrift“ und „Anzeigename“ umschalten › Vorschau ändert sich
- [ ] [beide] **Geschlecht zeigen** › in der Zeile der Person wählen; „…“ in der Zeile › **Löschen** › Rückfrage (UI-60)

### Datenort und Koppeln (AK-43, AK-44)
- [ ] [beide] Einrichten › Datenort › iCloud / OneDrive wechseln › Rückfrage „Datenort wechseln?“
- [ ] [beide] Datenort iCloud auf zwei Geräten mit derselben Apple-ID › Stundenthema, Sitzplan und Stiftnotiz an einem ändern › erscheint am anderen (erster Abgleich mit dem Schema in Production, 2026-12-30)
- [ ] [beide] Bei OneDrive › **Anmelden** › **Jetzt abgleichen**
- [ ] [Mac] **Gerät koppeln** › QR-Code; [iPad] **Mit anderem Gerät koppeln** › Code scannen › **Übernehmen** ›
      „Gekoppelt.“, Daten vom Mac erscheinen

### Ablage und Microsoft (AK-100, AK-103)
- [ ] [beide] Einrichten › Ablage › **Ordner freigeben** › Name › **Freigeben**; **Entfernen** nimmt sie zurück
- [ ] [beide] **Bei Microsoft anmelden** › gelingt; **Bei Microsoft abmelden** › Rückfrage nennt direkt gewähltes
      Material › danach Material „nicht verfügbar“, nach erneuter Anmeldung wieder da

### Erscheinungsbild und Kauf (AK-52–54, AK-40)
- [ ] [beide] Ohne Kauf: Einrichten › Erscheinungsbild gesperrt, Hinweis „Ohne Kauf gilt der Standard.“
- [ ] [beide] Mit Kauf: Grundton „Kühl“ › App wird kühl, nach Abgleich auch am anderen Gerät
- [ ] [beide] Hell/Dunkel › „Dunkel“ › nur die App dunkel; „Wie das System“ folgt wieder
- [ ] [beide] Helle Akzentfarbe wählen › Vorschau zeigt abgedunkelte Fassung, Text lesbar
- [ ] [beide] Einrichten › Kauf › **Angebote ansehen** › Jahresabo, Monatsabo und Einmalkauf mit Preis
- [ ] [beide] Monatsabo kaufen (Sandbox) › **Abo verwalten** erscheint; nach Ablauf gesperrt, Tafelbild nach erneutem Kauf wieder da
- [ ] [beide] Abo läuft ab, während der Zweitbildschirm verbunden ist › bleibt frei bis zum Trennen
- [ ] [beide] **Käufe wiederherstellen** › Kauf ist wieder da

## 3. Vorbereiten und Material

- [ ] [iPad] Vorbereiten › Woche als Liste, Stunde rechts; [Mac] Wochenraster mit Karten und Materialregal
- [ ] [beide] Vorherige/Nächste Woche/Diese Woche blättern
- [ ] [beide] Stunde › **Material hinzufügen** › **Aus Dateien** › PDF › Kachel erscheint; Mac und iPad zeigen es
      nach dem Abgleich (AK-4, AK-5)
- [ ] [beide] Angemeldet bei Microsoft: **Material hinzufügen › Aus OneDrive** › Datei wählen (AK-100)
- [ ] [Mac] Datei aus dem Finder auf eine Karte ziehen › „Hier ablegen“ › Karte zählt ein Material mehr (AK-112)
- [ ] [Mac] Material aus dem Materialregal auf eine Karte ziehen
- [ ] [beide] Zwei Materialien › Reihenfolge ändern (iPad **Material ordnen**) › Heute zeigt neue Reihenfolge (AK-6)
- [ ] [beide] Stundenangaben: Thema, Bereitlegen, Hausaufgabe eintragen › Return › gespeichert
- [ ] [beide] **Für andere Klasse übernehmen …** › Klasse › Stunde › Material steht dort auch (AK-7)
- [ ] [beide] Material › „Weitere Aktionen“ › **In die nächste Stunde** › steht in der nächsten Stunde der Klasse,
      nicht mehr hier (AK-8)
- [ ] [beide] Schalter **Ausfall** › Stunde „Entfällt“; **Material weiterreichen** (AK-15)
- [ ] [beide] **Vertretungsstunde** (+) › Datum, Stunde, `6c`, Mathe › **Anlegen** › nur an diesem Tag sichtbar (AK-16)
- [ ] [beide] Unterrichtsfreie Tage in der Woche › Fläche mit Feriennamen statt Karten (AK-113)

## 4. Heute und Stundenbühne

- [ ] [iPad] Heute › laufende Stunde vorgewählt, Zeitstrahl oben, „noch N Min.“, Materialien als Vorschaubilder;
      Leiste unten zeigt alle Knöpfe, kein Wort bricht um (iPad quer, AK-115)
- [ ] [iPad] Vorheriger/Nächster Tag/Heute; Seitenleisten-Knopf öffnet die Liste
- [ ] [Mac] Heute › Übersicht mit „Jetzt“, „Als Nächstes“, „Noch offen“, „Bald“ (AK-110)
- [ ] [Mac] **Stunde anklicken – mit und ohne Material** › Stundenbühne öffnet, **kein Absturz** (Fehler aus v0.1.2)
- [ ] [Mac] Stundenbühne › zweites Material anklicken › öffnet; „Danach: …“ steht da (AK-111); Zurück-Knopf
- [ ] [Mac] **Stundenbühne › PDF anklicken** › Anzeige erscheint, Blättern, Lösung und Hilfe sind da (Fehler bis v0.1.10)
- [ ] [Mac] Stundenbühne › nicht verfügbares Material anklicken › Meldung erscheint; Rechtsklick › Lösung hinzufügen, Neu verknüpfen
- [ ] [beide] Kachel gedrückt halten / Rechtsklick › In die nächste Stunde, Zuordnen …, Neu verknüpfen,
      In PowerPoint öffnen
- [ ] [iPad] Heute › Leiste **Tafel** › Tafel der gewählten Stunde öffnet als Vollbild › Strich › **Fertig** › Kachel „Tafel“
      zeigt das Tafelbild und die Zahl der Seiten (AK-181)
- [ ] [iPad] Stundenbühne › **Material hinzufügen** › einmal aus Dateien, einmal aus OneDrive › Kachel
      steht bei der Stunde und unter „Vorbereiten“ (AK-182)
- [ ] [beide] Kachel › **Lösung hinzufügen** › Datei über die Dateiauswahl wählen › Lösung ist da (Dateiauswahl geändert 2026-12-31)
- [ ] [beide] Menü „…“ in der Bühne (iPad) bzw. Bühnenspalte (Mac) › **Ausfall markieren** / **aufheben**
- [ ] [beide] „Material ohne Stunde“ (nach Ferien-/Ausfalländerung) › **Zuordnen …** › Stunde wählen
- [ ] [beide] Heute zeigt Leistungsnachweise aus dem Jahresplan an der passenden Stunde (AK-51)

## 5. Anzeige: PDF und Präsentation

- [ ] [beide] PDF-Kachel antippen › öffnet im Betrachter (iPad Vollbild, Mac als Blatt); Seite x von y, blättern
- [ ] [Mac] Leertaste/→ vor, ← zurück, Esc schließt
- [ ] [iPad] Mit dem Stift auf Seite 1 schreiben › **Fertig** › erneut öffnen › **Notiz ist noch da** (AK-13)
- [ ] [iPad] Auf Seite 2 schreiben, zu Seite 1 und zurück blättern, weiterschreiben › schließen, öffnen ›
      beide Striche da
- [ ] [iPad] Neben dem PDF liegt der Ordner `<Name>.frontstage-notizen`; Original unverändert (AK-13)
- [ ] [iPad] Material für andere Klasse übernommen › dort **ohne** die Notiz (AK-22)
- [ ] [beide] **Lösung hinzufügen …** › Vorschlag „… – Lösung.pdf“ › Kachel „mit Lösung“; Blatt und Lösung
      nebeneinander, **Seiten koppeln** an/aus wirkt (AK-69)
- [ ] [iPad] `.pptx` antippen (bei Microsoft angemeldet) › Folien in der App, ausgeblendete Folien fehlen (AK-80)
- [ ] [iPad] Auf Folie 2 schreiben, zu Folie 3 und **zurück zu Folie 2**, weiterschreiben › schließen › öffnen ›
      **alle Striche da** (Fehler aus v0.1.2: Striche gingen auf wieder gezeigten Folien verloren)
- [ ] [iPad] **Notizen** › **Diese Folie in die Präsentation übernehmen …** › bestätigen › in PowerPoint am Mac
      sind die Striche an derselben Stelle, rot, auswählbar; kein Reparaturdialog (AK-82)
- [ ] [iPad] **Sprechernotizen zeigen** › Notiz neben der Folie, nie auf dem Zweitbildschirm (AK-83)
- [ ] [iPad] Flugmodus › Präsentation öffnen › letzte Fassung mit „Stand von …“ (AK-80)
- [ ] [beide] Material des Tages einmal mit Netz geöffnet › Flugmodus › öffnet in unter 3 s (AK-17, AK-101)

## 6. Zweitbildschirm und Klassenbildschirm

Ohne Bildschirm nur die ersten zwei Punkte prüfen.

- [ ] [iPad] Smartboard-Leiste › **So verbinden** › Anleitung nennt AirPlay-Schritte und Kabel (AK-35)
- [ ] [Mac] Stundenbühne › Bühnenspalte zeigt „Kein Bildschirm verbunden“ › **So verbinden** › Mac-Anleitung
- [ ] [iPad] Apple TV per Bildschirmsynchronisierung verbinden › ohne weiteren Handgriff: Regieansicht, oben eine
      Zeile zur Stunde, darunter groß das Bild der Klasse, dann vier Tasten und eine Zeile mit Timer, Sitzplan und
      Arbeitsform; keine Bereichsleiste; Apple TV zeigt Klassenbildschirm (AK-116)
- [ ] [iPad] Regieansicht › **Material** › Liste über der Taste › Datei öffnen, Material hinzufügen (AK-182)
- [ ] [iPad] **Tafel** › **Material** › **Klasse** › **Dunkel**, dazwischen je einen Strich › das Bild springt nie, das
      Apple TV zeigt dasselbe, alle Striche sind später noch da; auch quer und hochkant (AK-190)
- [ ] [iPad] Schreiben mit vier Farben, Marker, Radierer, **Zurück**, „…“ (Palette des Systems); Doppeltipp am Stift
      wechselt wie in den Einstellungen; Handballen und Finger schreiben nicht mit (AK-191)
- [ ] [iPad] Tafel offen: Gong abwarten, Kabel ziehen, wieder anstecken › Tafel und Striche bleiben (AK-192)
- [ ] [iPad] **Heute** oben links › andere Bereiche › **Regieansicht** führt zurück (AK-193)
- [ ] [iPad] Schreibfläche am 11" groß genug? (UI-52)
- [ ] [iPad] Ohne Bildschirm: Tafel und PDF öffnen als Vollbild ohne Leisten (AK-188)
- [ ] [iPad] Ohne Kauf (nicht in TestFlight, dort ist alles frei) › kleine Schlösser, Tipp öffnet das Angebot (AK-189)
- [ ] [iPad] Regieansicht quer, hochkant und mit größter Schrift › jede Funktion mit einem Tipp erreichbar, nichts
      abgeschnitten (AK-186)
- [ ] [iPad] **App-Wechsel:** zu Safari und zurück, dann Kontrollzentrum auf und zu › am Apple TV nie „Heute“ oder das
      Vorschaubild; iPad danach sofort bedienbar; mit offener PDF wiederholen (AK-187)
- [ ] [beide] Klassenbildschirm zeigt Klasse, Fach, Uhrzeit, Stundenende, Thema, Bereitlegen – keine Dateinamen,
      keine anderen Klassen (AK-24, AK-25)
- [ ] [beide] Knöpfe nacheinander **Klasse**, **Material**, **Tafel**, **Dunkel** › Zweitbildschirm wechselt;
      Vorschaubild zeigt jedes Mal dasselbe (AK-29, AK-117)
- [ ] [iPad] Regieansicht › Material antippen › öffnet im Bild › mit dem Stift schreiben › **Strich erscheint sofort am
      Apple TV** (Fehler aus v0.1.2) › **Klasse** › wieder Klassenbildschirm (AK-118)
- [ ] [iPad] Dasselbe mit einer `.pptx` (Strich am Apple TV)
- [ ] [beide] **Dunkel** › schwarz › erneut › dieselbe Seite wieder da (AK-28)
- [ ] [beide] Lösung ist **nie** auf dem Zweitbildschirm zu sehen (AK-69)
- [ ] [iPad] Statt Zweitbildschirm spiegeln › Lösung und Sprechernotizen ausgeblendet mit Warnung,
      **Trotzdem zeigen** möglich
- [ ] [Mac] Gespiegelt › Bühne meldet „Bildschirm wird gespiegelt“ › „Als separaten Bildschirm verwenden“ ›
      Apple TV zeigt Klassenbildschirm (AK-119)
- [ ] [beide] Bildschirm trennen › „nicht verbunden“; iPad zurück zur Stundenbühne (AK-116, AK-117)
- [ ] [beide] Kabel statt AirPlay › verhält sich gleich (AK-35)
- [ ] [beide] **Timer** 5 Minuten › **Starten** › **Anhalten** › **Weiter** › **Beenden**; Restzeit bleibt bei
      PDF/Tafel sichtbar; Ablauf gibt Signal (AK-26)
- [ ] [iPad] Timer läuft › **+1 Min.** › beide Bildschirme springen hoch; nach dem Ablauf startet **+1 Min.** neu (AK-183)
- [ ] [beide] Timer, Klasse und Arbeitsform am Beamer aus der letzten Reihe lesbar (AK-185)
- [ ] [iPad] Arbeitsform in der Pause wählen › steht am Klassenbildschirm (AK-184)
- [ ] [beide] Arbeitsform **Partnerarbeit** › Symbol und Wort am Klassenbildschirm; **Keine** › weg (AK-27)
- [ ] [beide] Ohne Kauf: Klasse, Tafel, Timer › Kaufangebot statt Funktion; PDF am Zweitbildschirm geht (AK-40)

## 7. Tafel

- [ ] [beide] **Tafel** in Leiste/Bühnenspalte › öffnet (iPad als Vollbild, in der Regieansicht im Bild; Mac als Blatt)
- [ ] [iPad] Im Vollbild Seitenleiste ausblenden › Tafel wird größer; Blättern und **Seite hinzufügen** gehen weiter; nach erneutem
      Öffnen noch ausgeblendet
- [ ] [iPad] Mit dem Stift schreiben, einen Strich radieren › Zweitbildschirm zeigt die Seite ohne Bedienelemente
      (AK-30)
- [ ] [iPad] **Seite hinzufügen** › Kariert › zurückblättern › Seite 1 unverändert (AK-31)
- [ ] [iPad] **Hintergrund der Seite** wechseln
- [ ] [iPad] **Vorlage** › Material der Stunde › Ausschnitt ziehen › **Übernehmen** › neue Seite mit Ausschnitt
      als Hintergrund, beschreibbar (AK-38)
- [ ] [iPad] **Kamera** › Heft darunter › **Standbild** › darauf schreiben › nach Neustart noch da (AK-37)
- [ ] [iPad] **Abdecken** › Abdeckung schrittweise ziehen › Zweitbildschirm zeigt nur den freien Teil (AK-39)
- [ ] [beide] App beenden, Tafel der Stunde wieder öffnen › beide Seiten da (AK-32)
- [ ] [beide] **Letztes Tafelbild** › Tafelbild der gleichen Klasse und des gleichen Fachs (AK-33)
- [ ] [beide] **Als PDF sichern** › iPad zeigt „Wird vorbereitet …“ ohne Einfrieren, dann Teilen; PDF hat alle
      Seiten (AK-34)
- [ ] [beide] **Tafelbild löschen** › Rückfrage › Tafel leer

## 8. Sitzplan (AK-88–90, AK-93, AK-121, AK-122, AK-124)

- [ ] [beide] Sitzpläne › `8b` › **Neuer Sitzplan** › Aufbau anlegen, einen Platz ausschalten
- [ ] [beide] Sitzregeln: „Vorne“, „Nicht nebeneinander“ › **Erzeugen** › Regeln eingehalten; erneut **Erzeugen** ›
      anderer Plan
- [ ] [beide] Zu viele „Vorne“ › Meldung, alter Plan bleibt (AK-89)
- [ ] [beide] Zwei Personen tauschen › verletzte Regel wird angezeigt; **Festhalten** › neuer Plan behält den Platz
- [ ] [beide] **Als aktuellen Sitzplan nutzen** › in der Stunde der 8b **Sitzplan** › Namen an Plätzen, keine
      Regeln, kein Geschlecht
- [ ] [beide] Ohne Stunde: Sitzpläne › `8b` › **Sitzplan ansehen** › dasselbe Blatt wie in der Stunde; bei einer Klasse
      ohne Personen fehlt der Knopf (AK-124)
- [ ] [beide] **Sicht der Klasse** › um 180° gedreht; **Am Smartboard zeigen** › Dialog nennt Klasse und Plan; **Abbrechen** › nichts ändert sich; erneut, **Zeigen** › Zweitbildschirm zeigt nur Namen; über Leiste bzw. Stundenbühne erneut wählen › fragt wieder (AK-123)
- [ ] [beide] Sitzplan offen › Rückmeldung bietet kein Fensterfoto an
- [ ] [beide] Sitzplan › Aufbau › **Vorlage …** › U-Form › **Übernehmen** › U mit Doppeltischen, Seiten senkrecht
      (AK-121)
- [ ] [beide] **Erzeugen** mit Regel „nicht nebeneinander“ › an der Seite des U eingehalten (AK-121)
- [ ] [beide] Sitzplan › **Drucken …** › Vorschau mit Tafel, Namen, Tischen; Sicht der Klasse umschaltbar (AK-122);
      [iPad] der Dialog erscheint, [Mac] die Vorschau ist nicht leer
- [ ] [beide] Tischflächen und Trennlinien in Hell und Dunkel gut zu erkennen; belegte Plätze im Aufbau abgedunkelt (Q-71)

## 9. Jahresplan und Notenschlüssel

- [ ] [beide] Ohne Schuljahr › Hinweis mit **Schuljahr einrichten**
- [ ] [beide] **Neuer Jahresplan** › Englisch, Jahrgang 8 › **Anlegen** › Wochen ohne Ferienwochen, beide Halbjahre
      (AK-45, AK-46)
- [ ] [beide] Woche öffnen › Thema, Notizen, **Leistungsnachweis hinzufügen** (Klassenarbeit mit Tag, Test ohne Tag)
      › **Fertig** › steht in der Woche; nach Neustart und auf dem anderen Gerät da (AK-45, AK-47)
- [ ] [Mac] Woche öffnen › Bearbeiten geht (Mac-Variante bisher nicht geprüft)
- [ ] [beide] Ferien nachträglich ändern › Einträge unter „nicht zugeordnet“ › **Zuweisen** (AK-47)
- [ ] [beide] **Frühere Jahre** › Liste neuestes zuerst, nur gleiches Fach und Jahrgang, nicht bearbeitbar (AK-48)
- [ ] [beide] **Vorjahresplan übernehmen** › Rückfrage › Themen in gleichen Wochen, vorhandene bleiben (AK-49)
- [ ] [beide] Vorbereiten › Stunde der 8a › Themenvorschlag aus dem Jahresplan › antippen › Thema gesetzt (AK-50)
- [ ] [beide] **Notenschlüssel-Rechner** › IHK, 40 Punkte, Schritt 0,5 › Note 1 ab 37, 2 ab 32,5 … (AK-85)
- [ ] [beide] Notenformat Kommanoten/Zwischennoten/Tendenzen umschalten (AK-87)
- [ ] [beide] Notenspiegel eintragen › Durchschnitt stimmt › schließen, öffnen › **leer**, nichts gespeichert (AK-86)
- [ ] [beide] **Teilen** › Teilen-Dialog öffnet

## 10. Arbeitszeit

- [ ] [beide] Arbeitszeit › Tätigkeit „Korrektur“ starten › Klasse wählen › läuft; am anderen Gerät nach Abgleich
      dieselbe Beginnzeit (AK-70)
- [ ] [beide] **Wechseln zu** › Vor- und Nachbereitung › vorige endet zur Wechselzeit; **Stoppen**
- [ ] [beide] **Nachtragen** (+) › gestern 20:00, 1 h 30 min › **Sichern** › Tagessumme stimmt; Ende vor Beginn
      lässt sich nicht sichern (AK-72)
- [ ] [beide] **Einträge** › Eintrag öffnen, ändern; [iPad] wischen löschen › **Rückgängig**; [Mac] Entf › ⌘Z (AK-79)
- [ ] [beide] Auswertung Woche/Monat/Schuljahr › Verlauf, Wofür, Wann, Für wen (AK-73–75)
- [ ] [iPad] **Als CSV teilen** › „Wird vorbereitet …“ sofort sichtbar, **App friert nicht ein**, dann Teilen-Dialog
      (Fehler aus v0.1.2)
- [ ] [beide] CSV in Numbers öffnen › Kopfzeile Datum;Beginn;Ende;…, Umlaute korrekt, „2,00“ (AK-76)
- [ ] [beide] **Einstellungen** › Wochensoll, freie Arbeitstage, Unterricht aus Stundenplan zählen
- [ ] [Mac] Menü Arbeitszeit › Starten › Korrektur; ⌥⌘. stoppt; ⌥⌘N öffnet Nachtragen; Stoppen ohne laufende
      Erfassung ausgegraut (AK-78)
- [ ] [Mac] Menüleisten-Uhr zeigt Dauer; in laufender Stunde „9c · 23 Min.“ › **Stunde zeigen** öffnet die Bühne (AK-114)
- [ ] [beide] Widget „Arbeitszeit“ › Starten/Stoppen ohne die App zu öffnen (iPad); [iPad] Live-Aktivität auf dem
      Sperrbildschirm (AK-77)
- [ ] [iPad] Siri „Arbeitszeit heute“ › nennt Minuten
- [ ] iPhone, iPad und Mac offen › am iPhone starten, am Mac **Ändern …** (Beginn, Klasse), am iPad **Stoppen** › jeweils
      nach höchstens 10 Sekunden überall da, genau ein Eintrag (AK-145)
- [ ] iPad gesperrt, Widget sichtbar › am iPhone starten und stoppen › Widget zieht nach; notieren, wie lange es dauert
      (AK-146)

- [ ] iPad und iPhone › Korrektur läuft › am iPad **Pausieren** › Uhr steht auf beiden, „Pausiert seit …“ › am iPhone
      **Fortsetzen** › zählt ab dem alten Stand weiter › **Einträge** zeigt zwei Teile und die Pause dazwischen (AK-156)
- [ ] [iPhone] Live-Aktivität und kleines Widget › pausieren, fortsetzen, stoppen; Knöpfe lesbar und treffbar (AK-157)
- [ ] [Mac] ⌥⌘P pausiert und setzt fort; Menüleiste zeigt in der Pause das Pausensymbol; ⌘K bietet beides an
- [ ] [iPad] Siri „Arbeitszeit pausieren in Frontstage“ und „Arbeitszeit fortsetzen in Frontstage“

## 11. Hilfe und Rückmeldung

- [ ] [beide] „?“ in Heute, Vorbereiten, Jahresplan, Einrichten › jeweils passender Artikel (AK-56)
- [ ] [Mac] Menü Hilfe › Frontstage-Hilfe (⌘?) › Suche „AirPlay“, „ferien“, „xyz“ › passende Treffer bzw.
      „Keine Treffer“ (AK-57)
- [ ] [beide] Flugmodus › Hilfe öffnet ohne Netz (AK-55)
- [ ] [beide] Frische Installation › Kurz-Tipp erscheint einmal; **Kurz-Tipps erneut zeigen** › nach Neustart wieder;
      **Kurz-Tipps zeigen** aus › keiner (AK-60)
- [ ] [beide] **Rückmeldung geben** › Hinweis, Text › App beenden › Entwurf noch da (AK-58)
- [ ] [beide] **Beilegen** (Fensterfoto) › **Schwärzen** und Pfeil zeichnen › höchstens 5 Bilder (AK-59)
- [ ] [beide] Erstes Senden › Einwilligung mit **Datenschutz**-Link › **Zustimmen und senden** › „Danke! …“ mit
      Kennung; Rückmeldung erscheint auf der Verwaltungsseite
- [ ] [beide] Flugmodus › Senden › Entwurf bleibt, **Erneut versuchen** und **Per Mail senden** angeboten

## 12. Abgleich zwischen den Geräten

- [ ] Am Mac Stundenplan-Eintrag und Material anlegen › am iPad nach kurzer Zeit da (AK-4, AK-43)
- [ ] Am iPad Stiftnotiz auf PDF › am Mac sichtbar
- [ ] Klassenliste, Sitzplan, Jahresplan, Erscheinungsbild am einen Gerät ändern › am anderen da
- [ ] Beide Geräte offline ändern, dann online › nichts doppelt, nichts verloren (AK-71)

### Sitzpläne und Formulare (UI-38, UI-39)

- [ ] [beide] Sitzpläne › jede Klasse ist eine Kachel, mit Sitzplan zeigt sie ihn verkleinert **ohne Namen** (AK-148)
- [ ] [beide] Klasse öffnen › Sitzplan steht oben, ohne Scrollen sichtbar; Namen mehrspaltig darunter; iPad quer, hochkant
      und in Split View, Mac schmal und breit (AK-148)
- [ ] [beide] „…“ in der Zeile einer Person › **Löschen** › Rückfrage; „…“ am Sitzplan › **Löschen** › Rückfrage
- [ ] [Mac] Einrichten und alle Unterseiten › gruppierte Zeilen in mittiger Spalte, nichts abgeschnitten, keine weißen Balken
- [ ] [Mac] Jahresplan › Woche öffnen › Thema, mehrzeilige Notizen, Leistungsnachweis mit Notenschlüssel (AK-149)

## 13. Abschluss

- [ ] Keine Absturzberichte in TestFlight für diesen Build
- [ ] Alle ❌ als Issue angelegt oder im Release-PR genannt
- [ ] Entscheidung: Build an Tester geben ☐ ja ☐ nein

---

Nicht in dieser Liste, weil nicht von Hand am Gerät prüfbar: Schulmanager-Import (abgeschaltet, ADR-0016),
Rückmeldedienst-Server (AK-61–63, `uv run pytest` in `server/`), Startseite (AK-64, AK-65), Netzwerkmitschnitt
(AK-18) und Schlüsselbund-Prüfung (AK-20).

## 14. iPhone (nur Arbeitszeit, AK-127 bis AK-130)

- [ ] [iPhone] Erster Start › drei Bereiche: Heute, Auswertung, Einrichten; ohne Stundenplan führt **Datenort wählen** nach
      Einrichten
- [ ] [iPhone] Einrichten › Datenort › OneDrive koppeln (QR-Code vom iPad mit der Kamera) › Stundenplan erscheint; am iPad
      und Mac sind Material, Klassenlisten und Sitzpläne **unverändert** da
- [ ] [iPhone] Neu installiert, mit Microsoft Authenticator › Datenort OneDrive › Microsoft fragt genau **einmal**, kein
      Fehler (AK-147)
- [ ] [iPhone] Nach dem Unterricht › das Band zeigt Unterricht und gestrichelte Lücken › Vorschlag antippen › Lücke füllt
      sich, die Arbeitszeit wächst, die nächste Lücke ist dran › Eintrag steht nach dem Abgleich am iPad › **Rückgängig**
      nimmt ihn zurück › **Frei** schließt eine Lücke
- [ ] [iPhone] Wochenleiste › Tag mit Ring wählen › dessen Lücken erscheinen; Eintrag im Band antippen › Blatt zum Ändern
- [ ] [iPhone] Uhr-Leiste über den Tabs › Start im Menü › Dauer läuft in allen drei Bereichen › Tipp auf den Text öffnet das
      Blatt mit Klasse, Fach und allen Tätigkeiten › Stopp
- [ ] [iPhone] **Neuer Stapel** 8b, 5 Hefte › **Korrektur starten** › **Heft fertig** in der App, auf dem Sperrbildschirm und
      in der Dynamic Island › Stand stimmt überall, Restzeit erscheint
- [ ] [iPhone] Kontrollzentrum › Steuerelement „Arbeitszeit“ hinzufügen › bei geschlossener App ein- und ausschalten ›
      Erfassung startet und stoppt, die App geht nicht auf; dasselbe über die Aktionstaste
- [ ] [iPhone] Einrichten › **Abends erinnern** › Uhrzeit in wenigen Minuten, Lücke offen › Mitteilung ohne Klasse und
      Tätigkeit; Lücken geschlossen › keine Mitteilung
- [ ] [iPhone] Größte Schrift (Bedienungshilfen) › nichts abgeschnitten in Heute
- [ ] [iPhone] Bildschirm per AirPlay spiegeln › notieren, was der Fernseher zeigt (Spiegelbild oder Klassenbildschirm)
- [ ] [iPhone] Heute › nach rechts und links wischen, auch über einer Kachel beginnend › Tag und Wochenleiste wechseln
      gemeinsam, keine Lücke wird beantwortet; Auswertung › wischen blättert den Zeitraum; Einträge › vom linken Rand
      zurückwischen (AK-144)

## 15. Schnellzugriff und direktes Speichern (nur iPad, AK-131 bis AK-143)

- [ ] [iPad] In laufender Stunde, Bereich Sitzpläne › Lupe › erstes Material › öffnet in der Anzeige › **Fertig** › Heute
      zeigt diese Stunde (AK-131)
- [ ] [iPad] Schnellzugriff › „…“ an einem Material › **Anheften** › App neu starten › steht unter Angeheftet (AK-132);
      **In die laufende Stunde legen** › öffnet dort (AK-133)
- [ ] [iPad] Mit Tastatur ⌘K › Schreibmarke im Suchfeld › „8b eng“ › nur Treffer der 8b in Englisch (AK-134)
- [ ] [iPad] Vorbereiten und Jahresplan quer öffnen › passende Stunde bzw. passender Plan gewählt, Wochenleiste und
      Uhrzeiten vollständig lesbar (AK-135); Bühne › **Letzte Stunde** öffnet das damalige Material (AK-136)
- [ ] [iPad] **Kopie** einer Präsentation, am Mac geschlossen › auf Folie 2 schreiben › **Fertig** › **Direkt speichern** ›
      Heute meldet „gespeichert“ › in PowerPoint stehen die Striche an derselben Stelle, genau einmal (AK-140)
- [ ] [iPad] Dasselbe im Flugmodus, App beenden, Netz an, App öffnen › speichert von selbst, nichts doppelt (AK-141)
- [ ] [iPad] Schreiben, iPad sperren ohne **Fertig** › nach einer Minute am Mac prüfen; danach weiterschreiben (AK-142)
- [ ] [iPad] Einrichten › direktes Speichern aus › Striche bleiben in der Stunde wie bisher

## 16. Mac: Schnellzugriff und neue Übersicht (AK-150 bis AK-153)

- [ ] [Mac] Jahresplan, laufende Stunde mit Material › ⌘K › ↩ › Material öffnet sich › **Fertig** › Bühne dieser Stunde (AK-150)
- [ ] [Mac] ⌘K › „8b“ tippen › ↓ und ↑ wandern durch die Zeilen, die Schreibmarke bleibt › ↩ öffnet › Esc und Klick daneben
      schließen
- [ ] [Mac] ⌘K › „arbeitszeit“ › Tätigkeit wählen › Uhr läuft; wieder ⌘K › stoppen (AK-151)
- [ ] [Mac] Zwei Fenster › ⌘K wirkt nur im vorderen; mit offener Anzeige geschieht nichts (AK-152)
- [ ] [Mac] VoiceOver an › ⌘K › ↓ sagt die gewählte Zeile an
- [ ] [Mac] Kleinstes und sehr breites Fenster › Übersicht, Bühne, Arbeitszeit ohne Abgeschnittenes (AK-153)

## 17. Videos (AK-162 bis AK-165, AK-237 bis AK-239)

- [ ] [iPad] Smartboard verbunden › MP4 öffnen › läuft erst nach **Abspielen**, Smartboard nur das Bild, flüssig, Ton im Raum › „Dunkel“ ›
      Ton weg (AK-162)
- [ ] [iPad] Dasselbe mit einem großen Video (4K, vom iPhone hochkant) › Bild am iPad läuft mit und steht aufrecht
- [ ] [iPad] MKV öffnen › Hinweis und Übergabe an eine andere App (AK-163)
- [ ] [iPad] Ausschnitt antippen › hält am Ende an › **Abspielen** beginnt vorn (AK-164)
- [ ] [Mac] Ausschnitte in Vorbereiten setzen › für die Parallelklasse übernehmen › am iPad vorhanden (AK-165)
- [ ] [Mac] Video am Beamer › Leertaste und Pfeiltasten; im Namensfeld eines Ausschnitts schreibt die Leertaste ein Leerzeichen
- [ ] [iPad] **Am echten Smartboard, zuerst:** Bildschirmsynchronisierung › Video öffnen › steht unter den Tasten das Apple TV, und kommt der Ton im Raum?
      Auf „iPad“ umstellen › Warnung › über das Zeichen zurück (AK-238)
- [ ] [iPad] Dasselbe mit Kabel (HDMI) und mit einem Bluetooth-Lautsprecher › Name stimmt, keine Warnung
- [ ] [Mac] Ton zwischen Mac und Beamer umstellen › Zeile folgt; stumm oder ohne Beamer keine Warnung (AK-239)
- [ ] [beide] Ausschnitte ziehen und über die Pfeile umsortieren › **Fertig** › Reihenfolge am anderen Gerät gleich (AK-237)

## 18. Start auf anderem Gerät melden (AK-166)

- [ ] [iPad] Arbeitszeit › Einstellungen › **Start auf anderem Gerät melden** an › Erlaubnis geben › iPad sperren › am iPhone starten ›
      Mitteilung kommt, Zeit bis dahin notieren › antippen › Anzeige auf dem Sperrbildschirm › am iPhone stoppen › Anzeige weg
- [ ] [iPhone] Dasselbe umgekehrt, am iPad gestartet

## 19. Verschlüsselung (AK-167 bis AK-172)

Zuerst v0.1.13 auf allen Geräten installieren. Vorher am besten mit Beispieldaten prüfen: Ohne Schlüssel und Code sind die Daten verloren.

- [ ] [iPad] Einrichten › **Daten verschlüsseln …** › Code drucken und teilen › eine Gruppe falsch, dann richtig abtippen › Bestand
      unverändert zu sehen (AK-167, AK-168)
- [ ] [iPad] Während der Umstellung die App beenden › neu öffnen › alles da (AK-172)
- [ ] [Mac] Gleiche Apple-ID mit iCloud-Schlüsselbund › Daten erscheinen von selbst; Zeit notieren
- [ ] [Mac] Ohne iCloud-Schlüsselbund › Eingabe statt der Bereiche › falscher, dann richtiger Code (AK-169)
- [ ] [iPhone] Mit dem iPad koppeln › Arbeitszeit da; Code über fünf Minuten alt › abgelaufen (AK-170)
- [ ] [Mac] OneDrive im Browser › `Apps/Frontstage` › Dateien nach einem Beispielnamen durchsuchen › kein Treffer (AK-171)
- [ ] [iPhone] Widget und Sperrbildschirm zeigen die laufende Uhr weiter
- [ ] [iPad] Bildschirm über AirPlay spiegeln › Code bleibt verborgen, bis man ihn ausdrücklich zeigt
- [ ] [iPad] Notizen in ein PDF schreiben › am Mac dieselben Notizen
- [ ] [iPad + Mac] Ein Gerät bleibt auf 0.1.12, das andere schaltet ein (nur mit Beispieldaten) › nach zehn Minuten fehlt auf keinem Gerät etwas

## 20. Verwaltung des Dienstes (AK-195 bis AK-198)

Im Browser auf `/admin`, nur mit erfundenen Daten, nach jeder Auslieferung mit Änderungen an der Verwaltung.

- [ ] QR-Code mit einer echten Authenticator-App scannen, einschalten, Wiederherstellungscodes sichern › abmelden › Anmelden verlangt den Code (AK-198).
      Entfällt, sobald es Konten gibt: dann Abschnitt 24
- [ ] „Musterschule“ mit Rechnungsempfänger und Lizenz anlegen › vorgeschlagenes Ende ist der nächste 31. Juli (AK-195)
- [ ] Schule sperren und entsperren › Zustand wechselt (AK-195)
- [ ] Lizenzende auf in 20 Tagen setzen › steht in der Übersicht (AK-197)
- [ ] Schule und Rechnungsempfänger wieder löschen › beide Listen sind leer

## 21. Rechnungen in der Verwaltung (AK-205 bis AK-213)

Nur in einem eigenen Testbetrieb mit leerer Datenbank (`server/README.md`, „Einrichten“), nie im echten Dienst: Eine ausgestellte Rechnung bleibt acht
Jahre und verbraucht eine Nummer. Nur erfundene Daten.

- [ ] Ohne `BACKUP_DIR` eine Rechnung ausstellen wollen › „Noch nicht möglich“ mit Grund; „Vorschau“ geht (AK-209)
- [ ] `BACKUP_DIR` setzen, neu starten › Einstellungen › Rechnungen › **Sicherung** zeigt die letzte Sicherung
- [ ] Absender eintragen › „Musterschule“ › **Rechnung erstellen** mit 40 Codes › Angebot über 316,00 € herunterladen › annehmen › Lizenz zeigt 40
      Codes (AK-205)
- [ ] Rechnung ausstellen › PDF öffnen: Nummer, Anschriften, Positionen und Steuerhinweis lesbar; XML lässt sich herunterladen
- [ ] An ein eigenes Postfach verschicken › E-Mail mit Anhängen kommt an › noch einmal verschicken verlangt ein Häkchen
- [ ] Teilzahlung, dann Rest eintragen › „bezahlt“
- [ ] Absender ändern › PDF der alten Rechnung zeigt weiter den alten (AK-206)
- [ ] Stornieren › Stornorechnung nennt die Rechnung, Betrag „zu erstatten“, Lizenz unverändert (AK-207)
- [ ] Danach „Auftrag ändern“ und speichern › steht weiter in „Zu erledigen“, die Auftragsseite nennt die gültigen Codes (AK-212)
- [ ] Zweite Schule: 5 Codes berechnen, 5 mit demselben Ende nachbestellen › 0,00 € (AK-208)
- [ ] **Herunterladen …** › ZIP mit allen Belegen öffnet, `sha256sum -c SHA256SUMS` ohne Fehler; Summe in `zahlungen.csv` gleich „Eingegangen“ (AK-213)
- [ ] „Umsatz außerhalb“ auf 20.000 € setzen › Hinweis in der Übersicht (AK-211)
- [ ] Am Telefon: Liste, Auftrag und Rechnung ohne seitliches Rollen

## 22. Vor der ersten echten Rechnung (einmalig)

Im echten Dienst, in dieser Reihenfolge. Ablauf und Aufbewahrung: [Verfahrensbeschreibung](verfahrensbeschreibung-rechnungen.md).

- [ ] Gewerbe und Steuerart mit dem Steuerberater geklärt (Q-116 im PRD) und die Antwort dort eingetragen
- [ ] **Vor der ersten Schule und vor** `BACKUP_DIR`: unter Einstellungen › Anfragen von Schulen › **Datenschutz-Text ansehen** den Text gelesen,
      besonders „Bestellung deiner Schule“ und „Sicherungen“ (Q-44). Das geht schon ohne `DATA_KEY` und ohne zweiten Faktor. Beide Abschnitte
      erscheinen ohne eigenen Schalter und **sofort öffentlich**: „Bestellung deiner Schule“, sobald die erste Schule gespeichert ist,
      „Sicherungen“, sobald `DATA_KEY` und `BACKUP_DIR` gesetzt sind. `DATA_KEY` allein ändert an der Seite nichts.
- [ ] `DATA_KEY` im Stack gesetzt und getrennt vom Server und von den Sicherungen verwahrt
- [ ] Zweiter Faktor oder eigenes Konto (Abschnitt 24) eingerichtet, Wiederherstellungscodes gesichert
- [ ] Ordner auf einem **zweiten Gerät** angelegt, in `server/deploy/docker-compose.yml` eingehängt, `BACKUP_DIR=/backup` gesetzt, neu bereitgestellt
      (`server/README.md`, „Sicherung“) › Einstellungen › Rechnungen › **Sicherung** zeigt eine frische. Ohne sie stellt der Dienst nichts aus.
- [ ] Rücksicherung einmal ausgeführt, in ein **leeres Probe-Volume**, nie in das echte. Datum: ________

      Die Zeilen sind aus `server/README.md` und `server/deploy/docker-compose.yml` abgeleitet und **noch nicht im echten Stack gelaufen**. Auf dem Server
      ausführen; der echte Dienst läuft dabei weiter. Pfad und Dateiname der Sicherung anpassen.

      ```
      # Geheimnisse ohne Spur im Verlauf der Shell eingeben (Werte wie im Stack)
      read -rs DATA_KEY && export DATA_KEY
      read -rs ADMIN_PASSWORD_HASH && export ADMIN_PASSWORD_HASH

      docker volume create frontstage-probe
      docker run --rm --tmpfs /tmp -e DATA_KEY \
        -v frontstage-probe:/data -v /mnt/nas/frontstage-backup:/backup:ro \
        frontstage-service:lokal \
        python -m frontstage_service.restore_backup /backup/frontstage-JJJJMMTT-HHMMSS.fsb /data

      # Zweiter Dienst nur für die Probe, nur auf diesem Rechner erreichbar, ohne Sicherung und E-Mail
      docker run --rm --name frontstage-probe --tmpfs /tmp -p 127.0.0.1:8001:8000 \
        -e DATA_KEY -e ADMIN_PASSWORD_HASH -e COOKIE_SECURE=false \
        -e APP_KEY="$(openssl rand -base64 48)" -e SESSION_SECRET="$(openssl rand -base64 48)" \
        -v frontstage-probe:/data frontstage-service:lokal
      ```

      › Der erste Lauf meldet „Sicherung zurückgespielt“, das ausgeschaltete Anfrageformular und die Nummernkreise › vom eigenen Rechner `ssh -L 8001:127.0.0.1:8001 <server>`, dann
      `http://localhost:8001/admin` öffnen, mit Passwort und Code aus der App anmelden, eine Schule ansehen › mit Strg+C beenden, dann aufräumen:

      ```
      docker volume rm frontstage-probe
      unset DATA_KEY ADMIN_PASSWORD_HASH
      ```
- [ ] E-Mail entschieden: entweder `SMTP_HOST`, `SMTP_FROM` und Anmeldung gesetzt **und** dem Dienst das Netz `egress` gegeben (`server/README.md`,
      „Rechnungen verschicken“), oder bewusst herunterladen und von Hand vermerken. Einen Versand an das eigene Postfach vorher im Testbetrieb mit
      denselben SMTP-Angaben prüfen; der echte Dienst verschickt nur echte Rechnungen.
- [ ] Absender, Steuerart, Preisstaffel und Zahlungsziel unter Einstellungen › Rechnungen eingetragen und gegengelesen
- [ ] Muster aus „Vorschau“ (trägt „Entwurf“, keine Nummer) und die Verfahrensbeschreibung dem Steuerberater gezeigt; Antwort: ________
- [ ] Empfänger geprüft: Anschrift, Leitweg-ID oder Bestellnummer, Zustimmung zur elektronischen Rechnung. Nach dem Ausstellen ist nichts davon zu ändern.

## 23. Anfragen von Schulen einschalten (AK-214 bis AK-220, AK-227 bis AK-229)

Im echten Dienst, nach dem Ausrollen. Für die Probe nur erfundene Daten (Musterschule, `example.com`).

**Achtung, zuerst lesen:** Abschnitte der Datenschutzseite werden von selbst öffentlich, auch bei ausgeschalteten Anfragen: „Bestellung deiner
Schule“ mit der ersten gespeicherten Schule, „Sicherungen“ mit `BACKUP_DIR`. Das Ausrollen und `DATA_KEY` allein ändern an der Seite nichts.

- [ ] Einstellungen › Anfragen von Schulen › **Datenschutz-Text ansehen** vollständig gelesen (Q-44), **bevor** die erste Schule angelegt, `BACKUP_DIR`
      gesetzt oder die Anfragen eingeschaltet werden. Der Verweis steht dort auch ohne `DATA_KEY` und ohne zweiten Faktor.
- [ ] `DATA_KEY` im Stack gesetzt und getrennt verwahrt (`server/README.md`, „Verschlüsselung der Rückmeldungen“)
- [ ] Zweiter Faktor oder eigenes Konto (Abschnitt 24) eingerichtet, Wiederherstellungscodes gesichert
- [ ] Häkchen setzen, **Anfragen einschalten** › `/schule/` zeigt oben den Knopf „Für deine Schule anfragen“, die Startseite den Link, `/datenschutz/` nennt die Anfrage
- [ ] Startseite, Abschnitt „Für dein ganzes Kollegium.“: Preis, Grenzen und Mindestbetrag stimmen mit Einstellungen › Rechnungen überein (AK-227)
- [ ] Startseite am Telefon und am Rechner (Safari), eine halbe Minute lesen und dabei scrollen › unten kommt die Karte „Frontstage für dein ganzes
      Kollegium?“; der Verweis führt zum Abschnitt; nach dem Kreuz kommt sie erst nach dem Neuladen wieder (AK-228)
- [ ] `werbung/flyer-schulen-a5.pdf` gedruckt, QR-Code gescannt › öffnet `/schule/` (AK-229). Erst jetzt verteilen.
- [ ] Über die öffentliche Adresse (durch den Tunnel), vom Telefon im Mobilfunk: eine Probeanfrage senden, auch mit Name und
      Anschrift des Rechnungsempfängers (sonst entsteht beim Annehmen keiner) › „Danke“-Seite › sie steht in der Übersicht und unter den Anfragen
- [ ] Begrenzung je Absender: vom selben Telefon noch drei neue Anfragen senden › die vierte insgesamt wird abgewiesen („Von deinem Anschluss …“);
      von einem anderen Anschluss (WLAN zu Hause) geht weiterhin eine. Wird der zweite Anschluss mit abgewiesen, stimmt `TRUSTED_PROXIES` nicht.
- [ ] Die Probeanfrage mit Rechnungsempfänger annehmen (**Schule anlegen**) › Schule und Rechnungsempfänger stimmen, die Anfrage ist weg
- [ ] Alle Proben wieder löschen: übrige Anfragen ablehnen; die Probeschule löschen, mit dem Häkchen für den Rechnungsempfänger; **ohne** Auftrag oder
      Rechnung anzulegen (eine Rechnung bliebe acht Jahre) › die Proben stehen weder in der Übersicht noch in den Listen
- [ ] **Anfragen ausschalten** und wieder einschalten › `/schule/anfrage/` antwortet dazwischen „Anfragen nehmen wir gerade nicht an“

Laufend: „Zu erledigen“ ansehen. Anfragen löscht der Dienst selbst; angenommene Schulen ohne Bestellung, übrige Rechnungsempfänger und Belege nach
Ablauf der Aufbewahrung löscht der Betreiber von Hand. Ebenso im **Postfach**: Mails zu Anfragen, aus denen keine Bestellung wurde, sechs Monate nach
dem letzten Kontakt löschen, auch aus „Gesendet“ und dem Papierkorb. Die Datenschutzseite sagt das zu, der Dienst kennt das Postfach nicht.

## 24. Konten und Rollen in der Verwaltung (AK-221 bis AK-226)

Im echten Dienst, nach dem Ausrollen. Das erste Konto lässt sich nicht zurücknehmen: Danach gilt das gemeinsame Passwort nicht mehr.

- [ ] Sicherung von heute vorhanden, `DATA_KEY` gesetzt und getrennt verwahrt
- [ ] Nach dem Ausrollen, noch ohne Konto: Das bisherige Passwort gilt weiter
- [ ] Einstellungen › erstes Konto anlegen, QR-Code mit einer echten Authenticator-App scannen, Wiederherstellungscodes sichern (AK-221)
- [ ] Abmelden › das alte Passwort allein geht nicht mehr › Anmelden mit E-Mail-Adresse, Passwort und Code geht (AK-222)
- [ ] Zweiten Inhaber einladen, damit sich niemand aussperrt
- [ ] Mitarbeit einladen (Probe mit `example.com`), den Link in einem anderen Browser über die öffentliche Adresse annehmen; ihn danach erneut öffnen
      › „Dieser Link gilt nicht“ (AK-224)
- [ ] Als Mitarbeit: keine Einstellungen, kein Löschen; `/admin/settings` direkt aufgerufen wird abgelehnt (AK-223)
- [ ] Als Inhaber die Probe sperren, während sie angemeldet ist › ihr nächster Klick führt zur Anmeldung (AK-225)
- [ ] Container neu starten › die eigene Anmeldung bleibt bestehen
- [ ] Notfallbefehl einmal ausprobieren (`server/README.md`, „Verwaltung: Konten“) und den Link nutzen; danach gilt nur das neue Telefon (AK-226)
- [ ] Das Zugriffslog des Containers enthält keinen Einladungslink
- [ ] In Cloudflare eine Begrenzung für `/admin/login` eingerichtet (`server/README.md`, „Verwaltung: Konten“); danach einmal normal anmelden
- [ ] Im Mobilfunk mit richtigem Passwort dreimal einen falschen Code eingeben › am angemeldeten Rechner erscheint „Jemand kennt vermutlich dein Passwort“ ›
      „Das war ich“ (AK-222). Erscheint nach sechs falschen Codes auch im WLAN eine Sperre, stimmt `TRUSTED_PROXIES` nicht
- [ ] Probekonto löschen

**Bevor jemand außerhalb des bisherigen Kreises ein Konto bekommt:** Datenschutzseite prüfen. Dort steht, dass Rückmeldungen nur „wir, die Entwickler von
Frontstage“ lesen. Außerdem klären, ob es eine Verpflichtung auf Vertraulichkeit braucht.

Laufend: Wer nicht mehr mitarbeitet, wird am selben Tag gesperrt. Zweimal im Jahr die Liste der Konten durchsehen.

## 25. Material vorladen (AK-230 bis AK-233)

- [ ] [beide] Einrichten › Ablage › **Material vorladen** steht auf „7 Tage“; der Stand wird „Alles geladen, geprüft um …“
- [ ] [iPad] Danach Flugmodus › PDF, Bild und Präsentation der nächsten 7 Tage öffnen in der Anzeige (AK-230)
- [ ] [beide] Ein PDF in OneDrive ändern › zur App zurückkehren › neue Version ohne weiteren Tipp, auch im Flugmodus (AK-231)
- [ ] [beide] App vorne lassen, Datei ändern › nach spätestens 15 Minuten ist die neue Version da
- [ ] [beide] Vorbereiten › übernächste Woche › **Woche vorladen** › der Stand zählt hoch (AK-232)
- [ ] [beide] Zeitraum auf 14 Tage › App beenden und öffnen › steht noch; anderes Gerät unverändert (AK-233)
- [ ] [beide] Dasselbe mit einer Datei aus einem **freigegebenen OneDrive-Ordner**: Lädt sie vor, und kommt eine geänderte Version an? Hier
      verlässt sich die App auf das, was die OneDrive-App dem System meldet; am Gerät noch nicht belegt

## 26. Links und Videos aus dem Internet (AK-234 bis AK-236)

- [x] **Vor der Auslieferung:** CloudKit-Schema nach Production übertragen (`CD_WebLinkRecord`, Schema V8), erledigt 2027-01-02
- [ ] **Mit der Auslieferung:** Anleitung auf der Website ergänzen (`server/guide/heute.html`: Link einfügen, Videolinks), Testhinweise, Store-Text
- [ ] [iPad] Link auf ein MP4 einfügen › Smartboard nur das Bild, Ausschnitt setzen und antippen (AK-235)
- [ ] [iPad] Dasselbe mit einem HLS-Stream (`.m3u8`) › Bildformat stimmt, Springen trifft die Stelle (AK-235)
- [ ] [Mac] YouTube-Link und Website einfügen › öffnen im Browser; am iPad dieselbe Reihenfolge (AK-234). In Fassungen mit dem YouTube-Player
      (Abschnitt 30) nur die Website
- [ ] [iPad] Flugmodus › Videolink öffnen › Hinweis auf die Verbindung, kein Browser von selbst (AK-236)
- [ ] [iPad] **Einfügen** übernimmt eine in Safari kopierte Adresse
- [ ] [iPad] Im Schulnetz ausprobieren, welche Anbieter gesperrt sind

## 27. Finder-Dateien und Vorbereitung verschieben (AK-240 bis AK-244)

- [ ] [Mac] Angemeldet, ohne Ordnerfreigabe: PDF aus dem OneDrive-Ordner im Finder auf eine Karte ziehen › kein Hinweis, Datei öffnet; am iPad auch (AK-240)
- [ ] [Mac] Dasselbe mit Umlauten im Ordnernamen, mit einer PowerPoint-Datei und mit einer Datei, die nur in der Cloud liegt (Wolkensymbol)
- [ ] [Mac] Mit dem **privaten** und mit dem **Schulkonto** je einmal. Wie der Ordner unter `~/Library/CloudStorage` heißt, ist nur aus Berichten bekannt
- [ ] [Mac] Ohne Netz und mit einer Datei außerhalb von OneDrive › wie bisher (AK-241)
- [ ] [Mac] **Karte ziehen:** startet der Ziehvorgang, und öffnet ein einfacher Klick weiter die Stunde? Auch Kontextmenü, Leertaste und Return prüfen. Ob ein
      Knopf sich am Mac ziehen lässt, hängt vom System ab
- [ ] [Mac] Di auf Do ziehen › Rückgängig im Hinweis, noch einmal, ⌘Z (AK-242); auf eine vorbereitete Stunde › Tausch; auf einen Ausfall › Hinweis (AK-243)
- [ ] [Mac] Material aus dem Regal und aus dem Finder lässt sich weiter auf Karten ziehen
- [ ] [beide] Stiftnotizen neben dem Dokument stehen nach Verschieben und Tausch an der richtigen Stunde, auch wenn dieselbe Datei an beiden hängt
- [ ] [iPad] Gedrückt halten › **Vorbereitung verschieben …** › Stunde der nächsten Woche (AK-244)
- [x] **Mit der Auslieferung:** Anleitung auf der Website (`server/guide/`) und Testhinweise ergänzen

## 28. Klassenliste als Tabelle (AK-250 bis AK-253)

- [x] **Mit der Auslieferung:** Anleitung auf der Website anpassen (`server/guide/sitzplan.html`: in der Tabelle eintragen, „Mehrere Namen …“), Testhinweise
- [ ] [beide] Leere Klasse › in die letzte Zeile tippen › fünf erfundene Namen, jeweils Return › der Fokus bleibt, am iPad klappt die Tastatur nicht weg (AK-250)
- [ ] [iPad] Dasselbe bei 20 Personen › die leere Zeile bleibt über der Tastatur
- [ ] [beide] Seite öffnen › nur Namen; **Geschlecht zeigen** › Spalte erscheint; Seite neu öffnen › wieder nur Namen
- [ ] [beide] Geschlecht bei zehn Personen hintereinander setzen › ein Tipp, kein Ruckeln (AK-251)
- [ ] [beide] Namen ändern, dann „Zurück“, ohne Return › gesichert; am Mac Esc › verworfen
- [ ] [Mac] Nur mit der Tastatur: Tab und Return durch die Namen, neue Person anlegen
- [ ] [iPad] Halbes und schmales Fenster, Hochformat, größte Schrift › Menü statt Segmente, nichts abgeschnitten
- [ ] [beide] Dieselbe Person auf zwei Geräten ändern (AK-252)
- [ ] [beide] Spiegeln › die Spalte „Geschlecht“ verschwindet, danach ist sie wieder da (AK-253)
- [ ] [beide] VoiceOver: Jede Zeile nennt Name und „Geschlecht von …“; nach Return „Hinzugefügt. 6 von 35 Personen.“
- [ ] [beide] Frisches Gerät › vor dem ersten Namen erscheint der Hinweis zum Datenschutz, danach steht der Fokus in der leeren Zeile

## 29. Zweiter Bildschirm am Mac (AK-254 bis AK-256)

- [x] **Mit der Auslieferung:** Anleitung auf der Website (`server/guide/smartboard.html`) und Testhinweise ergänzen
- [ ] [Mac] An der Dockingstation ohne Unterricht › Frontstage starten › der zweite Monitor bleibt frei, kein Aufblitzen (AK-254)
- [ ] [Mac] Darstellung › **Klassenbildschirm zeigen** (⇧⌘K) › erscheint; noch einmal › weg; auch bei geschlossenem Hauptfenster (AK-255)
- [ ] [Mac] Stundenbühne einer Stunde › „Zweiter Bildschirm ist frei“ › **Klassenbildschirm zeigen** › Bedienung mit Vorschaubild › **Klassenbildschirm ausblenden**
- [ ] [Mac] Echte Stunde: erscheint 15 Minuten vorher, bleibt in der Pause, geht 10 Minuten nach der letzten Stunde weg (AK-254)
- [ ] [Mac] PDF offen, Stunde überziehen › bleibt stehen (AK-255)
- [ ] [Mac] Einrichten › **Zweiter Bildschirm** › alle drei Möglichkeiten; Neustart (AK-256)
- [ ] [Mac] Ruhezustand und Aufwachen an der Dockingstation › Stand wie vorher nach Einstellung
- [ ] [Mac] Im Klassenraum per AirPlay und per Kabel › wie bisher ohne Handgriff (AK-117, AK-119)

## 30. YouTube-Player (AK-257 bis AK-266)

Nur für die erste Fassung mit dem Player. Sie geht zuerst allein an die Gruppe *Team*; an die externe Gruppe erst, wenn das Tor unten bestanden ist.

**Vor dem Tag**

- [ ] `YOUTUBE_API_KEY` ist im Environment `release` hinterlegt; im Lauf steht keine Warnung, dass er fehlt
- [ ] Ein voller Lauf von `ci.yml` ist grün, Bilder angesehen (UI-62, UI-63)
- [ ] Repository-Variable `TESTFLIGHT_DISTRIBUTE=false` gesetzt, mit dem Auftraggeber abgesprochen (`docs/release/README.md`, Abschnitt 6)
- [ ] Absatz „YouTube“ steht online auf der Datenschutzseite, beide Links gehen

**Abnahme am iPad mit Smartboard im Schulnetz und am Mac mit zweitem Bildschirm**

- [ ] **1.** [beide] Zuerst, davon hängt der Rest ab: YouTube-Link öffnen, erlauben, abspielen und **während einer Werbung** „Dunkel“, Tafel und Abstecken, dazwischen
      jeweils weiter abspielen › Ton jedes Mal sofort aus; danach dasselbe im laufenden Video. Anstecken › an derselben Stelle, angehalten; **Abspielen** geht weiter (AK-260)
- [ ] **2.** [beide] Erlaubnis zurücknehmen, Link neu öffnen › Frage nur am Gerät, mit drei Links (Datenschutz von Frontstage, Nutzungsbedingungen von YouTube,
      Datenschutz von Google), jeder öffnet die richtige Seite › **Erlauben** › **Abspielen** startet am Smartboard, kein Fehler 153 (AK-257, AK-258)
- [ ] **3.** [iPad] Zwei Ausschnitte nacheinander, den zweiten, während der erste läuft › Beginn und Ende stimmen; kommt erneut Werbung? (AK-259)
- [ ] **4.** [beide] Ton kommt am Smartboard, die Zeile zur Tonausgabe stimmt (AK-258)
- [ ] **5.** [iPad] Werbung: wie oft, wie lang, stört das fehlende „Überspringen“? (AK-264) Notiert: ________
- [ ] **6.** [iPad] Timer läuft › Restzeit unter dem Video, nichts davor (AK-262)
- [ ] **7.** [iPad] Keine Aufforderung „Melde dich an“ im Player. Kommt sie im Schulnetz, hilft ein dauerhafter Speicher; das ändert den Datenschutztext
- [ ] [beide] Zuerst „Dunkel“, dann ein YouTube-Video öffnen › nirgends eine schwarze Fläche ohne Ausweg (AK-261)
- [ ] [beide] Ohne Smartboard: Titelmenü und Menüs der Leiste öffnen, während das Video läuft › liegen sie lange über dem Player? (UI-62.6)
- [ ] [beide] Gelöschtes, privates, gesperrtes und Live-Video › je ein passender Satz und „In YouTube öffnen“; Smartboard ohne Fehlerbild (AK-263)
- [ ] [iPad] Im Schulnetz und, wenn es sperrt, mit der IT klären, welche Adressen fehlen. Sicher nötig: `youtube.com`, `youtube-nocookie.com`,
      `googleapis.com`; Bilder und Videodaten kommen vermutlich von weiteren Adressen. Gefunden: ________
- [ ] [beide] Blatt „Ausschnitte“ bei laufendem Video › Video dahinter hält an; am iPad mit Tastatur bleibt die Liste bedienbar (AK-265)
- [ ] [beide] Einrichten › YouTube › **Erlaubnis zurücknehmen** bei offenem Video im zweiten Fenster › die Frage steht wieder da (AK-257)
- [ ] [iPad] VoiceOver und große Schrift: Frage, Tasten und Fehlertexte; Tasten im Player sind erreichbar
- [ ] [iPad] Während das Video am Gerät läuft, zum Home-Bildschirm › Ton aus; dasselbe im Blatt „Ausschnitte“
- [ ] [Mac] Während das Video läuft: ⌘H › Ton aus, mit und ohne zweiten Bildschirm. Ohne zweiten Bildschirm das Fenster minimieren › Ton aus; ebenso im Blatt
      „Ausschnitte“. Mit zweitem Bildschirm minimieren › das Video läuft dort weiter (AK-260)
- [ ] [Mac] Erst mit der Fassung, die FR-11.11 enthält: außerhalb des Unterrichts, zweiter Bildschirm verbunden, die Frage zu YouTube oder „Dunkel“ steht an › die App
      darf den zweiten Bildschirm dabei freigeben, der Player hält dann an; „Klassenbildschirm zeigen“ holt ihn zurück

**Tor:** Punkte 1 bis 4 bestanden, und vor dem Verteilen an die externe Gruppe:

- [ ] Q-120 beantwortet (App-Datenschutz im App Store)
- [ ] Texte, die mit YouTube nicht mehr ganz stimmen, vom Auftraggeber freigegeben und geändert (Vorschlag jeweils nach dem Pfeil):
  - Datenschutzseite, „Videos aus dem Internet“: „Andere Links öffnet dein Browser.“ → „Links zu YouTube siehe unten, alle anderen öffnet dein Browser.“
  - Datenschutzseite, „Die App“: „keine Werbung und keine Dienste, die dein Verhalten auswerten“ → anfügen: „Ausnahme: der Player von YouTube, wenn du ihn erlaubst (siehe unten).“
  - Datenschutzseite, „Kurz gesagt“: „keine Werbung“ → „keine Werbung von uns“
  - Store-Text (`store-texte.md`): „keine Werbung, kein Tracking“ → „keine Werbung von uns“; „kein Tracking“ erst nach Q-120
  - Datenblatt für Schulen, Satz „Keine Werbung, keine Auswertung des Verhaltens …“ → „… durch uns“, Ausnahme YouTube nennen
  - Datenblatt für Schulen, Tabelle „Was das Gerät verlässt“ → neue Zeile „Videolink abspielen: IP-Adresse an den Anbieter; YouTube nur nach Erlaubnis, an Google“
  - Hilfeartikel „Wo deine Daten liegen“ (`help.privacy.body`) → neuer Satz „Spielst du YouTube ab, gehen Daten an Google; die App fragt vorher.“ (der Artikel hat schon 249 von 250 Wörtern, also an anderer Stelle kürzen)
  - Blatt „Ausschnitte“ (`video.clips.hint`) und derselbe Satz im Hilfeartikel „Videos und Links“ (`help.videos.body`): „Die Videodatei bleibt unverändert“ → „Das Video bleibt
    unverändert“, denn bei YouTube gibt es keine Datei
- [ ] Testhinweise, Anleitung auf der Website und Store-Text um YouTube ergänzt
- [ ] Verteilen nach `docs/release/README.md`, Abschnitt 6, Variable zurücksetzen
- [ ] Ergebnis in `docs/research/2027-01-02-youtube-regeln.md` und in die Sitzungsnotiz

Nicht bestanden: nicht verteilen, Ursache beheben. Spielt das Smartboard gar nicht ab, bleibt als Rückfall der Player am Gerät mit Bildschirmsynchronisierung; das ist
dann neu zu entscheiden.
