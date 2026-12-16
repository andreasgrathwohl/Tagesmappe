import Testing

@testable import Frontstage

@Test("Startbereich: ohne Stundenplan Einrichten, sonst „Heute“ – am Mac die Übersicht (FR-4.1, UI-29)")
func initialSection() {
  #expect(AppSection.initial(isMac: false, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: true, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: false, hasTimetable: true) == .dayView)
  #expect(AppSection.initial(isMac: true, hasTimetable: true) == .dayView)
}

@Test("Reihenfolge der Bereiche: Jahresplan nach Vorbereiten, Arbeitszeit davor Einrichten (UI-2, UI-23)")
func sectionOrder() {
  #expect(AppSection.allCases == [.dayView, .preparation, .coursePlan, .workTime, .setup])
}
