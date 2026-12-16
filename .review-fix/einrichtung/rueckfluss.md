# Rückfluss – Fix-Bereich „einrichtung“ (Sitzplan, Jahresplan, Einrichtung)

Stand: Review vom 2026-12-16, Branch `andreasgrathwohl/fix-einrichtung`.

## Verhaltensänderungen → nachzuziehende Dokumentstellen

- **FR-22.6 / ADR-0024 / ARCHITECTURE (Bereich Zweitbildschirm):** Der Knopf im Blatt „Sitzplan“ erscheint jetzt auch am
  Mac, sobald ein Zweitbildschirm verbunden ist (`MacExternalDisplayController`), und führt wie am iPad über den
  Bestätigungsdialog. Damit kann am Mac erstmals eine Anfrage entstehen, und „Sitzplan“ in der Bedienung der
  Stundenbühne wird nach bestätigtem Zeigen wählbar. Wortlaut in FR-22.6 („Am Smartboard zeigen“) an den neuen Text
  anpassen (siehe unten).
- **Glossar / FR-22.6 / Hilfetext Sitzplan:** Dialog und Knopf sagen jetzt „Zweitbildschirm“ statt „Klassenbildschirm“
  bzw. „Smartboard“ (`seating.confirm.title %@`, `seating.confirm.titlePlain`, `seating.sheet.showOnBoard`,
  `seating.sheet.hideOnBoard`). Laut Glossar ist der Klassenbildschirm das, was der Zweitbildschirm zeigt, solange weder
  Material noch Tafel läuft; der Sitzplan ist ein eigener Inhalt. Der Titel von ADR-0024 („… auf dem
  Klassenbildschirm“) und der Kommentar in `SecondScreen/SeatingPlanConfirmation.swift` (fremder Bereich) verwenden den
  alten Begriff – beim Zusammenführen angleichen. Die Smartboard-Leiste (iPad) heißt weiter so; dort ist „Smartboard“
  Name des Bedienelements, nicht des Bildschirms.
- **FR-22.1:** Löschen einer Person fragt jetzt nach (Name, „samt Sitzregeln, Platz bleibt leer“). Namen, die schon in
  der Klassenliste stehen, werden beim Hinzufügen übersprungen, mit Hinweis `seating.error.alreadyListed` (bisher nur
  Doppelte innerhalb einer Eingabe). Satz „leere Zeilen und doppelte Zeilen der Eingabe entfallen“ ergänzen um „ebenso
  Namen, die schon in der Liste stehen“. Footer `seating.students.addFooter` ggf. mitziehen.
- **FR-22.7 / ADR-0021 (Datenschutz am Zweitbildschirm):** Löschen oder Umbenennen einer Person, Löschen eines
  Sitzplans und „Klassenliste löschen“ beenden die Anzeige am Zweitbildschirm, wenn sie einen der betroffenen Namen
  zeigt (`SecondScreenState.closeSeatingPlan(ifShowingAnyOf:)`, Erweiterung in `UI/Seating/ClassListView.swift`).
  Bisher schloss nur „Klassenliste löschen“, dafür aber auch den Sitzplan einer anderen Klasse.
- **FR-22.7:** „Klassenliste löschen“ zeigt einen Fehler oben in „Einrichten › Klassen“ an, statt lautlos zu scheitern.
- **FR-22.3 / UI-24:** Der Grund für „unerfüllbar“ unter „Hinweise“ verfällt, sobald sich Aufbau (Platz an/aus, Aufbau
  übernehmen) oder Sitzregeln (an/aus, neu, entfernt, festhalten) ändern.
- **UI-24 (Sitzplan-Editor):** Feld „Name des Sitzplans“/„Raum“ zeigt nach dem Speichern den gespeicherten Stand (leer →
  alter Name, gekürzt auf 60 Zeichen) und übernimmt einen neuen Stand vom anderen Gerät, solange es nicht bearbeitet wird.
