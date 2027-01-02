# YouTube-Player Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ein YouTube-Link an der Stunde läuft im offiziellen Player am Smartboard, ganz oder in Ausschnitten, gesteuert vom iPad oder Mac.

**Architecture:** Der Player läuft genau einmal, in einem `WKWebView`. Mit Smartboard steht er dort und wird per JavaScript vom Gerät
gesteuert, ohne Smartboard steht er am Gerät. Ein neues Modell `YouTubePlaybackModel` erfüllt dasselbe Protokoll wie das vorhandene
`VideoPlaybackModel`; so bleiben Tasten, Ausschnitte und Blatt „Ausschnitte“ dieselben.

**Tech Stack:** Swift 6, SwiftUI, WebKit, YouTube IFrame Player API, YouTube Data API v3; Kern nur Foundation; Tests mit Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-30-video-websites-zeigen-design.md`, Teil 2 (angenommen 2026-12-30). Regeln von YouTube:
`docs/research/2027-01-02-youtube-regeln.md`. Anforderung FR-26, Q-108 beantwortet.

**Voraussetzung:** v0.1.16 ist ausgeliefert und `main` in `feature/youtube` gemergt. Davor wird nicht gebaut. Plan 39 (Websites) ist unabhängig.

## Global Constraints

- iPad und Mac ab Version 26; nicht am iPhone (ADR-0025). Bezeichner englisch, Kommentare und Oberfläche deutsch (ADR-0009).
- **Nie etwas vor dem Player**, auch keine eigenen Tasten, Tippflächen, Timer oder Hinweise. Mindestens 200 × 200 Punkt.
- **Werbung, Logo und Links im Player bleiben unverändert und erreichbar.** Nichts wird heruntergeladen, kein eigenes Bild vom Player erzeugt.
- Der Player startet nur auf Tipp und hält an, sobald ihn niemand mehr sieht.
- Vor „Erlauben“ geht keine Anfrage an Google, auch nicht an die Data API.
- Gehört zum kostenlosen Teil: kein `Unlock` auf dem Weg zum Video (YouTube verbietet Entgelt fürs Ansehen).
- Der Schlüssel steht nie im Repo, in Logs, in Fehlertexten oder in einer Adresse. Das Repo ist öffentlich.
- Adressen, Video-Kennungen und Titel nie in Logs; keine neuen Zähler (FR-24 ist geschlossen). NFR-2: nichts über unseren Server.
- Kein Schema-Schritt: `WebLinkRecord` hat Adresse und Ausschnitte schon (V8).
- Nummern für AK, UI, RISK und Prüfliste erst beim Bau vergeben, nach einem Blick auf `main` (parallele Sitzungen).
- Höchstens ein Lauf von `ci.yml`, am Ende; App-Code vorher mit `scripts/swift-parse.ps1` prüfen.

## Entscheidungen und Gründe

- **Ein Player, der umzieht.** Verworfen: zwei Player (laufen auseinander, doppelte Werbung, doppelter Ton) und Bilder vom Player wie bei
  Websites in Plan 39 (kopiert YouTubes Inhalt, und ob laufendes Video im Bild erscheint, dokumentiert Apple nicht).
- **Was das iPad solange zeigt:** statt des Bildes eine ruhige Fläche „Das Video läuft am Smartboard“, darunter die gewohnten Tasten. Auch die
  kleinen Vorschauen (Leiste, Regieansicht, Mac) zeigen dafür nur Symbol und „YouTube-Video“.
- **Player ohne eigene Regler:** `controls=0`, `disablekb=1`, `fs=0`, `playsinline=1`, `rel=0`, `iv_load_policy=3`, `hl=de`. Alle Parameter sind
  dokumentiert, also erlaubt. Die Tasten darunter sind dieselben wie bei eigenen Videos; am Smartboard könnte ohnehin niemand tippen.
- **Ausschnitte mit `seekTo` statt `loadVideoById`.** Der Entwurf nannte `startSeconds`/`endSeconds`. Ein Neuladen je Ausschnitt könnte jedes Mal
  Werbung bringen, und nach einem Sprung gilt `endSeconds` laut Doku nicht mehr. Deshalb: einmal laden, springen, das Ende überwacht die App
  (Meldung alle 100 ms). Der Anfang kann weiter bis zu zwei Sekunden früher liegen.
- **Für jedes Video die strengste Einstellung:** `youtube-nocookie.com` und `WKWebsiteDataStore.nonPersistent()`. So gilt die Pflicht für Videos
  „für Kinder“ (Tracking aus) immer, ohne zweiten Weg im Code. Google beschreibt den Datenschutzmodus für Websites; ob er in der App greift,
  zeigt die Abnahme. Greift er nicht, bleibt `www.youtube.com` mit demselben flüchtigen Speicher.
- **Status „für Kinder“ wird trotzdem je Video abgefragt** (Developer Policies III.E.4.j), im selben Aufruf auch Länge und „einbettbar“. Ohne Antwort
  läuft das Video nicht; die App bietet „In YouTube öffnen“ an.
- **Der Status wird nur im Arbeitsspeicher behalten,** bis die App endet. So gibt es keine 30-Tage-Frist und nichts zu löschen. 10 000 Abfragen
  am Tag reichen dafür.
- **Ohne Schlüssel** (CI, eigener Bau) öffnen YouTube-Links wie bisher im Browser.
- **Zustimmung je Gerät,** mit Fassung: Ändert sich der Text, fragt die App neu. Verworfen: über iCloud abgleichen, denn die Daten gehen vom
  einzelnen Gerät aus.
- **Timer neben statt auf dem Video:** Läuft ein Timer, wird der Player kleiner und die Restzeit steht in einem Streifen darunter.
- **Startzeit im Link (`t=90`)** gilt als Startpunkt für „Ganzes Video“. Der Entwurf nennt sie nicht; wer so einen Link einfügt, meint die Stelle.
- **Kein Versuch vorab, sondern Abnahme vor dem Verteilen.** Ein Debug-Bau auf dem eigenen Gerät ist ohne Mac nicht möglich. Dass ein `WKWebView` ohne
  Tipp abspielt (`mediaTypesRequiringUserActionForPlayback = []`), ist dokumentiert. Die nächste Fassung geht deshalb erst nur an die interne
  Gruppe *Team*, dann prüft Andreas sie am Smartboard.
- **„Überspringen“ bei Werbung** geht am Smartboard nicht: Die Schnittstelle hat dafür keinen Befehl. Vorerst nur in der Hilfe genannt; ob es einen
  Knopf „Ans Gerät holen“ braucht, entscheidet die Abnahme.

## Review Focus

1. „Dunkel“, Tafel, anderes Material, Abstecken oder „Fertig“, während das Video oder Werbung läuft: Bild und Ton halten sofort an, auch ohne
   Smartboard („Dunkel“ verdeckt dort das Bild in der Regieansicht).
2. Ein zweiter Ausschnitt, getippt, während ein späterer läuft: Er startet und hält nicht gleich wieder an, weil noch die alte Zeit gemeldet wird.
3. Schulnetz sperrt YouTube oder nur `youtube-nocookie.com`: nach höchstens 35 Sekunden (bis zu 15 für die Abfrage, dann 20 für
   den Player) ein klarer Satz und „In YouTube öffnen“, kein endloses Laden.
4. Video privat, gelöscht, live oder zum Einbetten gesperrt: je ein passender Satz am Gerät, das Smartboard zeigt nie YouTubes Fehlerbild.
5. Smartboard wird bei laufendem Video angesteckt: Der Player zieht um, hält dabei an und steht an derselben Stelle.

---

### Task 1: Kern – Seite, Befehle, Meldungen und Zeiten

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/Web/YouTubePlayerPage.swift`, `Web/YouTubeTimeline.swift`
- Modify: `Packages/FrontstageCore/Sources/FrontstageCore/Web/WebLink.swift` (`WebLinkKind`, `WebAddress`)
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/YouTubePlayerPageTests.swift`, `YouTubeTimelineTests.swift`, `WebLinkTests.swift`

**Interfaces:**
- Produces:
  - `WebLinkKind.isVideo: Bool` (`.video` und `.youTube`); `WebAddress.youTubeStart(_ url: URL) -> Double?`
  - `enum YouTubePlayerPage { static func origin(bundleID: String) -> URL?; static func html(videoID: String, origin: URL) -> String?; static func isLargeEnough(width: Double, height: Double) -> Bool }`
  - `enum YouTubeCommand: Equatable { case play, pause, seek(Double), mute, unmute; var script: String }`
  - `enum YouTubeEvent: Equatable { case ready, state(YouTubeState), time(Double), failed(Int); init?(json: String) }`,
    `enum YouTubeState: Int { case unstarted = -1, ended, playing, paused, buffering, cued = 5 }`
  - `struct YouTubeTimeline { init(duration: Double); private(set) var range: VideoRange; private(set) var currentTime: Double; mutating func select(_ range: VideoRange); mutating func jump(to: Double); mutating func report(_ seconds: Double) -> Bool }` –
    `report` liefert `true`, wenn das Ende des Bereichs erreicht ist.

- [ ] Tests Seite: `origin(bundleID: "com.Example.App")` → `https://com.example.app`; `html` enthält `https://www.youtube-nocookie.com`, alle Parameter
  aus „Entscheidungen“, `origin` und die Kennung; `html(videoID: "abc\"><script", …)` und eine Kennung mit 10 Zeichen → `nil`;
  `isLargeEnough(200, 200)` → `true`, `(199, 400)` → `false`.
