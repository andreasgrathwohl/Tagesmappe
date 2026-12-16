# Rückfluss – Bereich „anzeige“ (Review 2026-12-16)

## Nachzuziehende Dokumentstellen

- **FR-22.6 (PRD), changed:** Endet die laufende Unterrichtsstunde oder wird sie von einer Stunde einer anderen Klasse
  abgelöst, schließt ein gezeigter Sitzplan von selbst (zurück zum Klassenbildschirm, auch als Rückweg aus „Dunkel“);
  eine offene Anfrage im Dialog verfällt. Er bleibt, wenn eine Stunde aus der Pause heraus beginnt (in der Pause
  gezeigt, damit die Klasse ihre Plätze findet) und bei einer weiteren Stunde derselben Klasse ohne Pause. Erneutes
  Zeigen fragt wie immer neu (ADR-0024). Zusätzlich: „Zeigen“ im Dialog bei „Dunkel“ hebt „Dunkel“ auf (bisher blieb
  der Bildschirm schwarz). Der Satz „„Dunkel“ merkt sich den Sitzplan als Rückweg“ bleibt richtig.
- **AK-123 / AK-90:** um den Stundenwechsel ergänzen (in der Pause gezeigter Sitzplan der 8b bleibt beim Beginn der
  8b-Stunde; er schließt am Ende der Stunde bzw. wenn direkt die 9c folgt; Doppelstunde der 8b: bleibt).
- **ADR-0024:** Ergänzung als Amends-ADR oder Changes-Zeile nicht nötig für den Kern („jedes Zeigen fragt neu“ bleibt);
  der Satz „Der Rückweg aus „Dunkel“ fragt nicht“ gilt weiter. Wortlaut des Dialogs ist jetzt „am Smartboard“ statt
  „auf dem Klassenbildschirm“ (siehe unten) – ADR-0024 benutzt „Klassenbildschirm“ für den verbundenen Bildschirm; im
  Glossar ist das der Zweitbildschirm. Beim nächsten Durchgang Wortlaut der ADR prüfen (nur Begriff, keine Entscheidung).
- **ARCHITECTURE, Bereich „anzeige“ (Zweitbildschirm):** Regel `SecondScreenSelection.seatingPlanEnds(from:to:)` und
  `runningLessonChanged(from:to:)` (Kern), `SecondScreenState.runningLessonChanged(from:to:)`; gemeldet von
  `LessonSessionState.lessonDidChange(to:)` über `onLessonChange(previous, current)`, verdrahtet in
  `ClassroomServices.shared`. `SecondScreenRootView` meldet die laufende Stunde selbst
  jede Minute (`RunningLesson.key`), damit der Wechsel auch bei Sitzplan oder „Dunkel“ ohne offene Smartboard-Leiste
  ankommt.
- **FR-6.3 / AK-69:** Am Mac greift der Lösungsschutz jetzt auch: Spiegelt der Mac (CGDisplayIsInMirrorSet, gemeldet
  über `SecondScreenState.isMirroring`) und ist kein eigener Zweitbildschirm verbunden, sind Lösung und Sprechernotizen
  ausgeblendet mit „Trotzdem zeigen“. Paritätstabelle „Erkennung der Bildschirmspiegelung: Mac nein“ → ja.
  Code-Kommentar „Auf dem Mac gibt es keine Erkennung“ entfernt.
- **UI-24.1:** „Schließen“ in der Smartboard-Leiste ist umgesetzt: Knopf `xmark` mit Kurzwort „Schließen“ (VoiceOver
  „Sitzplan schließen“) direkt nach den Inhaltsknöpfen, nur solange ein Sitzplan gezeigt ist oder hinter „Dunkel“
  wartet; in den kompakten Formen als Symbol neben dem Menü. Führt zum Klassenbildschirm. Regieansicht
  (`ControlRoomView`) und Mac-Bühne (`SecondScreenPanel`) haben ihn noch nicht – anderer Bereich (UI).
- **UI-30.2 / UI-8:** Gewählter Knopf der runden Leiste jetzt in den Rollen aus UI-8 (Fläche `themeStyle.text`, Inhalt
  `themeStyle.background`) statt `Color.primary`/`systemBackground`. Gleiches Muster steht noch in
  `ControlRoomView.modeButton` und `SecondScreenPanel.foreground` (anderer Bereich).
- **UI-30.2 / UI-11:** Timer-Knöpfe (Start, Anhalten, Fortsetzen, Beenden) am iPad mit mindestens 44 × 44 pt
  Trefferfläche; „Beenden“ ohne destruktive Rolle (kein Rot mehr, es geht keine Datei verloren). Der Hilfe-Knopf
  daneben (`Help/HelpButton.swift`) hat weiter keine Mindestgröße – anderer Bereich.
- **FR-12.5 (Kamera):** „Standbild“ ohne Bild meldet „Noch kein Kamerabild …“ statt „Speichern fehlgeschlagen“.
- **FR-12 / Tafel:** Fehler „Nicht gesichert“ in der Seitenleiste nach UI-11 (Symbol in Signalfarbe
  `unavailableSymbol`, Wort in Textfarbe) statt ganz rot.
