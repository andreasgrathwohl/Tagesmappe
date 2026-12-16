import Testing
@testable import FrontstageCore

struct SecondScreenSelectionTests {
  @Test("Startzustand ist Klassenbildschirm (FR-11)")
  func startsWithClassScreen() {
    let s = SecondScreenSelection()
    #expect(s.mode == .classScreen)
    #expect(s.availableModes == [.classScreen, .dark])
  }

  @Test("Öffnen zeigt Material, Schließen den Klassenbildschirm – nie die Tagesansicht (AK-23)")
  func openAndCloseMaterial() {
    var s = SecondScreenSelection()
    s.materialOpened();  #expect(s.mode == .material)
    s.materialClosed();  #expect(s.mode == .classScreen)
    #expect(!s.availableModes.contains(.material))
  }

  @Test("Dunkel und zurück zeigt wieder dasselbe Material (AK-28)")
  func darkRestoresPreviousMode() {
    var s = SecondScreenSelection()
    s.materialOpened()
    s.toggleDark();  #expect(s.mode == .dark)
    s.toggleDark();  #expect(s.mode == .material)
  }

  @Test("Umschalten Klassenbildschirm, Material, Tafel, Dunkel (AK-29)")
  func switchesThroughAllFourModes() {
    var s = SecondScreenSelection()
    s.materialOpened(); s.setBoardAvailable(true)
    for m in [SecondScreenContent.classScreen, .material, .board, .dark] {
      let accepted = s.select(m)
      #expect(accepted); #expect(s.mode == m)
    }
  }

  @Test("Nicht verfügbare Modi lassen den Zustand unverändert")
  func unavailableSelectionIsRejected() {
    var s = SecondScreenSelection()
    let material = s.select(.material)
    #expect(material == false); #expect(s.mode == .classScreen)
    let board = s.select(.board)
    #expect(board == false);    #expect(s.mode == .classScreen)
  }

  @Test("Material schließen während Dunkel: Dunkel bleibt, Rückweg führt zum Klassenbildschirm")
  func closeMaterialWhileDark() {
    var s = SecondScreenSelection()
    s.materialOpened(); s.toggleDark(); s.materialClosed()
    #expect(s.mode == .dark)
    s.toggleDark(); #expect(s.mode == .classScreen)
  }

  @Test("Material öffnen während Dunkel: bleibt dunkel, Rückweg zeigt das Material")
  func openMaterialWhileDark() {
    var s = SecondScreenSelection()
    s.toggleDark(); s.materialOpened()
    #expect(s.mode == .dark)
    s.toggleDark(); #expect(s.mode == .material)
  }

  @Test("Tafel nicht mehr verfügbar → Klassenbildschirm")
  func boardUnavailableFallsBack() {
    var s = SecondScreenSelection()
    s.setBoardAvailable(true); s.select(.board); s.setBoardAvailable(false)
    #expect(s.mode == .classScreen)
  }

  @Test("Verbinden hebt Dunkel auf, damit der Inhalt ohne Handgriff erscheint (AK-35)")
  func connectingClearsDark() {
    var s = SecondScreenSelection()
    s.toggleDark(); s.displayConnected()
    #expect(s.mode == .classScreen)
  }

  @Test("Verbinden lässt einen sichtbaren Modus unverändert (Review Focus 1)")
  func connectingKeepsVisibleMode() {
    var s = SecondScreenSelection()
    s.materialOpened(); s.displayConnected()
    #expect(s.mode == .material)
  }

  @Test("FR-22.6: Sitzplan gezeigt, dann geschlossen – zurück zum Klassenbildschirm")
  func seatingPlanShownAndClosed() {
    var s = SecondScreenSelection()
    s.materialOpened(); s.setBoardAvailable(true)
    s.showSeatingPlanConfirmed()
    #expect(s.mode == .seatingPlan)
    #expect(s.isSeatingPlanShown)
    #expect(s.availableModes == [.classScreen, .material, .board, .seatingPlan, .dark])
    s.seatingPlanClosed()
    #expect(s.mode == .classScreen)
    #expect(!s.availableModes.contains(.seatingPlan))
  }

