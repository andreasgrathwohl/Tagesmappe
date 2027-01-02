import XCTest

/// UI-Rauchtests (Teilplan 28): Die App startet mit erfundenen Daten im flüchtigen Speicher (`-FrontstageUITestSeed`,
/// siehe `DebugLaunch` im App-Ziel) und geht die Wege, an denen v0.1.2 abstürzte bzw. hing. Jedes Warten hat 10 s
/// Frist: Ein Hänger schlägt so fehl, statt den Lauf bis zur Obergrenze von `xcodebuild` aufzuhalten.
///
/// Swift-Hinweis: `XCUIApplication` und die Abfragen sind an den Haupt-Actor gebunden; Tests und Hilfen tragen deshalb
/// `@MainActor` (Swift 6, strikte Nebenläufigkeitsprüfung) – je Methode wie in Apples Vorlage, nicht an der Klasse,
/// deren Oberklasse `XCTestCase` keinem Actor gehört.
final class SmokeTests: XCTestCase {
  private static let timeout: TimeInterval = 10

  override func setUpWithError() throws {
    continueAfterFailure = false
    // App-Start auf frisch gebootetem Simulator plus Weg; CI setzt sonst 60 s je Test (Obergrenze dort 300 s).
    // 300 statt 120 s seit den Intel-Rechnern (2026-12-29): Der Weg über die Vorlage brauchte dort 111 und 169 s, ohne zu
    // hängen (v0.1.7). Einen Hänger fängt weiter die 10-s-Frist je Schritt.
    executionTimeAllowance = 300
  }

