---
status: ready
ready-since: 2026-11-13
date: 2026-11-13
---

# Frontstage — Architektur

**Beschreibt, entscheidet nicht.** Jede Festlegung ist eine ADR (`docs/adr/NNNN-titel.md`); dieses
Dokument sagt, wie gebaut wird, innerhalb dessen, was die ADRs festgelegt haben, und verweist mit
„gemäß ADR-NNNN“ darauf. Begriffe folgen dem Glossar im PRD.

**Besitzt nicht:** was das Produkt kann (`docs/PRD.md`) und wie es aussieht (`DESIGN.md`).

---

## Überblick

Abgeleitet aus den Bereichen unten; bei Abweichung gilt der Bereich.

```mermaid
flowchart TB
    subgraph Geraet["Gerät der Lehrkraft (iPad, Mac oder iPhone)"]
        subgraph UI["Oberflächen (SwiftUI) — Area plattform"]
            Tag["Tagesansicht"]
            Vorb["Vorbereiten"]
            Einr["Einrichten"]
            Jahr["Jahresplan"]
            Anz["Anzeige: PDF und Bild mit Stift, Tafel<br/>Zweitbildschirm mit Klassenbildschirm<br/>Area anzeige"]
        end
        Kern["Kern-Paket (ohne Oberfläche, mit Tests)<br/>Unterrichtsstunden berechnen · Schlüssel der Unterrichtsstunde ·<br/>Import-Abgleich · Zusammenführen nach dem Abgleich ·<br/>Unterrichtswochen · Vorjahresplan übernehmen"]
        Daten[("App-Daten (SwiftData)<br/>Stundenplan, Abweichungen, Zuordnungen,<br/>Materialverweise, Stiftnotizen,<br/>Stundenangaben, Tafelseiten,<br/>Schuljahre, Jahrespläne<br/>Area daten")]
        Lokal[("Nur auf diesem Gerät<br/>Ordnerfreigaben · Schlüsselbund")]
        Abl["Baustein Ablage<br/>auflösen · öffnen · bereithalten<br/>Area ablage"]
        OD["Baustein OneDrive-Zusatz<br/>nur nach Anmeldung"]
        DOD["Baustein OneDrive-Abgleich<br/>nur bei Datenort OneDrive"]
        Quel["Stundenplan-Quellen<br/>von Hand · (Schulmanager Online, abgeschaltet) · (WebUntis)<br/>Ferienkalender · Area stundenplan-quellen"]
    end

    iCloud[("Private iCloud-Datenbank<br/>der Lehrkraft")]
    Files["Dateien-Schnittstelle des Systems<br/>iCloud Drive · OneDrive · Google Drive · …"]
    Office["PowerPoint, Word, …"]
    Graph["Microsoft Graph"]
    SM["Schulmanager Online<br/>(inoffiziell, abgeschaltet)"]
    OH["OpenHolidays API<br/>(Schulferien, nur auf Tipp)"]
    Mail["Mail-Programm des Systems<br/>(Rückfall für Rückmeldungen)"]
    subgraph Betreiber["Beim Betreiber (Container hinter Reverse-Proxy mit TLS) — Area dienst"]
        Dienst["Frontstage-Dienst<br/>Annahme /api/v1/feedback · Verwaltungsseite /admin ·<br/>Startseite, Impressum, Datenschutz / ·<br/>Anfrageformular für Schulen /schule/anfrage/"]
        DVol[("Volume /data<br/>SQLite + Bilder")]
    end
    Browser["Browser<br/>(Betreiber, Interessierte)"]

    UI --> Kern
    Kern --> Daten
    UI --> Abl
    Anz --> Abl
    Abl --> Lokal
    Abl --> OD
    Quel --> Kern
    Quel --> Lokal
    Daten <-- "Spiegelung (Datenort iCloud), ADR-0012" --> iCloud
    Daten <--> DOD
    DOD -- "Datenordner Apps/Frontstage, ADR-0012" --> Graph
    Abl -- "ADR-0003" --> Files
    Abl -- "Übergabe der Datei" --> Office
    OD --> Graph
    OD -- "Office-Adresse, AutoSpeichern" --> Office
    Quel -- "ADR-0004" --> SM
    Quel -- "ADR-0023" --> OH
    UI -- "Rückmeldung, ADR-0015 (nur ausdrücklich gesendet)" --> Dienst
    UI -- "Rückfall, ADR-0014" --> Mail
    Dienst --> DVol
    Browser --> Dienst
```

Drei Dinge, die das Bild festhält: Keine Oberfläche spricht ein Fremdsystem direkt an – dazwischen
liegt immer ein Baustein. Nutzerdaten liegen auf keinem Server des Produkts (NFR-2); nach außen gehen nur
Apple, der Ablage-Anbieter, Microsoft (nach Anmeldung) sowie nur beim Übernehmen der Ferien die OpenHolidays API und nur beim Abspielen eines Videolinks dessen Anbieter (FR-26.1), bei YouTube erst nach „Erlauben“ Google (FR-26)
(ADR-0023); die Anbindung an Schulmanager ist abgeschaltet (ADR-0016) – dazu eine Rückmeldung, die
die Lehrkraft ausdrücklich an den Rückmeldedienst des Betreibers sendet (ADR-0015), ersatzweise über ihr
Mail-Programm (ADR-0014). Ordnerfreigaben und
Zugangsdaten verlassen das Gerät nie.

## Area: plattform

- area-status: detailed

Gemäß ADR-0001: eine native SwiftUI-App in einem Xcode-Projekt mit zwei Zielen, iPadOS und macOS, aus
gemeinsamem Code. Geräteunterschiede (Stift nur am Tablet, Ziehen aus dem Finder nur am Mac) liegen in
den Oberflächen, nicht im Datenmodell. Mindestversion iPadOS 26 und macOS 26 gemäß ADR-0007.

Gemäß ADR-0025 läuft das Ziel `Frontstage-iOS` auch auf dem iPhone (iOS 26), dort nur mit der Arbeitszeit:
`FrontstageApp` wählt nach `userInterfaceIdiom` die Wurzel `PhoneRootView` (`Frontstage/UI/Phone/`, nur unter
`#if os(iOS)`) statt `RootView`. Umgebung, Datenort und Abgleich sind dieselben; Startargument für Bilder:
`-FrontstagePhoneTab today|report|setup`.

### Bauen und Verteilen

- Gemäß ADR-0008: Das Xcode-Projekt wird aus `project.yml` mit XcodeGen erzeugt und nicht eingecheckt;
  Logik ohne Oberfläche liegt im Swift-Paket `Packages/FrontstageCore` (Swift Testing, `swift test`;
  Name gemäß ADR-0009);
  Sprachmodus Swift 6 strikt.
- Gemäß ADR-0009: Bezeichner im Code englisch nach der Spalte „Im Code“ des Glossars, Kommentare
  deutsch.

- Die App wird ausschließlich auf macOS gebaut – per CI (GitHub Actions, macOS-Runner) oder auf einem
  Mac. Auf dem Entwicklungsrechner (Windows) lässt sich nur das Kern-Paket mit Swift für Windows
  testen (`scripts/swift-test.ps1`); maßgeblich bleibt der CI-Lauf.
- CI läuft nie bei jedem Push (Runner kosten je Lauf): `ci.yml` (unsignierter Bau, App-Tests im Simulator) nur von
  Hand, `release.yml` bei einem Tag `vX.Y.Z` oder von Hand.
- Logik, die sich ohne Oberfläche prüfen lässt (Stundenplan-Auflösung, Identität, Import-Abgleich),
  liegt in einem eigenen Swift-Paket mit Tests, damit ein CI-Lauf möglichst viel belegt.
- Verteilung an Testerinnen über TestFlight; dafür ist ein Apple-Entwicklerkonto nötig (RISK-4). Einrichtung von
  Konto, Kennungen, App Store Connect und GitHub: `docs/release/README.md`.
- **Kennungen** sind Build-Einstellungen in `project.yml` mit Platzhaltern als Vorgabe: `FRONTSTAGE_BUNDLE_ID` (App für
  iPad und Mac – eine Kennung, ein Kauf für beide), daraus `<bundle>.widgets` (Widget-Erweiterung) und `<bundle>.tests`;
  `FRONTSTAGE_TEAM_ID` → `DEVELOPMENT_TEAM`; `CLOUDKIT_CONTAINER_ID` (`iCloud.<bundle>`), `APP_GROUP_ID`
  (`group.<bundle>`). Die Push-Umgebung im Entitlement (`FRONTSTAGE_APS_ENVIRONMENT`) bleibt `development`; beim
  Export für App Store Connect setzt Xcode sie aus dem Verteilungsprofil auf `production`. Am Mac überschreibt eine
  nicht versionierte `Config/Local.xcconfig` die Platzhalter (eingebunden über `Config/LocalOverrides.xcconfig` auf
  Zielebene, `#include?`).
- **Testen vor dem Verteilen** (`release.yml`, Jobs `tests` und `tests-ui`, Apple-Chip-Runner `macos-26`, ohne Secrets): Kerntests und App-Tests im
  iPad-Simulator, daneben die UI-Tests (seit dem Review 2026-12-03; vorher nur in `ci.yml`). Eigener Job mit eigenem Zeitlimit, weil Tests und
  Bau zusammen an die 60 Minuten eines Jobs stießen (v0.1.4: 58). Er läuft gleichzeitig mit
  `release-ipad` und `release-mac` (seit 2026-12-31, vorher davor); nur wenn beide Testjobs grün sind, starten `distribute-ipad` und `distribute-mac`.
- **Simulatorstart** (`scripts/boot-simulator.sh`, genutzt von `ci.yml` und `release.yml`): höchstens 10 Minuten je Versuch,
  danach einmal zurücksetzen und neu starten, dann Abbruch mit einer Meldung, die den Simulator nennt. `simctl bootstatus`
  allein wartet ohne Grenze; am 2026-12-30 kostete das einen Lauf von einer Stunde ohne Bau und Tests.
- **App-Tests im iPad-Simulator** (`scripts/test-ipad.sh`, genutzt von `ci.yml` und `release.yml`): ohne Debugger (nur im
  erzeugten Schema auf dem CI-Rechner, in Xcode bleibt er) und mit getrenntem Bau. Gebaut wird vor dem Start des Simulators, weil
  er den Rechner sonst bremst; App- und UI-Tests laufen in zwei Jobs gleichzeitig (`app`, `ui`), und die UI-Tests beginnen zwei Minuten nach dem Simulatorstart. Kommt acht Minuten nach dem Bau keine
  Testzeile, wird der Simulator zurückgesetzt und nur der Test einmal wiederholt; ein fehlgeschlagener Test nie.
- **Runner** (`ci.yml`, `release.yml`): Die iPad-Tests laufen auf Apple-Chip (`macos-26`), der Mac-Bau auf Intel (`macos-26-intel`), beide mit Xcode 26;
  nur der iPad-Bau für TestFlight auf `xcode-27`. Ist kein Apple-Rechner frei: in `ci.yml` die Eingabe `rechner`, in `release.yml` die Variable `TEST_RUNNER`. Den Weg des Zweitbildschirms ab iOS 27 (`#if compiler(>=6.4)`) übersetzt allein Xcode 27; mit Xcode 26
  gebaut fehlte er in der App ohne Fehlermeldung. `ci.yml` prüft ihn deshalb nicht mit.
- **Wächter „Stunde öffnen (macOS)“** (`ci.yml`): startet den Mac-Bau mit Beispieldaten, öffnet eine Stunde und verlangt,
  dass ein Fenster steht und die Rechenzeit zur Ruhe kommt; sonst ist der Lauf rot.
- **Umgebungswerte mit Aktionen sind vergleichbar** (`ShowSectionAction` für `showSetup` und `showPreparation`), keine
  nackten Closures: SwiftUI hält eine Closure bei jedem Durchreichen für geändert. Liest eine Ansicht mit
  `NavigationStack` sie, kann sie sich am Mac endlos neu aufbauen. Das gilt auch für Aktionen des Systems wie `openURL`: `DayView` und `VideoViewer` öffnen
  Adressen deshalb über `SystemDocumentHandOff` (Lauf 53322669539).
- **Signieren und Hochladen** (`release.yml`, je Plattform ein Job, `release-ipad` und `release-mac`, gleichzeitig): Werte prüfen, Version aus dem Tag bzw. Pflicht-Eingabe
  beim Handstart (`MARKETING_VERSION`), Build-Nummer `run_number * 10 + run_attempt` (`CURRENT_PROJECT_VERSION`,
  eindeutig auch bei Wiederholung), XcodeGen (Version und Prüfsumme festgeschrieben), dann je Plattform
  `xcodebuild archive` (Release) und `xcodebuild -exportArchive` mit `Config/ExportOptions.plist`
  (`app-store-connect`, `upload`; Team-ID zur Laufzeit per `plutil`). Signiert wird automatisch über einen
  App-Store-Connect-API-Schlüssel (`-allowProvisioningUpdates`, `-authenticationKey*`): Xcode legt Profile an und
  signiert den Export mit dem von Apple verwalteten Verteilungszertifikat; kein Zertifikat und kein Profil liegt im
  Repo. Die `.p8`-Datei entsteht nur im Temp-Ordner des Runners und wird am Ende gelöscht. Optional importiert der
  Lauf ein festes Entwicklungszertifikat (`.p12`-Secret) in einen temporären Schlüsselbund, damit nicht je Lauf ein
  neues entsteht.
  Das Repository ist öffentlich, Logs und Artefakte sind lesbar: Nicht geheime Kennungen sind Repository-Variablen;
  Schlüssel und Dienstadressen sind Secrets im Environment `release` (nur Tags `v*`) und stehen nur in den Schritten,
  die sie brauchen, maskiert. `MSAL_CLIENT_ID`, `YOUTUBE_API_KEY` und `FEEDBACK_*` erreichen `xcodebuild` über die
  temporäre, nicht versionierte `Config/Release.secrets.xcconfig` (eingebunden wie `Local.xcconfig`), weil `xcodebuild`
  Kommandozeilen-Einstellungen ausgibt. Bei Fehlern werden nur gefilterte Logs hochgeladen (3 Tage). Eingerichtet mit
  `scripts/release-einrichten.ps1`.
- **Verteilen an die externe TestFlight-Gruppe** (`release.yml`, Jobs `distribute-ipad` und `distribute-mac` auf
  `ubuntu-latest`, je nach grünen Tests und dem Upload ihrer Plattform):
  Apple verteilt neue Builds nur an interne Gruppen von selbst, daher fügt `scripts/testflight_distribute.py` (nur
  Standardbibliothek und `openssl`, Test: `scripts/test_testflight_distribute.py`) den hochgeladenen Build über die
  App Store Connect API der einen externen Gruppe mit öffentlichem Link hinzu: Token (ES256) mit dem Schlüssel aus
  `release`, Warten auf die Verarbeitung, „Was testen“ aus `docs/release/testhinweise.txt`, Einreichen zur Beta-Prüfung,
  Hinzufügen. Der Job ist `continue-on-error`, damit ein Fehlschlag den Release nicht rot färbt, und lässt sich einzeln
  neu starten; `TESTFLIGHT_DISTRIBUTE=false` schaltet ihn ab. Logs bleiben frei von Token, Bundle-ID und Kennungen
  von Apple (Einzelheiten: `docs/release/README.md`, Abschnitt 6).
- **Pflichtangaben der Bündel:** App-Icon im Asset-Katalog `Frontstage/Resources/Assets.xcassets` (UI-1; iPad eine
  Größe 1024 ohne Alpha plus eingefärbte Variante, Mac alle Größen; erzeugt mit `scripts/render-app-icon.py`);
  Datenschutzmanifeste `PrivacyInfo.xcprivacy` für App und Widget-Erweiterung (UserDefaults CA92.1 und 1C8F.1; die
  Rückmeldung als Kundensupport, Bilder und Diagnosedaten, nicht verknüpft, kein Tracking; dazu Produktinteraktion,
  Werbedaten und ungefährer Standort durch Google über den YouTube-Player, FR-26);
  `ITSAppUsesNonExemptEncryption = NO` (nur Verschlüsselung des Systems, auch CryptoKit); Mac-Kategorie Bildung.
- CloudKit: TestFlight und App Store nutzen nur die Produktionsumgebung. Das Schema leitet
  `scripts/cloudkit_schema.py` aus den Modellen ab; es kommt per Import in die Entwicklungsumgebung und wird vor jedem Build
  mit geänderten Modellen in der CloudKit Console nach Production übertragen (nur erweiterbar, ADR-0002;
  `docs/release/README.md`, Abschnitt 7). Stand 2026-12-31: Schemaversion 6 und `DeviceSignal` sind in Production; Version 7 (Verschlüsselung) steht noch aus.
- Texte der Oberfläche liegen von Anfang an in einer Übersetzungstabelle (deutsch als erste Sprache),
  damit weitere Sprachen ohne Umbau möglich sind (Q-10).

### Kauf

- Jahresabo und Monatsabo (eine Abogruppe) und der Einmalkauf (FR-13, gemäß ADR-0035) laufen über Apples Kaufsystem (StoreKit 2). Ob er
  besteht, prüft die App auf dem Gerät mit den signierten Kaufbelegen, die StoreKit liefert – ohne
  eigenen Server (NFR-2). Auf weiteren Geräten derselben Apple-ID meldet StoreKit den Kauf von selbst;
  „Käufe wiederherstellen“ gibt es zusätzlich, weil der App Store es verlangt.
- Freigeschaltet wird an genau einer Stelle („Freischaltung“), die Klassenbildschirm, Tafel und Erscheinungsbild abfragen.
  Ohne Kauf gilt der Standard des Erscheinungsbilds; eine gespeicherte Wahl bleibt erhalten und gilt, sobald der Kauf besteht (FR-13, FR-16).
  Ohne Kauf zeigen Klassenbildschirm und Tafel ein Kaufangebot; der Zweitbildschirm zeigt dann statt des Klassenbildschirms
  eine neutrale Fläche, und Material am Zweitbildschirm (FR-6.2) bleibt kostenlos.
- Der Ablauf eines Abos meldet sich nicht von selbst. Die App fragt deshalb beim Aktivwerden und nach dem Trennen des Zweitbildschirms neu
  (`UnlockRefresh`). Solange etwas gezeigt wird, schiebt `UnlockRules.staysUnlocked` die Sperre auf, höchstens zwölf Stunden.
- Der Kaufstand wird nicht in den App-Daten gespeichert und nicht gespiegelt – StoreKit ist die
  einzige Quelle.
- Die Schulversion (FR-13.2, später) wäre ein zweites Ziel im selben Xcode-Projekt, das die
  Freischaltung fest auf „gekauft“ setzt und als bezahlte App ohne In-App-Kauf erscheint.
  Geändert 2027-01-01 (ADR-0033, `proposed`): Das zweite Ziel bleibt, die Freischaltung käme aber aus der Schullizenz, nicht fest und
  nicht aus einer bezahlten App. Geplant, noch nicht gebaut; siehe `dienst`, „Schulportal und Schul-App (geplant)“.

### Hilfe und Rückmeldung

- Gemäß ADR-0014 liegen die Hilfeartikel (FR-17) in der App: Themen (`HelpTopic`), ihre Gruppen und verwandten
  Themen sind Daten im Kern-Paket; Titel, Kurzfassung, Stichwörter und Text jedes Artikels stehen in der
  Übersetzungstabelle (`help.<thema>.title|summary|keywords|body`, ADR-0009). Der Text ist eine kleine
  Markdown-Teilmenge (Absatz, Zwischentitel, Aufzählung, nummerierte Schritte, Hinweis; fett und Links im
  Absatz), die der Kern in Blöcke zerlegt; die Oberfläche setzt die Blöcke mit den Schriftgrößen aus DESIGN.md.
  Suche und Rangfolge rechnet der Kern (Titel vor Stichwort vor Kurzfassung vor Text, Umlaute und
  Groß-/Kleinschreibung gefaltet). Ein Test im Kern prüft, dass jedes Thema alle vier Texte hat und dass die
  Artikel nur die neutralen Beispielklassen nennen.
- Hilfeknöpfe öffnen den Artikel als Blatt an der Stelle, an der sie stehen – auch innerhalb anderer Blätter.
  Das Hilfecenter steht in Einrichten; das Menü „Hilfe“ öffnet es am iPad mit Tastatur als Blatt über der
  Hauptansicht, am Mac als eigenes Fenster (UI-26.4).
- Gemäß ADR-0015 lädt die App eine Rückmeldung zum Rückmeldedienst hoch (Area dienst), wenn die Build-Einstellung
  `FEEDBACK_URL` eine Adresse trägt (Info.plist `FrontstageFeedbackURL`, Schlüssel `FEEDBACK_APP_KEY` →
  `FrontstageFeedbackAppKey`, beide in CI aus Secrets): ein Multipart-Upload mit `URLSession`, Fortschritt, bis zu drei
  Versuchen bei Netz- und 5xx-Fehlern (507 wird nicht wiederholt; `Retry-After` gilt, bei mehr als 10 Sekunden gibt die
  App sofort auf). Wird der Entwurf nach einem Versuch geändert, bekommt er eine neue `clientDraftId` (lokale Datei
  `attempt.json` neben dem Entwurf); vor dem ersten Senden eine einmalige Zustimmung (gemerkt in `UserDefaults`,
  nicht abgeglichen) mit Link zur Datenschutzseite. Antwortet der Dienst nicht oder fehlt die Adresse, gilt der Weg
  unten.
- Gemäß ADR-0014 geht eine Rückmeldung als E-Mail über das Mail-Programm des Systems hinaus (iPad
  `MFMailComposeViewController`, Mac `NSSharingService.composeEmail`), Rückfall Teilen-Dialog und Kopieren. Die
  Empfangsadresse kommt aus der Build-Einstellung `FEEDBACK_EMAIL` (Info.plist `FrontstageFeedbackEmail`, in CI
  aus einem Secret). Betreff, Text und Geräteangaben stellt der Kern zusammen; die Geräteangaben lesen nur
  Version, System, Modellkennung, Art des Datenorts, Erscheinungsbild und Kaufstand – nie den Gerätenamen.
- Bildschirmfotos: Beim Start einer Rückmeldung nimmt die App das Fenster der Hauptszene auf (nie die Szene des
  Zweitbildschirms), nachdem ein offenes Hilfeblatt geschlossen ist, und bietet es an; beigelegt wird es erst auf
  Tipp (FR-17.4, `FeedbackModel.pendingWindowCapture`, nicht im Entwurf gespeichert). Bilder werden beim Hinzufügen auf höchstens
  2048 Pixel Kantenlänge verkleinert. Gezeichnet wird mit PencilKit (`PKDrawing`): am iPad in `PKCanvasView` mit
  `PKToolPicker` wie auf der Tafel, am Mac – wo es `PKCanvasView` nicht gibt – mit einer eigenen Zeichenfläche,
  die Ziehbewegungen zu `PKStroke` macht. Schwärzen sind deckende Rechtecke über der Zeichnung, nicht
  Marker-Striche (Marker sind durchscheinend). Beim Senden werden Bild, Zeichnung und Schwärzung zu einem JPEG
  zusammengesetzt; die Vorschau zeigt dasselbe, und gelingt das Zusammensetzen nicht, sind Senden und Teilen gesperrt.
  Das Hilfefenster zählt nicht als Hauptfenster und wird nie aufgenommen; der Kontext der Rückmeldung sperrt wie die
  Hauptansicht das Fensterfoto, solange Namen sichtbar sein können (FR-22.7).