- [ ] Tests Befehle und Meldungen: `.seek(90).script == "frontstage.seek(90.0)"`; `{"event":"state","value":1}` → `.state(.playing)`;
  `{"event":"time","value":12.5}` → `.time(12.5)`; `{"event":"error","value":150}` → `.failed(150)`; unbekanntes Ereignis, `value: 99` oder kein JSON → `nil`.
- [ ] Tests Zeiten (Länge 300): Bereich 10–20 gewählt, `jump(to: 10)`, Meldung 250 (alte Stelle) → `false`, `currentTime` bleibt 10; danach 8,5 → `false`
  (Schlüsselbild davor); 19,9 → `false`; 20,05 → `true`, `currentTime == 20`. Ganzes Video: 299,9 → `false`, das Ende meldet der Player selbst.
  Regel für die alte Stelle: Nach `jump` zählt eine Meldung erst, wenn sie höchstens 3 Sekunden vom Ziel entfernt ist.
- [ ] Tests Startzeit: `?t=90`, `&t=90s`, `?t=1m30s`, `?start=90` → 90; `t=abc`, `t=-5`, ohne Angabe → `nil`.
- [ ] Rot, umsetzen, grün: `.\scripts\swift-test.ps1 -Filter YouTube -PackagePath C:\Dev\tm-links\Packages\FrontstageCore` und `-Filter WebLinkTests`. Commit.

