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

  /// „Heute“ → Stunde der 8b → Stundenbühne.
  @MainActor func testOpenTodayAndLesson() throws {
    let app = launchApp()

    // Der Knopf „Heute“ der Tagesansicht (gleich beschriftet wie der Tab, deshalb über die Kennung).
    let today = app.buttons["dayView.today"].firstMatch
    XCTAssertTrue(today.waitForExistence(timeout: Self.timeout), "Knopf „Heute“ fehlt")
    today.tap()

    // Block der 8b im Zeitstrahl; seine Beschriftung beginnt mit „8b · Fach“.
    let lesson = app.buttons
      .matching(identifier: "timeline.lesson")
      .matching(NSPredicate(format: "label BEGINSWITH %@", "8b · "))
      .firstMatch
    XCTAssertTrue(lesson.waitForExistence(timeout: Self.timeout), "Stunde der 8b fehlt im Zeitstrahl")
    lesson.tap()

    let stageTitle = app.staticTexts["lesson.stage.title"].firstMatch
    XCTAssertTrue(stageTitle.waitForExistence(timeout: Self.timeout), "Stundenbühne erscheint nicht")
    let selected = app.buttons
      .matching(identifier: "timeline.lesson")
      .matching(NSPredicate(format: "label BEGINSWITH %@ AND selected == true", "8b · "))
      .firstMatch
    XCTAssertTrue(selected.waitForExistence(timeout: Self.timeout), "Stunde der 8b ist nicht gewählt")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  /// Einrichten › Klassen › 8b › Neuer Sitzplan → Aufbau → Vorlage … → U-Form → Übernehmen → Raster.
  @MainActor func testSeatingTemplateApply() throws {
    let app = launchApp()

    tapTab("Einrichten", in: app)
    // Listenzeilen meldet SwiftUI je nach System als Knopf oder als Zelle; deshalb ohne Festlegung auf den Typ.
    tap(anyElement("Klassen", in: app), "Klassen")
    tap(anyElement("seating.class.8b", in: app), "Klasse 8b")
    tap(anyElement("Neuer Sitzplan", in: app), "Neuer Sitzplan")
    // Segment „Aufbau“ im Kopf des Editors.
    tap(app.buttons["Aufbau"].firstMatch, "Aufbau")

    // „Vorlage …“ steht am Ende des Bearbeitungsbereichs; bei wenig Höhe dorthin blättern.
    let templateButton = app.buttons["seating.template.open"].firstMatch
    reveal(templateButton, in: app)
    tap(templateButton, "Vorlage …")

    // Anordnung als Menü: „U-Form“ wählen.
    let arrangement = app.buttons["seating.template.arrangement"].firstMatch
    if arrangement.waitForExistence(timeout: 3) {
      arrangement.tap()
    } else {
      // Rückfall, falls die Kennung nicht am Knopf des Menüs ankommt: „Anordnung“ (Wert „Reihen“).
      tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Anordnung")).firstMatch, "Anordnung")
    }
    tap(app.buttons["U-Form"].firstMatch, "U-Form")

    let apply = app.buttons["seating.template.apply"].firstMatch
    tap(apply, "Übernehmen")
    // Ein neuer Sitzplan hat keine Belegung, eine Rückfrage ist also nicht zu erwarten. Kommt sie doch, bestätigen.
    let confirm = app.sheets.buttons["Übernehmen"].firstMatch
    if confirm.waitForExistence(timeout: 2) { confirm.tap() }

    // Blatt zu, Raster mit dem Aufbau „U-Form“ (4 Doppeltische hinten, je Seite 3 senkrechte: 20 Plätze).
    XCTAssertTrue(apply.waitForNonExistence(timeout: Self.timeout), "Blatt „Vorlage“ schließt nicht")
    let seats = app.buttons.matching(
      NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Reihe ", ", frei"))
    XCTAssertTrue(seats.firstMatch.waitForExistence(timeout: Self.timeout), "Raster zeigt keine Plätze")
    let deadline = Date().addingTimeInterval(Self.timeout)
    while seats.count != 20, Date() < deadline {
      Thread.sleep(forTimeInterval: 0.5)
    }
    XCTAssertEqual(seats.count, 20, "Raster hat nicht den Aufbau „U-Form“")
    XCTAssertEqual(app.state, .runningForeground, "App läuft nicht mehr")
  }

  // MARK: - Hilfen

  /// Startet die App mit den Testdaten auf Deutsch. `-FrontstageUITestSeed` steht zuletzt: Als Argument ohne Wert
  /// darf es kein folgendes Paar wie `-AppleLanguages (de)` verschlucken.
  @MainActor private func launchApp() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-FrontstageUITestSeed"]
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

  /// Tab der App. Die Leiste oben am iPad meldet ihre Einträge je nach System als Tab-Leiste oder als Knöpfe.
  @MainActor private func tapTab(_ label: String, in app: XCUIApplication) {
    let inTabBar = app.tabBars.buttons[label].firstMatch
    if inTabBar.waitForExistence(timeout: 5) {
      inTabBar.tap()
    } else {
      tap(app.buttons[label].firstMatch, label)
    }
  }

  /// Blättert im Bearbeitungsbereich, bis das Element antippbar ist (höchstens sechsmal).
  @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
    if element.waitForExistence(timeout: 3), element.isHittable { return }
    let inspector = app.collectionViews["seating.editor.inspector"].firstMatch
    let area = inspector.exists ? inspector : app.collectionViews.firstMatch
    var attempts = 6
    while !(element.exists && element.isHittable), attempts > 0 {
      area.swipeUp()
      attempts -= 1
    }
  }
}