- Am Mac holen die Menüs „Arbeitszeit“ und „Rückmeldung senden“ sowie die Uhr in der Menüleiste ein Hauptfenster
  hervor, wenn keines zu sehen ist. Die Blätter für Hilfe, Rückmeldung und Zustimmung haben dort eine Mindestgröße.
- Der Entwurf einer Rückmeldung liegt nur auf dem Gerät im Ordner „Application Support“ der App, ohne Sicherung
  und ohne Abgleich; er ist kein Datensatz des Datenorts.
- Kurz-Tipps (FR-17.5) laufen über TipKit (`Tips.configure` beim Start; im Testlauf nicht). Zurücksetzen geht nur
  vor `Tips.configure` und wirkt deshalb ab dem nächsten Start.

### Oberflächen am Mac und iPad

- **Übersicht** (`Overview`, `UI/MacOverview/`, FR-4.1): am Mac der Start von „Heute“; Zeitstrahl des Tages,
  laufende oder nächste Stunde über die ganze Breite, darunter Kacheln (UI-41). Sie rechnet aus denselben Stunden wie die Tagesansicht.
  Fachfarben vergibt `SubjectTint` unter allen Fächern des Stundenplans; `DayView` reicht sie als `timetableSubjects` an
  Zeitstrahl und Bühne (UI-43).
- **Stundenbühne** (`LessonStage`, FR-4.2, FR-4.4): eine Unterrichtsstunde groß, am Mac mit der Glasspalte für den
  Zweitbildschirm (`SecondScreenPanel`), am iPad mit der runden Leiste. Am Mac ist die Übersicht unter der Bühne nicht im
  Fenster; Blätter und Meldungen hängen deshalb über `DayView.presentations(on:isActive:)` an der sichtbaren Seite. Knöpfe in
  Blättern neben „Fertig“ nutzen `ToolbarItemPlacement.sheetAction`, weil macOS `.primaryAction` dort weglässt.
- **Wochenraster** (`WeekGrid`, `UI/MacPreparation/`, FR-3.6): Tage als Spalten, Stunden als Zeilen. Rechts das
  **Materialregal** (`MaterialShelf`) mit OneDrive und den freigegebenen Ordnern samt Unterordnern. Material wird auf
  eine Karte gezogen (eigener Datentyp `com.frontstage.material-reference`, nur im macOS-Ziel deklariert) oder über das
  Kontextmenü zugeordnet. Auch die Karten selbst lassen sich ziehen (`MaterialDrop.lesson`, FR-8.1); dafür haben sie einen eigenen
  `PrimitiveButtonStyle`, weil ein gewöhnlicher Knopf am Mac den Mausdruck für sich nimmt.
- **Vorbereitung verschieben** (`PreparationMoveModel`, FR-8.1, UI-57): Ziehen, Kontextmenü, Einzelheiten und VoiceOver gehen durch `move(from:to:)`.
  Das Modell sichert vorher offene Textfelder und hält den letzten Schritt für den Hinweis; ⌘Z läuft über `PreparationMoveUndoCenter`.
- **Regieansicht** (`ControlRoom`, FR-11.8): am iPad bei verbundenem Zweitbildschirm mit eigenem Bild; ersetzt
  Zeitstrahl, Bühne und Leisten (`UI/ControlRoom/`, UI-52). `DayView` hält den Zustand und meldet die Ansicht als Preference
  (`ControlRoomCoverKey`); `RootView` zeichnet sie über der ganzen Oberfläche, damit weder Leiste noch Seitenleiste Platz nimmt. Die Aufteilung rechnet `ControlRoomMetrics` im Kern-Paket allein aus der
  Fenstergröße; `ControlRoomSlots` setzt Bild und Werkzeugzeile an diese Plätze. Tafel, Anzeige und Video lesen
  `controlRoomMetrics` aus der Umgebung und zeichnen sich dann ohne eigene Leiste im Bild. `ControlRoomStage` hält, was offen
  ist: Ein Wechsel bittet das Offene zu schließen (`leaveRequest`), es sichert, gibt den Bildschirm frei und meldet
  `didClose(_:)`; erst dann kommt das Nächste. `PenTools` steuert die Stifte der gerade beschriebenen `PKCanvasView`.
  Timer und Arbeitsform liegen in `ControlRoomTools`, „Material hinzufügen“ in `MaterialAdding` (auch für die Bühne).
  Material steht dort als Liste (`isMaterialListRow` schaltet `MaterialTile` um). Im Vollbild ohne Zweitbildschirm ist die
  `SmartboardBar` anfangs zu; `SmartboardBarToggle` in der Werkzeugleiste holt sie (UI-51.1).
  Vorschaubilder der Tafel rechnet `BoardThumbnails`; sie lesen die gespeicherte Seite über `BoardStore.preview(for:)`.
- **Klassenbildschirm** (`ClassScreenContentView`, `PhaseTimerOverlay`): Alle Maße sind Vielfache von
  `ClassScreenMetrics.unit` aus dem Kern-Paket (UI-50).
- **Abdeckung beim App-Wechsel** (`AppSwitchCoverController`, FR-11.10): ein eigenes `UIWindow` über dem Hauptfenster mit
  dem Bild des Zweitbildschirms, sobald die Szene den Fokus verliert. Es bleibt nach der Rückkehr, bis die Szene des
  Zweitbildschirms wieder steht. Den Ablauf entscheidet `AppSwitchCover` im Kern-Paket.
- **Schnellzugriff** (`QuickAccess`, `UI/QuickAccess/`, FR-23): nur am iPad ein siebter Tab mit der Rolle `.search`;
  `AppSection.allCases` bleibt bei den sechs Bereichen, damit Menü und Kürzel am Mac unverändert sind. Er öffnet nichts
  selbst, sondern stellt einen Wunsch in den `QuickAccessRouter`: Die Wurzel verbraucht daraus den Bereich
  (`QuickAccessNavigation`), `DayView` die Stunde, die Tafel oder das Material und geht dann den gewohnten Öffnen-Weg.
  `DayView` nimmt den Wunsch erst an, wenn sie zu sehen ist und im Fenster hängt. Suche (`QuickAccessSearch`), Verlauf
  (`QuickAccessHistory`) und die Wahl der laufenden oder nächsten Stunde (`UpcomingLessons`) liegen im Kern-Paket.
  Den Verlauf hält `QuickAccessHistoryStore` in `UserDefaults`, nur als Kennungen von Zuordnungen (FR-23.2).
  **Am Mac** (FR-23.4, UI-40) legt `QuickAccessPaletteHost` an der Wurzel eine Palette über das Fenster. Jedes Fenster hat
  seinen `QuickAccessPresenter` mit eigenem Router, damit ⌘K nur im vorderen wirkt; das Menü erreicht ihn als Fokuswert der
  Szene. `QuickAccessRows` baut die Zeilen plattformneutral aus demselben Modell. `DayView` öffnet die Bühne und wartet mit
  Material und Tafel, bis sie zu sehen ist: Ein Blatt an einer unsichtbaren Ansicht verwirft SwiftUI still.
- **Vorauswahl** (UI-35): Die Regel steht in `PreparationViewModel` und `CoursePlanListModel`; ob sie gilt, entscheidet
  die Ansicht nach ihrer Breite. **„Letzte Stunde“** (`LastLesson`) liest `TimetableCalculator.previousLesson`.

## Area: daten

- area-status: detailed

### Datenmodell

Gemäß ADR-0012 (SwiftData lokal; abgeglichen je nach gewähltem Datenort über die private iCloud-Datenbank
oder über den Datenordner in OneDrive; löst ADR-0010 ab, das ADR-0002 ablöste) und ADR-0005 (Identität der
Unterrichtsstunde). Wegen der iCloud-Spiegelung sind alle Eigenschaften optional oder haben einen
Vorgabewert, alle Beziehungen sind optional, und kein Modell nutzt Eindeutigkeitsregeln.

| Modell | Trägt | Hinweis |
|---|---|---|
| Stundenplan | Name, gültig ab/bis, Stundenplan-Quelle, Zahl der Wochenvarianten (1 oder 2), Bezugswoche für A, Zeitraster (je Stunde Beginn und Ende, FR-1.2) | genau einer ist aktiv |
| Stundenplan-Eintrag | Wochenvariante, Wochentag, Stunde, Klasse, Fach | gehört zu einem Stundenplan |
| unterrichtsfreier Zeitraum | von, bis, Bezeichnung, Herkunft (`originRaw`: fehlend = von Hand, `imported` = übernommen) | FR-7, FR-7.1; gemäß ADR-0023 ersetzt erneutes Übernehmen nur übernommene |
| Abweichung | Datum, Schlüssel der Unterrichtsstunde, Art (Ausfall, Vertretungsstunde), bei Vertretungsstunde: Stunde, Klasse, Fach | FR-8, FR-9, FR-2.2 |
| Zuordnung | Schlüssel der Unterrichtsstunde, Position, Verweis auf das Material, optional Verweis auf eine Lösung, optional Ausschnitte eines Videos (JSON) | FR-3, FR-3.1, FR-6.3, FR-25.1; gemäß ADR-0030 |
| Link | Schlüssel der Unterrichtsstunde, Position (gemeinsam mit den Zuordnungen), Adresse, Name, optional Ausschnitte (JSON), Änderungszeit | FR-26.1; gemäß ADR-0030 E3 eigene Datensatzart, die ältere Versionen übergehen; die Art wird aus der Adresse bestimmt, nie gespeichert |
| Materialverweis | Ordnerfreigabe, Pfad darin, ggf. OneDrive-Kennung, Anzeigename, Dateiart | gemäß ADR-0003 |
| Stiftnotiz | Verweis auf die Zuordnung, Seite (bei Bildern 1), Zeichnungsdaten, Seitengröße beim Zeichnen | **nur Ersatz** gemäß ADR-0011, wenn der Ordner des Dokuments nicht beschreibbar ist oder das Schreiben der Notiz-Datei beim Schließen scheitert; sonst liegen Stiftnotizen neben dem Dokument (Area anzeige) |
| Stundenangaben | Schlüssel der Unterrichtsstunde, Thema, Bereitlegen, Hausaufgabe | FR-11.1; höchstens ein Datensatz je Unterrichtsstunde |
| Tafelseite | Schlüssel der Unterrichtsstunde, Position, Hintergrund (leer, liniert, kariert oder ein Bild: Standbild der Kamera bzw. Vorlage, FR-12.5, FR-12.6), Zeichnungsdaten | FR-12.1, FR-12.2; die Tafelseiten einer Unterrichtsstunde bilden ihr Tafelbild; s. Area anzeige |
| Ordnerfreigabe | dauerhafter Systemverweis auf einen freigegebenen Ordner | **nur lokal je Gerät**, nicht gespiegelt (s. Area ablage) |
| Schuljahr | Kalenderjahr des Beginns (`startYear`), erster Schultag, erster Tag des zweiten Halbjahrs, letzter Schultag, Jahrgänge von Hand (Klasse → Jahrgang, nur für Klassen ohne Ziffern) | FR-15.1, gemäß ADR-0013; fachlicher Schlüssel `startYear`; keine Überschneidung zweier Schuljahre |
| Jahresplan | Fach (Schreibweise wie eingegeben), Jahrgang, `startYear` des Schuljahrs, Notiz zum Plan | FR-15, gemäß ADR-0013; fachlicher Schlüssel Fach (normalisiert) + Jahrgang + `startYear`; kein Verweis auf den Datensatz des Schuljahrs |
| Planwoche | Jahresplan (Beziehung, Löschen mit dem Plan), Montag der Kalenderwoche (leer = „nicht zugeordnet“), Position unter „nicht zugeordnet“, Thema, Notizen, Änderungszeit | FR-15.2; eine leere Planwoche (kein Thema, keine Notiz) wird nicht gespeichert bzw. gelöscht |
| Leistungsnachweis | Jahresplan (Beziehung, Löschen mit dem Plan), Montag der Kalenderwoche (leer = „nicht zugeordnet“), Tag (optional, in dieser Woche), Art (`test`, `classTest`), Titel, Notenschlüssel (fünf optionale Felder, FR-21.2), Änderungszeit | FR-15.2, FR-15.6, FR-21.2 |
| Erscheinungsbild | Grundton, Akzentfarbe (sRGB-Hex, leer = Standard), Hell/Dunkel, Änderungszeit | FR-16; ein Datensatz für alle Geräte, doppelte werden zusammengeführt |
| Arbeitszeit-Eintrag | Beginn, Ende (leer = läuft), Tätigkeit (Rohtext), Klasse und Fach (Text wie eingegeben, optional), Notiz, Herkunft (`timer`, `timerPaused`, `manual`), Anlage- und Änderungszeit | FR-20, gemäß ADR-0017 und ADR-0028; höchstens einer ohne Ende |
| Einstellungen der Arbeitszeit | Wochensoll (Minuten), freie Arbeitstage im Jahr, Unterricht aus dem Stundenplan zählen (ja/nein), Änderungszeit | FR-20.3, FR-20.4; ein Datensatz für alle Geräte, doppelte werden zusammengeführt wie das Erscheinungsbild |
| Schülerin/Schüler | Klasse (Text wie im Stundenplan), `startYear`, Anzeigename, Geschlecht (`female`, `male` oder leer), Position, Änderungszeit | FR-22.1, gemäß ADR-0021; Klassenliste = alle mit derselben Klasse (normalisiert) und demselben `startYear`; höchstens 35; **kein Notizfeld, kein Freitext, kein Merkmal** |
| Sitzregel | Klasse, `startYear`, Art (`fixedSeat`, `front`, `alone`, `apart`, `alternateGender`, `preferFront`), Kennung der Person, Kennung der zweiten Person (nur `apart`), Reihe und Spalte (nur `fixedSeat`), eingeschaltet, Änderungszeit | FR-22.3; **keine Begründung**; Verweise auf Personen als Kennung, keine Beziehung; eine Regel mit unbekannter Art oder fehlender Angabe wird übergangen |
| Sitzplan | Klasse, `startYear`, Name, Raumname, Raumaufbau (`layoutText`), Tischangaben (`tablesText`, optional), „vorne bis Reihe n“ (`frontRows`, optional), Belegung (`assignmentsText`), Startwert (`seedText`), aktiviert am, Änderungszeit | FR-22.2, FR-22.4, FR-22.10; aktuell ist der mit dem jüngsten `activatedAt`; Raum ist kein eigener Datensatz |

**Unterrichtsstunden werden nicht gespeichert, sondern berechnet:** aus Stundenplan, Wochenvariante des
Datums, unterrichtsfreien Zeiträumen und Abweichungen. Gespeichert wird nur, was die Lehrkraft dazu
tut (Zuordnungen, Abweichungen).

**Schlüssel der Unterrichtsstunde** gemäß ADR-0005: Datum + Klasse + Fach + laufende Nummer am Tag
(1 für die erste Stunde dieser Klasse in diesem Fach an diesem Tag, 2 für die zweite …). Klasse und
Fach werden vor dem Vergleich normalisiert (Groß-/Kleinschreibung, Leerzeichen, führende Nullen:
„8 b“, „08B“ → „8b“).

**Material ohne Stunde:** Passt zu einer Zuordnung keine berechnete Unterrichtsstunde mehr (Tag wurde
unterrichtsfrei, Klasse fällt an dem Tag weg), bleibt die Zuordnung erhalten und erscheint am
betreffenden Datum als „ohne Stunde“, bis die Lehrkraft sie verschiebt (FR-7, ADR-0005).

### Sitzplan

Gemäß ADR-0021 (Namen von Schülerinnen und Schülern, so wenig wie möglich) und FR-22. Alle Regeln sind reine Logik im
Kern-Paket (`Seating/`), mit Tests unter Windows; die App speichert nur die drei Datensätze oben.

- **Keine Beziehungen.** Schülerin/Schüler, Sitzregel und Sitzplan stehen je für sich und tragen Klasse und `startYear`
  (`ClassYear`) wie ein Jahresplan sein Schuljahr; Verweise auf Personen sind Kennungen (`UUID`). Gelöschte Personen
  verschwinden beim Lesen aus der Belegung (`SeatingArrangement.restricted`); ihre Sitzregeln löscht die App mit.
- **Zwei Textformate, Teil des Dateiformats und unveränderlich** (Neues kommt als neues Feld, ADR-0020):
  `layoutText` sind die Reihen von vorne nach hinten, getrennt durch `/`, je Zelle `x` (Platz) oder `.` (kein Platz),
  alle Reihen gleich lang, höchstens 10 Reihen und 14 Spalten (Beispiel `xx.xx.xx/xx.xx.xx`). `assignmentsText` ist
  `Reihe,Spalte=UUID`, getrennt durch `;`, sortiert nach Reihe und Spalte, beide ab 0. Unlesbare Einträge werden beim
  Lesen ausgelassen.
- **Tische und Vorlagen** (FR-22.10, Teilplan 28): `SeatingTable` (Art `TableKind` = `.single/.double/.group`,
  Ausrichtung `TableOrientation`, Plätze) und `SeatingLayout.tableList` tragen die Tische. Zwei **neue optionale Felder
  auf oberster Ebene** von `SeatingPlanPayload` und `SeatingPlanRecord` (beim Schreiben ausgelassen, wenn `nil`):
  `tablesText` (je Zelle des Rasters eine Tischkennung oder `.`, plus Art und Ausrichtung je Tisch) und `frontRows`
  („vorne bis Reihe n“). `layoutText` bleibt unverändert gültig und wird weiter geschrieben. **Gültigkeit:**
  `tablesText` gilt nur, wenn die Zellen mit Tischkennung genau den `x` in `layoutText` entsprechen, `frontRows` nur
  zwischen 1 und der Reihenzahl; sonst Rückfall auf „ohne Tischangaben“ (lückenlose waagerechte Läufe, erste Reihe mit
  Platz) – nie Absturz oder Planverlust. Grund: Eine ältere App-Version schreibt den Payload ohne die neuen Felder
  zurück oder ändert `layoutText` allein. `neighbors(of:)` und `isFront(_:)` kommen aus den Tischen; `SeatingGenerator`,
  `SeatingPrecheck` und `SeatingWishes` fragen `isFront` statt `frontRow`; der Vorabcheck „Einzelplatz“ rechnet mit
  einer oberen Schranke je Zusammenhangskomponente. `withTables(_:frontRows:)` und `tablesText` sind die Schreibwege.
  `SeatingTemplate` (`.rows`, `.uShape`, `.uShapeWithInner`, `.groups`; `layout(kind:)`, `seatCount(kind:)`) sind
  reine Funktionen im Kern: Vorlage plus Zahlen plus Tischart ergibt Raster, Tische und „vorne“; Unpassendes wird vorher
  abgewiesen. Schemaversion **V5** trägt die beiden Felder (`FrontstageSchemaV4` ist eingefroren, Migration
  `MigrationStage.lightweight`, Test V4 → V5). Das CloudKit-Schema mit V5 ist seit
  2026-12-30 in Production (`docs/release/README.md`, Abschnitt 7).
- **Übersicht und Klassenseite** (FR-22.1, UI-38): `ClassListModel.plans` hält je Klasse den Sitzplan für `SeatingMiniature`
  (`leadingPlan`: aktuell, sonst der erste) und liest ihn bei jedem `reload()` neu. Die Vorschau auf der Klassenseite ist
  dasselbe `SeatingGridView` mit `scrolls: false`.
- **Klassenliste als Tabelle** (FR-22.1, UI-60): `StudentTable` mit eigenen Zeilen in der rollenden Seite, kein `Table`. Was ein
  Feld beim Verlassen tut und was bei einer Änderung vom anderen Gerät gilt, entscheidet `StudentNameDraft` im Kern; neue Namen, einzeln
  oder als Liste, zerlegt `StudentNameBatch`. `ClassListModel.rename` und `setGender` lesen die Person vor dem Schreiben frisch,
  schreiben nur bei einer Änderung und legen nie eine neue an. Gründe für Abgelehntes (`StudentEntryIssue`) zeigt die Zeile, nach dem
  Blatt „Namen hinzufügen“ die Seite. Ob gespiegelt wird, meldet am iPad `ScreenCaptureReader`, am Mac `SecondScreenState`.
- **Drucken** (FR-22.11): `SeatingPrintout` (`Frontstage/UI/Seating/`) zeichnet den Sitzplan (eine Seite A4 quer, Schwarz
  auf Weiß, ohne Regeln und Geschlecht); „Drucken …“ im Editor (Lehrersicht) und im Blatt der Stunde (gezeigte Sicht)
  öffnet den Druckdialog des Systems. macOS braucht dafür die Berechtigung `com.apple.security.print`.
- **UI-Tests** (Teilplan 28): Das Ziel `FrontstageUITests` (XCUITest) startet die App mit dem DEBUG-Startargument
  `-FrontstageUITestSeed` und prüft Rauchfälle (Heute → Stunde 8b; Sitzpläne › 8b › neuer Sitzplan › Aufbau › Vorlage ›
  U-Form › Übernehmen; bis 2026-12-17 über „Einrichten › Klassen“, UI-31). Sie laufen im bestehenden Testschritt von `ci.yml` und damit auch in `release.yml`:
  ein roter UI-Test hält ein Release auf.
- **Generator** (`SeatingGenerator`): Vorprüfung durch Zählen (zu wenige Plätze, „vorne“ und Einzelplatz überbucht,
  fehlender fester Platz, direkte Widersprüche); dann Rücksetzsuche, die am stärksten eingeschränkte Person zuerst;
  dann Tauschsuche, die die Wünsche verbessert, ohne eine Sitzregel zu brechen (höchstens 200 Tausche). Scheitert die
  Suche vollständig, wird jede harte Regel einmal weggelassen (je 20 000 Schritte); Regeln, deren Weglassen eine
  Lösung ergibt, sind die verantwortlichen. Suchgrenze 200 000 Schritte.
- **Wunsch „möglichst vorne“:** gemessen wird der Abstand zur hintersten vorderen Reihe; in allen vorderen Reihen
  kostet ein Platz nichts.
- **Namensimport** (FR-22.9): Doppelte erkennt er an Vor- und Nachname, nicht am Anzeigenamen. Eine Textliste, deren
  erste Zeile „Nachname, Vorname“ ist und deren Zeilen höchstens ein solches Komma haben, liest er als eine Spalte und
  zerlegt sie.
- **Determinismus:** Gleicher Auftrag und gleicher Startwert ergeben auf jedem Gerät denselben Sitzplan. Zufall kommt
  aus einem eigenen SplitMix64 mit dem Startwert des Sitzplans (`seedText` als Text, weil JSON-Zahlen über 2^53 nicht
  sicher sind); jede Eingabe wird vorher sortiert (Personen nach Kennung, Plätze nach Reihe und Spalte), weil die
  Reihenfolge von `Set` und `Dictionary` in Swift je Prozess wechselt.
- **Schuljahr einer Klassenliste** (`ClassYear.startYear`): das eingerichtete Schuljahr, das den Tag enthält; sonst ab
  August das Kalenderjahr, davor das vorige. Klassenlisten früherer Schuljahre bietet „Klassen“ zum Löschen an.