  @Test("FR-22.6: „Dunkel“ merkt sich den Sitzplan als Rückweg")
  func seatingPlanSurvivesDark() {
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    s.toggleDark(); #expect(s.mode == .dark)
    s.toggleDark(); #expect(s.mode == .seatingPlan)
    // Dunkel, dann neu gezeigt und bestätigt: „Zeigen“ hebt „Dunkel“ auf (Review 2026-12-16, Befund 9).
    s.select(.classScreen)
    s.toggleDark()
    s.showSeatingPlanConfirmed()
    #expect(s.mode == .seatingPlan)
    // Geschlossen, während dunkel: der Rückweg führt zum Klassenbildschirm.
    s.toggleDark(); s.seatingPlanClosed()
    #expect(s.mode == .dark)
    s.toggleDark(); #expect(s.mode == .classScreen)
  }

  @Test("FR-22.6: Ohne gezeigten Sitzplan ist er nicht wählbar")
  func seatingPlanNotSelectableWhenClosed() {
    var s = SecondScreenSelection()
    let rejected = s.select(.seatingPlan)
    #expect(!rejected)
    #expect(s.mode == .classScreen)
    s.showSeatingPlanConfirmed(); s.select(.classScreen)
    let accepted = s.select(.seatingPlan)
    #expect(accepted)
    // Angenommen heißt nur angefragt: Erst die Bestätigung zeigt ihn (ADR-0024).
    #expect(s.mode == .classScreen)
    s.confirmSeatingPlan()
    #expect(s.mode == .seatingPlan)
    s.seatingPlanClosed()
    let rejectedAgain = s.select(.seatingPlan)
    #expect(!rejectedAgain)
  }

  @Test("ADR-0024: Die Anfrage zeigt den Sitzplan erst nach Bestätigung")
  func seatingPlanRequiresConfirmation() {
    var s = SecondScreenSelection()
    s.requestSeatingPlan()
    #expect(s.isSeatingPlanRequestPending)
    #expect(s.mode == .classScreen)
    #expect(!s.availableModes.contains(.seatingPlan))
    let confirmed = s.confirmSeatingPlan()
    #expect(confirmed)
    #expect(!s.isSeatingPlanRequestPending)
    #expect(s.mode == .seatingPlan)
  }

  @Test("ADR-0024: Abbrechen lässt den Bildschirm, wie er ist; eine spätere Bestätigung bewirkt nichts")
  func cancelledRequestChangesNothing() {
    var s = SecondScreenSelection()
    s.materialOpened()
    s.requestSeatingPlan()
    s.cancelSeatingPlanRequest()
    #expect(!s.isSeatingPlanRequestPending)
    #expect(s.mode == .material)
    let lateConfirm = s.confirmSeatingPlan()
    #expect(!lateConfirm)
    #expect(s.mode == .material)
    #expect(!s.isSeatingPlanShown)
  }

  @Test("ADR-0024: Jedes erneute Zeigen fragt wieder; die Bestätigung wird nicht gemerkt")
  func everySelectionAsksAgain() {
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    s.select(.classScreen)
    s.select(.seatingPlan)
    #expect(s.isSeatingPlanRequestPending)
    #expect(s.mode == .classScreen)
    s.cancelSeatingPlanRequest()
    s.select(.seatingPlan)
    #expect(s.isSeatingPlanRequestPending)
    s.confirmSeatingPlan()
    #expect(s.mode == .seatingPlan)
    // Steht er schon, fragt die Wahl nicht noch einmal.
    s.select(.seatingPlan)
    #expect(!s.isSeatingPlanRequestPending)
  }

  @Test("ADR-0024: Eine andere Wahl oder das Schließen lässt eine offene Anfrage verfallen")
  func otherSelectionDropsRequest() {
    var s = SecondScreenSelection()
    s.requestSeatingPlan()
    s.select(.classScreen)
    #expect(!s.isSeatingPlanRequestPending)
    let staleConfirm = s.confirmSeatingPlan()
    #expect(!staleConfirm)
    s.requestSeatingPlan()
    s.seatingPlanClosed()
    #expect(!s.isSeatingPlanRequestPending)
    #expect(s.mode == .classScreen)
  }

  @Test("ADR-0024: Bestätigt, während der Bildschirm dunkel ist – „Zeigen“ hebt „Dunkel“ auf wie jede helle Wahl")
  func confirmWhileDark() {
    var s = SecondScreenSelection()
    s.toggleDark()
    s.requestSeatingPlan()
    s.confirmSeatingPlan()
    #expect(s.mode == .seatingPlan)
    // „Dunkel“ und zurück führt wieder zum Sitzplan, ohne neue Frage.
    s.toggleDark()
    s.toggleDark()
    #expect(s.mode == .seatingPlan)
    #expect(!s.isSeatingPlanRequestPending)
  }

