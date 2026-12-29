import Testing

@testable import Frontstage

/// `ShowSectionAction` muss für SwiftUI vergleichbar sein, sonst läuft der Mac beim Öffnen einer Stunde in eine
/// Endlosschleife. Den ganzen Weg prüft der CI-Schritt „Stunde öffnen (macOS)“.
@MainActor @Suite struct ShowSectionActionTests {
  @Test("Gleicher Bereich mit neuer Closure gilt als unverändert")
  func sameSectionIsEqual() {
    #expect(ShowSectionAction(.setup) {} == ShowSectionAction(.setup) {})
  }

  @Test("Anderer Bereich oder die Vorgabe ohne Ziel gilt als geändert")
  func otherSectionDiffers() {
    #expect(ShowSectionAction(.setup) {} != ShowSectionAction(.preparation) {})
    #expect(ShowSectionAction(.setup) {} != ShowSectionAction())
  }

  @Test("Aufruf wie eine Funktion führt die Aktion aus")
  func callRunsAction() {
    var selection = AppSection.dayView
    let showSetup = ShowSectionAction(.setup) { selection = .setup }
    showSetup()
    #expect(selection == .setup)
  }
}
