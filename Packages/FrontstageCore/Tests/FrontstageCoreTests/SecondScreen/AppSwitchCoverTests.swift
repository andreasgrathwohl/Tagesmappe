import Testing

@testable import FrontstageCore

@Suite struct AppSwitchCoverTests {
  @Test("AK-187: App-Wechsel und zurück – verdeckt, bis der Zweitbildschirm wieder sein eigenes Bild hat")
  func coversUntilDisplayIsBack() {
    var cover = AppSwitchCover()
    cover.willDeactivate(isSecondScreenConnected: true)
    #expect(cover.isVisible)
    cover.didEnterBackground()
    cover.didActivate()
    #expect(cover.phase == .returning)
    #expect(cover.isVisible)
    cover.returnFinished()
    #expect(!cover.isVisible)
  }

  @Test("AK-187: Kontrollzentrum auf und zu – sofort wieder frei")
  func controlCenterUncoversAtOnce() {
    var cover = AppSwitchCover()
    cover.willDeactivate(isSecondScreenConnected: true)
    cover.didActivate()
    #expect(!cover.isVisible)
  }

  @Test("Ohne Zweitbildschirm bleibt das iPad unverdeckt")
  func staysHiddenWithoutDisplay() {
    var cover = AppSwitchCover()
    cover.willDeactivate(isSecondScreenConnected: false)
    cover.didEnterBackground()
    cover.didActivate()
    #expect(cover.phase == .hidden)
  }

  @Test("Gleich wieder weg, bevor der Bildschirm zurück war: Die Abdeckung bleibt, die alte Wartezeit zählt nicht")
  func leavingAgainWhileReturning() {
    var cover = AppSwitchCover()
    cover.willDeactivate(isSecondScreenConnected: true)
    cover.didEnterBackground()
    cover.didActivate()
    cover.willDeactivate(isSecondScreenConnected: false)
    cover.returnFinished()
    #expect(cover.isVisible)
  }
}
