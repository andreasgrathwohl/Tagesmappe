import Testing

@testable import Frontstage

@Test("Startbereich: ohne Stundenplan Einrichten, sonst „Heute“ – am Mac die Übersicht (FR-4.1, UI-29)")
func initialSection() {
  #expect(AppSection.initial(isMac: false, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: true, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: false, hasTimetable: true) == .dayView)
  #expect(AppSection.initial(isMac: true, hasTimetable: true) == .dayView)
}

@Test(
  "Reihenfolge der Bereiche: Jahresplan nach Vorbereiten, Sitzpläne nach Arbeitszeit, Einrichten zuletzt (UI-2, UI-23, UI-31)"
)
func sectionOrder() {
  #expect(AppSection.allCases == [.dayView, .preparation, .coursePlan, .workTime, .seatingPlans, .setup])
  // Am Mac zählen die Kürzel ⌘1 bis ⌘n die Fälle ab (UI-26.1); mehr als neun passen nicht auf die Zifferntasten.
  #expect(AppSection.allCases.count <= 9)
}

@Test("Startargument `-FrontstageInitialSection` nimmt die Rohwerte, die der CI-Lauf für Bildschirmfotos nutzt")
func sectionRawValues() {
  #expect(AppSection(rawValue: "seatingPlans") == .seatingPlans)
  #expect(AppSection(rawValue: "setup") == .setup)
  #expect(AppSection(rawValue: "quickAccess") == .quickAccess)
}

@Test("Der Schnellzugriff ist kein Bereich: Menü und Kürzel am Mac behalten ihre sechs (UI-34)")
func quickAccessIsNoSection() {
  #expect(!AppSection.allCases.contains(.quickAccess))
  #expect(AppSection.allCases.count == 6)
}