- **FR-15.1 / Hilfetext Schuljahre:** „Schuljahr entfernen“ fragt nach und meldet ein Scheitern
  (`setup.schoolYears.error.remove`); vorher `try?`.
- **FR-15.1 (Schreibweise):** Klassen unter „Jahrgang von Hand“ stehen normalisiert (klein, wie „ef“), nicht mehr
  großgeschrieben – einheitlich mit Klassen, Stundenplan und Druck.
- **FR-1 / AK zum Stundenplan-Editor:** Eine Stunde gilt auch dann als doppelt, wenn sich die Wochenvarianten
  überschneiden („beide Wochen“ neben „A“ oder „B“ in derselben Stunde, gleiche Klasse und gleiches Fach); A und B
  nebeneinander bleiben erlaubt.
- **FR-7.1 / UI-27:** „Erneut versuchen“ im Ferienblatt: Es gilt nur das Ergebnis des zuletzt begonnenen Abrufs.
- **FR-15.2 / UI-21:** Einen Leistungsnachweis entfernen fragt nach (mit Hinweis auf den Notenschlüssel, falls einer
  da ist). Der Titel wird beim Verlassen des Felds, mit Return und beim Schließen gespeichert, nicht mehr je
  Tastendruck; die Zeilen behalten ihren Platz, solange das Blatt offen ist.
- **FR-15.2:** „Neuer Jahresplan“ bleibt bei einem Fehler offen und sagt es; ohne Fächer/Jahrgänge bzw. ohne Schuljahr
  erklärt das Blatt, woher die Auswahl kommt.
- **FR-13 / Hilfetext Kauf:** „Käufe wiederherstellen“ meldet Erfolg („freigeschaltet“) oder „kein Kauf unter dieser
  Apple-ID“; der Fehlertext nennt den nächsten Schritt. `purchase.restore.failed` wird auch von
  `Purchase/PurchaseOfferView.swift` (fremder Bereich) genutzt – dort wirkt der neue Wortlaut mit; die Erfolgsmeldung
  gibt es dort noch nicht.
- **FR-14.1 (Koppeln):** Während „Wird gekoppelt …“ lässt sich das Blatt nicht schließen (Knopf gesperrt,
  Wegwischen gesperrt); der Zustand ist beschriftet.
- **UI-11 (alle Formulare in Einrichten und Jahresplan):** Fehlertexte nicht mehr rot, sondern `InlineErrorLabel`
  (neu, `UI/Setup/InlineErrorLabel.swift`): Wort in Textfarbe, Warnsymbol in `theme.unavailableSymbol` – dasselbe Muster
  wie bisher nur in `StudentListView`. Betroffen: Aussehen, Datenort, Vorschau, Unterrichtsfrei, Kauf, Ablage,
  Stundenplan-Eintrag, Stundenplan-Quelle, Schuljahr, Planwoche.
- **UI-9 / FR-16:** Auswahlrahmen im Stundenplan in `theme.accent` statt `Color.accentColor`.
- **UI-28.7 / UI-28.2:** „Frühere Jahre“ in der Zeilengrammatik (`scaledFont(.listTitle)` / `.listMeta`, Textfarbe statt
  `.headline` und Grau); Spaltenbreiten wachsen mit Dynamic Type (`@ScaledMetric`).
- **UI-26.6:** `.help` an allen reinen Symbolknöpfen im Bereich (Jahresplan, Sitzplan, Klassenliste, Unterrichtsfrei,
  Schuljahre, Stundenplan, Sitzplan-Blatt).
- **UI-26 (Blattgrößen am Mac):** Feste Mindest-/Idealgröße für Namen hinzufügen, Person bearbeiten, Regel hinzufügen,
  Datenschutz-Hinweis, Kaufangebot im Sitzplan, Frühere Jahre, Zeitraum hinzufügen, Schuljahr, Vorschau des Imports,
  Ordnername (Ablage).