- **Namen verlassen ihren Platz nicht** (FR-22.7): nie in `Logger` oder `print`, nie in Geräteangaben der Rückmeldung,
  Widgets oder Kurzbefehlen; Ansichten mit Namen melden sich über `containsPersonalData()` an, und solange eine
  sichtbar ist, bietet die Rückmeldung kein Fensterfoto an.

### Jahresplanung

Gemäß ADR-0013 (Jahresplan je Fach, Jahrgang und Schuljahr). Alle Regeln sind reine Logik im Kern-Paket
(`CoursePlan/`), mit Tests; die App speichert nur, was die Lehrkraft einträgt.

- **Unterrichtswochen werden berechnet, nicht gespeichert:** aus erstem und letztem Schultag des Schuljahrs
  und den unterrichtsfreien Zeiträumen (FR-7). Unterrichtstag = Montag bis Freitag im Schuljahr, nicht
  unterrichtsfrei; Unterrichtswoche = ISO-Kalenderwoche mit mindestens einem Unterrichtstag (Woche beginnt
  am Montag, Woche 1 des Kalenderjahrs enthält dessen ersten Donnerstag). Nummeriert ab 1 in zeitlicher
  Reihenfolge; Halbjahr = Halbjahr des ersten Unterrichtstags der Woche (vor dem Beginn des zweiten
  Halbjahrs → erstes). Der Stundenplan zählt nicht mit: Eine Woche ohne Stunde dieses Fachs ist trotzdem
  eine Unterrichtswoche.
- **Jahrgang einer Klasse:** erste Ziffernfolge in `SchoolClass.normalized` („8b“ → 8, „q11“ → 11, gültig
  1–13); sonst der von Hand gesetzte Jahrgang aus dem Schuljahr; sonst keiner (die Klasse hängt an keinem
  Jahresplan).
- **Zuordnung Planwoche ↔ Woche** über den Montag. Einträge, deren Montag leer ist oder keine Unterrichtswoche
  des Schuljahrs mehr trifft, zeigt der Jahresplan unter „nicht zugeordnet“ (leerer Montag nach Position,
  dann verwaiste nach Datum). Zuweisen setzt den Montag; ein Leistungsnachweis mit Tag behält dabei seinen
  Wochentag, wenn der in der Zielwoche ein Unterrichtstag ist, sonst verliert er den Tag.
- **Vorjahresplan übernehmen** (FR-15.4): Woche n des Quellplans → Woche n des Zielschuljahrs. Ziel hat
  bereits Thema oder Notiz in dieser Woche → die Planwoche der Quelle wird „nicht zugeordnet“ (nichts wird
  überschrieben). Quellwoche ohne Zielwoche (n größer als die Zahl der Zielwochen) und „nicht zugeordnete“
  Quelleinträge → „nicht zugeordnet“, in Wochenreihenfolge. Leistungsnachweise: gleicher Wochentag in der
  Zielwoche, wenn Unterrichtstag, sonst ohne Tag; ein gleicher Leistungsnachweis (Woche, Tag, Art, Titel)
  wird nicht doppelt angelegt. Die Notiz zum Plan wird angehängt, wenn sie im Ziel fehlt. Es entstehen neue
  Datensätze mit neuen Kennungen; der Quellplan bleibt unverändert.
- **Frühere Jahre** (FR-15.3): Jahrespläne mit gleichem Fach (normalisiert) und Jahrgang und kleinerem
  `startYear`, neuestes zuerst. Der Vergleich stellt sie Zeile für Zeile nach Wochennummer ab Beginn des
  Schuljahrs nebeneinander (dieselbe Zählung wie beim Übernehmen); kürzere Jahre haben leere Zellen; die
  Halbjahresgrenze steht je Spalte. Nur lesen.
- **Hinweis zur Unterrichtsstunde** (FR-15.5, FR-15.6): Für den Schlüssel einer Unterrichtsstunde (Datum,
  Klasse, Fach) wird berechnet: Schuljahr, das das Datum enthält → Jahrgang der Klasse → Jahresplan mit
  diesem Fach und Jahrgang → Planwoche und Leistungsnachweise der Kalenderwoche des Datums. Ergebnis:
  geplantes Thema (oder keines) und Leistungsnachweise – mit Tag nur an diesem Tag, ohne Tag als „diese
  Woche“. Ausfälle bekommen keinen Hinweis. Tagesansicht und Vorbereiten zeigen den Hinweis an der
  Unterrichtsstunde; Vorbereiten bietet das Thema als Thema der Stunde an (`LessonInfo.topic`, FR-11.1) und
  schreibt es nur auf Tipp. Gespeichert wird nichts davon.
- **Abgleich:** vier neue Modelle in beiden Datenorten (gemäß ADR-0012): `SyncModel` und `RecordPayload` im
  Kern, `RecordCodec` in der App, Reihenfolge Schuljahr → Jahresplan → Planwoche → Leistungsnachweis
  (Eltern vor Kindern). Dateien im Datenordner: `SchoolYear/`, `CoursePlan/`, `PlanWeek/`, `Assessment/`.
  Ein Gerät mit älterer App-Version kennt die Ordner nicht und lässt sie unberührt (RISK-10).
  Dazu kommt der Ordner `Theme/` (Erscheinungsbild, ein Datensatz): ein Gerät mit älterer Version lässt ihn unberührt.

### Arbeitszeit

Gemäß ADR-0017 (Arbeitszeit als abgeglichene Einträge, laufende Erfassung = Eintrag ohne Ende). Alle Regeln sind
reine Logik im Kern-Paket (`WorkTime/`), mit Tests; die App speichert nur Einträge und Einstellungen.

- **Starten, Stoppen, Wechseln** sind Schreibvorgänge an Einträgen: Starten beendet eine laufende Erfassung beim
  Startzeitpunkt und legt einen Eintrag ohne Ende an; Stoppen setzt das Ende; Wechseln tut beides mit demselben
  Zeitpunkt. Die laufende Dauer rechnet jedes Gerät aus Beginn und eigener Uhr (`TimelineView`).
- **Pause** (gemäß ADR-0028, FR-20.13): Pausieren setzt Ende und Herkunft `timerPaused`, Fortsetzen legt einen neuen Eintrag
  an. `WorkTimePause` findet die pausierte Erfassung und die früheren Teile, `WorkTimeSession` rechnet Arbeit und Pause
  zusammen; beide lesen nur Einträge. Der Schnappschuss trägt `paused` und an der laufenden Erfassung die Sekunden davor. Die
  Live-Aktivität hängt an der Kennung des ersten Teils (`stableID`) und übersteht so die Pause.
- **Laufende Erfassungen nach dem Abgleich** (`WorkTimeReconciler`): Laufen mehrere, läuft die mit dem spätesten
  Beginn weiter (Gleichstand: spätere Anlage, dann Kennung), jede andere endet beim Beginn der nächstjüngeren. Läuft
  im Zusammenführen nach jedem Abgleich (beide Datenorte), wie das Zusammenführen doppelter Datensätze.
- **Unterrichtszeit** (`TeachingTimeCalculator`): je Tag bis heute die Unterrichtsstunden aus
  `TimetableCalculator.lessons` ohne Ausfälle; Dauer aus dem Zeitraster, sonst 45 Minuten; Beginn aus dem Zeitraster,
  ohne Zeit ohne Uhrzeit (zählt dann in Summe, Tätigkeit und Klasse, nicht im Raster nach Uhrzeit). Gespeichert wird
  nichts (RISK-13).
- **Zeit über Mitternacht** wird nach dem Kalender des Geräts auf die Tage aufgeteilt; die laufende Erfassung zählt
  bis jetzt.
- **Startprüfung:** Kurzbefehl, Siri, Widget, Adresse und Menü gehen durch `WorkTimeModel.startCheck`.
- **Liste und Soll-Linie** rechnen wie die Auswertung: Tagessummen über Mitternacht aufgeteilt (die Zeile bleibt am
  Starttag), Monat und Schuljahr mit einem Soll je Woche, angebrochene Wochen anteilig.
- **Soll und Jahreskonto** (`WorkTimeBalance`): Bilanzjahr = erster Schultag des Schuljahrs (FR-15.1) bis zum Tag vor
  demselben Datum ein Jahr später, höchstens bis zum Tag vor dem ersten Schultag des folgenden eingerichteten
  Schuljahrs (FR-20.4); Jahressoll = Wochensoll / 5 × (Werktage Mo–Fr im Bilanzjahr − freie Arbeitstage);
  anteiliges Soll eines Zeitraums = Jahressoll × Werktage im Zeitraum / Werktage im Bilanzjahr (außerhalb eines
  Schuljahrs: Wochensoll / 5 je Werktag); Jahreskonto = Ist minus anteiliges Soll bis heute; Ferienausgleich =
  Jahressoll / Zahl der Unterrichtswochen (`TeachingWeekCalculator`, ADR-0013).
- **Auswertung** (`WorkTimeReport`): aus Einträgen und Unterrichtszeit eines Zeitraums – Summe, Summe je Tätigkeit,
  je Tag und je ISO-Woche (nach Tätigkeit), Raster Wochentag × Stunde, Anteil abends (ab 18 Uhr, Mo–Fr) und am
  Wochenende, je Klasse, Vor- und Nachbereitung je Unterrichtsstunde, Auffälligkeiten. Die Oberfläche zeichnet mit
  Swift Charts.
- **CSV** (`WorkTimeCSV`): Semikolon, Dezimalkomma, UTF-8 mit BOM, Zeilenende CRLF; Felder mit Semikolon,
  Anführungszeichen oder Zeilenumbruch in Anführungszeichen. Ein Eintrag über Mitternacht steht mit einer Zeile je Tag,
  auf den Zeitraum beschnitten; laufende Erfassungen fehlen.
- **Abgleich:** zwei neue Modelle in beiden Datenorten (gemäß ADR-0012): `SyncModel.workTimeEntry`
  („WorkTimeEntry“) und `.workTimeSettings` („WorkTimeSettings“), angehängt nach `theme`; `RecordPayload`, `RecordCodec`.
  Ein Gerät mit älterer App-Version lässt die Ordner unberührt.
- **Außerhalb der App** (gemäß ADR-0018, FR-20.7): Widget (iPad, Mac) und Live-Aktivität (iPad) leben in der
  Erweiterung `FrontstageWidgets` und lesen nur den Schnappschuss (`WorkTimeSnapshot`, JSON in den `UserDefaults` der
  App-Gruppe `FrontstageAppGroup`). Jeder Knopf dort und jeder Kurzbefehl ist ein App Intent (`Shared/`), unter iOS
  mit `LiveActivityIntent`; das System führt ihn im App-Prozess aus, wo er über `WorkTimeIntentBridge` den `DataStore`
  des aktuellen Datenorts nutzt – wie ein Tipp in der App. `LiveActivityIntent` gibt es nur unter iOS/iPadOS (macOS 26
  kennt ihn nicht, ActivityKit erst ab macOS 27.3): Am Mac sind die Widget-Knöpfe deshalb Links auf
  `frontstage://worktime/start/<Tätigkeit>` bzw. `/stop`, die die App ausführt; Kurzbefehle und Siri laufen dort ohnehin
  in der App. Nach jeder Änderung (auch nach einer Fernänderung im Hintergrund) schreibt
  `WorkTimeSurfaces` den Schnappschuss neu, lädt die Widgets neu und startet, aktualisiert oder beendet die
  Live-Aktivität. Speicherdatei und Abgleich bleiben unberührt. An einem neuen Tag wird der
  Schnappschuss auch bei gleichem Inhalt neu geschrieben.
- **Wischen am iPhone** (UI-37): `DayReviewModel.pages` hält alle sieben Tage fertig; `DayReviewSection` legt sie in eine
  seitenweise einrastende Scrollansicht, deren Position der gewählte Tag ist. In der Auswertung erkennt `PageSwipeGesture`
  (UIKit-Geste, die senkrechte Bewegungen ablehnt) das Wischen; „Einträge“ und Einstellungen liegen im `NavigationStack`.
- **iPhone** (gemäß ADR-0025, FR-20.10 bis FR-20.12): Die Regeln liegen im Kern. `DayReview` zieht von den nicht
  ausgefallenen Stunden eines Tages Einträge und „Frei“ (`DismissedGaps`) ab und liefert `DayGap`s samt Vorschlägen;
  gespeichert wird keine Lücke. `DayBand` legt Unterricht, Einträge, „Frei“ und Lücken eines Tages überlappungsfrei auf
  eine Achse (UI-33); die Uhr-Leiste (`PhoneClockAccessory`) hängt an der Tab-Leiste und liest denselben `WorkTimeModel`-Typ
  wie „Heute“. `GradingStack` zählt Hefte und rechnet die Restzeit aus den Einträgen, die er gestartet
  hat (`entryIDs`). `ReviewReminderPlan` nennt die nächsten Erinnerungstage, `ReviewReminder` plant sie als lokale
  Mitteilungen ohne Klasse und Tätigkeit. „Frei“, Stapel und Erinnerung liegen in den `UserDefaults` des Geräts.
- **Umschalter und Heft zählen:** `WorkTimeControl` (Kontrollzentrum, Aktionstaste) und „Heft fertig“ in der
  Live-Aktivität folgen ADR-0018: Schnappschuss lesen, Aktion als `LiveActivityIntent` im App-Prozess
  (`SetWorkTimeRunningIntent`, `MarkGradedIntent`). `ToggleWorkTimeIntent` steht für Kurzbefehle und NFC-Aufkleber bereit.
- **Mac:** Menü „Arbeitszeit“ (`CommandMenu`, auch Tastaturkürzel am iPad) und `MenuBarExtra` im App-Prozess.
- **Löschen** wirkt sofort; Rückgängig stellt den Eintrag mit derselben Kennung wieder her (`restoreWorkTimeEntry`).

### Datenort

Gemäß ADR-0012 wählt die Lehrkraft beim Einrichten den Datenort (FR-14); er gilt je Gerät und wird
nicht selbst abgeglichen (`UserDefaults`), auf allen Geräten einer Lehrkraft muss derselbe gewählt sein.
Ein zweites Gerät übernimmt ihn per Koppeln (FR-14.1, unten).

| Datenort | Arbeitsspeicher | Abgleich |
|---|---|---|
| iCloud | SwiftData lokal (eigene Speicherdatei) | Spiegelung in die private iCloud-Datenbank durch das System |
| OneDrive | SwiftData lokal, ohne Spiegelung (eigene Speicherdatei) | eigener Baustein „OneDrive-Abgleich“ über Microsoft Graph |

OneDrive-Abgleich:

- Der Datenordner ist der Ordner der App in OneDrive (`/me/drive/special/approot`, für die Lehrkraft
  sichtbar als `Apps/Frontstage`). Darin `library.json` (zufällige Bibliothekskennung, Formatversion) und
  je Modell ein Unterordner mit `<Kennung>.json` je Datensatz – Kennung, Änderungszeitpunkt, Gerät,
  Löschmarke, Inhalt. Zeichnungen und Bilder als `<Kennung>.<Feld>.<Prüfsumme>.bin` daneben
  (inhaltsadressiert: nie überschrieben, also nie im Konflikt; verwaiste erst nach 7 Tagen entfernt, und nur, wenn alle
  Datensatzdateien der Kennung – Original und Kopien – im selben Durchgang gelesen wurden; eine abgelaufene Löschmarke
  wird ebenfalls erst dann entfernt).
- **Umfang** (`SyncScope`, gemäß ADR-0025): Das iPhone gleicht mit `.workTime` nur Stundenplan, Stunden,
  unterrichtsfreie Zeiten, Änderungen, Schuljahre, Jahrespläne mit Wochen und Leistungsnachweisen, Erscheinungsbild und
  Arbeitszeit ab. Alles andere im Datenordner wird weder geladen noch geschrieben noch entfernt, auch keine verwaisten
  Anhänge. Eltern und Kinder einer Beziehung liegen immer auf derselben Seite. Auch der Wechsel von iCloud zu OneDrive
  nimmt am iPhone nur den Umfang mit, beim Beitritt zu einem gefüllten Datenordner nur Arbeitszeit-Einträge; den
  iCloud-Spiegel entfernt der nächste Start (`ModelContainerFactory.removeICloudMirror`). iCloud kennt keinen Umfang.
- Der Baustein spricht nur Graph (`graph.microsoft.com`) über die Anmeldung aus dem Bereich ablage
  (MSAL); Berechtigung `Files.ReadWrite`, erst bei der Wahl von OneDrive angefordert. Er schreibt nur in
  den App-Ordner, nie in Material.
- Ein Durchgang: Änderungen per Delta-Abfrage auf den App-Ordner holen (bei `410 Gone` neu aufzählen;
  ohne Delta bei Schulkonten: Modellordner auflisten, Q-33), geänderte Dateien laden, je Datensatz gilt
  der zuletzt geschriebene Stand (eine noch nicht geschriebene lokale Änderung mit dem
  Zeitpunkt ihrer letzten Änderung; bei gleicher Kennung gilt der erste Treffer, sie werden nicht als Doppelte geführt),
  dann dasselbe Zusammenführen wie nach einem iCloud-Abgleich (Nebenläufigkeit
  unten), dann lokale Änderungen schreiben (`PUT …:/content` mit `If-Match` auf das bekannte eTag).
- Auslöser: Start, Wechsel in den Vordergrund, Rückkehr des Netzes, 1 s nach jedem lokalen Speichern (nur Schreiben;
  bei einem Arbeitszeit-Eintrag sofort) und die Abfrage: gemäß ADR-0027 alle 5 s bei offener App, am Mac auch ohne Fenster.
  Eine Abfrage endet nach dem Delta, wenn es nichts Neues gibt; mindestens jede Minute läuft ein voller Durchgang. Nach
  einem Fehler und ohne Delta gilt eine Minute, nach 429 die Zeit aus `Retry-After`.
- **Gerätesignal** (gemäß ADR-0027, nur Datenort OneDrive): `DataFolderSync.onWorkTimeWritten` → `CloudDeviceSignal.send()`
  schreibt einen Datensatz `DeviceSignal` (nur `sentAt`) in eine eigene Zone der privaten iCloud-Datenbank. Ein
  `CKDatabaseSubscription` schickt den anderen Geräten eine stille Mitteilung; der App-Delegate reicht sie an
  `DeviceSignalReceiver` weiter, der Abgleich fragt bis zu dreimal nach (sofort, nach 2 s, nach 5 s) und frischt dann
  Widget und Live-Aktivität auf. Beginnen kann iOS eine Live-Aktivität dabei nicht; auf Wunsch meldet `RemoteStartNotice` den
  Start als örtliche Mitteilung (FR-20.14). Ohne iCloud bleibt nur die Abfrage; Fehler stehen im Protokoll.
- **Anmeldung beim Koppeln:** `DataLocationController.authorize` stellt höchstens eine sichtbare Anfrage an Microsoft.
  Zwei direkt nacheinander lässt die Authenticator-App scheitern (AADSTS165000).
- Fehler brechen nicht den ganzen Durchgang ab: Scheitert das Zusammenführen, wird das protokolliert, der Durchgang
  läuft mit Vollscan weiter und endet mit dem Status `failed`; der Zeitpunkt des letzten Abgleichs wird wie beim
  iCloud-Abgleich trotzdem gesetzt. Beim Schreiben gilt ein Fehler je Datensatz (er bleibt ausstehend); abgebrochen wird
  nur bei fehlendem Netz, nötiger Anmeldung, Drosselung oder nötigem Neuabgleich. Nach Stopp und Start prüft der erste
  Durchgang alle Datensätze.
- Der Client folgt Weiterleitungen ohne Anmeldekopf. Nach einem 401 holt er einmal ein neues Token erzwungen
  (`accessToken(forceRefresh:)`); erst ein zweites 401 heißt „Anmeldung nötig“.
- Was geändert ist, merkt sich ein lokales Buch je Gerät (Prüfsumme und Stand je Datensatz, Zeit und Prüfsumme der
  zuletzt erkannten lokalen Änderung in `LedgerEntry.lastLocalChangeAt`/`lastLocalChangeHash`, eTag je
  Datei, Delta-Link) – nicht abgeglichen, nicht gesichert. Die Records bekommen dafür keine neuen Felder.
- Löschen schreibt eine Löschmarke (`deleted: true`); Löschmarken älter als 90 Tage entfernt die App.
  Lokal gelöscht wird nur durch eine gelesene Löschmarke, nie weil eine Datei fehlt.
- Konfliktkopien (etwa von einem OneDrive-Synchronisierungsprogramm am PC: `<Kennung>-<Rechner>.json`)
  werden wie ein zweiter Stand desselben Datensatzes behandelt und danach entfernt.
- Wechsel des Datenorts: in der laufenden App; alle Datensätze werden mit Kennung und Anlagezeit in die
  Speicherdatei des neuen Orts übertragen, der Container wird neu gebaut. Liegen im Datenordner schon
  Daten (zweites Gerät), gilt für gemeinsame Datensätze der Stand im Datenordner; nur lokal Vorhandenes
  wird geschrieben. Der alte Ort bleibt unberührt stehen. Der Wechsel auf iCloud gelingt auch nach einem gescheiterten
  letzten Abgleich oder mit ausstehenden Änderungen; das hält `lastSwitchLeftPendingChanges` fest, und Einrichten › Datenort
  sowie das Koppeln sagen es. Scheitert das Zusammenführen nach der Übernahme, gilt der Wechsel trotzdem; scheitert die
  Übernahme, kann der iCloud-Speicher teilweise beschrieben sein. Ohne iCloud-Container (`FrontstageCloudKitContainer`)
  scheitert der Wechsel mit `DataLocationError.moveFailed`.
- Die App schreibt nur in den Datenordner, nie in Material (FR-3.4); Stiftnotizen neben dem Dokument
  (ADR-0011) laufen über den Zugriff auf das Material, nicht über den Datenort. Einzige Ausnahme: „In die Präsentation
  übernehmen“ (FR-6.6, ADR-0019) fügt auf ausdrücklichen Tipp Freihand in eine Präsentation ein, über Graph.

Koppeln (FR-14.1), ohne Server:

- Das erste Gerät zeigt in Einrichten einen QR-Code mit Formatversion, Datenort und bei OneDrive
  Bibliothekskennung, Laufwerks- und Ordnerkennung des App-Ordners sowie einem gekürzten Kontonamen als
  Hinweis. Erzeugt mit Core Image (`CIFilter.qrCodeGenerator()`).
- Das zweite Gerät scannt: am iPad mit VisionKit (`DataScannerViewController`), am Mac mit der Kamera
  über AVFoundation und Vision (`DetectBarcodesRequest`). Ohne Kamera zeigt das zweite Gerät den Hinweis,
  am anderen Gerät zu scannen, oder die Lehrkraft wählt von Hand.
- iCloud: der Code setzt nur den Datenort. OneDrive: Anmeldung mit demselben Microsoft-Konto, dann
  öffnet die App den App-Ordner direkt über Graph (keine Ordnerauswahl) und prüft Laufwerk, Ordner und
  `library.json`; passt etwas nicht (anderes Konto, andere Bibliothek), ändert sie nichts und sagt das.
- Der Code überträgt keinen Zugriff – nur Kennungen, die ohne Anmeldung am selben Konto nichts öffnen. Sind die Daten verschlüsselt, trägt er
  zusätzlich das Geheimnis, ist vertraulich und gilt fünf Minuten (ADR-0032, F8).

### Verschlüsselung

