# Rückfluss: Fix-Bereich kern-fach

## Verhaltensänderungen

- FR-22.9 / FR-22.1 (F1): „Namen aus Datei“ erkennt Dubletten an Vor- und Nachname, nicht mehr am gekürzten Anzeigenamen; zwei „Max M.“ verschiedener Personen erscheinen beide.
- FR-22.9 (F2): Eine Textliste, deren erste Zeile „Nachname, Vorname“ (Komma mit Leerzeichen, keine Spaltenüberschrift) ist und in der jede Zeile höchstens ein solches Komma hat, wird einspaltig gelesen und zerlegt.
- ADR-0004 / ARCHITECTURE Bereich Stundenplanquellen (F3): Die 05:30-Zeit wird gregorianisch in der Gerätezeitzone gebildet. Kein Dokumenttext nötig.
- FR-20.4 / AK-74 (F4): Der Kern kann das Bilanzjahr am Tag vor dem ersten Schultag des nächsten Schuljahrs enden lassen. **Wirkt erst, wenn die App die Parameter übergibt** (siehe unten); dann FR-20.4 ergänzen.
- FR-22.3 (F5): „möglichst vorne“ kostet in allen Reihen, die als „vorne“ gelten, nichts; gezählt wird der Abstand zur letzten vorderen Reihe.
- FR-15.5 (F6): Bei gleichem Änderungszeitpunkt zeigen Hinweis und Planansicht dieselbe Planwoche. Kein Dokumenttext nötig.
- FR-20.6 (F8): Die CSV teilt Einträge über Mitternacht je Tag (eine Zeile je Anteil, am Zeitraum abgeschnitten, Ende „00:00“); die Klasse steht in allen Zeilen normalisiert („8b“). Ggf. Hilfetext zur CSV.
- FR-20.7 / ADR-0017 (F10): Schnappschuss und App wählen bei gleichem Beginn dieselbe laufende Erfassung. Kein Dokumenttext nötig.

## Offen: App-Aufrufer (F4)

Alle zusammen umstellen, sonst passen Zeiträume nicht zusammen (der Vergleich in `WorkTimeModel.reload` spränge sonst auf heute zurück):

- `Frontstage/UI/WorkTime/WorkTimeModel.swift`: `accountingYear(for: $0, followingYears: years)` (Vergleich in `reload` und in `schoolYear(containing:in:)`), `containing(…, endsBeforeNextYear: true)`, `shifted(…, endsBeforeNextYear: true)`, beide `yearTarget(…, followingYears: years)`.
- `Frontstage/WorkTime/WorkTimeSurfaces.swift` `makeSnapshot`: `yearTarget(…, followingYears: years)`.

## Delegierte Entscheidungen

- F1: Zwei Personen mit gleichem Kürzel behalten denselben Anzeigenamen (FR-22 kennt keine Unterscheidungsregel; die Lehrkraft unterscheidet von Hand). Verworfen: automatisch längeres Kürzel („Max Mu.“), weil es mehr vom Nachnamen speichert als das gewählte Format.
- F2: Merkmal ist das Leerzeichen nach dem Komma. Verworfen: „genau ein Komma je Zeile“ allein, weil CSV-Dateien ohne Überschrift (`Max,Mustermann`) dann vertauscht würden. Folge: `Mustermann,Max` ohne Leerzeichen bleibt eine CSV (Spalten in der Vorschau wählbar); eine überschriftlose CSV „Vorname, Nachname“ mit Leerzeichen wird als „Nachname, Vorname“ gelesen.
- F4: Neue Parameter mit Vorgabe „aus“, damit die App unverändert bleibt. Als Folgejahr zählt nur ein Schuljahr, dessen erster Schultag im nächsten Kalenderjahr liegt.
- F8: Klasse in der CSV über `SchoolClass` (wie die Gruppierung im Bericht), auch bei freiem Text. Laufende Erfassungen fehlen weiterhin in der CSV (der Bericht zählt sie bis jetzt mit).

## Vorlage

- F1, zweiter Schritt: `ClassListModel.addStudents(fromText:)` (App) entfernt gleiche Zeilen des Eingabefelds (FR-22.1, AK-92). Zwei „Max M.“ aus dem Import stehen im Feld, werden aber beim Hinzufügen wieder zu einer Person, wenn die Lehrkraft eine davon nicht ändert. Empfehlung: entweder beim Import Gleichnamige sichtbar melden bzw. länger abkürzen (nur diese), oder den Import direkt hinzufügen lassen, ohne Zeilen zu vergleichen. Braucht eine Produktentscheidung.
- F7: `BoardHistory` kennt nur `LessonKey` ohne Stundennummer. Empfehlung: die App gibt je Schlüssel die Stunde aus der berechneten Tagesliste mit (`Lesson.period`) und `previousLessonKey` vergleicht (Tag, Stunde); die Identität der Stunde bleibt. Bis dahin steht die Einschränkung im Kommentar.
