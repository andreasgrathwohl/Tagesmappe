import Foundation
import Testing

@testable import FrontstageCore

private func lesson(
  _ start: (Int, Int), _ end: (Int, Int), cancelled: Bool = false, timed: Bool = true
) -> Lesson {
  Lesson(
    key: LessonKey(
      date: CalendarDay(year: 2027, month: 1, day: 11), schoolClass: SchoolClass("9c"),
      subject: Subject("Englisch"), ordinal: 1),
    period: 1,
    time: timed
      ? TimeOfDay(hour: start.0, minute: start.1)...TimeOfDay(hour: end.0, minute: end.1) : nil,
    isSubstituteLesson: false, isCancelled: cancelled, cancellationOrigin: nil)
}

@Suite("SecondScreen ClassScreenPresence (FR-11.11)")
struct ClassScreenPresenceTests {
  private func isTeaching(_ hour: Int, _ minute: Int, _ lessons: [Lesson]) -> Bool {
    ClassScreenPresence.isTeachingTime(now: TimeOfDay(hour: hour, minute: minute), lessons: lessons)
  }

  @Test("Unterrichtszeit: 15 Minuten davor bis 10 Minuten danach")
  func teachingTimeBounds() {
    let lessons = [lesson((8, 0), (8, 45))]
    #expect(!isTeaching(7, 44, lessons))
    #expect(isTeaching(7, 45, lessons))
    #expect(isTeaching(8, 20, lessons))
    #expect(isTeaching(8, 54, lessons))
    #expect(!isTeaching(8, 55, lessons))
  }

  @Test("Pause bis 25 Minuten bleibt Unterrichtszeit, eine Freistunde nicht")
  func breaks() {
    let lessons = [lesson((8, 0), (8, 45)), lesson((9, 10), (9, 55)), lesson((11, 0), (11, 45))]
    for minute in 45...59 { #expect(isTeaching(8, minute, lessons)) }
    #expect(isTeaching(9, 5, lessons))
    #expect(!isTeaching(10, 20, lessons))
  }

  @Test("Ausfall, fehlende Uhrzeit und freier Tag zählen nicht")
  func notTeaching() {
    #expect(!isTeaching(8, 20, [lesson((8, 0), (8, 45), cancelled: true)]))
    #expect(!isTeaching(8, 20, [lesson((8, 0), (8, 45), timed: false)]))
    #expect(!isTeaching(8, 20, []))
  }

  @Test("Uhrzeiten am Rand des Tages")
  func dayEdges() {
    #expect(isTeaching(0, 0, [lesson((0, 5), (0, 50))]))
    #expect(isTeaching(23, 59, [lesson((23, 0), (23, 55))]))
  }

  @Test("Nur im Unterricht: außerhalb bleibt der Bildschirm frei")
  func duringLessons() {
    var presence = ClassScreenPresence(timing: .duringLessons)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
  }

  @Test("Offenes Material hält die Anzeige nach der Stunde, holt sie aber nicht hervor")
  func openContentHolds() {
    var presence = ClassScreenPresence(timing: .duringLessons)
    presence.update(isTeachingTime: false, hasOpenContent: true)
    #expect(!presence.isShown)
    presence.update(isTeachingTime: true, hasOpenContent: true)
    presence.update(isTeachingTime: false, hasOpenContent: true)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
  }

  @Test("Ausblenden wirkt auch bei offenem Material nach der Stunde")
  func hideWithOpenContent() {
    var presence = ClassScreenPresence(timing: .duringLessons)
    presence.update(isTeachingTime: true, hasOpenContent: true)
    presence.update(isTeachingTime: false, hasOpenContent: true)
    presence.choose(shown: false)
    presence.update(isTeachingTime: false, hasOpenContent: true)
    #expect(!presence.isShown)
  }

  @Test("Von Hand gezeigt: bleibt bis nach der nächsten Stunde, auch wenn Material auf- und zugeht")
  func shownByHand() {
    var presence = ClassScreenPresence(timing: .duringLessons)
    presence.choose(shown: true)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: true)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
  }

  @Test("Im Unterricht ausgeblendet: erst zur nächsten Unterrichtszeit wieder da")
  func hiddenByHand() {
    var presence = ClassScreenPresence(timing: .duringLessons)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    presence.choose(shown: false)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(!presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(presence.isShown)
  }

  @Test("Nur auf Knopfdruck: bleibt über Stunden hinweg, bis ausgeblendet wird")
  func onRequest() {
    var presence = ClassScreenPresence(timing: .onRequest)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(!presence.isShown)
    presence.choose(shown: true)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
    presence.choose(shown: false)
    presence.update(isTeachingTime: true, hasOpenContent: true)
    #expect(!presence.isShown)
  }

  @Test("Immer: auch ohne Unterricht; ausgeblendet bis zum Abstecken")
  func always() {
    var presence = ClassScreenPresence(timing: .always)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
    presence.choose(shown: false)
    presence.update(isTeachingTime: true, hasOpenContent: false)
    #expect(!presence.isShown)
    presence.displayRemoved()
    #expect(!presence.isShown)
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
  }

  @Test("Neue Einstellung gilt sofort, dieselbe erneut ändert nichts")
  func changingTiming() {
    var presence = ClassScreenPresence(timing: .onRequest)
    presence.choose(shown: true)
    presence.timing = .onRequest
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(presence.isShown)
    presence.timing = .duringLessons
    presence.update(isTeachingTime: false, hasOpenContent: false)
    #expect(!presence.isShown)
  }
}