Gemäß ADR-0031 und ADR-0032 (NFR-5).

- **Kern** (`FrontstageCore/Sealing`): `SealedFrame` (Bytes), `SealingContext` (Zusatzdaten), `AESContentSealer` (CryptoKit), `RecoverySecret`
  (Wiederherstellungscode), `SealedPayload` (erhält unbekannte Felder), `KeyRing` (mehrere Schlüssel, einer schreibt).
- **`DataVault`** hält die Schlüssel aus dem Schlüsselbund (synchronisiert) und öffnet und verschlüsselt jeden Inhalt. Ein Schlüssel im Bund
  heißt „eingeschaltet“; einen zweiten Schalter gibt es nicht.
- **Zugang:** Jeder Datensatz hat `sealedContent` (Schemaversion 7) und im Code nur `content`. Vor dem Einschalten liest und schreibt `content`
  die alten Felder, danach nur das verschlüsselte. `saveAndBump()` speichert nie Lesbares neben einem Schlüssel.
- **Umstellung:** `DataStore.sealEverything` in Schritten, `sealRemaining` bei jedem Zusammenführen (`SyncMergeTrigger`), `StoreCompactor` beim
  nächsten Start (`CompactionSchedule`: 14 Tage lang höchstens täglich).
- **Mischbetrieb:** Geleerte Felder tragen je Datensatz eindeutige Werte (`BlankKey`), damit ältere App-Versionen nichts für doppelt halten.
  Was sie lesbar nachliefern, übernimmt `newerPlainMerged(into:)`, wenn es jünger ist. Fernänderungen lösen nie ein Umschreiben auf einen
  anderen Schlüssel aus.
- **Geräteablagen:** `LocalSealer` mit `LocalKey` (nur dieses Gerät, Gruppe `<bundle>.shared` für App und Widget).
- **Oberfläche:** `DataLocationController.encryption` ist der beobachtbare Stand; `EncryptionGate` zeigt ohne Schlüssel die Eingabe statt der
  Bereiche.

### Protokolle

Gemäß ADR-0021 stehen Namen und Inhalte nie in Protokollen. `LogSafeError.describe(_:)` gibt von einem Fehler nur den
Fallnamen eigener Fehlertypen bzw. Domäne und Code aus, nie `userInfo` oder `localizedDescription`. Die App protokolliert
Fehler nur so.

### Nebenläufigkeit

Gemäß ADR-0012 (für beide Datenorte) gewinnt bei gleichzeitiger Änderung desselben Datensatzes der zuletzt abgeglichene
Stand. Je Datenart:

| Datenart | Verhalten | Unterlegener Wert |
|---|---|---|
| Zuordnung hinzufügen (zwei Geräte, dieselbe Unterrichtsstunde) | beide bleiben; doppelte Verweise auf dieselbe Datei in derselben Unterrichtsstunde führt die App nach dem Abgleich zu einem zusammen | geht nicht verloren |
| Reihenfolge der Materialien | zuletzt abgeglichene Reihenfolge gilt; gleiche Positionen werden nach Anlagezeit aufgelöst | Reihenfolge des anderen Geräts verloren – hinnehmbar, sichtbar und sofort korrigierbar |
| Stundenplan-Eintrag ändern | zuletzt abgeglichener Stand gilt | verloren – selten (Stundenplan ändert sich wenige Male im Jahr) |
| Abweichung (Ausfall, Vertretungsstunde) | doppelte gleichartige Abweichungen werden zusammengeführt | geht nicht verloren |
| Stiftnotiz (zwei Geräte, dieselbe Seite derselben Zuordnung) | zuletzt abgeglichener Stand der Seite gilt | Striche des anderen Geräts auf dieser Seite verloren – selten (geschrieben wird am Tablet im Unterricht, s. Area anzeige) |

| Tafelseite (zwei Geräte, dieselbe Seite) | zuletzt abgeglichener Stand der Seite gilt | wie Stiftnotiz – selten |
| Stundenangaben (Thema, Hinweis) | doppelte Datensätze derselben Unterrichtsstunde werden zusammengeführt; je Feld gilt der zuletzt abgeglichene Stand | überschriebener Text verloren – hinnehmbar, sichtbar und sofort korrigierbar |
| Schuljahr (zwei Geräte legen dasselbe an) | doppelte mit gleichem `startYear` werden zusammengeführt, der älteste bleibt | Daten des jüngeren verloren – sichtbar, sofort korrigierbar |
| Jahresplan (zwei Geräte legen denselben an) | doppelte mit gleichem Schlüssel werden zusammengeführt; Planwochen und Leistungsnachweise des aufgegebenen hängt die App vorher an den behaltenen | geht nicht verloren |
| Planwoche (zwei Geräte, dieselbe Woche) | doppelte Planwochen eines Plans mit gleichem Montag werden zusammengeführt; der Inhalt der zuletzt geänderten gilt | Thema oder Notiz des anderen Geräts verloren – hinnehmbar, sichtbar |
| Leistungsnachweis | gleiche (Plan, Montag, Tag, Art, Titel) werden zusammengeführt | geht nicht verloren |
| Erscheinungsbild (zwei Geräte) | doppelte werden zusammengeführt; der Inhalt des zuletzt geänderten gilt | Wahl des anderen Geräts verloren – sichtbar, sofort korrigierbar |
| Laufende Erfassung (zwei Geräte starten offline) | die zuletzt begonnene läuft weiter, die ältere endet bei deren Beginn (ADR-0017) | geht nicht verloren; die ältere ist nur kürzer |
| Arbeitszeit-Eintrag (zwei Geräte ändern bzw. stoppen denselben) | zuletzt abgeglichener Stand gilt | Ende oder Text des anderen Geräts verloren – selten, sichtbar, sofort korrigierbar |
| Einstellungen der Arbeitszeit (zwei Geräte) | wie Erscheinungsbild | wie Erscheinungsbild |

Zusammenführen heißt: Nach jedem Abgleich sucht die App Datensätze mit gleichem fachlichem Schlüssel
und behält den ältesten. Werden dabei zwei Zuordnungen zu einer, werden die Stiftnotizen der
aufgegebenen vorher an die behaltene gehängt.

Mit iCloud kommt eine Fernänderung ohne lokales Speichern in den Kontext; `revision` stiege dann nicht, und eine
am anderen Gerät gestartete oder gestoppte Uhr bliebe bis zur nächsten eigenen Änderung unsichtbar. Deshalb
meldet `SyncMergeTrigger` nach dem entprellten Zusammenführen und beim Wechsel in den Vordergrund
`noteRemoteChange()`; die Oberfläche liest daraufhin neu. Sichern eines Arbeitszeit-Eintrags ohne Ende öffnet
nie einen inzwischen beendeten und legt keinen inzwischen gelöschten wieder an (ADR-0017).

### Betrieb

Sicherung und Wiederherstellung übernimmt der Datenort (gemäß ADR-0012): iCloud im Konto der Lehrkraft
oder der Datenordner in ihrem OneDrive. Der zu
prüfende Wiederherstellungsweg ist: App auf einem zweiten Gerät mit demselben Apple-Konto
installieren – Stundenplan und Zuordnungen erscheinen ohne Zutun; nur die Ordnerfreigaben müssen dort
einmal neu erteilt werden. Bei Datenort OneDrive: das zweite Gerät koppeln oder OneDrive von Hand wählen und mit
demselben Microsoft-Konto anmelden (FR-14.1). Stiftnotizen liegen neben dem Dokument in der Ablage (ADR-0011) und
kommen mit dieser, nicht mit dem Datenort.

### Datenformat erweitern (ADR-0020)

Das Datenformat wächst nur additiv: neue Felder sind optional, nichts wird umbenannt oder entfernt. Dafür gelten gemäß
ADR-0020 drei Mechanismen. Erstens beschreibt das SwiftData-Schema jede Version als `VersionedSchema`, und ein
`SchemaMigrationPlan` verbindet sie ausschließlich über leichtgewichtige Stufen (`MigrationStage.lightweight`), weil
CloudKit nur erweiterbare Schemas kennt. Zweitens erhält der Datenordner unbekannte Felder eines Datensatzes beim
Zurückschreiben: Sie liegen in `LedgerEntry.extraPayloadFields` und werden vom älteren Gerät unverändert wieder
ausgegeben. Drittens kappt `IncomingResolver` Zeitstempel, die mehr als 24 Stunden in der Zukunft liegen, auf `now`,
damit ein Gerät mit falsch gehender Uhr die Konfliktentscheidung nach `updatedAt` nicht dauerhaft gewinnt.

Grenzen dieser Mechanismen, bekannt und bis zur Erfahrung aus dem Pilot hingenommen:

- **Nur die oberste Ebene.** Erkannt und zurückgemischt werden Schlüssel auf oberster Ebene von `payload`. Ein neues
  Feld in einem verschachtelten Typ ginge beim Zurückschreiben durch ein älteres Gerät verloren. Deshalb gilt: Neue
  Felder nur auf der obersten Ebene; verschachtelte Typen werden nie erweitert, stattdessen kommt ein neues Feld auf
  oberster Ebene dazu. Das setzt voraus, dass jedes Modell jeden bekannten Schlüssel mit Wert ungleich `nil` wieder
  ausgibt; eine eigene `encode(to:)` darf das nicht ändern.
- **Zusatzfelder nach einem App-Update.** Kennt ein Gerät nach dem Update ein Feld, das bisher als Zusatzfeld im Buch
  lag, kommt der Wert nicht von selbst in die lokale Datenbank (die Datei wurde schon gesehen, `updatedAt` und Gerät
  sind gleich), und ein geleertes Feld wird aus den Zusatzfeldern wieder zurückgemischt. Beantwortet (Q-53, 2026-12-12):
  Beim ersten Abgleich nach dem Versionswechsel werden die Zusatzfelder jedes Buch-Eintrags lokal mit dem Datensatz
  gemischt, neu dekodiert und übernommen; lokale Werte gewinnen, wie beim Schreiben. Das geht ohne Netz und auch bei
  einer ausstehenden lokalen Änderung (ein erneutes Lesen der Datei scheiterte daran, dass `IncomingResolver` nur
  neuere Dateien übernimmt). Umsetzung: Teilplan 20, Task 4. Die erste neue Schemaversion V2 trägt die fünf
  Notenschlüssel-Felder (FR-21.2); V1 ist ab dann eingefroren und wird nicht mehr geändert. V3 trägt die Herkunft
  am unterrichtsfreien Zeitraum (FR-7.1, ADR-0023), V4 die drei Modelle des Sitzplans (FR-22, ADR-0021), V5 die Tischangaben und „vorne“ am Sitzplan (FR-22.10), V6 die Ausschnitte an der Zuordnung (FR-25.1, ADR-0030), V7 den verschlüsselten Inhalt an allen Modellen (ADR-0032), V8 die Links (`WebLinkRecord`, FR-26.1); jede
  Version ist eingefroren, sobald die nächste kommt. Offen bleibt Q-55: ob ein Gerät mit V1 über iCloud Werte
  nachlädt, die ein neueres Gerät vorher in noch unbekannte Felder geschrieben hat.
- **Das Kappen schützt nur beim Lesen fremder Dateien.** Ein Gerät mit falscher Uhr (zum Beispiel ein Jahr voraus) hat
  im eigenen Buch `updatedAt` in der Zukunft, übernimmt deshalb so lange keine fremden Änderungen an diesen
  Datensätzen und überschreibt sie bei der nächsten eigenen Änderung. Gekappt wird außerdem auf `now`, das nie vor
  `dirtySince` und `lastLocalChangeAt` liegt; eine Datei mit Zukunftsdatum schlägt deshalb eine ausstehende lokale Änderung. Zeigt der Pilot
  falsch gehende Uhren, ist das ein Grund, Option 3 aus ADR-0020 (Versionsnummer je Datensatz) wieder aufzugreifen.

### Vorbereitung verschieben (FR-8.1)

`DataStore.movePreparation(from:to:)` ändert nur Schlüssel und Position: Dateien und Links in gemeinsamer Reihenfolge (`LessonOrdered`), Tafelseiten und
Stundenangaben, in **einem** Speichervorgang. Lösung, Ausschnitte und Stiftnotizen hängen an der Zuordnung. Ob verschoben, getauscht oder abgelehnt wird,
entscheidet `PreparationMoveRule` im Kern. Das Ergebnis `PreparationMove` enthält nur Werte und genügt `undoPreparationMove(_:)`; zurück geht, was noch am Ziel
steht. Kein neues Feld, keine neue Schemaversion.

Notiz-Dateien neben dem Dokument (ADR-0011) tragen den Schlüssel der Stunde im Namen. Liegt dieselbe Datei an beiden Stunden, wandern sie beim Tauschen über einen
Zwischenschlüssel (laufende Nummer + 1000), sonst mischte der erste Umzug die Striche beider Stunden.

## Area: ablage

- area-status: detailed

Gemäß ADR-0003.

### Zugriff auf Material

- Die Lehrkraft gibt einmal je Gerät einen oder mehrere Ordner ihrer Ablage frei (Ordnerauswahl des
  Systems). Die App hält dafür je Ordner eine Ordnerfreigabe; diese ist an das Gerät gebunden und wird
  nicht gespiegelt.
- Ein Materialverweis nennt die Ordnerfreigabe über einen gespiegelten Namen der Freigabe plus den
  Pfad darin. Auf einem zweiten Gerät wird derselbe Ordner einmal freigegeben und dem Namen zugeordnet;
  danach lösen alle Verweise auch dort auf.
- Löst ein Verweis nicht auf (Datei umbenannt, verschoben, Freigabe fehlt), zeigt die Zuordnung das an
  und bietet Neuverknüpfen an; sie verschwindet nicht.
- Am Mac teilen sich alle Fenster eine `FolderGrantStore`-Instanz je Prozess, auch über einen Wechsel des Datenorts.
- Das Materialregal liest eine Ebene einer Ordnerfreigabe selbst (`MaterialShelfListing`, Bookmark mit
  `.withSecurityScope`, Zugriff nur während des Auflistens), weil `StorageService.files(in:)` nur die oberste Ebene
  liefert; erneuert werden Bookmarks weiter im `FolderGrantStore`.

### Öffnen

| Material | Weg |
|---|---|
| Präsentation, Dokument, Tabelle – ohne OneDrive-Anmeldung | Übergabe der Datei an die zuständige App (Öffnen am Ort, keine Kopie) |
| Office-Datei in OneDrive, Lehrkraft bei Microsoft angemeldet | Öffnen als Cloud-Dokument über die Office-Adresse, damit AutoSpeichern greift (FR-5.1) |
| PDF, Bild | eigene Anzeige (Area anzeige) |
| PDF, Bild direkt aus OneDrive | eigene Anzeige aus dem Zwischenspeicher der App (ADR-0022) |
| Video, auch direkt aus OneDrive | eigene Anzeige (Area anzeige), direkt aus OneDrive aus dem Zwischenspeicher; spielt das System das Format nicht ab, Übergabe |
| andere Datei direkt aus OneDrive, ohne Cloud-Dokument | OneDrive-Webadresse der Datei öffnen (OneDrive-App oder Browser), nie eine Kopie übergeben |

Schlägt das Öffnen als Cloud-Dokument fehl oder dauert es zu lang, fällt die App auf die Übergabe der
Datei zurück – das Verhalten, das OneDrive Opener am Mac dafür gefunden hat (Fenster „öffnet
ungewöhnlich lange“ mit „Lokal öffnen“).

### Bereithalten

Für NFR-1 und FR-3.8 lädt die App das Material der kommenden Unterrichtsstunden, sobald Netz da ist. Den Zeitraum
(`PreloadHorizon`, `UserDefaults`, je Gerät) rechnet `PrefetchPlanner` in Stunden um, die früheste zuerst. Die Tagesansicht zeigt je
Material, ob es auf dem Gerät liegt.

- **Ein Durchgang zur selben Zeit:** `StorageService.preload` reiht Aufträge aneinander (Aktivwerden, neues Netz, alle 15 Minuten im
  Vordergrund, Knopf). Je Durchgang: Dateien aus Freigaben anfordern, direkt gewählte über Graph, dann Kennungen und Folien-Fassungen.
- **Abgleich:** Bei direkt gewähltem Material und Folien-Fassungen über den eTag. Bei Freigaben über den Zustand, den der Anbieter dem System
  meldet; einen eigenen Vergleich gibt es dort nicht.
- **Stand:** `PreloadState` je Material (bereit, veraltet, fehlt, nur mit Netz, nicht verfügbar), zusammengefasst in `PreloadSummary`. Beides
  lebt nur im Arbeitsspeicher; nach dem Start gilt nichts als geprüft, bis der erste Vergleich lief.
- **Zuordnen:** Blätter laden sofort, die Folien-Fassung im Hintergrund, weil das Blatt „Material hinzufügen“ auf das Ende wartet.
- **Grenze:** Die Dateien liegen in `Caches`; das System darf sie bei Platzmangel löschen. Videos bleiben drei Wochen.

### Direkt aus OneDrive (ADR-0022)

- **Verweis:** gewöhnlicher Materialverweis ohne neues Feld: fester Freigabename `OneDrive (direkt)`
  (`DirectOneDrive.grantName`), Pfad ab der OneDrive-Wurzel, OneDrive-Kennung und Laufwerk. Der Name ist reserviert:
  keine Ordnerfreigabe trägt ihn, „Auf diesem Gerät noch nicht freigegeben“ zeigt ihn nicht. Findet Graph die Datei
  über die Kennung unter neuem Namen oder Ort, zieht die App Pfad und Anzeigenamen an allen Zuordnungen nach.
- **Drei Wege zu einer Datei:** Freigabe, Freigabe mit OneDrive-Kennung, direkt aus OneDrive. Die Oberflächen sehen
  nur `StorageService`; der verzweigt bei direkten Verweisen in `DirectMaterialService` (Bereithalten, Zustand,
  Webadresse) und in `GraphPenNoteFiles` (Stiftnotizen). Entschieden wird im Kern (`DirectOneDrive`).
- **Dateien aus dem Finder** (FR-3.9): `StorageService.assignableReference(forPickedFile:)` zerlegt den Pfad hinter `CloudStorage/OneDrive-…`
  (`PickedOneDriveFile` im Kern), liest den Ordner über Graph und nimmt den Eintrag nur bei gleichem Namen, passender Kontoart (`driveType`) und
  gleicher Größe oder Änderungszeit (`fileSystemInfo`). Sonst und nach 10 Sekunden gilt `reference(forPickedFile:)` über die Freigabe. Am iPad
  passen die Pfade nie; dort bleibt es beim bisherigen Weg.
- **Auswahl:** eigenes Blatt (UI-25, `OneDrivePickerModel`) über Graph `children` und `search` mit `Files.Read`.
  Ordner werden über ihren Pfad ab der Wurzel angesprochen, damit Lösung (FR-6.3) und Neu verknüpfen im Ordner des
  Blatts beginnen; die Suche liefert nur Dateien. Ob die Zustimmung zu `Files.ReadWrite` fehlt, prüft das Blatt still
  und bietet dann „Erlauben“ an. Notizen wandern beim Neu verknüpfen nur zwischen zwei direkten Verweisen.
- **Bereithalten:** PDFs und Bilder über Graph `…/content` in `Caches/DirectMaterial/<Laufwerk>_<Element>.<Endung>`
  mit eTag; online wird der eTag vor dem Öffnen verglichen, offline gilt ein Stand mit bekannt neuerem eTag als
  „älterer Stand“. Office-Dateien brauchen keine Kopie (Cloud-Dokument, Folien-Fassung).
- **Stiftnotizen:** Notiz-Ordner und Notiz-PDFs des Dokuments werden je Vorgang in einen temporären Ordner gespiegelt,
  `PenNoteFileStore` arbeitet unverändert darauf, danach lädt die App nur Unterschiede hoch bzw. löscht sie
  (`Files.ReadWrite`). Nur Pfade nach `PenNoteFileLayout.isNotesPath`, nie das Original. Ohne Zustimmung: Ersatz in
  den App-Daten wie bei schreibgeschützten Orten.
- **Abmelden:** Zuordnungen bleiben; direkt gewähltes Material ist „nicht verfügbar“ (Grund `grantMissing`, Text
  „bei Microsoft anmelden“), der Zwischenspeicher wird geleert.

### Fremdsysteme

- **Dateien-App und Ablage-Anbieter.** Grenze: ein Baustein „Ablage“, der Verweise auflöst, Dateien
  öffnet und bereithält; keine Oberfläche spricht Anbieter direkt an. Güte der Beschreibung:
  dokumentierte Systemschnittstelle, das Verhalten der einzelnen Anbieter dahinter ist aber
  unterschiedlich und nur durch Ausprobieren belegt. Bei Abweichung: Material als „nicht verfügbar“
  kennzeichnen, nie stillschweigend einen alten Stand zeigen.
- **Microsoft Graph und Office-Adressen (OneDrive).** Grenze: ein Baustein „OneDrive-Zusatz“, nur aktiv
  nach Anmeldung. Güte: Graph ist dokumentiert; das Format der Office-Adresse, mit der PowerPoint ein
  Cloud-Dokument öffnet, ist rückentwickelt (Erkenntnis aus OneDrive Opener, dort für den Mac belegt,
  für iPadOS ungeprüft – Q-18). Bei Abweichung: Rückfall auf die Übergabe der Datei.

## Area: stundenplan-quellen

- area-status: detailed

Gemäß ADR-0004. Jede Stundenplan-Quelle ist ein Baustein mit derselben Schnittstelle: Er liefert eine
Liste von Stundenplan-Einträgen und – wenn die Quelle das kann – Abweichungen für einen Zeitraum.
Bausteine: „von Hand“ (liefert nichts, der Stundenplan wird in der App gepflegt), „Schulmanager
Online“, später „WebUntis“ (FR-2.1).

Gemäß ADR-0016 ist „Schulmanager Online“ abgeschaltet: `TimetableSourceKind.isAvailable` ist dafür `false`. Der
Baustein wird weiter übersetzt und getestet, aber nicht angeboten und nicht abgefragt; Einrichten zeigt die
Stundenplan-Quelle nicht, solange nur „von Hand“ angeboten wird, und das Hilfethema fehlt. Ein Datenort, der noch
Schulmanager als Quelle trägt, wird beim Start auf „von Hand“ umgestellt, ebenso bei der nächsten Abfrage, wenn die
Quelle erst später durch den Abgleich ankommt; Zugangsdaten werden aus dem Schlüsselbund
gelöscht. Die Abschnitte unten beschreiben den Baustein für den Fall, dass er wieder eingeschaltet wird.

### Import-Abgleich

- Ein Import ersetzt den Stundenplan nicht blind: Er wird mit dem vorhandenen verglichen. Neue und
  geänderte Einträge werden der Lehrkraft vor der Übernahme gezeigt; von Hand geänderte Einträge gehen
  nie stillschweigend verloren (AK-3).
- Die Vorschau liegt nur auf dem Gerät, das abgefragt hat. Verwirft die Lehrkraft sie (oder behält bei einem
  Konflikt ihre Fassung), merkt sich das Gerät den Stundenplan-Teil des Stands als Prüfsumme; dieselbe
  Vorschau erscheint nicht wieder, erst ein neuer Unterschied. Ist der gespiegelte Stand neuer als die
  Vorschau (das andere Gerät hat später abgefragt), wird sie verworfen statt übernommen.