Die Seite lädt `https://www.youtube.com/iframe_api`, legt `YT.Player` mit `host: 'https://www.youtube-nocookie.com'` an, stellt `window.frontstage` mit
`play`, `pause`, `seek`, `mute`, `unmute` bereit und schickt Ereignisse als JSON-Text an `webkit.messageHandlers.frontstage`. `time` kommt alle 100 ms,
nur im Zustand „playing“. Hintergrund schwarz, Player in voller Fläche.

### Task 2: Kern – Status bei Google abfragen

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/Web/YouTubeVideoStatus.swift`
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/YouTubeVideoStatusTests.swift`

**Interfaces:**
- Produces: `struct YouTubeVideoStatus: Equatable, Sendable { let isMadeForKids: Bool; let isEmbeddable: Bool; let duration: Double? }` (`nil` = live oder
  angekündigt); `static func request(videoID: String, apiKey: String, bundleID: String) -> URLRequest`;
  `static func read(_ data: Data) throws -> YouTubeVideoStatus?` (`nil` = Video gibt es nicht oder es ist privat).

- [ ] Test Anfrage: Adresse genau `https://www.googleapis.com/youtube/v3/videos?part=status,contentDetails&id=<ID>&fields=items(status(embeddable,madeForKids),contentDetails/duration)`
  (prozentkodiert verglichen); Schlüssel nur im Kopf `X-goog-api-key`, Kennung unverändert in `X-Ios-Bundle-Identifier`; die Adresse enthält den Schlüssel nicht.
- [ ] Test Antwort: `PT1H2M3S` → 3723; `PT45S` → 45; `P1DT1S` → 86401; `P0D` oder fehlende Länge → `nil`; `items: []` → `nil`;
  fehlt `madeForKids`, wirft `read` (Status unbekannt heißt: nicht abspielen).
- [ ] Rot, umsetzen, grün, Commit.

### Task 3: Gemeinsames Protokoll für beide Player

