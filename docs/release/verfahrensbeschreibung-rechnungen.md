# Verfahrensbeschreibung: Rechnungen an Schulen

Stand: 2027-01-02, mit eigenen Konten für die Verwaltung (FR-18.8, FR-18.10, ADR-0034, ADR-0036). Sie beschreibt, wie Rechnungen entstehen, geschützt und aufbewahrt werden, damit der
Betreiber den Ablauf einer Prüferin oder einem Prüfer erklären kann. Sie ist keine Steuerberatung und von niemandem fachlich geprüft; offene Punkte
stehen am Ende. Ändert sich der Ablauf im Dienst, wird sie im selben Durchgang angepasst. Die Git-Historie dieser Datei zeigt die früheren Fassungen.

## 1. Womit gearbeitet wird

Alle Belege entstehen in der Verwaltung des Frontstage-Dienstes (`/admin`), einem selbst betriebenen Programm mit einer Datenbank. Ein zweites
Rechnungsprogramm gibt es nicht. Ausgaben, Steuererklärung und Bankanbindung gehören nicht dazu; für die Buchhaltung gibt es eine Ausfuhr. Absender,
Steuernummer und Bankverbindung stehen nur in der Datenbank, nie im öffentlichen Quelltext.

## 2. Ablauf

1. **Auftrag.** Der Betreiber legt ihn auf der Seite der Schule an: Zahl der Zugangscodes, Zeitraum, Positionen, Rabatt, Hinweis. Ein Entwurf ist frei
   änderbar und hat keine Nummer.
2. **Angebot,** freiwillig. Es ist ein PDF mit eigener Nummer. Der Betreiber lädt es herunter und verschickt es selbst. Ein neues Angebot zum selben
   Auftrag ersetzt das alte PDF; im Protokoll bleibt die alte Nummer.
3. **Annehmen.** Der Auftrag geht in die Lizenz der Schule ein. Endet er nicht später als die Lizenz, kommen seine Codes dazu. Endet er später, gelten
   sein Ende und seine Zahl an Codes statt der bisherigen, und zwar sofort, auch wenn er weniger Codes hat oder erst später beginnt. Die Seite zeigt die
   Lizenz vorher und nachher und warnt, wenn die Zahl schon vor dem Beginn sinkt (offen: Q-118 im PRD). Annehmen ist noch kein Beleg. Die Verwaltung
   zeigt jeden Auftrag an, dessen Codes gelten und der keine gültige Rechnung hat.
4. **Rechnung ausstellen.** Eine eigene Seite zeigt Empfänger, Betrag, Steuerart, Datum und Fälligkeit. Ausgestellt wird nur, was dort steht.
5. **Verschicken,** per E-Mail aus der Verwaltung oder von Hand mit Vermerk. Nichts geht ohne Knopfdruck hinaus.
6. **Zahlung.** Betrag und Tag trägt der Betreiber nach dem Kontoauszug ein, auch in Teilen. Eine Eintragung bleibt stehen; eine falsche wird mit
   einem Minusbetrag ausgeglichen.
7. **Erinnerung,** nur bei überfälligen Rechnungen: ein PDF mit dem offenen Betrag und einer neuen Frist von sieben Tagen, ohne Gebühr. Es wird nicht
   gespeichert, nur der Versand steht im Protokoll.
8. **Storno.** Eine ausgestellte Rechnung wird nie geändert. Ein Fehler wird durch eine eigene Stornorechnung über den ganzen Betrag aufgehoben, die
   Nummer und Datum der Rechnung nennt. Danach lässt sich der Auftrag berichtigen und neu berechnen. Schon eingegangenes Geld steht
   als „zu erstatten“ in der Übersicht, bis die Rückzahlung mit Minus eingetragen ist.

## 3. Nummern

| Beleg | Form |
|---|---|
| Angebot | `AN-JJJJ-NNNN` |
| Rechnung | `RE-JJJJ-NNNN` |
| Stornorechnung | `ST-JJJJ-NNNN` |

Jede Reihe beginnt in jedem Jahr bei 0001. Jahr und Datum richten sich nach der Zeit in Berlin. Die Nummer entsteht erst beim Ausstellen, zusammen mit
Inhalt und Dateien in einem einzigen Schritt: Scheitert er, ist auch keine Nummer verbraucht. Im laufenden Betrieb entsteht so keine Lücke. Nach einer
Rücksicherung kann in der Datenbank eine entstehen; warum und wie sie erklärt wird, steht in Abschnitt 7.

## 4. Was eine ausgestellte Rechnung festhält

Inhalt, Absender, Empfänger und Steuerart werden so gespeichert, wie sie beim Ausstellen waren. Dazu kommen zwei Dateien, jede mit Prüfsumme (SHA-256):