- Abweichungen aus der Quelle (Vertretungen, Ausfall) werden als Abweichungen mit Herkunft „Quelle“
  gespeichert und beim nächsten Import ersetzt; von Hand angelegte Abweichungen bleiben unberührt.
- Zeitpunkt gemäß ADR-0004: beim ersten Öffnen der App am Tag, soweit möglich als
  Hintergrund-Aktualisierung am Morgen, und auf Knopfdruck. Die Tagesansicht zeigt, von wann der Stand
  ist.

### Fremdsysteme

- **Schulmanager Online.** Grenze: allein der Baustein „Schulmanager Online“; fällt er aus, bleiben
  Stundenplan, Zuordnungen und Tagesansicht nutzbar. Güte der Beschreibung: rückentwickelt, ohne
  Zusage des Anbieters; für Lehrerkonten ungeprüft (Q-16). Bei Abweichung (Anmeldung scheitert,
  Antwort hat unerwartete Form): kein Teilimport, letzter Stand bleibt, die Tagesansicht zeigt das
  Alter des Stands und einen Hinweis; dreimal in Folge gescheitert → Hinweis, den Stundenplan von Hand
  zu pflegen.
- Zugangsdaten liegen nur im Schlüsselbund des Geräts (NFR-4) und werden nicht gespiegelt; auf einem
  zweiten Gerät meldet sich die Lehrkraft dort erneut an. Ein Gerät ohne Zugangsdaten fragt nicht ab und
  zählt keine Fehler; es zeigt den gespiegelten Stand mit dem ruhigen Hinweis, dass die Anmeldung auf
  diesem Gerät nötig ist. Nach falschen Zugangsdaten oder einem Konto mit mehreren Schulen werden die
  Zugangsdaten gelöscht (damit enden auch die automatischen Abfragen); nach Netz-, Server- oder
  Formfehlern bleiben sie.

### Ferienkalender (ADR-0023)

- Gemäß ADR-0023 kommen Schulferien live aus der OpenHolidays API (`GET /SchoolHolidays`, je Bundesland und Schuljahr
  1. August bis 31. Juli; bei Ländern mit Schularten `GET /Groups`). Gesetzliche Feiertage rechnet der Kern selbst
  (`PublicHolidays`). Abgefragt wird nur auf Tipp in „Einrichten › Unterrichtsfrei › Ferien übernehmen“.
- Schnitt: Der Kern (`FrontstageCore/Holidays`) baut die Adresse, liest die Antwort (`OpenHolidays`), filtert sie
  (`HolidayImport.schoolHolidays`: Ausnahmen mit Tag `Exception` übergangen, Schulart gefiltert, gleiche Tage einmal),
  ergänzt Feiertage (Montag bis Freitag, nicht in den Ferien) und rechnet den Plan „kommt dazu / wird ersetzt / bleibt /
  schon von Hand“ (`HolidayImport.plan`). Die App ruft über `SchoolHolidaySource` ab (Umsetzung `OpenHolidaysClient`
  über `HTTPTransport`) und schreibt den Plan mit `DataStore.applyHolidayImport` in einem Speichervorgang.
- Herkunft wie bei Abweichungen aus der Quelle: Übernommene Zeiträume tragen `imported` und werden beim nächsten
  Übernehmen desselben Schuljahrs ersetzt (alle übernommenen, die das Fenster überschneiden und nicht wieder kommen);
  von Hand eingetragene bleiben unberührt, auch wenn ein Kandidat dieselben Tage hat (er wird dann nicht angelegt).
  Übernommene Zeiträume werden nicht am Fenster beschnitten: Sommerferien über den 1. August bleiben ein Zeitraum.
- Bei „Erneut versuchen“ zählt nur der neueste Abruf.
- Bundesland, Schulart und der Schalter für Feiertage liegen gerätelokal in `UserDefaults` (`holidays.stateRaw`,
  `holidays.groupCode`, `holidays.includePublicHolidays`), nicht am Datenort.
- **Fremdsystem OpenHolidays API.** Grenze: allein das Blatt „Ferien übernehmen“; fällt der Dienst aus, bleiben alle
  Zeiträume und die Handeingabe (FR-7). Güte der Beschreibung: Swagger der Schnittstelle und ein echter Abruf, geprüft
  am 2026-12-12; Kern-Tests halten das Format mit einer erfundenen, verkürzten Probe fest. Bei Abweichung (Netzfehler,
  Status ungleich 200, unerwartete Form, keine Ferien): nichts übernommen, Fehler im Blatt, „Erneut versuchen“. Was das
  Gerät verlässt: Land, Bundesland, Zeitraum und die IP-Adresse; keine Nutzerdaten (NFR-2). Daten unter ODbL, die
  Namensnennung steht im Blatt, in der Hilfe und in der Datenschutzerklärung. RISK-20, Q-63.

## Area: dienst

- area-status: detailed

Gemäß ADR-0015: ein Container „Frontstage-Dienst“ beim Betreiber, der Rückmeldungen annimmt (FR-18), die
Verwaltungsseite trägt (FR-18.1) und Startseite, Impressum und Datenschutz ausliefert (FR-19, FR-19.1). Er hält keine
Nutzerdaten der App (NFR-2) – nur, was eine Lehrkraft ausdrücklich als Rückmeldung sendet, und Summen aus Nutzungsdaten nach
Zustimmung (ADR-0029, noch nicht freigeschaltet). Die App funktioniert ohne ihn vollständig.

### Aufbau

- Ordner `server/`: Paket `frontstage_service` (FastAPI-Anwendung), `templates/` (Jinja2 für die Verwaltungsseite),
  `landing/` (statische Startseite samt Impressum, Datenschutz und der gebauten Anleitung), `guide/` (Quellen der
  Anleitung), `tools/` (Generator der Anleitung, Prüfung der E-Rechnungen), `tests/` (pytest, HTTPX), `Dockerfile`,
  `docker-compose.yml`, `pyproject.toml` (Abhängigkeiten mit uv gesperrt), `README.md` (Betrieb).
- Ein Prozess (Uvicorn), ein Image (Python 3.12 slim, Nutzer ohne Root-Rechte), ein Volume `/data` mit
  `frontstage.sqlite3` (WAL) und `attachments/<rückmeldung>/<n>.<png|jpg>`.
- Einstellungen nur aus Umgebungsvariablen: `APP_KEY`, `ADMIN_PASSWORD_HASH` (Argon2), `SESSION_SECRET`,
  `RETENTION_DAYS` (365), `DATA_DIR` (`/data`). Fehlt eine Pflichtangabe, startet der Dienst nicht. Dazu `DATA_KEY` (Pflicht für Schulen und
  Rechnungen), `BACKUP_DIR` (Pflicht zum Ausstellen) und `SMTP_*` (freiwillig); vollständig in `server/README.md`.

### Annahme

- `POST /api/v1/feedback`, Multipart: Teil `feedback` (JSON: `clientDraftId` (UUID des Entwurfs), `kind` `idea|issue`, `text` 1–10 000 Zeichen, `topic`
  optional aus der Liste der Hilfethemen, `deviceInfo` optional, `appVersion`), Teile `attachment` 0–5 (PNG oder JPEG,
  am Inhalt erkannt, je ≤ 8 MB, zusammen ≤ 25 MB, je ≤ 16 Mio. Bildpunkte; höchstens zwei Anfragen kodieren
  gleichzeitig Bilder). Header `X-Frontstage-App-Key` muss `APP_KEY` gleichen (Vergleich in
  konstanter Zeit). Antwort 201 mit `id` (UUID) und `reference` (acht Zeichen, für Löschanfragen); kommt dieselbe
  `clientDraftId` erneut (Wiederholung nach verlorener Antwort), 200 mit derselben Antwort, ohne Doppel. Vertrag wörtlich wie
  Teilplan 11 (Entscheidung 16) und Teilplan 12 (Global Constraints).
- Fehler: 401 ohne/mit falschem Schlüssel, 411 ohne `Content-Length` (sonst wäre die Größengrenze per chunked
  Übertragung umgehbar; die App sendet die Länge immer), 413 bei zu großen oder zu vielen Teilen, 415 bei anderen Bildformaten, 422
  bei ungültigem JSON, 429 bei Überschreitung der Begrenzung (10 je Minute, 30 je Stunde je Absender – IPv4-Adresse oder IPv6-/64-Präfix,
  gelesen aus `X-Forwarded-For` des vertrauten Proxys –, und 200 gespeicherte Rückmeldungen je Stunde über alle
  Absender; eine Ablehnung an der gemeinsamen Grenze verbraucht kein Kontingent). Bilder werden vor dem Speichern dekodiert und ohne Metadaten neu
  geschrieben (EXIF entfernt).
- Die Begrenzung lebt im Speicher des Prozesses (ADR-0015, Kosten).

### Nutzungsdaten

Gemäß ADR-0029 (FR-18.3, FR-18.4, FR-24).

- **Dienst:** `POST /api/v1/usage` (JSON bis 8 KB, gleicher App-Schlüssel, eigene Begrenzer: 20 je Minute und 60 je Stunde je Absender,
  2 000 je Stunde insgesamt). Angenommen werden die laufende und die zwei vorigen Wochen. `usage_repository.py` erhöht in einer
  Transaktion die Summen in `usage_totals` und `usage_versions` und merkt sich nur eine Prüfsumme der Sendung. Vertrag und Namen:
  `usage_metrics.py`. Aufräumen im vorhandenen Lauf (`purge.py`).
- **Auswertung:** `usage_report.py` rechnet Anteile und blendet Werte unter fünf Geräten samt errechenbarer Nachbarn aus; `/admin/usage`
  und die CSV nutzen dasselbe Ergebnis.
- **Kern-Paket:** `Usage/` mit Namen (`UsageMetric`), Stufen, ISO-Wochen, Zählwerk (`UsageLog`), Sendung (`UsagePayload`) und den Regeln der
  Frage. Ein Test vergleicht Namen und Geräte mit `usage_metrics.py`.
- **App:** `UsageRecorder` (Antwort und Zähler in `UserDefaults`, je Gerät), `UsageUploader` (ein Versuch je Öffnen der App),
  `UsageTracking` an beiden Wurzeln. Zählstellen rufen `UsageRecorder.shared.record(_:)`; ohne Zustimmung kehrt es sofort zurück.
- **Freischaltung:** `UsageAvailability.isReleased`. Debug-Bau: `-FrontstageUsage ask|preview|on`, ohne Netz.

### Verwaltung

- `/admin`: serverseitig gerendert (Jinja2), Teilaktualisierungen mit htmx, keine Fremd-Skripte. Anmeldung mit
  Passwort gegen `ADMIN_PASSWORD_HASH`; Sitzung als signiertes Cookie (`Secure`, `HttpOnly`, `SameSite=Lax`,
  acht Stunden, auch serverseitig geprüft); Abmelden, ein neues Passwort und jeder Neustart beenden alle Sitzungen.
  Das gilt, solange es kein Konto gibt; danach siehe „Konten und Rollen“.
  Jede ändernde Anfrage trägt ein CSRF-Token; fünf Fehlversuche je Absender sperren zehn Minuten. Verwaltungsanfragen
  höchstens 128 KiB mit `Content-Length`, ohne Multipart (413 bzw. 415).
- Liste mit Filtern (Art, Bearbeitungsstand, Zeitraum als Kalendertage in Berlin; Daten außerhalb 2000–2999 werden
  ignoriert, Seitenzahl höchstens 1 000 000), Seiten zu 50; fehlende Bilder nennt die Detailansicht („n von m Bildern
  fehlen“); Detail mit Text, Hilfethema, Geräteangaben,
  Bildern; Bearbeitungsstand (`FeedbackStatus`), interne Notiz, Löschen mit Rückfrage; Ausfuhr der gefilterten Liste
  als CSV (UTF-8 mit BOM, Semikolon) oder JSON; Bilder nur nach Anmeldung (`/admin/attachments/...`).
- Sicherheitsheader für alle Seiten: `Content-Security-Policy` ohne Inline-Skripte, `X-Content-Type-Options`,
  `Referrer-Policy: no-referrer`, `frame-ancestors 'none'`; bei `COOKIE_SECURE` setzt der Dienst selbst
  `Strict-Transport-Security: max-age=31536000` (ohne `includeSubDomains`/`preload`).

### Schulen und Lizenzen

- Gebaut nach FR-18.5 bis FR-18.7. Das Paket `schools/` hält Datentypen und Lizenzregeln (`models.py`, ohne Ein-/Ausgabe), Prüfung der Formulare
  (`forms.py`) und das Repository. Schule und Rechnungsempfänger liegen als verschlüsseltes JSON in einer Spalte, wie die Rückmeldungen gemäß
  ADR-0031 (E7); lesbar bleiben Kennungen, Daten und Zahlen. Gespeichert wird nur mit `DATA_KEY`; sonst erklärt die Seite, was fehlt.
- Ein nicht lesbarer Datensatz bleibt in der Liste und lässt sich sperren, archivieren und löschen.
- `/admin/` ist die Übersicht (endende und abgelaufene Lizenzen, fehlende Angaben, neue Rückmeldungen, fehlender zweiter Faktor, dazu Aufträge,
  Rechnungen, Sicherung und Umsatzgrenzen). Die Rückmeldungen stehen unter `/admin/feedback`;
  alte Adressen mit Filter leitet der Dienst um.
- Fehler der Verwaltung zeigt `admin/errors.py` als Seite mit Klartext und Rückweg; Schnittstellen und htmx behalten ihre Antwort.
- Der Zustand einer Lizenz wird aus Kalendertagen in Berlin berechnet und nicht gespeichert; der Nachlauf dauert 30 Tage.
- Zweiter Faktor (`second_factor.py`): TOTP aus `cryptography`, je Zeitschritt einmal gültig; zehn Wiederherstellungscodes als HMAC mit
  `SESSION_SECRET`. Nach dem Passwort gibt es nur einen Zwischenstand, der nach fünf Minuten verfällt und nichts öffnet. Fünf Fehlversuche in
  zehn Minuten sperren die Codeeingabe für alle Absender. Ein- und Ausschalten beendet alle anderen Sitzungen. Zurücksetzen geht nur im Container
  (`python -m frontstage_service.reset_second_factor`). Mit dem ersten Konto entfällt dieser gemeinsame Faktor.

### Konten und Rollen

Gebaut nach FR-18.10, gemäß ADR-0036. Ohne Zeile in `admins` arbeitet die Anmeldung wie oben beschrieben.

- **Paket `admins/`:** `models.py` (Konto, `Role`) und `repository.py` (Konten, Codes, Links; jede Änderung in einer Transaktion,
  darin auch die Prüfung auf den letzten Inhaber). Seiten: `admin/routes_accounts.py` (Inhaber), `routes_invite.py` (ohne Anmeldung), `routes_account.py`
  („Mein Konto“), Regeln für Passwörter in `setup.py`. TOTP-Rechnung und Codes kommen aus `second_factor.py`.
- **Daten (Migration 7, nur additiv):** `admins`, `admin_recovery_codes`, `admin_links`, Spalte `audit_log.actor`. Name, Adresse und Geheimnis liegen
  verschlüsselt, gebunden an die Kennung des Kontos; `sealing.py` prüft sie beim Start mit.
- **Sitzung:** Das Cookie trägt Kennung und `session_key`, jede Anfrage liest das Konto einmal. Sperren, Löschen, Rollenwechsel, neues Passwort und
  Abmelden setzen einen neuen Schlüssel. Acht Stunden gelten weiter, ein Neustart beendet nichts.
- **Anmelden:** unbekannte und gesperrte Adressen kosten dieselbe Argon2-Prüfung wie echte und führen zur selben Meldung. Falsche Codes zählen
  im Speicher je Konto und Absender (`login_code_limiter`) und je Konto (`login_code_total_limiter`), in laufenden Sitzungen getrennt davon. `admins.failed_codes`
  zählt sie dauerhaft für den Hinweis an die Person.
- **Argon2:** höchstens zwei Prüfungen zugleich, bis zu acht Anfragen warten höchstens zwei Sekunden. Wer dann abgewiesen wird, hat keinen Fehlversuch.
- **Gleichzeitige Änderungen:** Passwort, Telefon und Wiederherstellungscodes ändert nur, wessen `session_key` in der Transaktion noch gilt; sonst zur Anmeldung.
- **Rechte:** zwei Abhängigkeiten, für alle Angemeldeten und für Inhaber. `tests/test_admin_roles.py` geht über alle Adressen unter `/admin`; eine ohne
  Einstufung lässt den Test scheitern.
- **Links:** In der Datenbank steht nur der SHA-256 des Tokens. `/admin/invite/<token>` merkt sich ihn in der Sitzung und leitet auf `/admin/invite` um;
  verbraucht wird er erst mit dem bestätigten Code. Der Entwurf dazwischen liegt verschlüsselt in der Sitzung, höchstens 30 Minuten. Das Image startet ohne
  Zugriffslog, und `access_log.py` kürzt die Adresse, falls es jemand einschaltet. Abgelaufene Links räumt der Dienst täglich weg.
- **Rückwege:** `reset_admin_access` erzeugt am Server einen Link für einen Inhaber und entsperrt ihn. `restore_backup` löscht Links, sperrt die Mitarbeit
  und erneuert alle `session_key`.

### Schulanfragen

Gebaut nach FR-18.9, im selben Prozess und derselben Datenbank. Weg der Daten: Formular der Website → Dienst → verschlüsselt in `school_requests` →
„Schule anlegen“ → Schule und Rechnungsempfänger (verschlüsselt wie oben), die Anfrage wird gelöscht.

- **Paket `school_requests/`:** `models.py` (Frist, ohne Ein-/Ausgabe), `forms.py` (Prüfung), `repository.py` (Schalter, Anfragen, Annehmen in einer
  Transaktion), `routes.py` (öffentlich); die Verwaltung liegt in `admin/routes_school_requests.py`, Vorlagen unter `templates/public/`.
- **Daten (Migration 6, nur additiv):** `school_request_settings` (eine Zeile, Schalter; ohne Zeile aus), `school_requests` (Inhalt als
  verschlüsseltes JSON; lesbar Kennung, Eingang, letzter Kontakt), Spalte `schools.request_contact_on`. Die Sicherung kopiert die
  ganze Datei; die Rücksicherung setzt danach `is_open` auf 0, damit ein ausgeschaltetes Formular nicht unbemerkt wieder öffnet.
- **Ohne Sitzung und Cookie:** Statt eines CSRF-Tokens prüft der Dienst `Sec-Fetch-Site`, ersatzweise `Origin`. Fehlt beides, nimmt er an.
- **Genau einmal:** Das Formular trägt eine Einmal-Kennung. Prüfen, Zählen und Speichern laufen unter einer Sperre (höchstens 2 s Wartezeit, höchstens
  vier zugleich, sonst 503 und höchstens eine Warnung je Minute). Eine Wiederholung öffnet höchstens einen Datensatz: den mit der Kennung des
  Formulars. Ist diese mit anderem Inhalt vergeben, entsteht die Kennung aus Formular und Inhalt (`ContentCipher.digest`, HMAC-SHA-256 mit einem aus
  `DATA_KEY` abgeleiteten Schlüssel), wird also ohne Suche wiedergefunden und verrät nichts über den Inhalt. Die Kennung der Schule wird aus der der Anfrage abgeleitet, damit ein zweiter Klick auf „Annehmen“ sie wiederfindet.
- **Grenzen:** drei Begrenzer im Speicher: alle Sendeversuche je Absender (20 je Minute, vor der Sperre geprüft), dazu, was gespeichert wird, je
  Absender (3 je Stunde und 10 je Tag) und über alle (50 je Stunde); höchstens 200 offene Anfragen, 32 KB je Sendung.
- **Bestellung** heißt Auftrag mit Stand `confirmed` oder `invoiced`, ein Beleg oder eine Lizenz. Dieselbe Regel steuert die Meldung in der Übersicht
  und den Abschnitt zu Anfragen auf der Datenschutzseite. Der Abschnitt zu Bestellungen hängt dagegen daran, ob überhaupt eine Schule, ein
  Rechnungsempfänger, ein Auftrag oder ein Beleg gespeichert ist (`SchoolRepository.has_data`).

### Rechnungen

Gebaut nach FR-18.8, gemäß ADR-0034, im selben Prozess und derselben Datenbank. Ablauf aus Sicht des Betreibers:
`docs/release/verfahrensbeschreibung-rechnungen.md`.

- **Paket `invoices/`:** `models.py` und `pricing.py` rechnen ohne Ein-/Ausgabe (Staffel, Nachbestellung, Umsatzgrenzen), `forms.py` prüft Formulare,
  `repository.py` schreibt, `einvoice.py` erzeugt das XML nach EN 16931 (ZUGFeRD und XRechnung) mit der Standardbibliothek, `pdf.py` das PDF/A-3b mit
  diesem XML als Anhang, `mail.py` verschickt, `export.py` liefert zwei CSV (Rechnungen nach Rechnungsdatum, Zahlungen nach Eingang) und ZIP. Einzige neue Abhängigkeit im Betrieb ist `fpdf2` (LGPL-3.0, dazu
  `fonttools`, direkt benutzt und darum eigens deklariert); die Schrift Noto Sans (OFL) liegt im Paket.
- **Auftrag und Angebot sind ein Datensatz** (`orders`) mit dem Stand `draft`, `quoted`, `confirmed`, `invoiced` oder `declined`. Jede inhaltliche
  Änderung setzt ihn auf `draft` zurück. Formulare tragen die Revision des Auftrags; eine veraltete Seite ändert nichts.
  Der Stand sagt nicht, ob die Codes gelten: Das zeigt die lesbare Spalte `granted`, gesetzt beim Annehmen, gelöscht beim Ablehnen. Aufträge ohne gültige
  Rechnung findet der Dienst damit ohne Entschlüsseln.
- **Lizenz als Kette:** Jeder angenommene Auftrag merkt sich die Lizenz davor und danach. Ändern oder Zurücknehmen rechnet die späteren Aufträge von
  dort neu durch. Passt die Lizenz nicht mehr zur Kette, wurde sie von Hand geändert; dann überschreibt der Dienst sie nicht, sondern zeigt die
  Abweichung.
- **Ausstellen** läuft in einer Transaktion (`BEGIN IMMEDIATE`): Nummer je Reihe und Jahr aus `number_sequences`, Inhalt, PDF, XML und Prüfsummen. Das
  Formular trägt einen Fingerabdruck dessen, was die Seite zeigte; weicht der Inhalt ab, entsteht nichts.
- **Unveränderbar:** Trigger weisen `UPDATE`, `DELETE` und `INSERT OR REPLACE` auf `invoices`, `payments` und `audit_log` ab. Löschen von Rechnungen
  und Zahlungen lassen sie zu, sobald `retention_until` vor dem Datum der Datenbank liegt. Wer die Datenbankdatei selbst in der Hand hat, kann Trigger
  entfernen.
- **Ablage:** Belege liegen als verschlüsselte BLOB in SQLite statt als Dateien, damit Nummer, Inhalt und Datei in einer Transaktion entstehen und
  eine Sicherung alles umfasst. Kosten: Die Datenbank wächst je Beleg um grob 100 KB. Lesbar bleiben Kennungen, Nummern, Daten, Beträge und Zustände.