- **UI-15 (Texte):** Am Mac passende Verben („Wähle …“ statt „Tippe …“) und Anrede „du“ statt Infinitiv in den
  Schlüsseln aus `strings-changed.json`.

## Delegierte Entscheidungen (two-way)

- **Zweitbildschirm schließen nach Namensabgleich statt nach Klassenzugehörigkeit.** Der Schnappschuss
  (`SeatingDisplay`) trägt nur Aufbau und Namen, keine Klasse. Geschlossen wird, sobald er einen betroffenen Namen zeigt.
  Folge: Steht derselbe Anzeigename in einer anderen Klasse, schließt auch deren Sitzplan – lieber einmal zu oft als
  ein gelöschter Name vor der Klasse. Verworfen: Klassenkennung in `SecondScreenState` aufnehmen (fremder Bereich,
  größerer Eingriff); weiter „jeden Sitzplan schließen“ (traf fremde Klassen ohne Grund).
- **„Unerfüllbar“ verfällt, statt neu berechnet zu werden.** Verworfen: nach jeder Änderung den Generator laufen lassen
  (vollständige Suche, teuer bei jedem Schalter). Die Lehrkraft erzeugt erneut und bekommt den aktuellen Grund.
- **Doppelte gegen die vorhandene Liste: überspringen mit Hinweis.** Verworfen: fragen, ob doppelt angelegt werden
  soll (zwei Personen gleichen Anzeigenamens sind in einer Klasse nicht unterscheidbar; FR-22.1 verlangt kurze Namen).
- **Ferien „Erneut versuchen“: Abrufzähler im Modell.** Verworfen: nur die Aufgabe im Blatt an `.task(id:)` binden – das
  Modell bliebe für jeden anderen Aufrufer anfällig.
- **Titel des Leistungsnachweises beim Verlassen des Felds speichern, Reihenfolge im offenen Blatt stabil.** Dazu
  ignoriert `PlanWeekEditor.updateAssessment` einen inzwischen entfernten Nachweis (sonst legte ein spätes Speichern
  ihn wieder an). Verworfen: Speichern mit Verzögerung (Timer) – mehr Zustand, gleicher Nutzen.
- **Rückfrage-Texte** (Person, Schuljahr, Leistungsnachweis) nach dem Muster „Sitzplan löschen?“ und
  „Klassenliste löschen?“ (Titel als Frage, Nachricht nennt die Folgen).
- **Blattgrößen** nach dem Muster `GradingKeySheet`/`SeatingTemplateSheet`, Maße je Inhalt (Formular klein, Raster
  groß wie `SeatingPlanSheet`).
- **Begriff „Zweitbildschirm“** für Dialog und Knöpfe im Sitzplan-Blatt (Glossar). Verworfen: „Smartboard“ (im Glossar
  nur Beispiel für den Zweitbildschirm, kein Begriff) und „Klassenbildschirm“ (meint einen anderen Inhalt).

## Für andere Bereiche (Befunde mit Fundstellen außerhalb)

- Mac-Parität 9 / Befund 1 (Teil Stundenbühne): `UI/MacOverview/SecondScreenPanel.swift` bietet „Sitzplan“ nur nach
  bestätigter Anfrage an; mit diesem Fix entsteht am Mac eine Anfrage aus dem Blatt „Sitzplan“. Ob die Bühne einen
  eigenen Einstieg zum Anfragen braucht, gehört zum Bereich MacOverview.
- `SecondScreen/SeatingPlanConfirmation.swift`: Doc-Kommentar „Sitzplan auf dem Klassenbildschirm zeigen?“ an den neuen
  Wortlaut angleichen.
- `Purchase/PurchaseOfferView.swift`: dieselbe Erfolgsmeldung nach „Käufe wiederherstellen“ wie in Einrichten
  (`purchase.restore.succeeded`, `purchase.restore.nothingFound`).
- HIG-iPad 14: `Help/HelpButton.swift` hat keine Mindest-Trefferfläche (auch im Abschnittskopf „Kauf“).