- ein PDF/A-3 mit eingebetteten Rechnungsdaten (ZUGFeRD, Profil EN 16931),
- eine XML-Datei: eine XRechnung, wenn der Empfänger eine E-Mail-Adresse hat, sonst die Rechnungsdaten aus dem PDF.

Ein Beleg über 0,00 € (etwa eine Nachbestellung, die der Mindestbetrag schon abdeckt) bekommt ebenfalls Nummer und Dateien. Statt Frist und Bankverbindung
steht darin „Es ist nichts zu zahlen.“

Beide werden danach nie neu erzeugt. Bei jedem Herunterladen prüft der Dienst die Prüfsumme und meldet eine Abweichung, statt die Datei auszuliefern.
Ob die Formate stimmen, prüfen offizielle Werkzeuge an erfundenen Musterbelegen bei Änderungen am Dienst, nicht an jeder einzelnen Rechnung.

## 5. Schutz vor Änderung

- Die Datenbank selbst weist jedes Ändern, Ersetzen und vorzeitige Löschen von Rechnungen und Zahlungen ab, auch wenn das Programm einen Fehler hätte.
- Das **Protokoll** wächst nur und lässt sich auch nach Ablauf der Fristen nicht löschen. Es nennt Zeitpunkt, Vorgang und Nummer oder Kennung für:
  Angebot, Annehmen, Ablehnen und Zurücknehmen, Ausstellen, Storno, Zahlung, Versand, geänderte Einstellungen und das Löschen von Belegen und ihren
  Aufträgen nach Ablauf der Frist. Dazu kommen Änderungen an den
  Konten der Verwaltung. Seit es Konten gibt, hält jeder Eintrag fest, welches Konto gehandelt hat, als Kennung; die Seite zeigt den Namen dazu, nach dem
  Löschen des Kontos „gelöschtes Konto“. Namen, Beträge und die früheren Werte einer Einstellung stehen nicht darin. Die letzten Änderungen an den Einstellungen
  zeigt die Seite der Einstellungen zu Rechnungen. Eine E-Mail, die sicher nicht hinausging, steht ebenfalls nicht darin.
- **Ohne Eintrag gelöscht** werden ein Entwurf, der nie angeboten oder angenommen war, und eine Schule ohne Rechnung. Mit der Schule verschwinden auch ihre
  angebotenen und angenommenen Aufträge samt Angebots-PDF. Frühere Einträge dazu, etwa zum Angebot, bleiben im Protokoll stehen.
- **Grenze:** Wer vollen Zugriff auf den Server und die Datenbankdatei hat, könnte diesen Schutz entfernen. Dagegen helfen nur der beschränkte Zugriff
  (Abschnitt 6) und die Sicherungen auf einem zweiten Gerät (Abschnitt 7).

## 6. Zugriff

Jede Person hat ein eigenes Konto mit E-Mail-Adresse, Passwort und einem Einmalcode aus einer Authenticator-App; der Code ist Pflicht. Eine Sitzung endet
nach acht Stunden. Es gibt zwei Rollen:

| Rolle | Darf |
|---|---|
| Inhaber | alles, auch Konten, Einstellungen zu Rechnungen und das Löschen nach Ablauf der Frist |
| Mitarbeit | Aufträge, Rechnungen, Stornos, Zahlungen, Versand und Ausfuhr; keine Einstellungen, kein Löschen |

Ein Inhaber lädt ein, sperrt und löscht Konten. Eine Sperre wirkt sofort. Wird ein Konto gelöscht, lässt sich der Name zu älteren Einträgen nicht mehr
anzeigen; wer früher Rechnungen bearbeitet hat, wird deshalb besser gesperrt als gelöscht.

**Bis das erste Konto angelegt ist,** gilt ein gemeinsames Passwort des Betreibers mit abschaltbarem zweiten Faktor. Ohne ihn ist nur das Anlegen von
Schulen, Rechnungsempfängern und Aufträgen gesperrt; Ansehen, Ausstellen, Stornieren und Löschen gehen dann mit dem Passwort allein. Einträge aus dieser
Zeit nennen keine Person.

Namen, Anschriften, Positionen und Dateien liegen verschlüsselt in der Datenbank; lesbar sind dort Kennungen, Nummern, Datumsangaben, Beträge und
Zustände. Der Schlüssel (`DATA_KEY`) steht nicht in der Datenbank. Geht er verloren, sind auch alle Belege verloren. Die Verschlüsselung schützt
Datenbankdatei und Sicherungen, nicht den laufenden Server: Wer Zugriff auf den Server und damit auf den Schlüssel hat, kann alles lesen.

## 7. Sicherung und Rücksicherung

- Der Dienst sichert die ganze Datenbank samt Belegen beim Start, täglich und nach jeder Rechnung und jedem Storno in den Ordner `BACKUP_DIR`. Jede
  Datei ist mit demselben Schlüssel verschlüsselt und wird nach dem Schreiben geöffnet und geprüft.
