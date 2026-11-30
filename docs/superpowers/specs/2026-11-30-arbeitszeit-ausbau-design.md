# Arbeitszeit – Ausbau: Widget, Live-Aktivität, Kurzbefehle, Mac-Menüs, Rückgängig — Design

Stand 2026-11-30. Wunsch von Andreas am 2026-11-30 zu den offenen Punkten aus Teilplan 15 („Rückgängig und Entf-Taste
beim Löschen, Menübefehle und Tastenkürzel am Mac, und Widget/Live-Aktivität/Kurzbefehle“): „bauen“. Einzelentscheidungen
delegiert (Vorgabe vom 2026-11-15), hier als solche gekennzeichnet. Baut auf `2026-11-30-arbeitszeit-design.md` auf.

## Absicht

Die Arbeitszeit soll sich starten und stoppen lassen, ohne erst die App zu öffnen und den Bereich zu suchen – vom
Sperrbildschirm, vom Home-Bildschirm, per Siri, am Mac aus der Menüleiste und mit Tastenkürzeln. Löschen soll sich wie
überall bei Apple zurücknehmen lassen.

- **Ziele:** (1) Widget auf iPad und Mac mit laufender Dauer, Stopp und Schnellstart; (2) Live-Aktivität auf dem
  iPad-Sperrbildschirm mit Stopp; (3) Kurzbefehle und Siri: starten (mit Tätigkeit), stoppen, „Arbeitszeit heute“;
  (4) Mac: Menü „Arbeitszeit“ mit Tastenkürzeln (auch iPad mit Tastatur) und Uhr in der Menüleiste; (5) Löschen sofort,
  mit Rückgängig (⌘Z, Hinweis mit Knopf) und Entf-Taste am Mac.
- **Nicht-Ziele:** Steuerelement im Kontrollzentrum (Berichte über nicht ausgeführte Intents aus Controls, später
  prüfen); Apple Watch; Push-Aktualisierung von Live-Aktivitäten über einen Server (NFR-2).
- **Anti-Ziele:** Widget oder Live-Aktivität schreiben an der Datenhaltung vorbei (zweiter Schreiber auf dieselbe
  Speicherdatei, eigener Abgleich); ein Kurzbefehl öffnet die App, obwohl er nur stoppen soll.

## Ansätze

- **Gewählt: Alle Schreibvorgänge laufen im App-Prozess über App Intents; Widget und Live-Aktivität lesen nur einen
  kleinen Schnappschuss aus einer App-Gruppe.** Die Intents (Start, Stopp, Wechsel) übernehmen `LiveActivityIntent`; laut
  Apple führt das System sie dann im Prozess der App aus, auch wenn der Knopf im Widget oder in der Live-Aktivität sitzt
  (sonst liefe ein Knopf-Intent im Prozess der Erweiterung). Kurzbefehle und Siri laufen ohnehin im App-Prozess. Die App
  schreibt nach jeder Änderung den Schnappschuss (laufende Erfassung, heute, diese Woche, Schnellstart-Tätigkeiten) in
  die App-Gruppe und lädt die Widgets neu. Speicherdatei und Abgleich bleiben unverändert.
- Verworfen: **Speicherdatei in die App-Gruppe verlegen, Widget liest und schreibt SwiftData direkt.** Zwei Prozesse
  an einer gespiegelten Speicherdatei (iCloud) bzw. am Buch des OneDrive-Abgleichs; Verlegen bestehender Daten; Berichte
  über gebrochenen Abgleich zwischen App und Erweiterung seit iOS 18.
- Verworfen: **Befehls-Eingang in der App-Gruppe** (Widget legt „Stopp um 15:10“ ab, die App holt es beim nächsten
  Start ab). Kein zweiter Schreiber, aber das andere Gerät erfährt den Stopp erst, wenn die App auf diesem Gerät wieder
  läuft.
- Verworfen für den Mac: **eigenes Hilfsprogramm in der Menüleiste.** `MenuBarExtra` in der App genügt; die App läuft
  am Mac ohnehin, solange die Uhr sichtbar sein soll.

## Verhalten

### Schnappschuss (für Widget und Live-Aktivität)

Laufende Erfassung (Kennung, Tätigkeit, Beginn, Klasse), Minuten heute und diese Woche ohne die laufende, Wochensoll
dieser Woche, bis zu vier Schnellstart-Tätigkeiten (die meistgenutzten der letzten 30 Tage nach Minuten, ohne
Unterricht, wenn Unterricht automatisch zählt; aufgefüllt in Listenreihenfolge), Zeitpunkt. Geschrieben nach jeder
Änderung der Daten (eigene oder vom anderen Gerät, auch im Hintergrund nach einer Fernänderung) und beim Wechsel in
den Vordergrund. Ohne Daten oder ohne App-Gruppe: Widget zeigt „Öffne Frontstage einmal“.

### Widget „Arbeitszeit“ (iPad und Mac)