**Files:**
- Create: `Frontstage/Video/VideoPlayback.swift`
- Modify: `Frontstage/Video/VideoPlaybackModel.swift`, `VideoControls.swift`, `VideoSurface.swift`, `VideoViewer.swift`, `VideoClipsEditor.swift`,
  `Frontstage/SecondScreen/SecondScreenState.swift` (`video`, `openVideo`, `closeVideo`, `pauseHiddenVideo`)
- Test: `FrontstageTests/SecondScreen/SecondScreenStateTests.swift`; vorhandene `VideoPlaybackModelTests` bleiben unverändert grün

**Interfaces:**
- Produces: `enum VideoPhase { loading, ready, unavailable, notPlayable, live, embeddingBlocked, closed }` (ersetzt `VideoPlaybackModel.Phase`, dort bleibt
  `typealias Phase = VideoPhase`);
  `@MainActor protocol VideoPlayback: AnyObject, Observable` mit `linkID, phase, duration, currentTime, isPlaying, isMuted, activeClipID, range, aspectRatio,
  pausesWhenCovered` und `load() async, close(), playWhole(), play(_ clip: VideoClip), selectWhole(), togglePlayback(), play(), pause(), skip(by:), seek(to:), toggleMute()`.
  `VideoPlaybackModel.pausesWhenCovered == false`.
- Consumes: nichts aus Task 1 und 2. Reine Umstellung, für eigene Videos ändert sich nichts.

- [ ] Test: Mit einem Ersatzobjekt, dessen `pausesWhenCovered` `true` ist, hält `toggleDark()` auch **ohne** verbundenes Smartboard an; mit
  `VideoPlaybackModel` läuft es dort weiter wie bisher.
- [ ] Umstellen: Ansichten und `SecondScreenState.video` nehmen `any VideoPlayback`. Swift-Hinweis für den Kommentar: Die Beobachtung funktioniert auch über
  `any`, weil das Objekt dahinter `@Observable` ist. `togglePlayback()` und `skip(by:)` als Vorgabe in einer Protokollerweiterung.
- [ ] `prepareAudio()`/`activateAudio()` aus dem Modell in `enum VideoAudio { @MainActor static func prepare(); @MainActor static func activate() }` (in
  `VideoPlayback.swift`) ziehen.
- [ ] `scripts/swift-parse.ps1`, Commit.

### Task 4: Player und Modell

**Files:**
- Create: `Frontstage/Video/YouTube/YouTubePlaybackModel.swift`, `YouTubeWebPlayer.swift`, `YouTubeSurface.swift`, `YouTubeLookup.swift`
- Modify: `Frontstage/Video/VideoSurface.swift`, `Frontstage/SecondScreen/SecondScreenRootView.swift` (`body`, `content`),
  `Frontstage/ClassScreen/PhaseTimerOverlay.swift`
- Test: `FrontstageTests/Video/YouTubePlaybackModelTests.swift`, `YouTubeLookupTests.swift`, `FrontstageTests/SecondScreenRenderingTests.swift`

**Interfaces:**
- Consumes: alles aus Task 1 bis 3; vorhanden: `HTTPTransport` (`Frontstage/TimetableSources/HTTPTransport.swift`).
- Produces:
  - `struct YouTubeConfiguration { let apiKey: String; let bundleID: String; static var current: YouTubeConfiguration? }` (`nil` ohne Schlüssel in `FrontstageYouTubeKey`)
  - `@MainActor final class YouTubeLookup { init(configuration:, transport: any HTTPTransport); func status(of videoID: String) async throws -> YouTubeVideoStatus? }`
  - `@MainActor protocol YouTubePlayerBridge: AnyObject { var onEvent: ((YouTubeEvent) -> Void)? { get set }; func load(videoID: String); func send(_ command: YouTubeCommand); func close() }`,
    umgesetzt von `YouTubeWebPlayer` (hält den `WKWebView`)
  - `@MainActor @Observable final class YouTubePlaybackModel: VideoPlayback`, `init(linkID: UUID, url: URL, lookup: YouTubeLookup, bridge: any YouTubePlayerBridge)`, `pausesWhenCovered == true`

