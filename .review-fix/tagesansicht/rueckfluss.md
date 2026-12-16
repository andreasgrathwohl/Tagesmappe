# Rückfluss – Fix-Bereich „tagesansicht“ (Review 2026-12-16)

## Dokumente nachziehen

- **FR-4.1 / UI-29 / AK-110:** Code folgt jetzt dem Dokument – der Mac startet in „Heute“ (Übersicht). Der Code (2026-11-14) war älter als FR-4.1 und UI-29 (2026-12-13). Kein Dokument-Nachzug nötig; ggf. Changes-Zeile „umgesetzt“.
- **UI-13 (iPad, Stundenbühne):** An leeren Tagen (Ferien, kein Unterricht, Fehler) stehen über der Aussage die Statusleiste der Quelle und die Zeile „Material ohne Stunde“; vorher fehlten beide bei eingeklappter Liste. In UI-30.1/UI-13 als umgesetzt vermerken.
- **UI-13 (Ladefehler ohne Stand):** „Der Tag konnte nicht geladen werden“ hat jetzt den Knopf „Erneut abfragen“ (liest den Tag neu); Beschreibungstext angepasst (strings-changed).
- **UI-3 / UI-28.1:** Der Takt der Tagesansicht läuft beim Erscheinen sofort (nach Tab-Wechsel kein veralteter „Jetzt“-Stand bis 30 s) und erkennt einen neuen Kalendertag auch ohne Szenenwechsel (App über Mitternacht im Vordergrund → zurück zu heute, Automatik).
- **UI-3 (Aussagezeile der Liste):** Reihenfolge jetzt Ausfall → „Material nicht verfügbar“ → Vertretung → „ohne Material“ → Thema. In UI-3 oder UI-11 die Rangfolge der einen Aussagezeile festhalten.
- **FR-7:** „Zuordnen …“ in der Tagesansicht bietet die nächsten 14 Tage ab dem angezeigten Tag, aber nie vor heute an (wie Vorbereiten).
- **FR-8 / UI-26:** Vorbereiten-Kontextmenü zeigt „Ausfall aufheben“ nur bei einem Ausfall von Hand (wie Tagesansicht und Bühne). Gleiches fehlt noch im Mac-Wochenraster: `Frontstage/UI/MacPreparation/WeekGridView.swift` ca. Z. 395–399 (Bereich MacPreparation).
- **FR-9:** Blatt „Vertretungsstunde“: Stunde als „3. Stunde“; Datum in der laufenden Woche heute vorbelegt, sonst Montag der angezeigten Woche.
- **FR-3 / UI-26.3 (Material entfernen):** Entfernen (Menü, Wischen, ⌫ am Mac) fragt jetzt nach („„Name“ aus dieser Stunde entfernen?“), mit Hinweis auf die Lösung; ein Speicherfehler beim Entfernen wird gemeldet statt nur geloggt. UI-26.3 („⌫ entfernt Material“) um die Rückfrage ergänzen; Hilfe „Vorbereiten“ ggf. erwähnen.
- **FR-6.3:** Im Vorschlagsdialog der Lösung heißt der Abbruch „Abbrechen“ (neuer Schlüssel `common.cancel`) statt „Ausfall markieren“; „Andere Datei wählen …“ öffnet die Dateiauswahl erst nach Abbau des Dialogs.
- **FR-13 / Glossar „Kaufangebot“:** `controls.locked` heißt jetzt wie das Kaufangebot „Klassenbildschirm und Tafel freischalten“ (Timer und Arbeitsform gehören laut FR-13 zum Klassenbildschirm). „Käufe wiederherstellen“ im Kaufangebot meldet jetzt Erfolg („freigeschaltet“ / „kein Kauf gefunden“) und den Fehler mit nächstem Schritt, als Symbol + Text statt rotem Text. Dasselbe fehlt noch in `Frontstage/UI/Setup/SetupView.swift` ca. Z. 62–75 (Bereich Setup, HIG-iPad 12).
- **UI-15:** „Kein Unterricht“ (`preparation.noLessons`) heißt wie in der Tagesansicht „Keine Stunden an diesem Tag“.
- **UI-28.8 (Mac-Zeilen):** Zeilen in Stundendetail (Vorbereiten), Zuordnen-, Kopieren- und OneDrive-Blatt nutzen `DayViewLayout.rowHeight` (Mac 32 pt, iPad 44 pt) statt fest 44 pt.
- **UI-26.5:** Kommentar zur Mindestfenstergröße korrigiert (Detail 460 statt 440 pt); die Rechnung deckt Übersicht und Wochenraster mit Materialregal (UI-29) nicht ab – UI-26.5 nachrechnen bzw. neu entscheiden (Wert 900 × 560 unverändert).
- **Ordnerfreigaben (ARCHITECTURE, Bereich Ablage/Storage):** Am Mac teilen alle Fenster eine prozessweite `FolderGrantStore`-Instanz (`ScopedServicesHolder.sharedGrants`); vorher überschrieben sich zwei Fenster die Freigaben. Die Instanz bleibt auch beim Wechsel des Datenorts dieselbe (Freigaben hängen am Gerät).