- Klein: läuft → Tätigkeit, Klasse, laufende Dauer (`Text(timerInterval:)`, zählt ohne Neuladen), Knopf „Stoppen“;
  läuft nicht → „Heute 3 Std., 20 Min.“ und Knopf der meistgenutzten Tätigkeit.
- Mittel: zusätzlich Woche „24 Std. von 41 Std.“ und bis zu vier Schnellstart-Knöpfe (bei laufender Erfassung „Wechseln“).
- iPad-Sperrbildschirm (`accessoryRectangular`): Tätigkeit und laufende Dauer bzw. „Heute …“.
- Tippen außerhalb der Knöpfe öffnet die App im Bereich Arbeitszeit (`frontstage://worktime`).

### Live-Aktivität (iPad)

- Startet, sobald auf diesem Gerät eine laufende Erfassung bekannt ist (eigener Start, Kurzbefehl, Widget oder vom
  anderen Gerät beim nächsten Aktivwerden bzw. Hintergrund-Abgleich); endet beim Stopp. Wechsel aktualisiert sie.
- Zeigt Tätigkeit, Klasse, „seit 14:05“ und die laufende Dauer; Knopf „Stoppen“. Abschaltbar in den Einstellungen der
  Arbeitszeit („Auf dem Sperrbildschirm zeigen“, Vorgabe an, je Gerät).
- Kosten: Stoppt das andere Gerät, endet die Live-Aktivität erst, wenn dieses Gerät den Abgleich erhält.

### Kurzbefehle und Siri

- „Arbeitszeit starten“ (Parameter Tätigkeit, optional Klasse als Text), „Arbeitszeit stoppen“, „Arbeitszeit heute“
  (antwortet „Heute 3 Std., 20 Min., diese Woche 24 Std. von 41 Std.“ und ob gerade etwas läuft). Als App-Kurzbefehle mit
  deutschen Sätzen („Starte Korrektur in Frontstage“). Starten mit laufender Erfassung = Wechseln. Läuft nichts, sagt
  Stoppen das.

### Mac: Menü und Menüleiste

- Menü „Arbeitszeit“ (Mac-Menüleiste und Tastaturkürzel am iPad): „Starten“ (Untermenü der Tätigkeiten), „Stoppen“ ⌥⌘.,
  „Nachtragen …“ ⌥⌘N, „Einträge“ ⌥⌘E, „Arbeitszeit zeigen“ ⌥⌘A. Stoppen ist ohne laufende Erfassung deaktiviert.
  Nachtragen und Einträge wechseln in den Bereich und öffnen das Blatt.
- Uhr in der Menüleiste (`MenuBarExtra`, nur Mac): läuft → Symbol mit laufender Dauer, sonst nur Symbol. Menü:
  Tätigkeit und Dauer, Stoppen, Wechseln zu …, Starten …, „Arbeitszeit öffnen“. Abschaltbar („In der Menüleiste
  zeigen“, Vorgabe an, je Gerät).

### Löschen mit Rückgängig

- Löschen (Wischen, Kontextmenü, am Mac Entf-Taste auf dem ausgewählten Eintrag) wirkt sofort, ohne Rückfrage – die
  Rückfrage aus Teilplan 15 entfällt (HIG: umkehrbare Aktionen nicht bestätigen lassen, sondern rückgängig machbar).
- Danach unten ein Hinweis „Eintrag gelöscht“ mit „Rückgängig“ (verschwindet nach 6 s) und ⌘Z über den Rückgängig-Manager
  des Fensters. Rückgängig stellt den Eintrag mit derselben Kennung wieder her, auch eine laufende Erfassung, sofern
  inzwischen keine andere läuft (sonst als beendet beim Beginn der jüngeren).

## Technik (für die Planung)

- Kern: `WorkTimeSnapshot` (Codable) mit Erzeugung aus Einträgen und Unterrichtszeit, `WorkTimeQuickActivities`.
- Gemeinsamer Ordner `Shared/` (App und Erweiterung): Snapshot-Zugriff über die App-Gruppe, `ActivityAttributes`,
  Intents. In der Erweiterung ist `perform()` ein Platzhalter (Bedingung `FRONTSTAGE_APP` nur im App-Ziel).
- Neue Ziele `FrontstageWidgets-iOS` und `FrontstageWidgets-macOS` (WidgetKit), eingebettet in die Apps. App-Gruppe als
  Build-Einstellung `APP_GROUP_ID` (Platzhalter `group.com.example.frontstage`), Info.plist-Schlüssel
  `FrontstageAppGroup`. iOS-App: `NSSupportsLiveActivities`.
- App: `WorkTimeIntentBridge` (Zugriff der Intents auf den aktuellen `DataStore`), `WorkTimeSurfaces` (Schnappschuss,
  Widget-Neuladen, Live-Aktivität), `WorkTimeCommands` und `WorkTimeMenuBarExtra`, Rückgängig im `WorkTimeModel`.

## Was der Planung überlassen bleibt

Dateiaufteilung, genaue Widget-Gestaltung innerhalb von UI-19, Wortlaut der Siri-Sätze innerhalb UI-15.
