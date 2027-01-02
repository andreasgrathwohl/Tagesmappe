import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Wechsel in der Regieansicht (UI-52): Der nächste Inhalt kommt erst, wenn der offene gesichert und geschlossen hat.
@MainActor struct ControlRoomStageTests {
  private static func key(_ schoolClass: String) -> LessonKey {
    LessonKey(
      date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass(schoolClass),
      subject: Subject("Mathematik"), ordinal: 1)
  }

  @Test("Ohne offenen Inhalt öffnet die Tafel sofort und gehört zu ihrer Stunde")
  func opensImmediately() {
    let stage = ControlRoomStage()
    stage.isLeft = true
    stage.show(.board(Self.key("8b")), host: Self.key("8b"))
    #expect(stage.content == .board(Self.key("8b")))
    #expect(stage.hostKey == Self.key("8b"))
    #expect(!stage.isLeft)
    #expect(stage.leaveRequest == 0)
  }

  @Test("Ein Wechsel bittet zuerst um Schließen und zeigt das Neue erst danach")
  func switchesAfterClosing() {
    let stage = ControlRoomStage()
    let link = UUID()
    stage.show(.board(Self.key("8b")), host: Self.key("8b"))
    stage.show(.viewer(link), host: Self.key("8b"))
    #expect(stage.content == .board(Self.key("8b")))
    #expect(stage.leaveRequest == 1)
    stage.didClose(.board(Self.key("8b")))
    #expect(stage.content == .viewer(link))
    // Eine verspätete Meldung der alten Tafel schließt das Neue nicht.
    stage.didClose(.board(Self.key("8b")))
    #expect(stage.content == .viewer(link))
  }

  @Test("Scheitert das Sichern, bleibt der Inhalt; es zählt nur der letzte Wunsch")
  func lastWishWins() {
    let stage = ControlRoomStage()
    var steps: [String] = []
    stage.show(.board(Self.key("8b")), host: Self.key("8b"))
    stage.leave { steps.append("klasse") }
    #expect(stage.content != nil)
    stage.leave { steps.append("heute") }
    stage.didClose(.board(Self.key("8b")))
    #expect(steps == ["heute"])
    #expect(stage.content == nil)
    #expect(stage.hostKey == nil)
  }

  @Test("FR-26: „Dunkel“ lässt nur das Bild frei, das darum gebeten hat, nicht das nächste")
  func exemptFromDark() {
    let stage = ControlRoomStage()
    let link = UUID()
    #expect(!stage.isExemptFromDark)
    stage.show(.viewer(link), host: Self.key("8b"))
    #expect(!stage.isExemptFromDark)
    stage.exemptFromDark = .viewer(link)
    #expect(stage.isExemptFromDark)
    stage.show(.board(Self.key("8b")), host: Self.key("8b"))
    stage.didClose(.viewer(link))
    #expect(stage.content == .board(Self.key("8b")) && !stage.isExemptFromDark)
    // Eine verspätete Meldung der alten Anzeige gilt nicht für die Tafel.
    stage.exemptFromDark = .viewer(link)
    #expect(!stage.isExemptFromDark)
  }

  @Test("Denselben Inhalt noch einmal zu öffnen schließt ihn nicht")
  func sameContentStays() {
    let stage = ControlRoomStage()
    let link = UUID()
    stage.show(.viewer(link), host: Self.key("8b"))
    stage.show(.viewer(link), host: Self.key("8b"))
    #expect(stage.leaveRequest == 0)
  }

  @Test("Verschwindet die Regieansicht, verfällt der gemerkte Schritt")
  func abandonDropsNextStep() {
    let stage = ControlRoomStage()
    var didRun = false
    stage.show(.board(Self.key("8b")), host: Self.key("8b"))
    stage.leave { didRun = true }
    stage.abandon()
    stage.didClose(.board(Self.key("8b")))
    #expect(!didRun)
    #expect(stage.content == nil)
  }
}