- **Versand** (`deliveries`): Die Kennung des Formulars ist der Primärschlüssel und wird vor dem Senden eingetragen; so geht jedes Formular höchstens
  einmal hinaus. Gesendet wird außerhalb der Transaktion mit `smtplib`, immer verschlüsselt, höchstens 15 Sekunden. Bleibt die Bestätigung des
  Mailservers aus, gilt der Versand als unklar. Ohne `SMTP_HOST` ist er aus.
- **Im Stack** hängt der Dienst nur im internen Netz `edge`. Für E-Mail braucht er zusätzlich `egress`, für die Sicherung einen eingehängten Ordner;
  beides schaltet der Betreiber ein.
- **Prüfung der Formate:** Der Job `einvoice` in `server.yml` prüft Musterbelege mit Mustang, KoSIT-Validator und veraPDF; Versionen und Prüfsummen
  stehen in `tools/einvoice_check/fetch_tools.py`. Der Job `test` erzeugt außerdem im gebauten Image ein PDF und eine Sicherung als UID 10001.

### Schulportal und Schul-App (geplant)

Reihenfolge und Voraussetzungen: `docs/superpowers/specs/2027-01-01-schulmodus-design.md`.

- **Schulportal, Funktionsfreigabe und Schul-App (FR-13.3 bis FR-13.5), nach der Antwort von Apple** (Q-114 im PRD), gemäß ADR-0033
  (`proposed`): `/portal` mit eigener, von `/admin` getrennter Sitzung und eine Schnittstelle, die der Schul-App signierte Bestätigungen
  ausstellt.

### Startseite

- Statische Dateien unter `/` (HTML, CSS, wenig JavaScript), Schriften mit freier Lizenz (OFL) als WOFF2 auf dem
  eigenen Server statt über Google Fonts (keine Übertragung von Besucher-Adressen an Dritte), keine Cookies, keine
  Messung, keine Fremd-Skripte. Darstellungen der App sind Bildschirmfotos der Beispielschule (WebP unter
  `landing/assets/bilder/`, Herkunft unten); nachgebaut ist nur die Farbvorschau. Impressum und Datenschutz sind eigene Seiten (`/impressum`,
  `/datenschutz`); die App verlinkt `/datenschutz`.
- Aufbau der Startseite (FR-19): erst die Erklärung (erster Bildschirm, „Was ist Frontstage?“, drei Schritte), dann
  der Schultag in Stationen, dann „Das brauchst du“, Preise, Daten, Fragen. Ein Motiv trägt die Seite: die gelbe
  Kapsel „Jetzt“ der App (Uhr im Kopf, große Fläche hinter den Geräten, Knöpfe, Aufzählungszeichen).
- Anbieterangaben (FR-19.1): Die beiden Rechtsseiten tragen an den Stellen für Name, Anschrift, E-Mail und Telefon
  Platzhalter in `<span data-legal="…">`. `legal.py` ersetzt sie beim Ausliefern durch `LEGAL_NAME`,
  `LEGAL_ADDRESS` (Zeilen mit `|` getrennt), `LEGAL_EMAIL` und `LEGAL_PHONE` aus der Umgebung, HTML-maskiert, und
  entfernt den Hinweis „Entwurf“, sobald Name, Anschrift und E-Mail gesetzt sind. Die Angaben stehen so nie im
  öffentlichen Repository.
- Bedingte Abschnitte (FR-18.9): `datenschutz/` und `schule/` tragen Fassungen für „läuft“ (`<template data-if="…">`) und „läuft nicht“
  (`<!-- …:off -->`). `legal.py` wählt beim Ausliefern nach `requests`, `request_data`, `schools` und `backup`; die Verwaltung zeigt als Vorschau alle,
  auch ohne `DATA_KEY`. `DATA_KEY` allein ändert an den Seiten nichts. Beide kommen mit `Cache-Control: no-cache`, damit kein Zwischenspeicher nach einer
  Änderung die alte Fassung zeigt.
- Angebot für Schulen (FR-19.5): Abschnitt und Hinweiskarte stehen in `index.html` in `<template data-if="requests">`. Beim Ausliefern von `/` wählt erst
  `render_landing_index` die Fassung für TestFlight, dann `select_sections` die Abschnitte (umgekehrt blieben beide TestFlight-Fassungen stehen), zuletzt
  ersetzt `fill_school_price` den Platzhalter `{{SCHOOL_PRICE}}`. Den Text dazu baut `school_price` aus der Staffel (`InvoiceRepository.get_pricing`).
  Gelesen wird je Aufruf über eine eigene Verbindung: Fehlt die Datenbank, entfällt der Abschnitt, scheitert nur die Staffel, entfällt der Preis.
  Die Karte trägt `hidden`; `site.js` zeigt sie, hängt sie dabei hinter den Abschnitt in Bildmitte (Reihenfolge der Tabulatortaste) und merkt
  sich nichts über den Aufruf hinaus.
- Anleitung (FR-19.2): Die Inhalte liegen als HTML-Ausschnitte unter `server/guide/` (eine Datei je Thema, dazu das
  Gerüst `layout.html`). `tools/build_guide.py` setzt sie zusammen (Gerüst, Themenliste, Sprungliste ab drei
  Abschnitten, „Zurück“/„Weiter“) und schreibt `landing/anleitung/<thema>/index.html`. Die gebauten Seiten sind
  eingecheckt; ein Test vergleicht sie mit dem Bau, sodass im Container kein Bauschritt läuft und der Dienst sie wie
  jede andere statische Datei ausliefert. Nach einer Änderung unter `guide/`: `uv run python tools/build_guide.py`.
  Derselbe Bauschritt hängt auf allen Seiten der Startseite eine Prüfsumme an die Verweise auf Stil- und
  Skriptdateien (`/assets/site.css?v=…`): Der Zwischenspeicher vor dem Dienst und der Browser halten diese Dateien
  mehrere Stunden, ohne die Marke träfen nach einer Auslieferung neue Seiten auf alte Stile. Ein Test prüft, dass
  jede Marke zum Inhalt passt; nach einer Änderung unter `landing/assets/` wird deshalb ebenfalls neu gebaut.
  Beispielansichten sind keine Bilddateien, sondern HTML mit den Bausteinen `ui-*` und `seats` in
  `illustrations.css` (`role="img"` mit Beschreibung, Unterschrift „Beispielansicht“); ihre Schrift hängt an der
  Breite der Abbildung, sie schrumpfen also wie ein Bildschirmfoto.
- Einladung zum Testen (FR-19.3): `index.html` trägt beide Fassungen, „Bald im App Store“ zwischen
  `<!-- tf:off -->` und `<!-- /tf:off -->`, „Jetzt testen“ in `<template data-tf="on">`. `landing_page.py` lässt beim
  Ausliefern von `/` genau eine stehen und setzt den Link aus `TESTFLIGHT_URL` HTML-maskiert ein. Als Link gilt nur
  `https://testflight.apple.com/join/<Code>`; alles andere zählt als nicht gesetzt (Warnung im Log beim Start). Die
  Rohdatei unter `/index.html` zeigt die Fassung ohne Link, weil ein `<template>` nicht dargestellt wird.
- Bilder der App: `ci.yml` mit der Eingabe `werbebilder` baut Mac und iPad ohne Tests und fotografiert die Beispielschule
  (`DebugShowcase.swift`, Startargument `-FrontstageShowcase YES`, nur Debug). `server/tools/build_pictures.py` schneidet die
  heruntergeladenen Fotos zu und schreibt WebP nach `landing/assets/bilder/`.
- Freigabepaket (FR-19.4): `landing/schule/` mit Seite, `frontstage-datenblatt.pdf` und `frontstage-vorlagen.docx`. Quellen sind
  `server/school/datenblatt.html` (Druck über Chrome ohne Kopf- und Fußzeile) und `server/school/vorlagen.py` (python-docx).
- Größe (Test `test_size_budget`): jede Datei höchstens 120 KB, Bilder höchstens 180 KB, Unterlagen höchstens 200 KB; Startseite ohne
  Schriften, Bilder, Unterlagen und Anleitung höchstens 200 KB, die Anleitung höchstens 160 KB, alle Bilder zusammen höchstens 1600 KB.

### Aufbewahrung und Betrieb

- Beim Start und danach alle 24 Stunden löscht der Dienst Rückmeldungen, die älter als `RETENTION_DAYS` sind, samt
  Bildordner (FR-18.2). Im selben Lauf löscht er Schulanfragen, deren letzter Kontakt mehr als sechs Monate zurückliegt (FR-18.9), und leert die
  Begrenzer; diese leert er außerdem jede Minute. `python -m frontstage_service.purge` räumt Rückmeldungen und Anfragen von Hand auf.
  Jeder Schritt ist einzeln abgesichert (`retention.run_all`): Scheitert einer, laufen die übrigen und das Leeren des WAL trotzdem; der Fehler steht im
  Log, das Kommando endet mit Fehlercode 1.
- `GET /healthz` prüft, ob die Datenbank lesbar ist. Der Reverse-Proxy des Betreibers beendet TLS und setzt
  `X-Forwarded-For`; der Container lauscht nur intern.
- Sicherung (ADR-0034, E7): Mit `BACKUP_DIR` und `DATA_KEY` schreibt `backup.py` beim Start, alle 24 Stunden und nach jeder Rechnung und jedem Storno
  die ganze Datenbank als eine verschlüsselte Datei, öffnet und prüft sie und räumt nach Tagen auf (30 neueste Tage mit Sicherung, von den zwei
  neuesten alle Dateien bis 30). `backup_runner.py` lässt das neben dem Dienst laufen und merkt sich die letzte fertige Sicherung im Speicher, damit
  ein hängendes Laufwerk keine Anfrage aufhält. Zurück geht es mit `python -m frontstage_service.restore_backup`; `--last-number` hebt die
  Nummernkreise an, und das Anfrageformular für Schulen ist danach aus. Bilder der Rückmeldungen sind nicht enthalten, dafür bleibt der Abzug von Hand.
- Image regelmäßig neu bauen (RISK-12).
- CI: eigener Linux-Lauf (`.github/workflows/server.yml`) mit Tests und Image-Bau, bei Pull Requests mit Änderungen
  unter `server/**` und von Hand; berührt die macOS-Läufe nicht.

## Area: anzeige

- area-status: detailed

Eigene Anzeige von PDFs und Bildern mit Stift (FR-6), gebaut mit den Systembausteinen für
PDF-Darstellung (PDFKit) und Stifteingabe (PencilKit), gemäß ADR-0001. Präsentiert wird über die
Bildschirmverbindung des Systems (AirPlay oder Kabel); die App baut keine eigene Übertragung, liefert
dem verbundenen Bildschirm aber einen eigenen Inhalt (FR-6.2).

### Zweitbildschirm

Grundlage ist Apples Entwicklerdoku „Presenting content on a connected display“ (gelesen 2026-11-13):

- Ohne Zutun der App spiegelt das System das Tablet-Bild auf den verbundenen Bildschirm. Für eigenen
  Inhalt stellt das System eine zweite Szene mit der Rolle `windowExternalDisplayNonInteractive`
  bereit; ihr Inhalt füllt den ganzen Bildschirm und nimmt keine Eingaben an. (Eine „Szene“ ist in
  UIKit eine eigenständige Instanz der Oberfläche mit eigenem Fenster. SwiftUI hat dafür keinen
  eigenen Baustein – die Szene wird in UIKit angelegt und zeigt eine SwiftUI-Ansicht über
  `UIHostingController`.)
- Ab iOS 27 bekommt die App diese Szene nur, wenn sie vorher ein Szenen-Zubehör anmeldet
  (`UISceneAccessory.externalNonInteractive`, angemeldet an einem View-Controller mit
  `registerSceneAccessory`). In früheren Versionen verband das System die Szene von selbst. Die
  Anmeldung gilt, solange dieser View-Controller gezeigt wird.
- Weil die Tagesansicht nie auf dem Zweitbildschirm erscheinen darf (FR-6.2), wird das Zubehör an der
  Hauptansicht der App angemeldet und gilt damit, solange die App im Vordergrund ist – nicht erst, wenn
  die Anzeige offen ist. Sonst würde das System die Tagesansicht spiegeln.
- Aus demselben Grund nimmt die App eine Szene mit dieser Rolle in jeder Version selbst an, auch ab
  iOS 27: Fehlt in einem Stand der Weg über das Zubehör (gebaut mit einem Werkzeug ohne die
  iOS-27-Schnittstellen), bekommt die Szene trotzdem den Inhalt des Zweitbildschirms und nie die
  Hauptansicht.
- Die Szene zeigt genau einen von fünf Zuständen (FR-11.5): **Klassenbildschirm** (Ruhezustand,
  FR-11), **Material** (aktuelle Seite mit Stiftnotizen), **Tafel** (aktuelle Tafelseite, FR-12), **Sitzplan**
  (FR-22.6, unten) oder **Dunkel** (FR-11.4) – immer ohne Bedienelemente. Blättern, Zoomen und Schreiben am Tablet werden
  dorthin übertragen (ob das Zoomen ankommt, ist nicht belegt, Q-93).
- Der Zustand liegt an einer Stelle („Zustand des Zweitbildschirms“), die beide Szenen beobachten:
  Die Szene auf dem Tablet ändert ihn, die Szene auf dem Zweitbildschirm zeichnet ihn. Das
  Vorschaubild am Tablet (FR-11.5) ist dieselbe Ansicht noch einmal, verkleinert – kein Bildschirmfoto,
  damit es nie etwas anderes zeigt als der Zweitbildschirm.
- Dieser Zustand samt Timer (FR-11.2) und Arbeitsform (FR-11.3) ist flüchtig: Er gilt für die laufende
  Unterrichtsstunde auf diesem Gerät, wird nicht gespeichert und nicht gespiegelt. Der Timer rechnet
  aus einem Endzeitpunkt, nicht aus gezählten Sekunden, damit er nach einem kurzen Wechsel in eine
  andere App stimmt.
- Die App bleibt ohne verbundenen Bildschirm voll nutzbar; Verbinden und Trennen mitten in der Stunde
  ändern nur, ob die zweite Szene existiert.
- Die Verbindung startet die App nicht selbst (FR-11.6): Dafür gibt es keine erlaubte Schnittstelle;
  die einbaubare AirPlay-Auswahl (`AVRoutePickerView`) leitet nur Ton und Video weiter und liefert
  keine zweite Szene. Den Verbindungsstand leitet die App daraus ab, ob das System die zweite Szene
  verbunden hat – AirPlay und Kabel sind für sie dasselbe. „So verbinden“ ist eine Anleitung in der
  App, kein Sprung in das Kontrollzentrum (auch dafür gibt es keine Schnittstelle).
- Geht die App in den Hintergrund (Material öffnet in PowerPoint, FR-5), endet ihr Einfluss auf den
  Bildschirm; es gilt, was die andere App und das System tun (RISK-5, Q-22).
- Am Mac regelt das System, ob ein AirPlay-Bildschirm spiegelt oder eigener Bildschirm ist. Eine eigene Szene gibt es
  dort nicht: `MacExternalDisplayController` legt auf dem gewählten externen Bildschirm ein randloses, nicht bedienbares
  AppKit-Fenster über der Menüleiste an und zeigt darin dieselbe Ansicht wie die Szene am iPad (`NSHostingView`).
  Externer geht vor eingebautem Bildschirm, gespiegelte nie (FR-11.9). Spiegelung erkennt die App über
  `CGDisplayIsInMirrorSet` (`SecondScreenState.isMirroring`).
- Das Fenster am Mac besteht nur, solange der Klassenbildschirm zu sehen sein soll (FR-11.11). Das entscheidet `ClassScreenPresence` im Kern-Paket aus
  Einstellung (`UserDefaults`, je Mac), Wahl von Hand und Unterrichtszeit. Der Controller wertet bei jeder Änderung der Bildschirme, nach der Bindung des
  Datenspeichers und alle 30 Sekunden aus, den Timer gibt es nur bei vorhandenem zweiten Bildschirm. Bleibt der Bildschirm frei, gilt er als nicht verbunden
  (`isConnected` falsch, `isStandby` wahr): Material öffnet dann nur am Mac, und der Sitzplan lässt sich nicht zeigen.

Nicht belegt und am Gerät zu prüfen: das Verhalten über AirPlay im Schulnetz (Verzögerung beim
Schreiben), und der Übergang zwischen eigener Szene und Spiegelung beim App-Wechsel.

### Darstellung

- Die Datei wird über den Baustein „Ablage“ gelesen (Ordnerfreigabe, Area ablage) und nie verändert;
  die Anzeige schreibt nur die Stiftnotizen daneben (Notiz-Datei und Notiz-PDF, Abschnitt Stiftnotizen, gemäß
  ADR-0011).
- Ein PDF wird seitenweise gezeigt; ein Bild gilt als Dokument mit einer Seite. Über jeder Seite liegt
  eine durchsichtige Zeichenfläche, die mit der Seite zoomt und verschiebt.
- Geschrieben wird am Tablet mit dem Stift. Am Mac werden Stiftnotizen angezeigt, aber nicht
  gezeichnet (Area plattform: Stift nur am Tablet). Hinweis für den Bau: Die Zeichenfläche von
  PencilKit gibt es nach heutigem Stand nur auf dem Tablet, das Datenformat der Zeichnung lässt sich
  aber auch am Mac lesen und darstellen – beim ersten Bau zu belegen.

### Videos

Gemäß FR-25, FR-25.1, FR-25.2 und ADR-0030.

- `VideoPlaybackModel` hält je geöffnetem Video einen `AVPlayer`, den Zustand und den Dateizugriff (`ScopedFile`). Smartboard, Anzeige
  und Vorschau zeigen denselben Player, deshalb laufen Bild und Ton nie auseinander.
- Bei mehreren `AVPlayerLayer` an einem Player zeigt laut Apple nur die zuletzt angelegte ein Bild. Die eine Layer bekommt das
  Smartboard, ohne Smartboard die Anzeige am Gerät (`VideoSurface`); alle übrigen Flächen zeichnen Einzelbilder aus
  `AVPlayerItemVideoOutput` (`VideoFrameSource`, höchstens 25 je Sekunde und 1280 Punkt).
- Ausschnitte enden über `forwardPlaybackEndTime`. Abgespielt wird erst, wenn der Sprung zum Anfang fertig ist.
- Die Reihenfolge der Ausschnitte ist die Reihenfolge in der gespeicherten Liste (`VideoClips`), ohne eigenes Feld. Eine App vor v0.1.16 ordnet beim
  Sichern wieder nach der Zeit.
- **Tonausgabe** (FR-25.2): `AudioOutput` liest am iPad `AVAudioSession.currentRoute` und hört auf `routeChangeNotification`, am Mac liest es den
  Standardausgang über Core Audio, alle zwei Sekunden. Die Art des Tons (`.playback`) setzt die App schon beim Laden, sonst nennt das System vor dem
  Abspielen den falschen Ausgang. Namen von Ausgängen stehen nie in Logs.
- `allowsExternalPlayback` ist aus: Sonst schickte das System das Video selbst per AirPlay und ersetzte den Inhalt des
  Zweitbildschirms.
- `SecondScreenState` kennt Material oder Video, nie beides, und hält das Video an, sobald die Klasse es nicht mehr sieht.
- Ob ein Format läuft, prüft die App je Datei (`isPlayable` und eine Bildspur).
- **Links** (FR-26.1): Der Player liest über `VideoSource`, entweder eine Datei (`ScopedFile`) oder eine Adresse (`RemoteVideo`). Ein Stream nennt
  keine Bildspur; sein Format kommt aus `presentationSize`. `VideoLoadFailure` trennt Netzfehler, unbekanntes Format und Live-Übertragung.
- In der Oberfläche ist ein Link ein `MaterialLinkItem` mit `webLink` und einem Platzhalter als Verweis; Reihenfolge, Schieben und Kopieren laufen über
  `LessonOrdered` für beide Datensatzarten. Die Ablage wird für Links nie gefragt (`MaterialLinkItem.files`).

Am Gerät zu prüfen: Einzelbilder am iPad bei großen Videos, Ton über AirPlay.

### YouTube

Gemäß FR-26, UI-62 und UI-63. Code unter `Frontstage/Video/YouTube/`, Seite, Meldungen und Zeiten im Kern (`Web/YouTube…`).

- **Gleiche Bedienung:** `YouTubePlaybackModel` und `VideoPlaybackModel` erfüllen `VideoPlayback`. Anzeige, Tasten, Blatt „Ausschnitte“ und `SecondScreenState` kennen nur dieses
  Protokoll. `pausesWhenCovered` unterscheidet: Ein YouTube-Player hält auch ohne Smartboard an, sobald ihn etwas verbirgt.
- **Ungesehen:** `pausesUnseenPlayer` an Anzeige und Blatt „Ausschnitte“ hört auf die Szene im Hintergrund (iPad), auf ⌘H und auf das Minimieren (Mac). `SecondScreenState.pauseUnseenPlayer`
  entscheidet: App ausgeblendet hält immer an, denn am Mac verschwindet auch das Fenster am Smartboard; ein minimiertes Fenster nur, wenn der Player am Gerät steht.
- **Anhalten** geht doppelt an den Player: `pauseVideo()` der IFrame-API und `pauseAllMediaPlayback` von WebKit, damit auch eine Werbung und ein Player ohne Fenster still sind. WebKit sperrt dabei
  nichts, `playVideo()` startet danach wieder.
- **Erlaubnis vor allem anderen:** `YouTubeAccess.makeModel` ist der einzige Weg zu einem Player und liefert ohne Schlüssel oder ohne Erlaubnis nichts. Die Erlaubnis liegt mit der Fassung
  der Frage in `UserDefaults`, je Gerät. Ohne Schlüssel in der Info.plist (`FrontstageYouTubeKey`) entscheidet `AppEnvironment.playsVideo`, dass der Link im Browser öffnet.
- **Abfrage:** `YouTubeLookup` fragt `videos.list` der YouTube Data API direkt vom Gerät: Länge, einbettbar, „für Kinder“. Der Schlüssel steht nur im Kopf der Anfrage, die Bundle-ID
  daneben, weil er auf sie beschränkt ist. Nur Antworten mit Länge bleiben im Arbeitsspeicher, bis die App endet. Fehlt eine Angabe, läuft das Video nicht.
- **„Für Kinder“** ändert den Ablauf nicht: Jedes Video läuft über `youtube-nocookie.com` und `WKWebsiteDataStore.nonPersistent()`, also mit der strengsten Einstellung.
- **Ein Player:** `YouTubeWebPlayer` hält einen `WKWebView` mit einer eigenen Seite und der IFrame-API. Befehle gehen per JavaScript hinein, Meldungen als JSON heraus. Die Basisadresse
  `https://<Bundle-ID>` setzt den verlangten `Referer`. Links aus dem Player öffnen im Browser.
- **Umzug:** `YouTubeSurface` zeigt den Player nur an der einen Stelle mit `isPrimary`. `YouTubeHostView` nimmt den `WKWebView` auf, sobald sie im Fenster steht, und hält ihn vorher an. Beim Laden steht er
  am Gerät, weil WebKit Seiten ohne Fenster anhalten kann; danach zieht er ans Smartboard. Unter 200 × 200 Punkt zeigt die Fläche einen Hinweis statt des Players.