- [ ] Tests Modell mit Ersatz für `bridge` und `transport` (kein Netz):
  - `isEmbeddable == false` → `.embeddingBlocked`, `bridge.load` wird nie gerufen; Länge `nil` → `.live`; Video fehlt, HTTP 403 oder kein Netz → `.unavailable`.
  - Fehler 101 und 150 → `.embeddingBlocked`; 2, 5, 100, 153 → `.unavailable`; kein `ready` nach 20 Sekunden (Frist im Test einstellbar) → `.unavailable`.
  - `load()` startet nichts: Bis `play()` sendet das Modell weder `.play` noch `.seek`.
  - `play(clip)` sendet `.seek(10)`, dann `.play`; Meldung 20,05 → `.pause` und `isPlaying == false`; danach `play()` → wieder `.seek(10)`.
  - Link mit `t=90`: erstes `play()` sendet `.seek(90)`; `playWhole()` später beginnt ebenfalls bei 90.
  - Zustand `buffering` gilt als `isPlaying`; `surfaceWillMove()` sendet `.pause` und behält `currentTime`.
- [ ] Tests Abfrage: zweimal dasselbe Video → eine Anfrage; ein Fehler wird nicht gemerkt.
- [ ] `YouTubeWebPlayer`: `allowsInlineMediaPlayback = true`, `mediaTypesRequiringUserActionForPlayback = []`, `websiteDataStore = .nonPersistent()`,
  `loadHTMLString(_:baseURL:)` mit `YouTubePlayerPage.origin` (setzt den Referer, sonst Fehler 153). Der `userContentController` hält den Empfänger stark:
  schwachen Zwischenempfänger verwenden und in `close()` abmelden. Links aus dem Player (neues Fenster, Hauptrahmen) öffnen im Browser des Geräts.
  Beendet WebKit den Prozess, lädt die Seite neu und steht angehalten an derselben Stelle.
- [ ] `YouTubeSurface(model:isPrimary:)`: `isPrimary` → der `WKWebView`, eingehängt in eine eigene Grundansicht, die vor dem Umhängen `surfaceWillMove()` ruft;
  sonst die ruhige Fläche. Am Gerät nimmt der Player Tipps an („Überspringen“, Logo). Ist die Fläche kleiner als erlaubt, steht dort „Mach das Fenster
  größer, dann erscheint das Video“, und das Modell hält an.
- [ ] `SecondScreenRootView`: Bei YouTube entfällt `ClassScreenOverlay`. Läuft ein Timer (und `unlock.isUnlocked`), steht der Player über einem Streifen mit der
  Restzeit, Schriftgröße wie die Karte (`60 * unit`), rechtsbündig. Test: mit laufendem Timer überlappen sich Player- und Timer-Rahmen nicht.
- [ ] `scripts/swift-parse.ps1`, Commit.

### Task 5: Zustimmung, Öffnen und Anzeige

**Files:**
- Create: `Frontstage/Video/YouTube/YouTubeConsent.swift`, `Frontstage/UI/Setup/YouTubeSettings.swift`
- Modify: `Frontstage/Video/VideoViewer.swift`, `VideoClipsEditor.swift`, `Frontstage/UI/DayView/DayViewModel.swift` (`openAction(for:)`),
  `Frontstage/UI/Preparation/PreparationStore.swift` (`MaterialLinkItem.init(_ record: WebLinkRecord)`: `fileKind: .video`, wenn `kind.isVideo`),
  `Frontstage/UI/Shared/WebLinkSheet.swift` (Hinweis), `Frontstage/UI/Setup/SetupView.swift` (nach `UsageSettingsSection()`), `Frontstage/App/AppEnvironment.swift`
  (`var youTubeAvailable = false`), `Frontstage/App/ScopedAppContent.swift:100`, `Frontstage/App/DebugLaunch.swift`, Texte über `scripts/add_strings.py`
- Test: `FrontstageTests/Video/YouTubeConsentTests.swift`, `FrontstageTests/UI/DayViewModelTests.swift`, `FrontstageTests/Data/DataStoreWebLinkTests.swift`,
  `FrontstageUITests/SmokeTests.swift`

**Design-Takt:** Hauptstufe. Aufbau und Stil nach UI-46 und `UsageConsentSheet`; neu und ohne Beschluss sind nur die ruhige Fläche und der Timer-Streifen. Beides
als delegiert in `DESIGN.md` eintragen und Andreas mit den Bildern aus dem CI-Lauf zeigen.

**Interfaces:**
- Produces: `struct YouTubeConsent { static let currentVersion = 1; init(defaults: UserDefaults); var isGiven: Bool; func give(); func withdraw() }`
  (Schlüssel `youTube.consentVersion`); `struct YouTubeConsentGate<Content: View>: View` zeigt die Frage, bis zugestimmt ist, und erzeugt `Content` erst danach.

