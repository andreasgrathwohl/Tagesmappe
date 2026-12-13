import Testing

@testable import FrontstageCore

@Suite("DayView LessonDetailMode")
struct LessonDetailModeTests {
  @Test("UI-30.4: eigenes Bild am Zweitbildschirm, regulär breit → Regieansicht")
  func connectedRegularIsControlRoom() {
    #expect(LessonDetailMode.make(isSecondScreenConnected: true, isCompactWidth: false) == .controlRoom)
  }

  @Test("UI-30.4: nicht verbunden (auch bei Spiegelung) → Bühne")
  func disconnectedIsStage() {
    // Spiegelung meldet SecondScreenState.isConnected == false.
    #expect(LessonDetailMode.make(isSecondScreenConnected: false, isCompactWidth: false) == .stage)
    #expect(LessonDetailMode.make(isSecondScreenConnected: false, isCompactWidth: true) == .stage)
  }

  @Test("UI-30.4: schmale Breite → nie Regieansicht")
  func connectedCompactIsStage() {
    #expect(LessonDetailMode.make(isSecondScreenConnected: true, isCompactWidth: true) == .stage)
  }
}
