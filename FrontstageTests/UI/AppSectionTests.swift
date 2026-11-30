import Testing

@testable import Frontstage

@Test("Startbereich: ohne Stundenplan Einrichten, sonst iPad Tagesansicht, Mac Vorbereiten")
func initialSection() {
  #expect(AppSection.initial(isMac: false, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: true, hasTimetable: false) == .setup)
  #expect(AppSection.initial(isMac: false, hasTimetable: true) == .dayView)
  #expect(AppSection.initial(isMac: true, hasTimetable: true) == .preparation)
}

@Test("Jahresplan liegt zwischen Vorbereiten und Einrichten")
func coursePlanSectionOrder() {
  #expect(AppSection.allCases == [.dayView, .preparation, .coursePlan, .workTime, .setup])
  #expect(AppSection.initial(isMac: true, hasTimetable: true) == .preparation)  // Startbereich unverändert
}

@Test("Arbeitszeit liegt zwischen Jahresplan und Einrichten, Symbol Uhr")
func workTimeSection() {
  #expect(AppSection.workTime.systemImage == "clock")
  #expect(AppSection.allCases.firstIndex(of: .workTime) == AppSection.allCases.firstIndex(of: .coursePlan).map { $0 + 1 })
}