## Delegierte Entscheidungen (two-way)

- **Aussagezeile: „nicht verfügbar“ vor „Vertretung“.** Grund: UI-3 verlangt, dass die vier Aussagen unterscheidbar bleiben; Vertretung gehört nicht zu den vier und trägt keine Signalfarbe, „nicht verfügbar“ verlangt Handeln. „Ohne Material“ bleibt hinter „Vertretung“, weil eine Vertretung meist ohne Material beginnt und sonst nie als Vertretung erkennbar wäre. Verworfen: alle vier Aussagen vor Vertretung (Vertretung wäre in der Liste praktisch unsichtbar); zweite Aussagezeile (widerspricht UI-3/UI-4, eine Zeile).
- **Neuer Kalendertag im Takt → wie beim Aktivwerden zu heute.** Grund: gleiches Verhalten wie `sceneDidBecomeActive`, ein Weg statt zwei. Verworfen: nur springen, wenn noch der alte heutige Tag angezeigt wird (weicht vom Aktivwerden ab).
- **Zuordnungsziele ab max(angezeigter Tag, heute).** Grund: Vergangene Stunden sind kein sinnvolles Ziel; ein künftiger Tag (z. B. Ferienwoche) bleibt Startpunkt, weil das Material dort hingehört. Verworfen: immer ab heute wie Vorbereiten (verlöre den Bezug zum angezeigten künftigen Tag).
- **Abbruch im Lösungsdialog: neuer Schlüssel `common.cancel`.** Grund: Es gab nur bereichsgebundene „Abbrechen“-Schlüssel; der Auftrag nennt `common.cancel`. Verworfen: `board.cancel` wiederverwenden (fremder Bereich).
- **„OK“ im Dialog „Lieber ohne AutoSpeichern öffnen?“ → „Mit AutoSpeichern weiter“.** Grund: Antwort beschreibt, was passiert (HIG Alerts). Verworfen: „Abbrechen“ (es wird nichts abgebrochen, das Material ist offen).
- **Dateiauswahl nach „Andere Datei wählen“ 350 ms verzögert.** Grund: unschädlich auch dann, wenn der Präsentationskonflikt nicht auftritt. Verworfen: Start über `onChange` des Dialogs (feuert ebenfalls während des Abbaus).
- **Mac-Blattgrößen:** Zuordnen/Kopieren 420–480 × 420–560, Vertretung 380–440 × 300–360, OneDrive-Auswahl 480–560 × 420–560 (Muster `GradingKeySheet`). Am Gerät zu bestätigen.
- **Rückfrage vor „Material entfernen“** statt Undo-Verwaltung (Undo ist laut Auftrag Struktur → Vorlage).
- **Theme statt Grau:** Leerhinweise in Zuordnen/Kopieren und Kastenüberschriften der Regieansicht in `style.text` mit `scaledFont(.detailMeta)` (Überschrift halbfett wie zuvor), Ordnerpfad in der OneDrive-Suche `scaledFont(.listMeta)`.
