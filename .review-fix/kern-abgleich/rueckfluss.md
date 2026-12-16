# Rückfluss – Fix-Bereich kern-abgleich (Review 2026-12-16)

Keine neuen oder geänderten Oberflächentexte (darum keine `strings-*.json`).

## Verhaltensänderungen → nachzuziehende Dokumentstellen

- **K1** – `docs/ARCHITECTURE.md`, Area daten, OneDrive-Abgleich, Spiegelstrich zu den Anhängen („verwaiste erst nach
  7 Tagen entfernt“): ergänzen, dass ein Anhang nur dann als verwaist gilt, wenn alle Datensatzdateien seiner Kennung
  (Original und Kopien) im selben Durchgang gelesen wurden. Ebenso: eine abgelaufene Löschmarke wird erst entfernt,
  wenn keine ungelesene Datensatzdatei der Kennung mehr im Ordner liegt (sonst nächster Durchgang).
- **K2** – `docs/ARCHITECTURE.md`, Area daten, „Ein Durchgang: … (eine noch nicht geschriebene lokale Änderung mit
  ihrem Änderungszeitpunkt)“: präzisieren auf „mit dem Zeitpunkt ihrer **letzten** Änderung“. Spiegelstrich „Was
  geändert ist, merkt sich ein lokales Buch …“: das Buch hält je Datensatz zusätzlich Zeitpunkt und Prüfsumme der
  letzten erkannten lokalen Änderung (`LedgerEntry.lastLocalChangeAt`, `lastLocalChangeHash`; lokale Gerätedatei,
  kein Datenordner-Format). Abschnitt „Datenformat erweitern (ADR-0020)“, letzter Punkt („`now`, das nie vor
  `dirtySince` liegt“): gilt unverändert auch für `lastLocalChangeAt` (beide ≤ `now`).
- **K3** – ADR-0011 / `docs/ARCHITECTURE.md` (Stiftnotizen, Schieben und Neu verknüpfen, AK-22): Beim Schieben und
  Neu verknüpfen wandern nur die Notiz-Dateien des betroffenen Dokuments; Dateien eines gleichnamigen Dokuments anderer
  Endung bleiben liegen. Ausweichnamen werden am Namen zugeordnet, Standardnamen über das Feld `document`. Beim
  Schieben weicht eine eigene Datei auf den Ausweichnamen aus, wenn der Standardname der Zielstunde dem Nachbarn
  gehört (statt zu mischen). Keine Änderung des Dateiformats.
- **K4** – wie K3: Neu verknüpfen auf eine gleichnamige Datei in einem anderen Ordner überträgt die Notizen
  (bisher: nichts übertragen, Notizen blieben beim alten Dokument).
- **K5** – `docs/ARCHITECTURE.md`, Nebenläufigkeit, „Zusammenführen heißt …“: optional ergänzen, dass Datensätze mit
  derselben Kennung nicht als Dubletten gelten (nie gelöscht; erster Treffer gilt, wie in `DataStore+Merge`).
- **K6** – FR-6.3 (Lösung neben dem Blatt) bzw. Hilfetext zur Lösungssuche, falls die Regel dort steht: „Ein
  Lösungswort am Anfang **oder** am Ende“ – beide Stellen werden geprüft, auch wenn das Blatt selbst mit einem
  Lösungswort beginnt (Beispiel „Key words Unit 3“ → „Key words Unit 3 Lösung“).
- **K7** – ADR-0019 / `docs/ARCHITECTURE.md` (Präsentationen, eigenes Deflate): feste Obergrenze 256 MB je
  entpacktem Eintrag (`Inflate.maxEntrySize`), darüber Fehler statt Entpacken.

## Auftrag an den App-Aufrufer (Viewer-Bereich / Integration)

Datei: `Frontstage/Viewer/PenNotes/PenNoteFileService.swift` (im Auftrag „PenNoteFileStore.swift“ genannt; die
Aufrufe von `planMove`/`planRelink` stehen in `PenNoteFileService`). Kompiliert unverändert weiter (neue Parameter
haben Vorgaben), schöpft die Korrektur aber erst mit diesen Angaben aus:

1. **`ownedLessonFiles:`** an `PenNoteRelocation.planMove` (in `runPass`) und `planRelink` (in `moveNotes`) übergeben:
   die Pfade (relativ zum Dokumentordner, wie `existingNotesPaths`) aller Stunden-Dateien unter dem **Standardnamen**
   im Notiz-Ordner, deren dekodiertes Feld `document` das Dokument nennt (`PenNoteFile.belongs(toDocument:)` mit dem
   Dateinamen des Dokuments; bei `planRelink` das **alte** Dokument). Nicht lesbare Dateien: nicht aufnehmen (bleiben
   liegen, besser als fremde Notizen zu verschieben). Ohne Angabe gelten alle Standardnamen weiter als eigene.
   Ausweichnamen anderer Endung bleiben schon jetzt ohne Angabe liegen.
