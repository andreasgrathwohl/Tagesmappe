# Rückfluss Fix-Bereich „arbeitszeit“

## Verhaltensänderungen (Dokumente nachziehen)

- FR-20.3 / AK-73 / ARCHITECTURE (Arbeitszeit): Eine gemeinsame Startprüfung (`WorkTimeModel.startCheck`) gilt für Kurzbefehl, Siri, Widget, Adresse und Menü. „Unterricht“ wird abgelehnt, solange er aus dem Stundenplan zählt (Kurzbefehl mit Fehlertext, Adresse zeigt den Bereich). Delegiert: Ablehnen statt stillem Ignorieren.
- FR-20.7: Läuft die Tätigkeit schon, startet nichts neu; der Kurzbefehl sagt „… läuft schon“. Eine andere genannte Klasse ist weiterhin ein Wechsel. Delegiert; verworfen: jeden zweiten Start als Wechsel zu behandeln (zerlegt den Eintrag).
- UI-18: Der Bildschirm lädt beim Tageswechsel und beim Zurückkehren neu; wer den laufenden Zeitraum ansah, sieht den neuen, wer zurückgeblättert hat, bleibt dort.
- UI-18 (Eintragsliste): Tagessummen teilen Einträge über Mitternacht wie die Auswertung. Die Zeile bleibt beim Starttag; der Folgetag kann eine Überschrift mit Summe ohne Zeile haben. Delegiert; verworfen: Eintrag an beiden Tagen zeigen (doppelte Listenzeile, doppeltes Löschen).
- UI-18 (Verlauf): Die Soll-Linie kommt aus derselben Kern-Rechnung wie die Kacheln; bei Monat und Schuljahr ein Stück je Woche, angeschnittene Wochen anteilig. Delegiert.
- UI-18 („Wann“): Das Raster beginnt bei Arbeit vor 6 Uhr entsprechend früher.
- ADR-0018 / ARCHITECTURE (Widget): Der Schnappschuss wird am neuen Tag auch bei gleichem Inhalt neu geschrieben.
- FR-17.4 / RISK-11: Die Vorschau-Kachel zeigt Schwärzung und Zeichnung. Lässt sich ein Bild nicht vollständig zusammensetzen, sind Senden und Teilen gesperrt, mit Hinweis (vorher: Bild fiel still weg). Delegiert.
- FR-17.3 / FR-18 / ADR-0015 (Client-Seite): Wurde ein Entwurf nach einem Sendeversuch geändert, bekommt er eine neue `clientDraftId` (lokale Datei `attempt.json` neben dem Entwurf). Kosten: War der erste Versuch doch angekommen, liegen zwei Einträge beim Dienst. Vertrag unverändert. Delegiert; verworfen: Dienst überschreiben lassen (Vertragsänderung).
- ADR-0015 (Wiederholungen): 507 wird nicht wiederholt; `Retry-After` wird abgewartet, über 10 s gibt die App sofort auf. Delegiert.
- FR-17.3: Beim Hochladefehler kein zusätzlicher Hinweisdialog mehr, nur der Abschnitt im Formular (mit VoiceOver-Ansage). Ein vorhandener Entwurf ohne Thema übernimmt das Thema des neuen Aufrufs; die Art bleibt. Delegiert.
- FR-22.7: Die Vorgabe des Rückmeldekontexts sperrt das Fensterfoto wie `RootView`. Geräteangaben vor dem ersten Erscheinen der Wurzelansicht bleiben neutrale Vorgabewerte.
- UI-26 (Mac): Menü „Arbeitszeit“, „Rückmeldung senden“ und die Menüleisten-Uhr öffnen ein Hauptfenster, wenn keines sichtbar ist; das Hilfefenster zählt nicht und wird nie fotografiert.
- UI (Mac): Hilfe-, Rückmeldungs- und Einwilligungsblatt haben Mindestgrößen. Hilfe-Knopf am iPad mindestens 44 × 44 pt (Abschnittsüberschriften werden dadurch höher).
- ADR-0016: Eine abgeschaltete Quelle, die erst durch den Abgleich ankommt, wird bei der nächsten Abfrage auf „von Hand“ gestellt.
- UI-11: „Text zu lang“ in der Rückmeldung mit Warnsymbol statt nur roter Schrift.
- Hilfetexte (`help.*`): siehe `strings-changed.json` („Wähle“ statt „Tippe“, Vorbereiten am Mac als Wochenraster beschrieben).

## In anderen Bereichen nötig

- `Frontstage/App/RootView.swift`: Das Rückmeldeblatt hängt an `SupportCoordinator.shared` und öffnet sich in jedem Fenster (Mac-Parität 2, Nebenbefund).
- `Frontstage/ClassScreen/ClassroomControls.swift`: Trefferfläche der Leisten-Knöpfe (HIG-iPad 3, Rest).

## Vorlage (nicht gebaut)

- Widget „Heute“ während des Tages (Bericht Arbeitszeit 2, Szenario 1): Beendete Unterrichtsstunden kommen erst an, wenn die App läuft. Empfehlung: Der Schnappschuss trägt die Endzeiten der heutigen Stunden, das Widget legt je Ende einen Zeitleisten-Eintrag an (Änderung am Kern-Typ `WorkTimeSnapshot`).
- Adresse ohne Rückfrage (Bericht Arbeitszeit 4): entspricht ADR-0018 und UI-19 (Mac-Widget als Link). Empfehlung: so lassen; wer mehr Schutz will, braucht einen neuen Beschluss (etwa Kennwort in der Widget-Adresse).
- „Sofort“ und „Sichern“ in den Arbeitszeit-Einstellungen (HIG-Mac 23): Umbau des Blatts bzw. eigene Einstellungsszene. Empfehlung: zusammen mit HIG-Mac 8 entscheiden.
- Undo-Verwaltung (HIG-Mac 7), Menübefehle (HIG-Mac 9), Formularstile (HIG-Mac 17): Strukturthemen.
- `Summary("Starte …")` in `StartWorkTimeIntent` fest deutsch (Bericht Arbeitszeit 15, zweiter Teil): wie die Sätze in `FrontstageShortcuts`; Empfehlung: erst mit einer zweiten Sprache umstellen.
- `help.secondScreen.body` beschreibt nur den Weg am iPad; ein Mac-Abschnitt braucht einen geprüften Ablauf am Gerät.
