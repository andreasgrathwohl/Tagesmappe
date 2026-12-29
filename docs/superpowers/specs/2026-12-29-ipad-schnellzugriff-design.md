# iPad: Schnellzugriff, schneller bedienen, Striche direkt in PowerPoint

Auftrag von Andreas (2026-12-29): „Überarbeite das App Design und die Funktionalität der tablet App zusätzlich.
Schnellzugriff einführen und die App einfacher und schneller bedienbar machen. Stiftzeichnungen auf pptx direkt speichern
und nicht erst auf Button Anweisung.“

Ziel: im Unterricht mit einem Tipp zum Material, ohne Umweg über Listen; gezeichnet heißt gespeichert.
Anti-Ziele: zweiter Weg mit eigenem Zustand neben der Tagesansicht; beschädigte oder doppelt beschriebene
Präsentationen; Warten beim Schließen der Anzeige; mehr Knöpfe auf „Heute“.

Zweistufige Entscheidungen (umkehrbar) sind an uns delegiert. Das Zurückschreiben in Dateien ist one-way; dass es ohne
Knopf geschieht, hat Andreas selbst entschieden, die Einzelheiten unten sind delegiert.

## A · Striche direkt in die Präsentation (ADR-0026, FR-6.6, UI-20)

1. **Zeitpunkt:** beim Schließen der Anzeige und, wenn die App bei offener Anzeige länger als 5 Sekunden im Hintergrund
   ist. Solange die Folie offen ist, bleiben die Striche radierbar. Verworfen: nach jedem Strich (jeder Upload schreibt
   die ganze Datei, sperrt das Zeichnen für Sekunden und nimmt das Radieren).
2. **Nur beschriebene Folien:** Es zählen die Folien, auf denen seit dem Öffnen gezeichnet oder radiert wurde. Ältere
   Notizen auf anderen Folien bleiben in ihrer Stunde.
3. **Schließen wartet nicht.** Der Dienst `InkAutoSaver` arbeitet danach weiter. Offene Aufträge (Zuordnung +
   Folien-Kennungen) stehen ab dem ersten Strich in `UserDefaults` und überleben einen Abbruch der App. Nachgeholt wird
   beim Aktivwerden und wenn das Netz zurückkommt.
4. **Einmal fragen:** Beim ersten Schließen mit neuen Strichen fragt die Anzeige „Striche immer direkt speichern?“ mit den
   Folgen. „Direkt speichern“ holt zugleich die Berechtigung. Danach nie wieder; Schalter in Einrichten › Ablage.
5. **Nie doppelt:** Geht die Antwort auf den Upload verloren, würde ein neuer Versuch dieselben Striche noch einmal
   anfügen. Vor dem Anfügen prüft der Kern deshalb, ob genau dieser Freihand-Teil schon an der Folie hängt.
6. **Fehler:** Die Striche bleiben in der Stundennotiz. „Heute“ sagt in einer ruhigen Zeile, was fehlt; die Kachel zeigt
   „Striche noch nicht in PowerPoint“, bis es gelungen ist.
7. Übernehmen von Hand (Menü „Notizen“) bleibt; ist das direkte Speichern an, ohne Rückfrage.
8. Öffnet die Lehrkraft dieselbe Datei, während noch gespeichert wird, wartet die Anzeige höchstens 8 Sekunden, dann
   bricht sie das Speichern ab (der Auftrag bleibt).

## B · Schnellzugriff (FR-23, UI-34)

Eigener Eintrag am Ende der Leiste (`Tab(role: .search)`, Titel „Schnellzugriff“, Tastatur ⌘K). Nur am iPad; der
Mac hat Übersicht und Menüs und bleibt unverändert.

Ohne Suchtext, in dieser Reihenfolge; leere Abschnitte fehlen:
- **Jetzt / Als Nächstes:** laufende, sonst nächste stattfindende Stunde (heute, sonst der nächste Unterrichtstag) mit
  Klasse, Fach, Zeit, Thema; Knöpfe: erstes Material (betont), höchstens drei weitere, „Tafel“, „Stunde zeigen“.
- **Angeheftet** und **Zuletzt geöffnet** (je höchstens 8): Name, darunter Klasse und Tag. Kontextmenü „Anheften“ /
  „Nicht mehr anheften“ und „In die laufende Stunde legen“ (ordnet zu und öffnet).
- **Klassen:** eine Kachel je Klasse mit ihrer nächsten Stunde.
- **Schnell erledigt:** Arbeitszeit starten bzw. stoppen, Klassenbildschirm zeigen, Sitzpläne, Einrichten.

Mit Suchtext: Treffer aus Material (60 Tage zurück, 28 voraus), Stunden (heute bis 28 Tage voraus: Klasse, Fach, Thema)
und Bereichen. Jedes Wort muss am Anfang eines Wortes im Titel oder Untertitel vorkommen, ohne Rücksicht auf Groß-/
Kleinschreibung und Umlautpunkte; Titeltreffer vor Untertiteltreffern, bei Gleichstand der nähere Tag. Je Gruppe höchstens 8.

**Ein Weg:** Alles, was zu einer Stunde gehört, öffnet über „Heute“ (Tag und Stunde wählen, dann Material oder Tafel). Nach
„Fertig“ steht man in der Stunde. Verworfen: eigene Anzeige im Schnellzugriff (zweiter Gastgeber für Zweitbildschirm und
Zoom); schwebendes Blatt über jedem Bereich (stört sich mit offenen Blättern).

Angeheftet und Zuletzt liegen nur auf diesem Gerät (`UserDefaults`, nur Kennungen von Zuordnungen, keine Namen). Verworfen:
im Datenort (neue Schema-Version für eine Bequemlichkeit).

## C · Schneller im Bereich (UI-35)

- „Vorbereiten“ öffnet mit der laufenden, sonst nächsten Stunde der Woche statt „Wähle eine Stunde“; nach einem
  Wochenwechsel mit der ersten Stunde der neuen Woche. „Jahresplan“ öffnet den Plan zur laufenden oder nächsten Stunde
  (Fach und Jahrgang), sonst den ersten. Nur bei regulärer Breite; schmal öffnete die Auswahl das Detail ungefragt.
- Wochenspalte: 340 bis 440 pt breit, ideal 380; der Wochenwechsel (‹ Diese Woche ›) steht fest über der Liste statt im
  Überlauf der Werkzeugleiste. Passt „8b · Englisch“ und Uhrzeit nicht in eine Zeile, steht die Zeit darunter; nichts
  wird gekürzt.
- Stundenbühne: Die Fläche füllt die Höhe. Unter den Kacheln „Letzte Stunde“: Material der vorigen Stunde dieser Klasse in
  diesem Fach (höchstens 60 Tage zurück), ein Tipp öffnet es.

## D · Material wechseln, ohne zu schließen (UI-36)

Der Titel der Anzeige ist ein Menü mit allem Material der Stunde, das in der Anzeige öffnet. Der Wechsel sichert das
bisherige Material wie „Fertig“. Bei nur einem Material bleibt der Titel ein Titel, ebenso in der Regieansicht. Nur am iPad.
Beim Bauen geändert: „Tafel“ entfällt im Menü, die Smartboard-Leiste führt schon dorthin (Gründe in UI-36).

## Grenzen

Kein neues Schema, keine neue Abhängigkeit, keine Namen in Logs (ADR-0021). Bezeichner englisch, Kommentare deutsch,
Texte in `Localizable.xcstrings`. Reine Regeln (Suche, Auswahl) in `FrontstageCore` mit Tests unter Windows.