2. **`sameDocumentFolder:`** an `planRelink` übergeben: `true` nur, wenn altes und neues Dokument im selben Ordner
   liegen (gleiche Freigabe und gleicher Ordneranteil von `relativePath`; bei OneDrive dieselbe Elternkennung bzw.
   derselbe Ordnerpfad). Vorgabe `true` = bisheriges, für `Unit 1/Blatt.pdf` → `Unit 2/Blatt.pdf` falsches Verhalten.
   `GraphPenNoteFiles.apply` unterscheidet bereits über `fileIdentity` zwischen einem und zwei Spiegeln – dieselbe
   Information passt hier.

## Delegiert getroffene Entscheidungen (two-way)

- **K1, einfachste sichere Lösung:** Verwaist-Prüfung (Schritt 7) überspringen, sobald im Ordnerbild eine
  Datensatzdatei der Kennung liegt, die nicht gelesen wurde; abgelaufene Löschmarke (Schritt 6) in diesem Fall
  zurückstellen und das Original nicht als gesehen merken. Verworfen: die Hashes des ungelesenen Originals im Buch
  merken – mehr Zustand im Buch für einen Fall, den ein späterer Durchgang ohnehin auflöst. Schritt 3 (Gewinnerwahl
  nur unter Gelesenem) braucht keine Änderung: Ein ungelesenes Original ist schon gesehen, sein Stand steht im Buch,
  und Schritt 4 vergleicht den Gewinner damit – eine ältere Kopie wird weder übernommen noch zurückgeschrieben (Test
  `olderCopyLosesAgainstUnreadOriginal`). Restfall ohne Buch-Eintrag (gesehenes Original, Eintrag fehlt) ist im
  Code nicht erreichbar (`recordSeen` nur nach Übernahme oder unterlegenem Vergleich mit vorhandenem Eintrag).
- **K2, Buchfelder:** zwei neue optionale Felder `lastLocalChangeAt`/`lastLocalChangeHash` in `LedgerEntry` statt
  `dirtySince` umzudeuten – `dirtySince` bleibt „ausstehend seit“ (für `dirtyIDs` und den Beitritt). Ein älteres Buch
  oder ein Beitritt (`lastLocalChangeAt == nil` bei ausstehendem Eintrag) übernimmt beim ersten Prüfen `dirtySince`
  als Zeitpunkt und merkt nur die Prüfsumme – so schiebt der Wechsel auf die neue Version keinen Zeitpunkt vor, und
  beim Beitritt gewinnt weiter der Ordner. Verworfen: `dirtySince = now` bei jeder Prüfung (schiebt den Zeitpunkt bei
  jedem Scan vor) und ein Zähler je Änderung (braucht trotzdem die Prüfsumme).
- **K3, Zugehörigkeit:** Ausweichnamen am Namen zuordnen (eindeutig, auch ohne Eingabe), Standardnamen nur über die
  neue Eingabe `ownedLessonFiles` (Inhalt bestimmt, ADR-0011 Entscheidung 2). Verworfen: Standardnamen per Heuristik
  (etwa „gehört dem, der keinen Ausweichnamen hat“) – falsch, wenn der Nachbar seine Datei gelöscht hat. Das Notiz-PDF
  einer Stunde bleibt liegen, wenn das Dokument für diese Stunde nur fremde Dateien hat.
- **K4:** additive Eingabe `sameDocumentFolder: Bool = true` statt einer Pfadvergleichs-Heuristik, weil der Planer
  nur Pfade relativ zum jeweiligen Dokumentordner sieht.
- **K5:** erster Treffer gewinnt (`uniquingKeysWith`), gleiche Kennung wird nie als aufgegeben geführt (gilt für alle
  Arten über `survivors` und für Stundenangaben). Unschädlich auch, falls doppelte Kennungen nie auftreten.
- **K6:** `remainder(of:)` → `remainders(of:)` (privat, einziger Aufrufer `bestCandidate`), liefert beide Kandidaten.
- **K7:** 256 MB je Eintrag. Begründung: entpackt werden nur XML-Teile (Folien, Beziehungen, `[Content_Types].xml`,
  Tabellenblätter beim Namensimport), die Kilobytes bis wenige Megabytes groß sind; Medien werden beim Schreiben
  gepackt kopiert. Das Test-Paket `Praesentation-Test.pptx` hat 30 KB. Verworfen: kleinere Grenze (z. B. 16 MB) –
  sehr große Folien mit eingebetteten Tabellen könnten sie reißen, ohne Sicherheitsgewinn gegenüber 256 MB.

## Beobachtet, nicht geändert (außerhalb des Auftrags)

- Notiz-PDFs tragen nur den Stamm im Namen (`Blatt – Notizen 8b 2026-11-17.pdf`); `Blatt.pdf` und `Blatt.png`
  erzeugen für dieselbe Stunde denselben PDF-Namen. Das ist eine Lücke in ADR-0011 (Dateinamen neben dem Dokument =
  Eingriff in Dateien der Lehrkraft, one-way) – Vorlage für den Doku-Worker bzw. eine Folge-ADR.
- `planRelink` von `Blatt.pdf` auf `Blatt.png` im selben Ordner (Test `relinkSameStemDoesNotSelfMerge`) überträgt
  nichts; die Standarddatei trägt dann weiter `document: "Blatt.pdf"` und wird von `PenNoteFileStore.read` für
  `Blatt.png` nicht als eigene erkannt. Unverändert gelassen (Verhalten durch bestehenden Test festgeschrieben).