- [ ] Tests: Fassung 0 oder fehlend → nicht erteilt; `withdraw()` → wieder nicht erteilt. `openAction` für `https://youtu.be/abcdefghijk`: mit
  `youTubeAvailable` → `.viewer`, ohne → `.browse`. YouTube-Link hat `fileKind == .video`, eine Website weiter `.other`.
- [ ] UI-Test `testYouTubeConsent` mit `-FrontstageYouTube consent` (Beispiellink, Platzhalter als Schlüssel): Frage erscheint, „In YouTube öffnen“ ist da, „Fertig“ schließt.
  Er tippt nicht auf „Erlauben“, also läuft er ohne Netz.
- [ ] Anzeige: Frage in der Anzeige und im Blatt „Ausschnitte“, nie am Smartboard. Danach `VStack` aus Fläche und `VideoControls`, **auch in der Regieansicht**:
  Dort liegen die Tasten bei eigenen Videos über dem Bild, bei YouTube darunter im selben Platz (`ControlRoomSlots`, `picture`). Die Tippfläche über dem Bild
  (`surface(_:)`) entfällt. Öffnet sich ein Blatt über dem Player, hält er vorher an.
- [ ] Der Tipp „SmartboardBarTip“ und andere Einblendungen dürfen nicht über den Player ragen: solange er am Gerät steht, `popoverTip` aus.
- [ ] „Einrichten“: Abschnitt „YouTube“, nur mit Schlüssel. Zeigt „Erlaubt“ mit „Erlaubnis zurücknehmen“ oder „Noch nicht erlaubt“, dazu die drei Links.
- [ ] Texte (du-Form):
  - Frage: **„YouTube-Videos in Frontstage zeigen?“** „Das Video kommt direkt von YouTube. Google erfährt dabei die IP-Adresse dieses Geräts, welches Video
    läuft und dass du es mit Frontstage abspielst. Es kann Werbung kommen. Klassen, Namen und Stundenplan gibt Frontstage nicht weiter.“ „Mit
    „Erlauben“ stimmst du unserer Datenschutzerklärung zu und nimmst die Nutzungsbedingungen von YouTube an. Du kannst das unter „Einrichten“
    zurücknehmen.“ Links: „Datenschutz von Frontstage“, „Nutzungsbedingungen von YouTube“ (`https://www.youtube.com/t/terms`), „Datenschutz von Google“
    (`https://www.google.com/policies/privacy`). Knöpfe: „Erlauben“, „In YouTube öffnen“.
  - Gesperrt: **„Dieses Video läuft nur auf YouTube“** „Wer es hochgeladen hat, erlaubt das Abspielen in anderen Apps nicht.“
  - Nicht ladbar: „Das Video lässt sich nicht laden. Vielleicht fehlt die Verbindung, es wurde gelöscht oder euer Schulnetz sperrt YouTube.“
  - Live: vorhandener Text `webLink.live`. Ruhige Fläche: „Das Video läuft am Smartboard“. Hinweis im Linkblatt: „Dieses Video zeigt Frontstage mit dem Player
    von YouTube, auch in Ausschnitten. Dafür brauchst du im Unterricht Internet.“
- [ ] `scripts/swift-parse.ps1`, Commit.

### Task 6: Schlüssel in den Bau

**Files:**
- Modify: `project.yml` (Einstellung `YOUTUBE_API_KEY: ""` neben `MSAL_CLIENT_ID`, Zeile 29; Info-Eintrag `FrontstageYouTubeKey: $(YOUTUBE_API_KEY)` neben `MSALClientID` in beiden App-Zielen),
  `.github/workflows/release.yml`, `Config/Local.xcconfig.example`, `docs/release/README.md`

- [ ] `release.yml`: `YOUTUBE_API_KEY` überall ergänzen, wo `MSAL_CLIENT_ID` steht: Kommentar im Kopf, `env` der Prüfung, Maskieren, Warnung bei fehlendem Wert,
  Schreiben nach `Config/Release.secrets.xcconfig`, `env` und `names` beim Schwärzen der Logs. Prüfen: `grep -c MSAL_CLIENT_ID` und `grep -c YOUTUBE_API_KEY` sind gleich.
- [ ] `ci.yml` bekommt den Schlüssel nicht.
- [ ] `git grep -nE "AIza[0-9A-Za-z_-]{10}"` ist leer (so beginnen Google-Schlüssel). Commit.

