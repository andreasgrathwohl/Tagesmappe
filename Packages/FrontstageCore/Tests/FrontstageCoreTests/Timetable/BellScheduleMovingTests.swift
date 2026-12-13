import Testing

@testable import FrontstageCore

@Suite("Zeitraster bearbeiten: Dauer bleibt, Nachbarn weichen aus (FR-1.2, UI-22)")
struct BellScheduleMovingTests {
  private func t(_ hour: Int, _ minute: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: minute) }

  /// 1: 8:00–8:45, 2: 8:50–9:35, 3: 9:55–10:40 (große Pause vor der 3.).
  private var sample: BellSchedule {
    BellSchedule(periods: [1: t(8, 0)...t(8, 45), 2: t(8, 50)...t(9, 35), 3: t(9, 55)...t(10, 40)])
  }

  @Test("Beginn verschieben: Ende wandert mit, Dauer bleibt")
  func startKeepsDuration() throws {
    let moved = try #require(sample.movingStart(of: 1, to: t(7, 50)))
    #expect(moved.periods[1] == t(7, 50)...t(8, 35))
    #expect(moved.periods[2] == t(8, 50)...t(9, 35))
  }

  @Test("Beginn hinter das bisherige Ende: kein Fehler, die Stunde rutscht als Ganzes")
  func startPastOldEnd() throws {
    let moved = try #require(sample.movingStart(of: 3, to: t(11, 0)))
    #expect(moved.periods[3] == t(11, 0)...t(11, 45))
  }

  @Test("Beginn später: die nächste Stunde weicht nur so weit aus wie nötig, die übernächste nicht")
  func laterStartPushesFollowingMinimally() throws {
    let moved = try #require(sample.movingStart(of: 1, to: t(8, 10)))
    #expect(moved.periods[1] == t(8, 10)...t(8, 55))
    #expect(moved.periods[2] == t(8, 55)...t(9, 40))
    #expect(moved.periods[3] == t(9, 55)...t(10, 40))
  }

  @Test("Ende verlängern ändert die Dauer und schiebt Folgestunden, die im Weg sind")
  func longerEndPushesFollowing() throws {
    let moved = try #require(sample.movingEnd(of: 2, to: t(10, 5)))
    #expect(moved.periods[2] == t(8, 50)...t(10, 5))
    #expect(moved.periods[3] == t(10, 5)...t(10, 50))
    #expect(moved.periods[1] == t(8, 0)...t(8, 45))
  }

  @Test("Ende vor den Beginn: die Stunde rutscht nach vorn, Dauer bleibt, die vorige weicht aus")
  func endBeforeStartMovesLessonEarlier() throws {
    let moved = try #require(sample.movingEnd(of: 2, to: t(8, 40)))
    #expect(moved.periods[2] == t(7, 55)...t(8, 40))
    #expect(moved.periods[1] == t(7, 10)...t(7, 55))
  }

  @Test("Ende kürzen innerhalb der Stunde ändert nur die Dauer")
  func shorterEnd() throws {
    let moved = try #require(sample.movingEnd(of: 1, to: t(8, 30)))
    #expect(moved.periods[1] == t(8, 0)...t(8, 30))
    #expect(moved.periods[2] == t(8, 50)...t(9, 35))
  }

  @Test("Früherer Beginn in die vorige Stunde: die vorige weicht nach vorn aus")
  func earlierStartPushesPrevious() throws {
    let moved = try #require(sample.movingStart(of: 2, to: t(8, 30)))
    #expect(moved.periods[2] == t(8, 30)...t(9, 15))
    #expect(moved.periods[1] == t(7, 45)...t(8, 30))
  }

  @Test("Über Mitternacht hinaus oder vor 0:00 gibt es kein Ergebnis")
  func outOfDay() {
    #expect(sample.movingStart(of: 3, to: t(23, 30)) == nil)
    #expect(sample.movingEnd(of: 3, to: t(23, 59)) != nil)
    #expect(BellSchedule(periods: [1: t(0, 10)...t(0, 55), 2: t(1, 0)...t(1, 45)]).movingStart(of: 2, to: t(0, 20)) == nil)
  }

  @Test("Unbekannte Stunde gibt kein Ergebnis")
  func unknownPeriod() {
    #expect(sample.movingStart(of: 9, to: t(8, 0)) == nil)
    #expect(sample.movingEnd(of: 9, to: t(8, 0)) == nil)
  }
}