- Aufbewahrt werden die 30 neuesten Tage mit einer Sicherung. Gelöschte Daten bleiben so lange noch in den Sicherungen.
- Ist die letzte Sicherung älter als zwei Tage oder fehlt sie, stellt der Dienst keine Rechnung aus; die Übersicht weist darauf hin.
- Zurückgespielt wird mit einem Befehl in einen leeren Datenordner (`server/README.md`, „Sicherung“). **Danach fehlt alles, was nach der Sicherung
  geschah:** Belege, Zahlungen, Versandvermerke, Einträge im Protokoll, geänderte Aufträge, Lizenzen und Einstellungen. Zahlungen lösen selbst keine
  Sicherung aus. Der Betreiber
  - gibt beim Zurückspielen die höchste vergebene Nummer jeder Reihe an (`--last-number`), damit keine doppelt vergeben wird. Fehlen Belege, entsteht
    dadurch bewusst eine Lücke in der Datenbank. Erklärt wird sie durch die aufbewahrten PDF der fehlenden Belege; deshalb jedes ausgestellte PDF auch
    außerhalb des Dienstes ablegen,
  - trägt Zahlungen zu den vorhandenen Rechnungen anhand des Kontoauszugs nach, ebenso Versandvermerke,
  - prüft, ob eine Rechnung storniert war, deren Stornorechnung jetzt fehlt: Sie erscheint wieder als gültig,
  - löscht erneut, was seit der Sicherung gelöscht oder abgelehnt wurde. Das Anfrageformular für Schulen ist danach ausgeschaltet,
  - prüft die Inhaber und entsperrt die Mitarbeit einzeln: Ihre Konten sind nach der Rücksicherung gesperrt.

## 8. Aufbewahrung und Löschen

Jeder Beleg bleibt bis zum 31. Dezember des achten Jahres nach dem Ausstellungsjahr: eine Rechnung aus 2027 bis zum 31.12.2035. Der Dienst löscht
danach nichts von selbst. Die Übersicht meldet, was gelöscht werden darf; der Betreiber löscht jede Rechnung einzeln über eine Bestätigungsseite. Mit
ihr gehen ihre Stornorechnung, Zahlungen und Dateien, mit dem letzten Beleg auch der Auftrag. Eine stornierte Rechnung wartet, bis auch die Frist
ihrer Stornorechnung um ist. Eine Schule mit Rechnung lässt sich nur archivieren.

## 9. Ausfuhr

Unter „Rechnungen › Herunterladen“ liefert der Dienst für einen Zeitraum:

- die Liste der Rechnungen und Stornorechnungen nach Rechnungsdatum (CSV),
- die Liste der Zahlungen nach dem Tag des Eingangs (CSV), eine Zeile je Bewegung, Erstattungen und Korrekturen mit Minus. Die Summe eines Jahres ist der
  eingegangene Umsatz auf der Seite „Rechnungen“, ohne den Umsatz außerhalb,
- ein ZIP mit allen PDF und XML des Zeitraums, beiden Listen und den Prüfsummen.

Die Dateien sind unverschlüsselt. Ist ein Beleg beschädigt, gibt es keine unvollständige Datei, sondern eine Meldung mit der
Nummer.

## 10. Was der Betreiber selbst tut

- Steuerart mit dem Steuerberater klären und eintragen; der Dienst stellt sie nie von selbst um. Umsätze außerhalb (App Store, andere Tätigkeiten) als
  Jahressumme nachtragen.
- Zahlungseingänge mit dem Konto abgleichen, Erstattungen nach einem Storno auszahlen und mit Minus eintragen.
- Den Umsatz im Blick behalten: Die Übersicht zeigt den des laufenden Jahres, sobald es eine Rechnung gibt, und weist ab 80 % einer Grenze darauf hin,
  solange die Kleinunternehmerregelung eingetragen ist.
- Den Ordner der Sicherung auf ein zweites Gerät legen und gelegentlich eine Rücksicherung üben; beides kann der Dienst nicht prüfen.
- `DATA_KEY` und Wiederherstellungscodes getrennt vom Server aufbewahren.
- Angebote, selbst verschickte E-Mails und Schriftwechsel aufbewahren, soweit das nötig ist; der Dienst legt keine Kopie verschickter E-Mails ab.
- Vor dem elektronischen Versand auf die Zustimmung des Empfängers achten. Sie wird beim Rechnungsempfänger vermerkt; fehlt der
  Vermerk, warnt der Dienst beim Verschicken, sperrt aber nicht.

## Offen

- Steuerart und Gewerbe (Q-116 im PRD).
- Ob diese Beschreibung, das Muster einer Rechnung und die Berechnung des Umsatzes genügen: mit dem Steuerberater klären. Schritte dazu:
  [Prüfliste](pruefliste.md), Abschnitt 22.
