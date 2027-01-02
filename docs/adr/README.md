---
status: ready
ready-since: 2026-11-13
date: 2026-11-13
---

# Architekturentscheidungen

Ebenenkopf der ADRs; Stand der ADR-Ebene steht hier, die einzelnen ADRs liegen als Dateien in diesem Ordner.

Die ADR-Dateien daneben tragen MADR-Statuswerte (`proposed`, `accepted`, …), dieses README die Dokumentwerte (`draft | clarifying | ready | not-needed`).

Hier steht bewusst keine Liste der ADRs.

## Open Questions

- ~~Q-14~~: Identität der Unterrichtsstunde → answered 2026-11-13: ADR-0005 accepted
- ~~Q-15~~: Abfragehäufigkeit Schulmanager → answered 2026-11-13: ADR-0004 accepted

- ~~Q-17~~: Ort der Stiftnotizen → answered 2026-11-13: ADR-0006 accepted

Offen und für die ADR-Ebene relevant, aber anderswo geführt: Q-16 im PRD (liefern Lehrerkonten
Stundenplan und Vertretungen?); Q-18 in `docs/ARCHITECTURE.md` (AutoSpeichern über die Office-Adresse
auf iPadOS).

Freigegeben von Andreas am 2026-11-13: keine ADR mit `reversibility: one-way` ist `proposed`. Das gilt
auch nach ADR-0006 (am selben Tag von Andreas entschieden und `accepted`).

Ergänzt 2026-11-16: ADR-0014 (Rückmeldung per E-Mail über das System, ohne eigenen Server) ist
`two-way` und `accepted` (Entscheidung von Andreas delegiert); die Freigabe oben gilt unverändert. Offen und
anderswo geführt: Q-42 im PRD (Empfangsadresse und Datenschutz).

Ergänzt 2026-11-16: ADR-0015 (Rückmeldung an einen eigenen Dienst im Container, `Amends: ADR-0014`) ist
`two-way` und `accepted` und führt den neuen Bereich `dienst` ein; NFR-2 ist dafür geändert. Offen und im PRD geführt:
Q-43 (Domain und Hoster), Q-44 (Impressum und Datenschutz), Q-45 (Aufbewahrungsfrist).

Ergänzt 2026-11-20: ADR-0016 (Schulmanager-Anbindung abgeschaltet, Baustein bleibt im Code, `Amends: ADR-0004`) ist
`two-way` und `accepted` (Wunsch von Andreas: ungeklärte Zulässigkeit, Recht und Datenschutz); die Freigabe oben gilt
unverändert.

Ergänzt 2026-11-30: ADR-0017 (Arbeitszeit als abgeglichene Einträge, laufende Erfassung als Eintrag ohne Ende) ist
`one-way` und `accepted`; Entscheidung von Andreas delegiert (Vorgabe vom 2026-11-15), getroffen am 2026-11-30. Die
Freigabe oben gilt damit fort: keine `one-way`-ADR ist `proposed`.

Ergänzt 2026-11-30: ADR-0018 (Widget, Live-Aktivität und Kurzbefehle schreiben nur über App Intents im App-Prozess,
lesen einen Schnappschuss aus der App-Gruppe) ist `two-way` und `accepted`; Entscheidung delegiert.

Ergänzt 2026-12-01: ADR-0019 (Präsentationen über die Folien-Fassung von OneDrive anzeigen, Striche als PowerPoint-Freihand
zurückschreiben, `Amends: ADR-0003, ADR-0011`) ist `one-way` und `accepted`; Entscheidung von Andreas („beides“) und
delegiert. Die Freigabe oben gilt fort.

Ergänzt 2026-12-04: ADR-0020 (Datenformat versioniert und nur additiv erweitern, `Amends: ADR-0002, ADR-0012`) ist
`one-way` und **`accepted`**: Empfehlung aus dem Review vom 2026-12-03, von Andreas am 2026-12-04 angenommen
(One-way-Entscheidungen werden seit 2026-12-04 nicht mehr delegiert). Die Freigabe oben gilt wieder: keine `one-way`-ADR ist `proposed`.

Ergänzt 2026-12-12: ADR-0021 (Namen von Schülerinnen und Schülern für den Sitzplan speichern, so wenig wie möglich)
ist `one-way` und **`accepted`**: von Andreas am 2026-12-12 entschieden, Option 1 mit E1 bis E4 jeweils „ja“. Die
Freigabe oben gilt fort: keine `one-way`-ADR ist `proposed`.

Ergänzt 2026-12-12: ADR-0022 (OneDrive-Material direkt wählen, ohne Ordnerfreigabe, `Amends: ADR-0003`) ist `one-way`
und **`accepted`**: Entscheidung von Andreas nach der ersten TestFlight-Rückmeldung. Die Freigabe oben gilt fort.

Ergänzt 2026-12-12: ADR-0023 (Ferien live aus der OpenHolidays API, übernommene Zeiträume mit Herkunft) ist `one-way`
und **`accepted`**: Entscheidung von Andreas, gegen die Empfehlung „mitgeliefert“ der Prüfnotiz
`docs/research/ferien-quellen.md`. Die Freigabe oben gilt fort. Offen und im PRD geführt: Q-63 (Aufbewahrung der
Serverprotokolle bei OpenHolidays).