- **Ausschnitte** sind Sprünge (`seekTo`) in einem einmal geladenen Video. Das Ende überwacht `YouTubeTimeline` an den Zeiten, die alle 100 ms kommen; eine Meldung zählt nach einem Sprung erst nahe am Ziel.
- **Fristen:** 15 Sekunden für die Abfrage, 20 für den Player. Ein Fehler, auch einer erst beim Abspielen, schließt den Player und gibt das Smartboard frei.
- **Smartboard:** `SecondScreenRootView` stapelt Player und `PhaseTimerStrip` in einem `VStack`, statt den Timer darüber zu legen. `VideoPlace` sagt `SecondScreenState`, wo das Video offen ist; davon
  hängt ab, ob „Dunkel“ beim Öffnen und beim Trennen endet.

Bekannte Grenzen: Lädt WebKit die Seite nach einem Absturz neu, gibt es dafür keine Frist. Öffnet am Mac ohne zweiten
Bildschirm ein anderes Fenster Tafel oder Klassenbildschirm, bleibt das Video schwarz, bis es neu geöffnet wird.

Nur gelesen und auf Syntax geprüft, am Gerät und im CI-Lauf zu belegen: das Abspielen ohne Tipp in der Seite, der Umzug zwischen den Fenstern, sofort stiller Ton auch in Werbung, das Anhalten bei ⌘H und beim Minimieren und der
Datenschutzmodus in der App.

### Klassenbildschirm

- Klasse, Fach und Stundenende kommen aus der berechneten laufenden Unterrichtsstunde (Area daten),
  Thema und Hinweis aus den Stundenangaben (FR-11.1). Er bekommt nur die Daten dieser einen
  Unterrichtsstunde gereicht – so kann er nichts anderer Klassen und keine Dateinamen zeigen (FR-11).
- Welche Fassung er zeigt (vor Beginn, während, letzte fünf Minuten, kein Unterricht mehr), wird aus
  Uhrzeit und den berechneten Unterrichtsstunden des Tages abgeleitet, nicht gespeichert (FR-11.7).
  Ausfälle zählen nicht mit. Vor Beginn bekommt er die Daten der nächsten Unterrichtsstunde gereicht.
- Der Timer liegt als eigene Schicht über allen Zuständen außer Dunkel, damit er auch über Material
  und Tafel sichtbar bleibt; am Ende gibt er ein sichtbares und hörbares Signal (FR-11.2). Der Ton
  läuft über die Tonausgabe des Systems und damit bei AirPlay über den Bildschirm im Klassenraum.
  Ausnahme ist YouTube: Dort steht er als Streifen unter dem Player (FR-26).
- **Sitzplan** (FR-22.6, gemäß ADR-0021): ein fünfter Inhalt neben Klassenbildschirm, Material, Tafel und Dunkel, nur
  auf ausdrücklichen Tipp und nur mit Kauf (sonst neutrale Fläche). Der Zweitbildschirm bekommt nur `SeatingDisplay`
  gereicht: den Raumaufbau, schon in die Sicht der Klasse gedreht, und Anzeigenamen je Platz – nie Regeln, Geschlecht
  oder Kennungen. Schließen führt zum Klassenbildschirm, „Dunkel“ merkt sich den Sitzplan als Rückweg.
  Gemäß ADR-0024 ist jedes Zeigen eine Anfrage: `SecondScreenSelection` (Kern) hält sie offen und schaltet erst mit
  `confirmSeatingPlan()` um; `SecondScreenState` nimmt neue Sitzpläne nur über `requestSeatingPlan(_:title:host:)` an,
  das erneute Wählen über `select(.seatingPlan, confirmationHost:)`, beides nur bei verbundenem Bildschirm. Den Dialog
  zeigt die anfragende Ansicht selbst (`seatingPlanConfirmation(host:)`), damit er in der obersten Darstellung steht.
  Der Sitzplan schließt, wenn die laufende Stunde endet oder von einer Stunde einer anderen Klasse abgelöst wird
  (FR-22.6): `SecondScreenSelection.seatingPlanEnds(from:to:)` und `runningLessonChanged(from:to:)` im Kern,
  `SecondScreenState.runningLessonChanged(from:to:)` in der App. Gemeldet wird der Wechsel von
  `LessonSessionState.lessonDidChange(to:)` (verdrahtet in `ClassroomServices.shared`) und jede Minute von
  `SecondScreenRootView`, damit er auch bei Sitzplan oder „Dunkel“ ankommt. „Zeigen“ hebt „Dunkel“ auf.

### Tafel

- Die Tafel ist dieselbe Zeichenfläche wie in der Darstellung von Material, nur ohne Datei darunter:
  statt einer PDF-Seite liegt ein gezeichneter Hintergrund (leer, liniert, kariert) unter der
  Stiftschicht.
- Je Seite ein Datensatz „Tafelseite“ an der Unterrichtsstunde (Area daten), gespeichert und
  über den Datenort abgeglichen (ausgelagerte Zeichnungsdaten, Speichern beim Absetzen des Stifts; gemäß
  ADR-0012). Die App schreibt dafür nicht in die Ablage – anders als bei Stiftnotizen (ADR-0011), denn ein Tafelbild
  gehört zu keinem Dokument.
- „Letztes Tafelbild“ (FR-12.3) wird berechnet, nicht gespeichert: die jüngste frühere
  Unterrichtsstunde mit gleicher Klasse und gleichem Fach, zu der Tafelseiten existieren. Fällt eine
  Unterrichtsstunde später aus dem Stundenplan, bleiben ihre Tafelseiten erhalten und darüber
  erreichbar.
- Sichern als PDF (FR-12.4): Die App erzeugt das PDF aus Hintergrund und Zeichnung und übergibt es
  dem Teilen-Dialog des Systems; die Lehrkraft wählt dort das Ziel. Die App schreibt also auch hier
  nicht selbst über eine Ordnerfreigabe in die Ablage, und es entsteht kein zweiter Stand eines
  Materials (FR-3.4 betrifft Material, nicht Tafelbilder).
- Geschrieben wird am Tablet. Am Mac lassen sich Tafelbilder ansehen und als PDF sichern, nicht
  zeichnen (wie bei Stiftnotizen).
- **Kamera (FR-12.5):** Das Livebild der Kamera läuft als Hintergrund unter der Stiftschicht und
  wird nicht gespeichert. „Standbild“ legt eine neue Tafelseite an, deren Hintergrund das Bild ist
  (ausgelagerter Anhang wie die Zeichnungsdaten). Die App braucht dafür die Kamerafreigabe des
  Systems; ohne sie fehlt nur diese Funktion. Standbilder können Arbeiten von Schülerinnen und
  Schülern zeigen – sie liegen wie alle App-Daten nur im Datenort der Lehrkraft, also in ihrem iCloud oder
  ihrem OneDrive (NFR-2, ADR-0012).
- **Vorlage (FR-12.6):** Die gewählte Seite oder ihr Ausschnitt wird einmal als Bild gerendert und
  als Hintergrund der neuen Tafelseite gespeichert. Die Tafelseite hält damit ein Abbild, keinen
  Verweis: Ändert sich die Datei später, bleibt die Tafelseite, wie sie war. Das ist keine Kopie der
  Datei im Sinn von FR-3.4 – in der Ablage entsteht nichts, und das Material bleibt der eine Stand.
- **Abdecken (FR-12.7):** Die Abdeckung gehört zum flüchtigen Zustand des Zweitbildschirms, nicht zum
  Tafelbild. Die Szene auf dem Zweitbildschirm zeichnet sie deckend, die am Tablet durchscheinend.

### Lösung neben dem Blatt

- Die Lösung (FR-6.3) ist ein zweiter Verweis an der Zuordnung, in denselben Feldern wie der Verweis des Materials
  (Präfix `solution`, alle optional gemäß ADR-0002). Schieben ändert nur den Schlüssel der Zuordnung und nimmt sie damit
  mit; Übernehmen, Neu verknüpfen, Bereithalten und das Zusammenführen doppelter Zuordnungen beziehen sie ein.
- Die Anzeige liest die Lösung über denselben Weg wie das Material (nur lesend, gemäß ADR-0003) und zeigt sie mit der
  Darstellung ohne Zeichenfläche. Sie gelangt nie in den Zustand des Zweitbildschirms; der kennt nur das Material.
- Den Vorschlag aus dem Ordner trifft eine reine Namensregel im Kern-Paket; die App liefert nur die Namen der Dateien
  neben dem Blatt.
- Spiegelt das System das Bild, ohne dass die App einen eigenen Zweitbildschirm hat, blendet die Anzeige die Lösung
  (und die Sprechernotizen) aus, mit „Trotzdem zeigen“ (UI-17; ob die Anforderung das vorsieht: Q-73). Am iPad meldet
  UIKit die Spiegelung über den Aufnahmezustand der Szene, am Mac `SecondScreenState.isMirroring`.
- Der Vorschlag findet das Lösungswort am Anfang oder am Ende des Namens, beides auch dann, wenn das Blatt selbst mit
  einem Lösungswort beginnt.

### Präsentationen in der Anzeige

Gemäß ADR-0019 (FR-6.4 bis FR-6.7). Reine Logik im Kern (`Presentation/`), mit Tests.

- **Folien-Fassung:** Für eine `.pptx`/`.ppsx` in einem OneDrive-Ordner (Zuordnung über `OneDriveService`) holt die App
  `GET /drives/{drive}/items/{item}/content?format=pdf` (302 auf eine kurzlebige Adresse, ohne Anmeldekopf laden) und legt
  das PDF mit dem eTag der Datei im Zwischenspeicher der App ab (`Caches/Presentations/<Laufwerk>_<Element>.pdf` +
  `.json`), nie in der Ablage. Neu geholt wird, wenn der eTag der Datei (Graph-Metadaten) vom gespeicherten abweicht.
  Berechtigung `Files.Read` wie für Material. Scheitert es, entscheidet `OpenRouter` für die bisherige Übergabe.
- **Struktur:** aus der lokalen PPTX (über den Zugriff auf das Material) gelesen: `ppt/presentation.xml` (`p:sldIdLst`,
  `p:sldSz`), Beziehungen zu den Folien, `show="0"` je Folie, Text der Sprechernotizen (`notesSlide`). ZIP/OPC liest der
  Kern selbst (Inflate in Swift), damit kein Fremdbaustein nötig ist. Je entpacktem Eintrag gilt eine feste
  Obergrenze von 256 MB (`Inflate.maxEntrySize`), darüber ein Fehler.
- **Seite → Folie:** Seitenzahl = Folien → 1:1; = sichtbare Folien → nur sichtbare; sonst nach Seitenzahl mit Hinweis.
- **Notiz-Anker:** `PenNotePage.slideID` (optional). Lesen: mit Kennung → Seite der Folie; ohne → Index. Schreiben:
  Index und Kennung. Notizen zu fehlenden Folien bleiben in der Notiz-Datei.
- **Übernehmen:** Berechtigung `Files.ReadWrite` (nachgefragt), aktuelle PPTX über Graph laden, je Folie Freihand anfügen:
  Teil `/ppt/ink/inkN.xml` (`application/inkml+xml`, Override in `[Content_Types].xml`), Beziehung `customXml` von der
  Folie, im `p:spTree` am Ende `mc:AlternateContent` mit `p:contentPart` (`p14:xfrm` = Begrenzungsbox in EMU) und
  `mc:Fallback` mit PNG (`/ppt/media/`); InkML in 0,01 mm (`resolution` 1000/cm), Farbe/Breite aus dem Stift. Formkennung =
  höchste der Folie + 1. Unveränderte ZIP-Einträge werden byte-genau übernommen, geänderte und neue ungepackt
  geschrieben. Hochladen über eine Upload-Sitzung mit `If-Match` (eTag); bei 412 einmal neu laden und erneut anfügen.
  Danach Striche aus der Notiz-Datei der Stunde entfernen, Fassung neu holen. Geprüft in PowerPoint für das Web
  (2026-12-01, `docs/research/2026-12-01-pptx-freihand-und-graph-pdf.md`).
- **Direkt speichern (gemäß ADR-0026):** `ViewerModel.drawingChanged` merkt je Zuordnung die beschriebene Folie in
  `InkAutoSaver` (`UserDefaults`, nur dieses Gerät). Nach dem Schließen, beim Aktivwerden und mit neuem Netz arbeitet
  `processPending` die Aufträge nacheinander ab: Fassung und Struktur holen, Notizseiten der Folien umrechnen, über
  `InkCommitService` hochladen, dann aus der Notiz-Datei entfernen und das Notiz-PDF nachziehen. Solange eine Anzeige offen
  ist (`beginEditing`), gehören Notizen und Datei ihr. `PresentationInkWriter.contains` vergleicht die InkML-Bytes, damit
  eine Wiederholung nichts doppelt anfügt.
- **Schließen im Hintergrund:** `ViewerClosings` führt `ViewerModel.close()` nach dem Verschwinden der Anzeige aus und lässt
  ein erneutes Öffnen derselben Zuordnung darauf warten; `BackgroundWork` bittet iOS um Zeit. Blättern und Freigeben des
  Zweitbildschirms warten nicht auf das Schreiben.
- **Sprechernotizen:** eigene Spalte neben der Folie wie die Lösung (UI-17), gleiche Sichtbarkeitsregel; nie in
  `SecondScreenState`.

### Stiftnotizen

Gemäß ADR-0011 (löst ADR-0006 ab) liegen Stiftnotizen neben dem Dokument in der Ablage; gemäß FR-6.1
gehören sie zur Unterrichtsstunde. Das Original wird nie verändert.

- **Notiz-Datei:** neben `<Name>.<Endung>` der Ordner `<Name>.frontstage-notizen/`, darin je
  Unterrichtsstunde eine Datei mit dem Schlüssel in dateinamentauglicher Form, z. B.
  `2026-11-17_8b_englisch_1.json` (umkehrbar; `|` aus dem Speichertext des Schlüssels ist in OneDrive und
  Windows verboten; maßgeblich ist das Feld `lessonKey` in der Datei, gemäß ADR-0005) mit
  Zeichnungsdaten je Seite (PencilKit-Daten, Base64) und der Seitengröße beim Zeichnen. Je Stunde eine
  Datei, damit zwei Geräte nur bei derselben Stunde dieselbe Datei schreiben.
- **Lesbares PDF:** beim Schließen der Anzeige `<Name> – Notizen <Klasse> <JJJJ-MM-TT>.pdf` daneben,
  erzeugt mit PDFKit: Seiten des Originals plus die Striche als Ink-Anmerkungen (bei Bildern: das Bild
  als PDF-Seite). Geschrieben beim Schließen, wenn sich etwas geändert hat oder es fehlt; ohne Striche
  wird es entfernt (sonst erzeugte jedes bloße Ansehen eine Datei, die der Anbieter abgleicht).
  Maßgeblich bleibt die Notiz-Datei. Teilen sich zwei Dokumente den Grundnamen (`Tafelbild.pdf`,
  `Tafelbild.png`), heißen die Stunden-Dateien `<Schlüssel>.<endung>.json`.
- Geschrieben wird über den Baustein „Ablage“ (Ordnerfreigabe des Materials, Dateikoordination des
  Systems); gespeichert beim Absetzen des Stifts mit kurzer Verzögerung und sicher beim Schließen
  (AK-13). Der Abgleich zwischen Geräten läuft über den Ablage-Anbieter, unabhängig vom Datenort.
- „In die nächste Stunde schieben“ und Weiterreichen bei Ausfall benennen die Stunden-Datei und das PDF
  auf den neuen Schlüssel um. Der Kern (`PenNoteRelocation`) kann dabei nur die Dateien des betroffenen Dokuments
  bewegen: gleichnamige Dateien eines Nachbardokuments mit anderer Endung bleiben liegen (Ausweichnamen am Namen,
  Standardnamen über das Feld `document`, als Eingabe `ownedLessonFiles`), und ist der Standardname der Zielstunde
  belegt, nimmt er den Ausweichnamen. Der App-Aufrufer reicht diese Angaben noch nicht durch (Q-92). „Für <Klasse> übernehmen“ legt nichts an (FR-6.1, AK-22). Wird die letzte
  Zuordnung eines Dokuments zu einer Stunde gelöscht, bleiben Notiz-Datei und PDF erhalten – sie
  gehören der Lehrkraft, nicht der App.
- Ist der Ordner des Dokuments nicht beschreibbar, liegen die Notizen der Stunde ersatzweise im
  Datenort (Area daten, Modell Stiftnotiz) und die Anzeige sagt das.
- Scheitert das Schreiben der Notiz-Datei beim Schließen (Fehler oder gesperrte Datei), gehen die noch
  nicht geschriebenen Seiten ebenfalls in den Ersatz im Datenort, statt verloren zu gehen. Beim nächsten
  Öffnen gewinnt je Seite der neuere Stand; neuere Ersatz-Seiten werden so bald wie möglich in die
  Notiz-Datei geschrieben, Ersatz-Seiten, die die Datei gleich alt oder neuer hat, werden gelöscht.
  Solange Seiten nur im Datenort liegen, sagt die Anzeige das.
- Wird die Anzeige geschlossen, während sie noch lädt, bricht das Laden ab und ändert danach nichts mehr
  (auch nicht am Zweitbildschirm).
- Seitengröße weicht ab oder Seite fehlt (Dokument ersetzt oder umgebaut): Notiz bleibt sichtbar mit
  Hinweis auf eine frühere Fassung, wird nie stillschweigend verworfen.
- Neu verknüpfen: Die App sucht Notiz-Ordner und PDFs am alten Ort und bietet an, sie neben die neue
  Datei zu verschieben. Liegt die neue Datei gleichen Namens in einem anderen Ordner, wandern die Notizen mit; der Kern
  braucht dafür die Angabe `sameDocumentFolder`, die der App-Aufrufer noch nicht durchreicht (Q-92).

---

## Open Questions

- ~~Q-14~~: Wovon hängt die Identität einer Unterrichtsstunde ab, damit Zuordnungen eine Änderung des Stundenplans überstehen? → answered 2026-11-13: Datum + Klasse + Fach + laufende Nummer, Material folgt der Klasse (ADR-0005, accepted)
- ~~Q-15~~: Wie oft und wodurch ausgelöst wird der Schulmanager abgefragt, und wie spät dürfen Vertretungen dort ankommen? → answered 2026-11-13: einmal je Morgen und auf Knopfdruck; Vertretungen am selben Morgen (ADR-0004, accepted)
- ~~Q-17~~: Wo liegen Stiftnotizen auf PDFs und Bildern – in der Datei in der Ablage (dann sieht sie jede andere App und jedes Gerät, das Original ist aber verändert) oder getrennt in den App-Daten (Original bleibt unberührt, Notizen sieht nur diese App)? Bis zur Klärung wird nichts angenommen; der Bereich `anzeige` bleibt `draft`. → answered 2026-11-13: getrennt in den App-Daten (ADR-0006, accepted); je Zuordnung (FR-6.1, Q-20 im PRD) → changed 2026-11-14: neben dem Dokument, Notiz-Datei plus lesbares PDF (ADR-0011 löst ADR-0006 ab)
- Q-32: Übergibt `UIDocumentInteractionController` auf iPadOS 26 eine Datei aus der Ablage zum Bearbeiten am Ort, oder öffnet die Ziel-App sie nur lesend bzw. als Kopie? (Gefunden beim Planen von Teilplan 03; Prüfung am Gerät; bei „nur Kopie“ ist FR-3.4/AK-11 ohne OneDrive-Zusatz gefährdet.)
- Q-33: Funktioniert die Delta-Abfrage auf dem App-Ordner (`/me/drive/special/approot/delta`) bei Schul- und Arbeitskonten (OneDrive for Business), oder nur bei privaten Konten? (Gefunden beim Planen von Teilplan 08; die Graph-Referenz nennt Delta nur am Wurzelordner, die Seite zum App-Ordner auch am App-Ordner. Rückfall: Modellordner auflisten. Prüfung am Gerät.) Stand 2026-11-14: Microsoft nennt den App-Ordner ausdrücklich auch für OneDrive for work or school und führt `special/approot/delta` als Operation, die Delta-Referenz zeigt für Arbeitskonten aber nur Routen am Wurzelordner; weiter unbelegt, Rückfall bleibt (`docs/research/2026-11-14-onedrive-schulkonten.md`).
- Q-34: Dürfen Lehrkräfte selbst `Files.ReadWrite` für Frontstage zustimmen, oder verlangen Schulträger (Entra-ID-Mandanten) eine Administratorzustimmung? (Gefunden beim Planen von Teilplan 08; ohne Zustimmung bleibt nur iCloud als Datenort.) Stand 2026-11-14: hängt vom Mandanten ab; `Files.ReadWrite` braucht laut Microsoft keine Administratorzustimmung, viele Schulträger schränken die Nutzerzustimmung aber ein (nur verifizierte Herausgeber, nur als gering eingestufte Berechtigungen). Voraussetzung für Schulen ist eine Herausgeberverifizierung bei Microsoft; die Schul-IT kann per Admin-Zustimmungs-Link freigeben (`docs/research/2026-11-14-onedrive-schulkonten.md`). Stand 2026-12-12: Entra meldet für die Frontstage-Registrierung selbst, dass Endbenutzer neu registrierten mehrinstanzenfähigen Apps ohne verifizierten Herausgeber nicht zustimmen können; bis zur Verifizierung brauchen Schulkonten also die Freigabe der Schul-IT (`docs/release/README.md`, Abschnitte 5 und 9). Offen bleibt, ob mit Verifizierung jeder Mandant die Zustimmung erlaubt.
- Q-18: Öffnet PowerPoint auf iPadOS ein OneDrive-Dokument über die Office-Adresse mit AutoSpeichern, so wie am Mac? (Prüfung auf einem echten iPad nötig; siehe RISK-2.)
- Q-88: ADR-0012 sagt „Schreiben außerhalb des App-Ordners verbietet sich die App selbst“; ADR-0019 und ADR-0022 erlauben Schreiben in die Präsentation und neben das Dokument, ohne `Amends: ADR-0012`, und der Code tut es (`GraphPenNoteFiles`, `InkCommitService`). — Empfehlung: neue ADR mit `Amends: ADR-0012`, die beide Ausnahmen nennt (one-way, ADR-0012).
- Q-89: ADR-0002 trägt `superseded by ADR-0010`, seine iCloud-Regeln gelten aber weiter (ADR-0010: „ADR-0002 unverändert“, ADR-0020 ergänzt es). — Empfehlung: die weitergeltenden Regeln in einer neuen ADR mit `Amends: ADR-0012` ausdrücklich festhalten; bis dahin gelten sie wie hier beschrieben.
- Q-90: Nach jeder Fernänderung liest der Vollscan alle Zeichnungen und Bilder auf dem Hauptthread. — Empfehlung: den Scan auf die angewandten und gelöschten Kennungen begrenzen und Anhänge erst beim Schreiben laden.
- Q-91: `BoardHistory` kennt keine Stundennummer; liegt am selben Tag eine Vertretung vor einer regulären Stunde desselben Fachs, gilt sie für „Letztes Tafelbild“ als die spätere. — Empfehlung: die App gibt je Schlüssel die Stunde mit, verglichen wird (Tag, Stunde); die Identität der Stunde bleibt.
- Q-92: Die App reicht `ownedLessonFiles` und `sameDocumentFolder` noch nicht an den Kern durch; beim Schieben und Neu verknüpfen wirkt deshalb das bisherige Verhalten. — Empfehlung: anschließen, sobald die Angaben an der Aufrufstelle sicher vorliegen.
- Q-93: Zoomen am iPad kommt am Zweitbildschirm vermutlich nicht an (`PDFDisplayView` ruft bei `autoScales` nur `go(to:on:)`; nicht am Gerät belegt). — Empfehlung: am Gerät prüfen, dann den Maßstab übertragen oder die Beschreibung oben auf Blättern und Schreiben beschränken.
- ~~Q-94~~: An weiteren Stellen (unter anderem Klassenliste, Tagesansicht, Arbeitszeit) werden Fehler vollständig und öffentlich protokolliert. — Empfehlung: alle auf `LogSafeError.describe(_:)` umstellen. → answered 2026-12-16: umgesetzt beim Zusammenführen der Behebung.

