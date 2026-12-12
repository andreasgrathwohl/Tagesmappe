# Prüfnotiz — Quellen für Schulferien (FR-7.1, Q-62)

Stand: 2026-12-12. Befunde mit Quelle, **keine Entscheidung**. Was nicht geprüft werden konnte, steht als „nicht geprüft“;
nichts davon ist erschlossen. Gesetzliche Feiertage sind nicht Teil dieser Notiz: Sie werden im Kern berechnet
(`PublicHolidays`), weil sie sich aus Gesetzen und der Osterformel ergeben.

## Befunde je Quelle

### KMK-Ferientermine

- Die KMK führt die Termine nicht selbst, sondern verlinkt die Ferienseiten der 16 Länder. Das Sekretariat veröffentlicht
  eine Übersicht je Schuljahr als PDF (2025/26 bis 2028/29) und die Termine des laufenden Schuljahrs als `.ics`-Dateien.
  Die Sommerferien sind für 2025 bis 2030 langfristig abgestimmt, die übrigen Termine „bestimmen“ die Länder und melden sie
  dem Sekretariat. Archiv ab 1952/53. <https://www.kmk.org/service/ferien.html>, <https://www.kmk.org/service/ferienregelung.html>
- Lizenz oder Nutzungsbedingungen für die Termine stehen auf der Seite nicht; nur „© KMK 2026“ im Fußbereich. Eine
  ausdrückliche Weiterverwendung in einer App ist damit nicht belegt (nicht geprüft: Impressum, Nutzungsbedingungen).
- Vorlauf: Sommerferien bis 2030, Gesamtübersicht (PDF) 4 Schuljahre, `.ics` nur das laufende Schuljahr (Seitenstand 2026/27).
- Eine Programmierschnittstelle gibt es nicht; die `.ics`-Dateien und PDFs sind Dateien auf kmk.org.

### OpenHolidays API (openholidaysapi.org)

- Offenes Datenprojekt mit REST-Schnittstelle, Antworten als JSON oder iCal, 36 Länder, Abfrage höchstens 3 Jahre je Anfrage.
  <https://www.openholidaysapi.org/>
- Daten im Repository `openpotato/openholidaysapi.data`, Lizenz **ODbL-1.0** (Namensnennung, Weitergabe unter gleichen
  Bedingungen bei abgeleiteten Datenbanken). Deutschland mit Feiertagen und Schulferien **ab 2012**, Länder-Untergliederung
  laut Projekt abfragbar; Vollständigkeit aller 16 Länder wurde hier nicht je Land nachgeprüft.
  <https://github.com/openpotato/openholidaysapi.data>
- Datenherkunft je Land steht unter `openholidaysapi.org/en/sources/`; die Seite war beim Abruf nicht erreichbar (404), die
  Herkunft ist daher **nicht geprüft**. Gepflegt von der Gemeinschaft (Pull Requests, Issues; 21 offene Issues, 31 offene
  Pull Requests zum Abrufzeitpunkt).
- Verfügbarkeit, Ratenbegrenzung und Datenschutz der gehosteten Schnittstelle: auf der Startseite nicht angegeben, die
  Datenschutzseite war nicht abrufbar (nicht geprüft). Die Rohdaten lassen sich als Dateien beziehen und mitliefern.

### ferien-api.de

- Dienst und Code (Spring Boot/Kotlin, Lizenz MIT) im Repository `paulbrejla/ferien-api`; die Daten liegen als
  `ferien_<Land>.ics` in einem getrennten Repository `ferien-api-data`. Die MIT-Lizenz gilt für den Code; eine Datenlizenz
  wurde nicht gefunden. <https://github.com/paulbrejla/ferien-api>
- Der Dienst begrenzt Anfragen „aggressiv“; wer mehr braucht, soll selbst hosten (Angabe im Repository). Beim Abruf der
  Webseite kam HTTP 429.
- Datenstand, Jahre im Voraus und Aktualität: nicht geprüft (Repository nennt keine Jahre, kein Commit-Datum sichtbar).
- Ein einzelner privater Betreiber; Ausfall und Einstellung sind nicht ausgeschlossen (Einschätzung, kein Beleg).

### ICS-Dateien der Kultusministerien