Ergänzt 2026-12-16: ADR-0024 (Sitzplan mit Namen nur nach Bestätigung im Dialog am Zweitbildschirm,
`Amends: ADR-0021`) ist `two-way` und `accepted`: Vorgabe von Andreas vom 2026-12-16 zu E4. Offen und im PRD geführt:
Q-72 (Blatt „Sitzplan“ bei Bildschirmspiegelung).

Ergänzt 2026-12-16: Zwei Hinweise zum Lesen, ohne eine ADR umzuschreiben. ADR-0024 nennt den Bildschirm, den sie meint,
„Klassenbildschirm“; nach dem Glossar ist das der Zweitbildschirm (der Klassenbildschirm ist einer seiner Inhalte). Ihr
Frontmatter sagt `area: daten`, beschrieben ist sie im Architecture Doc unter `anzeige`. ADR-0002 trägt
`superseded by ADR-0010`; die iCloud-Regeln daraus gelten weiter (ADR-0010, ADR-0020; offen als Q-89).

Ergänzt 2026-12-29: ADR-0025 (dieselbe App auch fürs iPhone, dort nur die Arbeitszeit,
`Amends: ADR-0001, ADR-0012, ADR-0018`) ist `one-way` und **`accepted`**: Vorschlag samt Folgen Andreas am 2026-12-29
vorgelegt und von ihm angenommen; die Einzelregeln sind delegiert. Die Freigabe oben gilt fort. Offen und im PRD geführt:
Q-105 („Frei“ und Korrekturstapel abgleichen).

Ergänzt 2026-12-29: ADR-0026 (neue Striche beim Schließen direkt in die Präsentation speichern, `Amends: ADR-0019`) ist
`one-way` und **`accepted`**: Vorgabe von Andreas vom 2026-12-29; die Einzelregeln sind delegiert. Die Freigabe oben gilt
fort.

Ergänzt 2026-12-30: ADR-0027 (Arbeitszeit sofort auf allen Geräten: schnelle Abfrage und inhaltsloses Gerätesignal,
`Amends: ADR-0017`) ist `two-way` und **`accepted`**: Auftrag von Andreas vom 2026-12-30, der Weg ist delegiert.

Ergänzt 2026-12-30: ADR-0028 (Pause der Arbeitszeit als Kennzeichnung am Eintrag, `Amends: ADR-0017`) ist `two-way` und
**`accepted`**: Wunsch von Andreas vom 2026-12-30, der Weg ist delegiert.

Ergänzt 2026-12-30: ADR-0029 (Nutzungsdaten nur mit Zustimmung und nur als Summen, `Amends: ADR-0015`) ist `one-way` und
**`accepted`**: Entwurf Andreas am 2026-12-30 vorgelegt und von ihm angenommen; die Einzelregeln sind delegiert. Die Freigabe oben
gilt fort. Offen und im PRD geführt: Q-107 (Zeitpunkt der Freischaltung).

Ergänzt 2026-12-30: ADR-0030 (Ausschnitte an der Zuordnung, Links als eigene Datensatzart, `Amends: ADR-0003`) ist `one-way` und
**`accepted`**: Entwurf Andreas am 2026-12-30 vorgelegt und von ihm angenommen; die Einzelregeln sind delegiert. Die Freigabe oben gilt
fort. Q-108 (YouTubes Pflicht „für Kinder“) ist seit 2027-01-02 beantwortet.

Ergänzt 2026-12-31: ADR-0031 (sensible Daten vor dem Speichern in der App verschlüsseln, `Amends: ADR-0012, ADR-0020, ADR-0021`) ist
`one-way` und **`accepted`**: Vorgabe und Entscheidung von Andreas am 2026-12-31 (Wiederherstellungscode und Ausnahmen jeweils „ja“, Q-109).
Die Freigabe oben gilt fort.

Ergänzt 2026-12-31: ADR-0032 (Form der Verschlüsselung, `Amends: ADR-0012, ADR-0020, ADR-0031`) ist `one-way` und **`accepted`** als Umsetzung
von ADR-0031; die Einzelregeln sind delegiert.

Ergänzt 2027-01-01: ADR-0033 (Schulversion als eigene App mit Schullizenz, signierter Bestätigung und Funktionsfreigabe, `Amends: ADR-0015`) ist
`one-way` und **`proposed`**: Weg von Andreas gewählt, angenommen wird sie erst nach der Antwort von Apple (Q-114 im PRD). Bis dahin gilt die
Freigabe oben für sie nicht, und nichts daraus wird gebaut. Offen und im PRD geführt: Q-115 (Vertrieb am Mac), Q-117 (Auftragsverarbeitung).

Ergänzt 2027-01-01: ADR-0034 (Rechnungen im eigenen Dienst, `Amends: ADR-0015`) ist `one-way` und **`accepted`**: Entscheidung von Andreas vom
2027-01-01. Offen und im PRD geführt: Q-116 (Steuerart und Gewerbe).

Ergänzt 2027-01-01: ADR-0035 (Jahresabo und Monatsabo neben dem Einmalkauf) ist `one-way` und **`accepted`**: Angebote und Preise von Andreas am
2027-01-01 angenommen; die Regeln zu Quelle, Ablauf und gescheiterter Abbuchung sind delegiert. Die Freigabe oben gilt fort.

Ergänzt 2027-01-02: ADR-0036 (Konten und Rollen in der Verwaltung, `Amends: ADR-0015`) ist `two-way` und **`accepted`**: Grundzüge von Andreas am
2027-01-02 freigegeben, Einzelheiten delegiert. Die Freigabe oben gilt fort.