## Changes

- 2026-11-13: plattform, daten, ablage, stundenplan-quellen, anzeige new — Bereichsliste vor der ersten ADR
- 2026-11-13: plattform, daten, ablage, stundenplan-quellen changed — ausgearbeitet nach Freigabe der ADR-Ebene; anzeige bleibt draft (Q-17)
- 2026-11-13: anzeige changed — ausgearbeitet nach ADR-0006 (Stiftnotizen getrennt in den App-Daten) und FR-6.1 (je Zuordnung); daten changed — Modell Stiftnotiz, Nebenläufigkeit und Zusammenführen ergänzt
- 2026-11-13: Überblick new — Bausteinbild, abgeleitet aus den Bereichen
- 2026-11-13: anzeige changed — Zweitbildschirm über eigene Szene statt reiner Spiegelung (FR-6.2); vorher: „Präsentiert wird über die Bildschirmspiegelung des Systems (AirPlay); die App baut keine eigene Übertragung.“
- 2026-11-13: anzeige changed — vier Zustände des Zweitbildschirms, Klassenbildschirm und Tafel (FR-11, FR-12); daten changed — Modelle Stundenangaben und Tafelseite, Nebenläufigkeit ergänzt
- 2026-11-13: anzeige changed — Timer als Schicht über allen Zuständen (FR-11.2); Verbindung wird erkannt, nicht gestartet (FR-11.6)
- 2026-11-13: plattform changed — Kauf über StoreKit, ohne Server (FR-13); Titel auf „Pult“
- 2026-11-13: Titel auf „Frontstage“
- 2026-11-13: plattform changed — Mindestversion (ADR-0007), XcodeGen und Kern-Paket (ADR-0008), beide two-way, Status bleibt ready
- 2026-11-13: plattform changed — Code-Sprache (ADR-0009): Bezeichner englisch, Kommentare deutsch; Kern-Paket heißt `FrontstageCore`
- 2026-11-13: Q-32 new — Bearbeiten am Ort über `UIDocumentInteractionController` (aus Teilplan 03)
- 2026-11-13: plattform changed — Kern-Paket lokal mit Swift für Windows testbar (`scripts/swift-test.ps1`), App weiter nur auf macOS
- 2026-11-14: daten changed — Datenort wählbar (ADR-0010 löst ADR-0002 ab, FR-14): Abschnitt Datenort, Datenordner-Abgleich, Betrieb; Bausteinbild ergänzt
- 2026-11-14: daten changed — Datenort iCloud oder OneDrive über Microsoft Graph (ADR-0012 löst ADR-0010 ab): Abschnitt Datenort neu (App-Ordner, Delta, Buch je Gerät, inhaltsadressierte Anhänge, Wechsel in der laufenden App, Beitreten), Koppeln per QR-Code (FR-14.1); Bausteinbild: OneDrive-Abgleich statt Abgleich über die Dateien-Schnittstelle; Q-33, Q-34 new
- 2026-11-14: anzeige changed — Stiftnotizen neben dem Dokument (ADR-0011 löst ADR-0006 ab): Notiz-Datei je Stunde und lesbares PDF; daten changed — Modell Stiftnotiz nur noch Ersatz
- 2026-11-14: anzeige changed — Dateiname der Stunden-Datei dateinamentauglich, Notiz-PDF nur nach Änderung, gleicher Grundname (beim Nachziehen von Teilplan 06 gefunden)
- 2026-11-14: anzeige changed — Widersprüche zu ADR-0011/ADR-0012 bereinigt (beim Nachziehen der Teilpläne 04–07 gefunden): Darstellung schreibt Stiftnotizen neben das Dokument statt „schreibt nie in die Ablage (ADR-0006)“; Tafelseiten über den Datenort statt „Muster von ADR-0006“; Standbilder im Datenort statt „nur im iCloud-Bereich“; daten changed — Betrieb nennt den Wiederherstellungsweg bei OneDrive
- 2026-11-13: Architecture Doc status ready — freigegeben von Andreas; offen bleiben Q-18 (am Gerät) und im PRD Q-22, beide blockieren den Bau nicht, weil für beide ein Rückfall beschrieben ist (Übergabe der Datei bzw. RISK-5)
- 2026-11-13: anzeige changed — Klassenbildschirm im Verlauf der Stunde (FR-11.7), Kamera, Vorlage, Abdecken (FR-12.5 bis FR-12.7); daten changed — Stundenangaben mit Bereitlegen und Hausaufgabe, Tafelseite mit Bild als Hintergrund
- 2026-11-14: stundenplan-quellen changed — Vorschau je Gerät gemerkt (Prüfsumme des Stundenplan-Teils) und bei neuerem gespiegeltem Stand verworfen; Gerät ohne Zugangsdaten fragt nicht ab und zeigt einen ruhigen Hinweis; Zugangsdaten nach falschen Zugangsdaten und mehreren Schulen gelöscht, nach Netz-/Server-/Formfehlern behalten (Abschlussreview Teilplan 05)
- 2026-11-14: anzeige changed — Szene des Zweitbildschirms wird auch ab iOS 27 immer angenommen (FR-6.2, Stand ohne iOS-27-Werkzeug); Stiftnotizen: gescheitertes Schreiben beim Schließen geht in den Ersatz im Datenort, beim Öffnen gewinnt je Seite der neuere Stand, überholter Ersatz wird gelöscht; Schließen während des Ladens bricht das Laden ab (Nachtrag Teilplan 06)
- 2026-11-14: daten changed — Jahresplanung (FR-15, ADR-0013): Modelle Schuljahr, Jahresplan, Planwoche, Leistungsnachweis; Abschnitt Jahresplanung (Unterrichtswochen berechnet, Jahrgang aus dem Klassennamen, Zuordnung über den Montag, Vorjahresplan übernehmen, frühere Jahre, Hinweis zur Unterrichtsstunde, Abgleich); Nebenläufigkeit ergänzt; Bausteinbild um Jahresplan ergänzt
- 2026-11-14: daten changed — Q-33, Q-34 mit Rechercheergebnis ergänzt (beide weiter offen, Prüfung im Schul-Testmandanten)
- 2026-11-15: daten changed — Erscheinungsbild als abgeglichener Datensatz (FR-16), Modell, Nebenläufigkeit und Ordner `Theme/` ergänzt; plattform changed — Freischaltung um das Erscheinungsbild ergänzt (FR-13)
- 2026-11-16: dienst new — Rückmeldedienst im Container mit Annahme, Verwaltungsseite, Startseite, Aufbewahrung und Betrieb (ADR-0015, FR-18 bis FR-19.1); plattform changed — Rückmeldung zuerst per Upload zum Dienst mit Zustimmung, Mail/Teilen als Rückfall; Überblick: Dienst und Volume beim Betreiber, Satz zu NFR-2 angepasst
- 2026-11-16: plattform changed — Abschnitt „Hilfe und Rückmeldung“ (FR-17, ADR-0014): Hilfeartikel in der Übersetzungstabelle, Aufbau und Suche im Kern, Rückmeldung per E-Mail über das System, Bildschirmfotos mit PencilKit und Schwärzung, Entwurf nur auf dem Gerät, Kurz-Tipps über TipKit; Überblick: Rückmeldung als einziger weiterer Weg nach außen
- 2026-11-16: dienst changed — Annahme: 411 ohne `Content-Length` ergänzt (Abschlussreview Teilplan 12); für die App endgültig wie die übrigen 4xx
- 2026-11-16: dienst changed — Betrieb als git-verwalteter Dockhand-Stack (`server/deploy/docker-compose.yml`) hinter einem Cloudflare Tunnel (teach.grathwohl.dev, Q-43): Dienst nur im internen Netz, Tunnel-Container mit fester Adresse als einziger vertrauter Proxy, `NOINDEX`; Sitzungscookie `SameSite=Lax` statt Strict
- 2026-11-16: dienst changed — Annahme: `clientDraftId` und Antwort 200 bei Wiederholung nachgetragen, damit der Vertrag in allen drei Quellen gleich ist
- 2026-11-22: anzeige, daten changed — Lösung neben dem Blatt als zweiter Verweis an der Zuordnung, nie am Zweitbildschirm (FR-6.3)
- 2026-11-30: daten changed — Arbeitszeit (FR-20, ADR-0017): Modelle Arbeitszeit-Eintrag und Einstellungen der Arbeitszeit, Abschnitt Arbeitszeit (Starten/Stoppen, laufende Erfassungen nach dem Abgleich, Unterrichtszeit, Soll und Jahreskonto, Auswertung, CSV, Abgleich), Nebenläufigkeit ergänzt
- 2026-11-30: daten changed — iCloud: Oberfläche liest nach Fernänderung neu (`noteRemoteChange`); Sichern ohne Ende öffnet keinen beendeten und belebt keinen gelöschten Arbeitszeit-Eintrag (Final-Review I-1, I-2)
- 2026-11-30: daten changed — Arbeitszeit außerhalb der App: Widget, Live-Aktivität, Kurzbefehle über App Intents im App-Prozess und Schnappschuss in der App-Gruppe (ADR-0018); Mac-Menü und Menüleiste; Löschen mit Rückgängig
- 2026-11-30: daten changed — Mac: Widget-Knöpfe als Links `frontstage://worktime…`, weil `LiveActivityIntent` unter macOS 26 fehlt (Apple-Doku `LiveActivityIntent`: iOS/iPadOS 17+)
- 2026-12-01: anzeige changed — Präsentationen in der Anzeige (FR-6.4 bis FR-6.7, ADR-0019): Folien-Fassung über Graph mit eTag, Struktur aus der PPTX, Notiz-Anker an der Folie, Übernehmen als PowerPoint-Freihand, Sprechernotizen; daten changed — Ausnahme vom Schreibverbot in Material für das Übernehmen
- 2026-12-02: plattform changed — Bauen und Verteilen: Kennungen als Build-Einstellungen, Release-Workflow zu TestFlight mit App-Store-Connect-API-Schlüssel, App-Icon, Datenschutzmanifeste, Exportkonformität; `ci.yml` nur noch von Hand
- 2026-12-02: plattform changed — Release nach Sicherheitsprüfung: Secrets im Environment `release` und nur in den Schritten, Build-Secrets über temporäre xcconfig statt Kommandozeile, gefilterte Logs, optionales `.p12`, Build-Nummer mit Versuch
- 2026-12-02: dienst changed — öffentliche Adresse `frontstage.grathwohl.dev` (Q-43 changed); DNS-Eintrag `frontstage` als CNAME auf den bestehenden Tunnel, `teach.grathwohl.dev` übergangsweise weiter
- 2026-12-02: dienst changed — Startseite erklärt sich selbst vor dem Schultag (FR-19 changed); Anbieterangaben der Rechtsseiten aus der Umgebung über `legal.py` (FR-19.1, Q-44 changed)
- 2026-12-02: dienst changed — DNS-Eintrag `teach.grathwohl.dev` entfernt; einzige öffentliche Adresse `frontstage.grathwohl.dev`
- 2026-12-12: daten changed — Notenschlüssel am Leistungsnachweis: fünf optionale Felder auf oberster Ebene des `payload` (FR-21.2, ADR-0020); Zusatzfelder nach dem Versionswechsel lokal übernommen (Q-53 answered); keine Leistungsdaten zu Personen im Datenmodell (FR-21.4)
- 2026-12-12: ablage changed — direkt aus OneDrive (ADR-0022, FR-3.5, Teilplan 22): fester Freigabename, Bereithalten im Zwischenspeicher, Stiftnotizen über Graph-Spiegel, Abmelden; Tabelle „Öffnen“ ergänzt
- 2026-12-12: stundenplan-quellen changed — Abschnitt Ferienkalender (ADR-0023): Ferien live aus der OpenHolidays API, Schnitt Kern/App, Herkunft und Ersetzen, Fremdsystem; daten changed — unterrichtsfreier Zeitraum trägt Herkunft (`originRaw`, FR-7.1)
- 2026-12-12: daten changed — Sitzplan (FR-22, ADR-0021): Modelle Schülerin/Schüler, Sitzregel, Sitzplan ohne Beziehungen; Abschnitt Sitzplan (Generator im Kern, Determinismus, zwei Textformate, Schuljahr der Klassenliste, Schutz der Namen); Schemaversion 4 (nach dem Ferien-Import, der V3 belegt); anzeige changed — Sitzplan als Inhalt des Zweitbildschirms
- 2026-12-12: daten changed — Schemaversionen beim Zusammenführen festgehalten: V3 Herkunft am unterrichtsfreien Zeitraum (FR-7.1), V4 Sitzplan (FR-22); der Sitzplan war auf seinem Branch zunächst V3
- 2026-12-15: daten changed — Sitzplan (FR-22.10, FR-22.11, Teilplan 28): Tische (`SeatingTable`, `TableKind`), Vorlagen im Kern, zwei optionale Felder `tablesText` und `frontRows` auf oberster Ebene, Schemaversion 5 (V4 eingefroren), CloudKit-Schema-Deploy vor dem nächsten Release; Drucken (`SeatingPrintout`, Berechtigung `com.apple.security.print`); UI-Test-Ziel `FrontstageUITests`
- 2026-12-16: anzeige changed — Sitzplan am Zweitbildschirm nur nach Bestätigung im Dialog (ADR-0024): Anfrage im Kern, Dialog je anfragender Ansicht
- 2026-12-16: plattform, daten, ablage, stundenplan-quellen, dienst, anzeige changed — Rückfluss der Behebung nach dem Review vom 2026-12-16 (Sitzungsnotiz): Hilfefenster und Rückmeldung; Abschnitt Oberflächen am Mac und iPad; Abgleich und Datenort bei Fehlern; Protokolle; Namensimport, Bilanzjahr, CSV; Materialregal; OpenHolidays im Überblick; Grenzen und Sitzungen des Dienstes; fünf Zustände des Zweitbildschirms, Mac-Zweitbildschirm, Sitzplan beim Stundenwechsel
- 2026-12-16: Q-88 bis Q-94 new
- 2026-12-16: Q-94 answered — alle Fehlerprotokolle über `LogSafeError.describe`
- 2026-12-17: daten changed — UI-Rauchtest des Sitzplans startet im neuen Bereich „Sitzpläne“ statt unter „Einrichten › Klassen“ (UI-31)
- 2026-12-30: daten changed — Übersicht und Klassenseite der Sitzpläne: Miniatur, Vorschau ohne eigenes Scrollen (UI-38)
- 2026-12-17: dienst changed — Anleitung als gebaute statische Seiten (FR-19.2: `guide/`, `tools/build_guide.py`, `landing/anleitung/`), Einladung zum Testen über `TESTFLIGHT_URL` und `landing_page.py` (FR-19.3), Größenbudget neu geschnitten
- 2026-12-17: plattform new — Verteilen: Job `distribute` in `release.yml` fügt neue Builds über die App Store Connect API der externen TestFlight-Gruppe hinzu (Apple verteilt nur an interne Gruppen von selbst; fastlane verworfen)
- 2026-12-17: dienst changed — Verweise auf Stil- und Skriptdateien tragen eine Prüfsumme (`tools/build_guide.py`), weil der Zwischenspeicher vor dem Dienst nach einer Auslieferung noch die alte Stildatei zu den neuen Seiten lieferte
- 2026-12-29: plattform changed — `release.yml` testet in einem eigenen Job `tests` vor `release` (Zeitlimit je Job statt gemeinsam)
- 2026-12-29: plattform, daten changed — iPhone nur für die Arbeitszeit (`PhoneRootView`), Umfang des OneDrive-Abgleichs (`SyncScope`), Tagesrückblick, Korrekturstapel, Umschalter im Kontrollzentrum (ADR-0025, FR-20.10 bis FR-20.12)
- 2026-12-29: arbeitszeit changed — `DayBand` und Uhr-Leiste am iPhone (UI-33)
- 2026-12-29: plattform changed — Tests und Mac-Bau auf Intel-Runnern, iPad-Bau weiter mit Xcode 27; `release.yml` baut und verteilt je Plattform in eigenen Jobs, `ci.yml` prüft Mac und iPad gleichzeitig
- 2026-12-29: plattform changed — `showSetup` und `showPreparation` als vergleichbarer Typ statt Closure (Endlosschleife am Mac beim Öffnen einer Stunde); CI-Wächter „Stunde öffnen (macOS)“
- 2026-12-29: plattform changed — Schnellzugriff am iPad (`QuickAccessRouter`, FR-23), Vorauswahl und „Letzte Stunde“ (UI-35)
- 2026-12-29: anzeige changed — neue Striche beim Schließen direkt in die Präsentation (`InkAutoSaver`, ADR-0026), Schließen im Hintergrund, Materialwechsel über den Titel (UI-36); Notizen neben direkt gewähltem Material schreibt jetzt auch die Anzeige über Graph, mit letztem bekannten Stand ohne Netz (`DirectPenNoteCache`)
- 2026-12-29: arbeitszeit changed — Wischen und Seiten am iPhone (UI-37)
- 2026-12-30: daten changed — Abfrage alle 5 s, Arbeitszeit ohne Entprellzeit, Gerätesignal über iCloud (`DeviceSignal`, ADR-0027); Koppeln mit OneDrive fragt nur einmal bei Microsoft an
- 2026-12-30: arbeitszeit changed — Widget, Siri und Kontrollzentrum holen vor einem Stopp den Stand der anderen Geräte und laden danach gleich hoch (`WorkTimeIntentBridge.willChange`, `didChange`)
- 2026-12-30: plattform changed — Schnellzugriff am Mac als Palette mit Router je Fenster (FR-23.4, UI-40), Übersicht und Mac-Feinschliff (UI-41, UI-42)
- 2026-12-30: daten changed — CloudKit-Schema (V5, `DeviceSignal`) nach Production übertragen; Weg über den Import in der Konsole statt über einen Token
- 2026-12-30: daten changed — Pause der Arbeitszeit: Herkunft `timerPaused`, `WorkTimePause`, `WorkTimeSession`, Live-Aktivität über Pausen hinweg (ADR-0028)
- 2026-12-30: daten, ablage, anzeige changed — Videos mit Ausschnitten (`VideoPlaybackModel`, `VideoSurface`), Schema V6, Dateiart „Video“ aus der Endung (ADR-0030)
- 2026-12-30: daten changed — Mitteilung bei einem Start auf einem anderen Gerät (`RemoteStartNotice`, FR-20.14)
- 2026-12-31: plattform changed — `release.yml` baut und lädt gleichzeitig mit den Tests, verteilt extern erst nach grünen Tests; Bilder in `ci.yml` nur auf Wunsch; CloudKit-Schema V6 in Production
- 2026-12-31: daten, plattform changed — Verschlüsselung in der App (`DataVault`, `LocalSealer`), Schema V7, Datenordner Format 2, zweite Schlüsselbund-Gruppe (ADR-0032)
- 2027-01-01: dienst changed — Startseite mit echten Bildern der Beispielschule (`build_pictures.py`, CI-Eingabe `werbebilder`), Freigabepaket unter `/schule/` (FR-19.4), Größenbudget neu geschnitten
- 2027-01-01: dienst changed — Schulen, Lizenzen, zweiter Faktor, Rechnungen und Schulportal als geplant beschrieben (ADR-0033 `proposed`, ADR-0034); plattform changed — Freischaltung der Schulversion aus der Schullizenz, geplant
- 2027-01-01: dienst changed — Belege erzeugen (`invoices/einvoice.py`, `pdf.py`), neue Abhängigkeit `fpdf2`, Prüfung der E-Rechnungen als Job `einvoice` (ADR-0034)
- 2027-01-01: Kauf changed — Jahresabo und Monatsabo neben dem Einmalkauf, erneute Abfrage und Aufschub (ADR-0035)
- 2027-01-01: dienst changed — Abschnitt „Rechnungen“ vom Plan zum gebauten Stand (FR-18.8, ADR-0034): Aufträge, Ausstellen, Trigger, Versand, Ausfuhr; eigene verschlüsselte Sicherung mit Rücksicherung; „Schulportal und Schul-App (geplant)“ steht jetzt für sich
- 2027-01-01: dienst changed — Endprüfung der Rechnungen: Spalte `granted`, Liste der Zahlungen, `fonttools` deklariert, PDF und Sicherung im Image geprüft
- 2027-01-01: dienst changed — Schulanfragen (FR-18.9): öffentliches Formular, Paket `school_requests/`, Migration 6, bedingte Abschnitte der Datenschutzseite; nach der Endprüfung: Grenze für alle Sendeversuche, Abschnitt zu Bestellungen erst mit gespeicherten Daten, Rücksicherung schaltet das Formular aus, Aufräumen in einzeln abgesicherten Schritten
- 2027-01-02: dienst changed — Abschnitt „Konten und Rollen“ (FR-18.10, ADR-0036): Paket `admins/`, Migration 7, Sitzung je Konto, Rollen je Adresse, Einladungslinks, Notfallbefehl, Rücksicherung
- 2027-01-02: dienst changed — Startseite mit Abschnitt, Preis und Hinweiskarte für Schulen (FR-19.5)
- 2027-01-02: dienst changed — Konten nach der Sicherheitsprüfung: Begrenzung der Codes je Absender und je Konto, `failed_codes`, Warten auf Argon2, offene Links enden mit neuem Zugang, Adressen mit ungültiger Kennung zeigen die 404-Seite
- 2027-01-02: ablage changed — „Bereithalten“ mit Zeitraum, einem Durchgang, regelmäßigem Abgleich und Stand (FR-3.8, Plan 40)
- 2027-01-02: daten, anzeige changed — Links als eigene Datensatzart, Schema V8, Videos aus dem Internet (FR-26.1, ADR-0030 E3)
- 2027-01-02: anzeige changed — Tonausgabe am Video (`AudioOutput`), Reihenfolge der Ausschnitte aus der Liste (FR-25.1, FR-25.2)
- 2027-01-02: ablage, plattform, daten changed — Finder-Dateien als direkter OneDrive-Verweis (FR-3.9), Vorbereitung verschieben (FR-8.1, Plan 41)
- 2027-01-02: daten changed — Klassenliste als Tabelle (`StudentTable`, `StudentNameDraft`, `StudentNameBatch`), ohne Änderung am Datenformat (FR-22.1, Plan 42)
- 2027-01-02: plattform changed — iPad-Tests bauen vor dem Start des Simulators, UI-Tests in eigenem Job (`tests-ui`, `ipad-ui`), beide auf Apple-Chip; Mac-Bilder in `ci.yml` nur auf Wunsch
- 2027-01-02: anzeige changed — Abschnitt „YouTube“: ein Player in einem `WKWebView`, Erlaubnis, Abfrage bei Google, Timer-Streifen (FR-26, Plan 43)