- Die Länderseiten sind über den Bildungsserver verlinkt (<https://www.bildungsserver.de/Ferienkalender-280-de.html>); ob
  und in welchem Format jedes der 16 Länder eine `.ics` anbietet, wurde **nicht Land für Land geprüft**. Befund der
  Suche: Es gibt keine einheitliche Schnittstelle; Dateien und Adressen unterscheiden sich je Land.
- Die KMK bietet die `.ics` für alle Länder gebündelt (siehe oben); Drittanbieter wie schulferien.eu bieten Abos, geben aber
  als Herkunft die Beschlüsse der Kultusministerien an und raten zum Abgleich mit dem Ministerium.

### Mitgelieferte Daten im App-Bundle

- Wie weit die Länder im Voraus festlegen: laut KMK sind Sommerferien bis 2030 abgestimmt, die übrigen Ferien meist nur für das
  laufende und das nächste Schuljahr veröffentlicht (Seite zeigt Gesamtübersichten bis 2028/29). Mitgelieferte Daten wären
  daher mit der Zeit lückenhaft, und die Termine einzelner Ferien können sich nachträglich ändern (KMK-Archiv zu 2020/21:
  Abweichungen wegen der Pandemie).
- Offline und ohne Datenabfluss; Pflege durch ein App-Update je Jahr. Ein App-Update braucht den App-Store-Weg (TestFlight/Prüfung).

## Vergleich nach den Kriterien

| Kriterium | KMK-Dateien | OpenHolidays | ferien-api.de | Länder-ICS | im Bundle |
|---|---|---|---|---|---|
| Personenbezug beim Abruf | Abruf einer statischen Datei; ohne Konto, sonst IP und Zeit im Serverprotokoll | Abruf bei fremdem Dienst; IP im Serverprotokoll, Datenschutzseite nicht geprüft | wie OpenHolidays, Betreiber privat | je Land | keiner |
| Was das Gerät verlässt | Anfrage nach einer Datei, nur Land und Schuljahr ergeben sich aus der Datei | Anfrage mit Land und Zeitraum | Anfrage mit Land | wie KMK | nichts |
| Verlässlichkeit | amtliche Übersicht der Länder; Angabe „Länderportale maßgeblich“ | Gemeinschaftsdaten, Herkunft nicht geprüft | privater Dienst, Datenstand nicht geprüft | amtlich, aber uneinheitlich | so aktuell wie die letzte Version |
| Lizenz | nicht angegeben | ODbL-1.0 | Code MIT, Daten unklar | nicht geprüft | folgt der Quelle |
| Pflegeaufwand | Format wechselt vermutlich je Jahr (PDF/ICS), Entwickler müsste auswerten | gering (JSON), Schnittstelle fremd | gering, Abhängigkeit von einer Person | hoch (16 Formate) | jährlich Daten erneuern, App-Update |
| Offline | nach Download | nach Download und Zwischenspeicher | wie OpenHolidays | wie KMK | ja |

## Empfehlung (Empfehlung, kein Beschluss)

Die Ferien aus **mitgelieferten Daten** ableiten, die ein Skript beim Entwickler jährlich aus den Rohdaten von OpenHolidays
(ODbL, Deutschland ab 2012, mit Namensnennung) erzeugt und gegen die KMK-Übersicht abgleicht; die App liest sie offline,
die Lehrkraft kann jeden Tag von Hand korrigieren (FR-7 bleibt maßgeblich). Gründe: Kein Abruf, also kein Personenbezug und
kein Ausfall; die Lizenz ist die einzige ausdrücklich belegte; die KMK-Dateien dienen als amtliche Gegenprobe, weil für sie
keine Nutzungsbedingungen belegt sind. Zu beachten: Die ODbL verlangt Namensnennung (Hilfe oder Über-Seite der App) und gilt
für abgeleitete Datenbanken; der Vorlauf bleibt kurz (nächstes Schuljahr verlässlich, Sommerferien länger), ein später
nachlieferbarer Datenstand aus dem Rückmeldedienst (ADR-0015) wäre eine Erweiterung, die eine eigene Entscheidung braucht.

## Offen und nicht geprüft

- Datenherkunft je Land bei OpenHolidays und ihre Vollständigkeit für alle 16 Länder.
- Nutzungsbedingungen der KMK für die Termine (Impressum).
- Datenschutzerklärung und Verfügbarkeit von OpenHolidays und ferien-api.de.
- Ob und wie jedes Land eine `.ics`-Datei anbietet.