  /// „Heute“ → Stunde der 8b → Stundenbühne der 8b.
  @MainActor func testOpenTodayAndLesson() throws {
    let app = launchApp()

    // Der Knopf „Heute“ der Tagesansicht (gleich beschriftet wie der Tab, deshalb über die Kennung).
    tap(app.buttons["dayView.today"].firstMatch, "Heute")

    // Block der 8b im Zeitstrahl; seine Beschriftung beginnt mit „8b · Fach“. Laufend ist um 10:10 die 9c, die Bühne
    // muss also wirklich wechseln.
    let lesson = app.buttons
      .matching(identifier: "timeline.lesson")
      .matching(NSPredicate(format: "label BEGINSWITH %@", "8b · "))
      .firstMatch
    tap(lesson, "Stunde der 8b im Zeitstrahl")

    // Die Bühne zeigt die 8b: im Titel (ohne Thema „8b · Fach“) oder in der Zeile darunter („8b · Fach · Stunde“).
    let stageShows8b = app.descendants(matching: .any)
      .matching(
        NSPredicate(
          format: "(identifier == %@ OR identifier == %@) AND label CONTAINS %@", "lesson.stage.title",
          "lesson.stage.meta", "8b · ")
      )
      .firstMatch
    XCTAssertTrue(stageShows8b.waitForExistence(timeout: Self.timeout), "Stundenbühne zeigt nicht die 8b")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// Sitzpläne › 8b › Neuer Sitzplan → Aufbau → Vorlage … → U-Form → Übernehmen → Raster.
  @MainActor func testSeatingTemplateApply() throws {
    // Direkt im Bereich „Sitzpläne“ (UI-31; bis 2026-12-17 „Einrichten › Klassen“): Die schwebende Tab-Leiste am iPad
    // ist für XCUITest nicht verlässlich ansprechbar.
    let app = launchApp(section: "seatingPlans")

    // Listenzeilen meldet SwiftUI je nach System als Knopf oder als Zelle; deshalb ohne Festlegung auf den Typ.
    tap(anyElement("seating.class.8b", in: app), "Klasse 8b")
    tap(anyElement("Neuer Sitzplan", in: app), "Neuer Sitzplan")
    // Segment „Aufbau“ im Kopf des Editors.
    tap(app.buttons["Aufbau"].firstMatch, "Aufbau")

    // „Vorlage …“ steht am Ende des Bearbeitungsbereichs; bei wenig Höhe dorthin blättern. Der Bereich ist die Liste
    // mit der Überschrift „Sitzregeln“.
    let inspector = app.collectionViews
      .containing(NSPredicate(format: "label ==[c] %@", "Sitzregeln"))
      .firstMatch
    XCTAssertTrue(inspector.waitForExistence(timeout: Self.timeout), "Bearbeitungsbereich fehlt")
    let templateButton = app.buttons["seating.template.open"].firstMatch
    reveal(templateButton, inFrame: inspector.frame, in: app)
    tap(templateButton, "Vorlage …")

    // Anordnung als Menü: „U-Form“ wählen.
    let arrangement = app.buttons["seating.template.arrangement"].firstMatch
    if arrangement.waitForExistence(timeout: Self.timeout) {
      arrangement.tap()
    } else {
      // Rückfall, falls die Kennung nicht am Knopf des Menüs ankommt: „Anordnung“ (Wert „Reihen“).
      tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Anordnung")).firstMatch, "Anordnung")
    }
    tap(app.buttons["U-Form"].firstMatch, "U-Form")

    // Erwartete Platzzahl aus dem Blatt: „Plätze: 20 · Personen: 3“ unter der Vorschau.
    let seatCountPrefix = "Plätze: "
    let seatCountText = app.staticTexts
      .matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", seatCountPrefix, " · Personen: "))
      .firstMatch
    if !seatCountText.exists {
      let sheetList = app.collectionViews.containing(.button, identifier: "seating.template.arrangement").firstMatch
      reveal(seatCountText, inFrame: sheetList.frame, in: app)
    }
    XCTAssertTrue(seatCountText.waitForExistence(timeout: Self.timeout), "Platzzahl im Blatt fehlt")
    let expectedSeats =
      Int(seatCountText.label.dropFirst(seatCountPrefix.count).split(separator: " ").first ?? "") ?? 0
    XCTAssertGreaterThan(expectedSeats, 0, "Platzzahl nicht lesbar: \(seatCountText.label)")

    // Ein neuer Sitzplan hat keine Belegung: „Übernehmen“ wirkt ohne Rückfrage. Erschiene sie doch, schlägt das
    // Warten auf das Schließen des Blatts fehl.
    let apply = app.buttons["seating.template.apply"].firstMatch
    tap(apply, "Übernehmen")
    XCTAssertTrue(apply.waitForNonExistence(timeout: Self.timeout), "Blatt „Vorlage“ schließt nicht")

    // Raster mit dem neuen Aufbau: jeder Platz ist ein Knopf „Reihe r, Platz p, frei“.
    let seats = app.buttons.matching(
      NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Reihe ", ", frei"))
    XCTAssertTrue(seats.firstMatch.waitForExistence(timeout: Self.timeout), "Raster zeigt keine Plätze")
    let deadline = Date().addingTimeInterval(Self.timeout)
    while seats.count != expectedSeats, Date() < deadline {
      Thread.sleep(forTimeInterval: 0.5)
    }
    XCTAssertEqual(seats.count, expectedSeats, "Raster hat nicht den Aufbau der Vorlage „U-Form“")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// iPhone-Oberfläche (UI-37): Tage und Zeiträume wischen, „Einträge“ mit Wischen vom Rand verlassen. Läuft am
  /// iPad-Simulator; `-FrontstagePhoneTab` zeigt dort die Oberfläche des iPhones.
  @MainActor func testPhoneSwipeNavigation() throws {
    var app = launchApp(phoneTab: "today")
    let today = app.buttons["review.day.6"].firstMatch
    let yesterday = app.buttons["review.day.5"].firstMatch
    XCTAssertTrue(today.waitForExistence(timeout: Self.timeout), "Wochenleiste fehlt")
    XCTAssertTrue(today.isSelected, "Der Rückblick beginnt nicht mit heute")
    let pager = anyElement("review.pager", in: app)
    XCTAssertTrue(pager.waitForExistence(timeout: Self.timeout), "Tage zum Wischen fehlen")
    pager.swipeRight()
    assertSelected(yesterday, "gestern nach Wischen nach rechts")
    pager.swipeLeft()
    assertSelected(today, "heute nach Wischen nach links")
    // Das Wischen beginnt über Knöpfen und darf keinen davon auslösen.
    XCTAssertFalse(app.buttons["Rückgängig"].exists, "Wischen hat eine Lücke beantwortet")
    app.terminate()

    app = launchApp(phoneTab: "report")
    let period = app.staticTexts["workTime.period.title"].firstMatch
    XCTAssertTrue(period.waitForExistence(timeout: Self.timeout), "Zeitraum fehlt")
    let current = period.label
    // Über Bildschirmpunkte: Die Auswertung ist höher als der Bildschirm, ihre Mitte läge außerhalb.
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
      .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.6)))
    XCTAssertTrue(waitUntil(Self.timeout) { period.exists && period.label != current }, "Wischen blättert den Zeitraum nicht")

    tap(app.buttons["Einträge"].firstMatch, "Einträge")
    let entries = app.navigationBars["Einträge"].firstMatch
    XCTAssertTrue(entries.waitForExistence(timeout: Self.timeout), "Seite „Einträge“ öffnet nicht")
    let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
    edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    XCTAssertTrue(entries.waitForNonExistence(timeout: Self.timeout), "Wischen vom Rand führt nicht zurück")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// Schnellzugriff (FR-23): „Tafel“ wechselt nach „Heute“ und öffnet dort das Vollbild; „Fertig“ führt zur Stunde. Der
  /// Weg beginnt mit „Heute“ noch ungebaut – der heikle Fall, weil ein versteckter Bereich nichts zeigen kann.
  @MainActor func testQuickAccessOpensBoard() throws {
    let app = launchApp(section: "quickAccess")
    // Um 10:10 läuft die 9c; ihre Fläche steht oben.
    tap(app.buttons["Tafel"].firstMatch, "Tafel")
    // „Fertig“ steht mit und ohne Freischaltung über der Tafel.
    let done = app.buttons["Fertig"].firstMatch
    tap(done, "Fertig")
    XCTAssertTrue(done.waitForNonExistence(timeout: Self.timeout), "Tafel schließt nicht")
    let stageShows9c = app.descendants(matching: .any)
      .matching(
        NSPredicate(
          format: "(identifier == %@ OR identifier == %@) AND label CONTAINS %@", "lesson.stage.title",
          "lesson.stage.meta", "9c · ")
      )
      .firstMatch
    XCTAssertTrue(stageShows9c.waitForExistence(timeout: Self.timeout), "„Heute“ zeigt nicht die Stunde der 9c")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// Suche im Schnellzugriff (FR-23.3): Das Feld steht ohne weiteren Tipp da; „8b eng“ findet die Stunde, ein Tipp zeigt
  /// sie in „Heute“.
  @MainActor func testQuickAccessSearch() throws {
    let app = launchApp(section: "quickAccess")
    let field = app.searchFields.firstMatch
    tap(field, "Suchfeld")
    field.typeText("8b eng")
    let hit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "8b · Englisch")).firstMatch
    tap(hit, "Treffer 8b · Englisch")
    // Laufend ist um 10:10 die 9c; die Bühne muss also wirklich wechseln.
    let stageShowsEnglish = app.descendants(matching: .any)
      .matching(
        NSPredicate(
          format: "(identifier == %@ OR identifier == %@) AND label CONTAINS %@", "lesson.stage.title",
          "lesson.stage.meta", "8b · Englisch")
      )
      .firstMatch
    XCTAssertTrue(stageShowsEnglish.waitForExistence(timeout: Self.timeout), "„Heute“ zeigt nicht 8b Englisch")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// „Als CSV teilen“ in der Arbeitszeit öffnet den Teilen-Dialog. Bis v0.1.10 geschah am Knopf in der Werkzeugleiste
  /// nichts. Je Oberfläche (iPad, iPhone) ein eigener Test mit eigener Zeitgrenze.
  @MainActor func testShareWorkTime() throws {
    assertSharesWorkTime(launchApp(section: "workTime"))
  }

  @MainActor func testPhoneShareWorkTime() throws {
    assertSharesWorkTime(launchApp(phoneTab: "report"))
  }

  @MainActor private func assertSharesWorkTime(_ app: XCUIApplication) {
    let share = app.buttons["Als CSV teilen"].firstMatch
    if !share.waitForExistence(timeout: Self.timeout) {
      // Bei wenig Platz liegt der Knopf im Menü „…“ der Leiste (so am iPad im Hochformat). Gesucht über die Kennung
      // des Systems: Vorgelesen heißt das Menü je nach Sprache „Weitere“ oder „More“.
      tap(app.buttons["OverflowBarButtonItem"].firstMatch, "Menü „…“")
      // Das Aufklappen des Menüs zeichnet der Simulator in Software; Abfragen dabei liefen in XCTests 30-s-Grenze
      // (Lauf 53030854344, zweiter Versuch: Der Knopf war da, die Antwort kam 12 s zu spät).
      letSimulatorSettle(30)
    }
    tap(share, "Als CSV teilen")
    letSimulatorSettle(10)
    // Den Dialog zeichnet das System; seine Kennung wechselte schon zwischen Versionen, deshalb gelten beide.
    let shareDialog = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier IN %@", ["ActivityListView", "UIActivityContentView"])).firstMatch
    XCTAssertTrue(shareDialog.waitForExistence(timeout: Self.timeout), "Teilen-Dialog erscheint nicht")
  }

  /// Ausschnitt eines Videos (FR-25.1): Der Knopf spielt ihn, am Ende bleibt das Video dort stehen; „Ausschnitte“ öffnet
  /// das Blatt zum Bearbeiten.
  @MainActor func testVideoClip() throws {
    let app = launchApp(extra: ["-FrontstageVideo", "viewer"])
    let clip = app.buttons["Messung"].firstMatch
    // Das Beispielvideo entsteht erst beim Öffnen.
    letSimulatorSettle(30)
    XCTAssertTrue(clip.waitForExistence(timeout: 120), "Video mit Ausschnitten erscheint nicht")
    XCTAssertFalse(clip.isSelected, "Ein Ausschnitt ist schon gewählt")
    clip.tap()
    assertSelected(clip, "Ausschnitt „Messung“")
    let time = app.staticTexts["video.time"].firstMatch
    let playPause = app.buttons["video.playPause"].firstMatch
    // Die letzte Meldung des Players liegt mitunter ein Bild vor dem Ende, dann steht dort noch 0:22.
    XCTAssertTrue(
      waitUntil(60) { ["0:22", "0:23"].contains(time.label) && playPause.label == "Abspielen" },
      "Ausschnitt hält nicht bei 0:23 an: \(time.label), Knopf „\(playPause.label)“")

    tap(app.buttons["Ausschnitte"].firstMatch, "Ausschnitte")
    let add = app.buttons["Ausschnitt hinzufügen"].firstMatch
    letSimulatorSettle(40)
    XCTAssertTrue(add.waitForExistence(timeout: 60), "Blatt „Ausschnitte“ fehlt")
    tap(app.buttons["Abbrechen"].firstMatch, "Abbrechen")
    // Auch das Blatt hat „Fertig“; erst nach dem Schließen ist der Knopf eindeutig.
    XCTAssertTrue(add.waitForNonExistence(timeout: Self.timeout), "Blatt „Ausschnitte“ schließt nicht")
    tap(app.buttons["Fertig"].firstMatch, "Fertig")
    XCTAssertTrue(playPause.waitForNonExistence(timeout: Self.timeout), "Video schließt nicht")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// Frage vor dem ersten YouTube-Video (FR-26). Der Test tippt nicht auf „Erlauben“; so läuft er ohne Netz.
  @MainActor func testYouTubeConsent() throws {
    let app = launchApp(extra: ["-FrontstageYouTube", "consent"])
    let question = app.staticTexts["YouTube-Videos in Frontstage zeigen?"].firstMatch
    letSimulatorSettle(10)
    XCTAssertTrue(question.waitForExistence(timeout: 60), "Frage vor dem YouTube-Video erscheint nicht")
    XCTAssertTrue(app.buttons["Erlauben"].firstMatch.exists, "„Erlauben“ fehlt")
    XCTAssertTrue(app.buttons["In YouTube öffnen"].firstMatch.exists, "„In YouTube öffnen“ fehlt")
    XCTAssertFalse(app.buttons["video.playPause"].firstMatch.exists, "Tasten schon vor der Erlaubnis")
    tap(app.buttons["Fertig"].firstMatch, "Fertig")
    XCTAssertTrue(question.waitForNonExistence(timeout: Self.timeout), "Frage schließt nicht")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  // MARK: - Hilfen

  @MainActor private func assertSelected(
    _ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertTrue(waitUntil(60) { element.isSelected }, "Nicht gewählt: \(name)", file: file, line: line)
  }

  /// Wartet, ohne die App abzufragen. Der Simulator zeichnet auf den Intel-Rechnern in Software; solange er mit Video oder Blatt
  /// beschäftigt ist, bleibt schon die erste Abfrage hängen, und XCTest bricht jede einzelne nach 30 s ab, unabhängig vom
  /// `timeout` von `waitForExistence` (Lauf 52938938091; in grünen Läufen dauerte dieselbe Abfrage 4 und 26 s).
  @MainActor private func letSimulatorSettle(_ seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
  }

  /// Sieht bis zu `limit` Sekunden lang immer wieder nach.
  @MainActor private func waitUntil(_ limit: TimeInterval, _ condition: @MainActor () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while !condition() {
      if Date() > deadline { return false }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return true
  }

  /// Startet die App mit den Testdaten auf Deutsch, wahlweise in einem Bereich (`-FrontstageInitialSection`, siehe
  /// `RootView`). `-FrontstageUITestSeed` steht zuletzt: Als Argument ohne Wert darf es kein folgendes Paar
  /// verschlucken.
  @MainActor private func launchApp(
    section: String? = nil, phoneTab: String? = nil, extra: [String] = []
  ) -> XCUIApplication {
    let app = XCUIApplication()
    var arguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    if let section { arguments += ["-FrontstageInitialSection", section] }
    if let phoneTab { arguments += ["-FrontstagePhoneTab", phoneTab] }
    app.launchArguments = arguments + extra + ["-FrontstageUITestSeed"]
    app.launch()
    return app
  }

  /// Wartet bis zu 10 s auf das Element und tippt es an.
  @MainActor private func tap(
    _ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertTrue(
      element.waitForExistence(timeout: Self.timeout), "„\(name)“ erscheint nicht", file: file, line: line)
    element.tap()
  }

  /// Element mit dieser Kennung oder Beschriftung, gleich welchen Typs.
  @MainActor private func anyElement(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// Zieht in einer Liste nach oben, bis das Element antippbar ist (höchstens sechsmal). Über Bildschirmpunkte statt
  /// über ein Element der Liste: Ein Element, das beim Blättern aus dem Bild läuft, ließe sich danach nicht mehr finden.
  @MainActor private func reveal(_ element: XCUIElement, inFrame frame: CGRect, in app: XCUIApplication) {
    guard !frame.isEmpty else { return }
    let origin = app.coordinate(withNormalizedOffset: .zero)
    let start = origin.withOffset(CGVector(dx: frame.midX, dy: frame.maxY - frame.height * 0.2))
    let end = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + frame.height * 0.2))
    var attempts = 6
    while !(element.exists && element.isHittable), attempts > 0 {
      start.press(forDuration: 0.05, thenDragTo: end)
      attempts -= 1
    }
  }
}