- **Mac, Tafel-Blatt:** Mindestgröße 720 × 480 (Wunsch 900 × 620) statt fester Mindestgröße 900 × 620 – passt jetzt
  ins kleinste Fenster (900 × 560, UI-26.5).
- **AK-29 / FR-11.4:** „Tafel“ in der Smartboard-Leiste der Anzeige öffnet die Tafel-Sitzung der Stunde und zeigt die
  Tafel (bisher leere Fläche), wie Regieansicht und Mac-Bühne.
- **Glossar / Texte:** Dialogtitel „„%@“ am Smartboard zeigen?“ statt „auf dem Klassenbildschirm“ (Glossar:
  Klassenbildschirm ist ein eigener Inhalt; der Knopf heißt „Am Smartboard zeigen“), siehe `strings-changed.json`.
- **Hilfetext Klassenbildschirm / Sitzplan:** falls er sagt, der Sitzplan bleibe bis zum Schließen, um
  „schließt beim Stundenwechsel“ ergänzen.

## Delegierte Entscheidungen (two-way)

1. **Sitzplan endet, wenn eine laufende Stunde endet oder von einer Stunde einer anderen Klasse abgelöst wird**
   (Entscheidung des Koordinators, two-way): vorher gemeldete Stunde ≠ nil UND (neue Stunde = nil ODER andere
   `schoolClass`). Er bleibt bei Pause → Stunde und bei Stunde → Stunde derselben Klasse (Doppelstunde ohne Pause).
   Begründung: Der häufigste Gebrauch ist, den Sitzplan in der Pause vor der Stunde zu zeigen, damit die Klasse beim
   Hereinkommen ihre Plätze findet; mit dem Klingeln verschwände er sonst genau dann.
   Verworfen: bei jedem Wechsel der gemeldeten Stunde schließen (erster Stand dieses Branches) – schützt am stärksten,
   nimmt aber den Sitzplan beim Stundenbeginn weg.
   Restfall: Ein in der Pause gezeigter Sitzplan einer **anderen** Klasse bleibt beim Beginn der nächsten Stunde stehen,
   weil der gezeigte Sitzplan seine Klasse nicht kennt (`SeatingDisplay` trägt nur Aufbau und Namen). **Vorlage:**
   `requestSeatingPlan` könnte die Klasse (`SchoolClass`) mitgeben; dann schlösse ein Stundenbeginn einer anderen Klasse
   auch diesen Sitzplan.
2. **Meldeweg:** Rückruf `onLessonChange` an `LessonSessionState` statt einer zweiten Erkennung im Zustand des
   Zweitbildschirms. Verworfen: eigener Minutentakt in `SecondScreenState` – zweite Quelle für „laufende Stunde“.
   Zusätzlich meldet `SecondScreenRootView` die Stunde, weil die bisherigen Melder (Klassenbildschirm, Smartboard-Leiste)
   bei Sitzplan bzw. „Dunkel“ ohne offene Leiste nicht laufen.
3. **„Zeigen“ bei „Dunkel“ hebt „Dunkel“ auf** (Befund 9). Begründung: „Zeigen“ ist eine ausdrückliche Wahl wie jeder
   helle Knopf der Leiste; vorher blieb der Bildschirm schwarz, ein erneuter Tipp fragte nur wieder. Verworfen: Verhalten
   wie `materialOpened()` (dunkel bleiben) – das passt zu einem Öffnen nebenbei, nicht zu einer bestätigten Wahl. Zwei
   Kerntests (`seatingPlanSurvivesDark`, `confirmWhileDark`) entsprechend geändert.
4. **Mac-Spiegelung aus `SecondScreenState.isMirroring`** (Befund Viewer 2). Begründung: Die Erkennung
   (`CGDisplayIsInMirrorSet` in `MacExternalDisplayController`) existiert und läuft ab Start; keine neue API. Verworfen
   (als Ausweichweg beschrieben): am Mac `nil` = „unbekannt“, was `SolutionVisibility`/`SpeakerNotesPane` als „nicht
   zeigen“ behandeln – schützt, verbirgt die Lösung aber immer, auch ohne Beamer.
5. **„Schließen“ als eigener Knopf neben „Sitzplan“** statt Umdeutung des Sitzplan-Knopfs. Begründung: UI-24.1 nennt
   „Schließen“ ausdrücklich; Symbol `xmark` und Knopfform wie die übrigen Knöpfe der Leiste (kein neues Aussehen).
6. **„Beenden“ des Timers ohne `.destructive`** (HIG-iPad 17): HIG reserviert die Rolle für Datenverlust.
7. **„Tafel“ aus der Anzeige öffnet die Tafel-Sitzung** (Befund 5); die Sitzung bleibt offen, bis eine Tafel sie
   schließt oder der Datenort wechselt. Verworfen: „Tafel“ in der Anzeige ausblenden – nähme eine beschlossene Funktion
   (AK-29) weg.
