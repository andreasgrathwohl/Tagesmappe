# Plan 42: Klassenliste als Tabelle

**Ziel:** Auf der Klassenseite stehen die Personen als Tabelle. Name und Geschlecht ändert man in der Zeile, neue Personen trägt man am Ende der Tabelle ein, mehrere
hintereinander mit der Tastatur. Mac und iPad gleich.

**Anlass:** zwei Rückmeldungen aus TestFlight (Mac 0.1.15, iPad 0.1.10) mit demselben Wunsch: „Einfach eine Tabelle. Darin hinzufügen und direkt die Eigenschaften
editierbar machen.“ Bisher Kacheln (UI-38), jede Änderung in einem Blatt. Soll in v0.1.16.

**Grenzen:** keine Änderung am Datenformat (`StudentRecord.genderRaw` gibt es), keine neuen Angaben zu Personen (ADR-0021), Sitzplan bleibt vor der Liste (UI-38).

**Design-Takt:** Hauptstufe. Beschluss UI-60 (delegiert), geprüft mit `apple-design`.

## Wege

| Weg | Vorzug | Nachteil |
|---|---|---|
| **Eigene Zeilen in der Seite** (gewählt) | ein Rollweg mit dem Sitzplan, gleich auf beiden Geräten, Spalten passen sich der Breite an | Spalten nicht sortierbar |
| `Table` von SwiftUI | Systemtabelle am Mac, sortierbar | rollt für sich in der rollenden Seite; zeigt bei schmaler Breite am iPad nur die erste Spalte, das Geschlecht fehlte |
| Blatt behalten, Geschlecht über das Kontextmenü | kleinster Eingriff | Hinzufügen bleibt im Blatt, Kontextmenüs findet kaum jemand |

## Entschieden (delegiert)

- **Geschlecht mit einem Tipp:** Segmente „Weiblich | Männlich | Keine Angabe“; unter 524 pt Breite als Menü, bei sehr großer Schrift oder unter 374 pt unter dem Namen.
- **Gesichert wird beim Verlassen des Felds,** mit Return und beim Verlassen der Seite, nicht je Tastendruck: Jedes Sichern liest Klassenliste und Sitzpläne neu.
- **Leerer Name:** Der bisherige kommt zurück, mit Hinweis. **Zu langer Name:** Der Text bleibt stehen, mit „Noch nicht gesichert“.
- **Doppelter Name:** neu eintragen geht nicht (wie bisher, FR-22.1); umbenennen geht, beide Zeilen tragen einen Hinweis (Q-77: Zwei Personen dürfen gleich heißen).
- **Änderung vom anderen Gerät während der Eingabe:** Was getippt ist, gewinnt. Wer nur im Feld steht, sieht den neuen Namen. Eine dort gelöschte Person entsteht nicht neu.
- **„Mehrere Namen …“** öffnet das bisherige Blatt (Liste einfügen, Datei, FR-22.9). Das Plus in der Leiste springt in die leere Zeile.
- **Löschen** unter „…“ je Zeile, mit der bisherigen Rückfrage. Das Blatt „Person bearbeiten“ entfällt.
- **Geschlecht nie im gespiegelten Bild:** Solange das Gerät gespiegelt wird, fehlt die Spalte (Grund von ADR-0021: Die Klasse sieht mit).

## Schritte

- [x] Kern, Tests zuerst: `StudentNameDraft`, `StudentNameBatch`, `Student.idsSharingName(in:)` (neu, `Packages/FrontstageCore/Sources/FrontstageCore/Seating/StudentNameEntry.swift`)
- [x] `ClassListModel`: `enter(_:in:)` neu, `rename` und `setGender` melden `StudentEntryIssue` (neu) statt `errorKey`; `addStudents(fromText:to:)` nutzt `StudentNameBatch`
- [x] `Frontstage/UI/Seating/StudentTable.swift` (neu), `StudentListView.nameSection` ersetzt, `StudentEditSheet` entfernt
- [x] Texte in `Localizable.xcstrings`, Hilfeartikel `help.seatingPlan.body` (höchstens 250 Wörter)
- [x] App-Tests in `FrontstageTests/UI/ClassListModelTests.swift`; Foto `seatingTable` in `ci.yml` (`-FrontstageClassTable YES`)
- [x] PRD (FR-22.1, FR-22.7, FR-22.9, AK-250 bis AK-253), ARCHITECTURE, DESIGN UI-60, Prüfliste 28, Sitzungsnotiz, wiki, README
- [ ] Ein CI-Lauf auf macOS, gemeinsam mit den übrigen Änderungen für v0.1.16