  @Test("FR-22.6: Stundenwechsel schließt einen gezeigten Sitzplan, zurück zum Klassenbildschirm")
  func lessonChangeClosesShownSeatingPlan() {
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    let closed = s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson9c)
    #expect(closed)
    #expect(s.mode == .classScreen)
    #expect(!s.isSeatingPlanShown)
    #expect(!s.availableModes.contains(.seatingPlan))
  }

  @Test("FR-22.6: Stundenwechsel bei „Dunkel“ – der Rückweg zeigt nicht mehr den Sitzplan der alten Klasse")
  func lessonChangeWhileDarkDropsSeatingPlanReturn() {
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    s.toggleDark()
    s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson9c)
    #expect(s.mode == .dark)
    s.toggleDark()
    #expect(s.mode == .classScreen)
  }

  @Test("FR-22.6: Stundenwechsel lässt eine offene Anfrage verfallen")
  func lessonChangeDropsPendingRequest() {
    var s = SecondScreenSelection()
    s.requestSeatingPlan()
    let closed = s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson9c)
    #expect(closed)
    #expect(!s.isSeatingPlanRequestPending)
    let lateConfirm = s.confirmSeatingPlan()
    #expect(!lateConfirm)
  }

  @Test("FR-22.6: Ohne Sitzplan ändert der Stundenwechsel nichts")
  func lessonChangeWithoutSeatingPlanKeepsContent() {
    var s = SecondScreenSelection()
    s.materialOpened()
    let closed = s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson9c)
    #expect(!closed)
    #expect(s.mode == .material)
    #expect(s.isMaterialOpen)
  }

  // MARK: Wann der Stundenwechsel den Sitzplan beendet

  static let lesson8b1 = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Mathe"),
    ordinal: 1)
  static let lesson8b2 = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Physik"),
    ordinal: 1)
  static let lesson9c = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("9c"), subject: Subject("Mathe"),
    ordinal: 1)

  @Test("FR-22.6: Stunde → Pause beendet den Sitzplan")
  func lessonToBreakEnds() {
    #expect(SecondScreenSelection.seatingPlanEnds(from: Self.lesson8b1, to: nil))
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    let closed = s.runningLessonChanged(from: Self.lesson8b1, to: nil)
    #expect(closed)
    #expect(s.mode == .classScreen)
  }

  @Test("FR-22.6: Stunde der 8b → Stunde der 9c beendet den Sitzplan")
  func otherClassEnds() {
    #expect(SecondScreenSelection.seatingPlanEnds(from: Self.lesson8b1, to: Self.lesson9c))
  }

  @Test("FR-22.6: Doppelstunde derselben Klasse ohne Pause – der Sitzplan bleibt")
  func sameClassKeeps() {
    #expect(!SecondScreenSelection.seatingPlanEnds(from: Self.lesson8b1, to: Self.lesson8b2))
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    let closed = s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson8b2)
    #expect(!closed)
    #expect(s.mode == .seatingPlan)
    #expect(s.isSeatingPlanShown)
  }

  @Test("FR-22.6: Pause → Stunde – der in der Pause gezeigte Sitzplan bleibt")
  func breakToLessonKeeps() {
    #expect(!SecondScreenSelection.seatingPlanEnds(from: nil, to: Self.lesson8b1))
    #expect(!SecondScreenSelection.seatingPlanEnds(from: nil, to: nil))
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    s.toggleDark()
    let closed = s.runningLessonChanged(from: nil, to: Self.lesson8b1)
    #expect(!closed)
    s.toggleDark()
    #expect(s.mode == .seatingPlan)
  }

  @Test("ADR-0024: Nach dem Stundenwechsel fragt ein erneutes Zeigen wieder")
  func lessonChangeThenShowAsksAgain() {
    var s = SecondScreenSelection()
    s.showSeatingPlanConfirmed()
    s.runningLessonChanged(from: Self.lesson8b1, to: Self.lesson9c)
    s.requestSeatingPlan()
    #expect(s.isSeatingPlanRequestPending)
    #expect(s.mode == .classScreen)
  }
}

private extension SecondScreenSelection {
  /// Anfrage und Bestätigung in einem Schritt – der Weg „Am Smartboard zeigen“ → „Zeigen“.
  mutating func showSeatingPlanConfirmed() {
    requestSeatingPlan()
    confirmSeatingPlan()
  }
}