### Task 7: Dokumente und ein CI-Lauf

- [ ] PRD: FR-26 auf `[MVP]` mit Wortlaut, AK, NFR-2, FR-18.3, FR-13 (kostenloser Teil), Glossar, RISK (YouTube ändert Regeln oder Player; Werbung vor der Klasse;
  Schlüssel lässt sich aus der App lesen, ist aber auf App und Schnittstelle beschränkt), `## Changes`, Zahl der Lieferstufen. ARCHITECTURE (Area anzeige),
  DESIGN.md, Prüfnotiz mit den Befunden zu Datenschutzmodus und Kopfzeilen ergänzen.
- [ ] Hilfe `help.videos.body` (höchstens 250 Wörter, ohne `%` und `@`): YouTube, Werbung lässt sich am Smartboard nicht überspringen, Anfang bis zu zwei Sekunden
  früher, das Schulnetz muss `youtube.com` und `youtube-nocookie.com` zulassen. Danach alle Kern-Tests neu laufen lassen.
- [ ] `server/landing/datenschutz/index.html`, neuer Absatz nach „Videos aus dem Internet“. **Erst online, wenn Andreas ihn freigegeben hat**, und vor dem Verteilen:
  „**YouTube:** Fügst du einen Link zu YouTube ein und erlaubst das Abspielen in Frontstage, nutzt die App die YouTube-Schnittstellen (YouTube API Services).
  Dein Gerät fragt dann direkt bei Google nach Länge und Freigabe des Videos und lädt den Player von YouTube. Google erfährt dabei deine IP-Adresse, welches Video
  läuft und dass du es mit Frontstage abspielst; YouTube kann Werbung zeigen und im Player Daten wie Cookies ablegen. Frontstage löscht sie, wenn du das Video schließt.
  Wir erfahren davon nichts. Es gelten die Nutzungsbedingungen von YouTube und die Datenschutzerklärung von Google. Deine Erlaubnis nimmst du unter „Einrichten“
  zurück.“ Mit Links auf beide Seiten.
- [ ] Datenschutzangaben im App Store prüfen: Ändert der eingebettete Player die Antworten? Befund vorlegen, nichts selbst umstellen.
- [ ] `docs/release/pruefliste.md` (Abnahme unten), `docs/release/testhinweise.txt`, `wiki/Fahrplan.md`, `README.md`, Sitzungsnotiz.
- [ ] `swift-test.ps1`, `swift-parse.ps1`, `uv run pytest` in `server/`, Durchsicht auf Compilerfehler, **ein** Lauf von `ci.yml`, Bilder ansehen, PR.

### Task 8: Abnahme am Smartboard (Tor vor dem Verteilen)

- [ ] Die Fassung mit dem Player mit `TESTFLIGHT_DISTRIBUTE=false` ausliefern, sodass sie nur die Gruppe *Team* bekommt. Variable und Tag nur nach Absprache mit Andreas.
- [ ] Andreas prüft am iPad mit Smartboard, im Schulnetz, und am Mac mit zweitem Bildschirm:
  1. Tipp auf „Abspielen“ startet am Smartboard; kein Fehler 153.
  2. Zwei Ausschnitte nacheinander: Beginn, Ende, kommt erneut Werbung?
  3. Ton am Smartboard, Zeile zur Tonausgabe stimmt.
  4. Werbung: wie oft, wie lang, stört das fehlende „Überspringen“?
  5. „Dunkel“, Tafel und Abstecken: Ton sofort aus. Anstecken: weiter an derselben Stelle.
  6. Timer läuft: Restzeit unter dem Video, nichts davor.
  7. Keine Aufforderung „Melde dich an“ im Player. Kommt sie im Schulnetz, hilft ein eigener dauerhafter Speicher statt des flüchtigen; das ändert den Datenschutztext.
- [ ] **Tor:** Punkte 1, 2, 3 und 5 bestanden → nach `docs/release/README.md`, Abschnitt 6, an die externe Gruppe verteilen und die Variable zurücksetzen. Sonst nicht
  verteilen, Ursache beheben. Spielt das Smartboard gar nicht ab, bleibt als Rückfall: Player am Gerät und Bildschirmsynchronisierung, neu zu entscheiden.
- [ ] Ergebnis nach `docs/research/2027-01-02-youtube-regeln.md` und in die Sitzungsnotiz.
