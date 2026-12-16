import Foundation
import Testing
@testable import FrontstageCore

@Suite("WorkTimeCSV")
struct WorkTimeCSVTests {
  private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
  }

  private func date(_ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: min))!
  }

  private let labels = WorkTimeCSVLabels(
    activity: [.grading: "Korrektur", .teaching: "Unterricht", .preparation: "Vorbereitung"],
    timer: "Uhr", manual: "Manuell", timetable: "Stundenplan")

  private let range = CalendarDay(year: 2026, month: 12, day: 1)...CalendarDay(
    year: 2026, month: 12, day: 7)

  @Test("Kopfzeile, Zeilen, Maskierung, BOM und Zeilenende")
  func headerAndRows() {
    let graded = WorkTimeEntry(
      start: date(1, 19), end: date(1, 21), activity: .grading, schoolClassText: "9c",
      note: "KA 1; Teil \"2\"", origin: .timer, createdAt: date(1, 19))
    let running = WorkTimeEntry(
      start: date(2, 9), end: nil, activity: .preparation, createdAt: date(2, 9))
    let untimed = TeachingSession(
      day: CalendarDay(year: 2026, month: 12, day: 1), time: nil, minutes: 45,
      schoolClass: SchoolClass("8b"), subject: Subject("Mathe"))
    let data = WorkTimeCSV.make(
      entries: [graded, running], teaching: [untimed], range: range, calendar: cal, labels: labels)

    #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
    let text = String(decoding: data.dropFirst(3), as: UTF8.self)
    #expect(text.hasSuffix("\r\n"))
    let lines = text.components(separatedBy: "\r\n").dropLast()
    #expect(lines.count == 3)  // Kopf + Unterricht + Korrektur; laufender Eintrag fehlt
    #expect(lines[0] == "Datum;Beginn;Ende;Stunden;Tätigkeit;Klasse;Fach;Notiz;Herkunft")
    // Unterricht ohne Zeit sortiert vor dem Eintrag desselben Tages.
    #expect(lines[1] == "01.12.2026;;;0,75;Unterricht;8b;Mathe;;Stundenplan")
    #expect(lines[2] == "01.12.2026;19:00;21:00;2,00;Korrektur;9c;;\"KA 1; Teil \"\"2\"\"\";Uhr")
  }

  @Test("Stunden mit Komma und Rundung")
  func hoursFormatting() {
    let e = WorkTimeEntry(
      start: date(3, 8), end: date(3, 8, 20), activity: .preparation, createdAt: date(3, 8))
    let data = WorkTimeCSV.make(
      entries: [e], teaching: [], range: range, calendar: cal, labels: labels)
    let text = String(decoding: data.dropFirst(3), as: UTF8.self)
    #expect(text.contains("03.12.2026;08:00;08:20;0,33;Vorbereitung;;;;Manuell"))
  }

  @Test("Außerhalb des Zeitraums fehlt")
  func outsideRangeSkipped() {
    let e = WorkTimeEntry(
      start: date(10, 8), end: date(10, 9), activity: .preparation, createdAt: date(10, 8))
    let data = WorkTimeCSV.make(
      entries: [e], teaching: [], range: range, calendar: cal, labels: labels)
    let text = String(decoding: data.dropFirst(3), as: UTF8.self)
    #expect(text == WorkTimeCSV.header + "\r\n")
  }

  @Test("Über Mitternacht: eine Zeile je Tagesanteil, am Zeitraum abgeschnitten wie im Bericht")
  func splitsAtMidnightAndClipsToRange() {
    let e = WorkTimeEntry(
      start: date(7, 23), end: date(8, 1), activity: .grading, createdAt: date(7, 23))
    func lines(_ range: ClosedRange<CalendarDay>) -> [String] {
      let data = WorkTimeCSV.make(
        entries: [e], teaching: [], range: range, calendar: cal, labels: labels)
      return String(decoding: data.dropFirst(3), as: UTF8.self)
        .components(separatedBy: "\r\n").dropFirst().dropLast().map { $0 }
    }
    // Der Zeitraum endet am Starttag: nur 60 Minuten.
    #expect(lines(range) == ["07.12.2026;23:00;00:00;1,00;Korrektur;;;;Manuell"])
    // Der Zeitraum beginnt am Folgetag: nur der Anteil nach Mitternacht.
    let next = CalendarDay(year: 2026, month: 12, day: 8)...CalendarDay(year: 2026, month: 12, day: 9)
    #expect(lines(next) == ["08.12.2026;00:00;01:00;1,00;Korrektur;;;;Manuell"])
  }

  @Test("Klasse steht in Hand- und Stundenplan-Zeilen gleich geschrieben")
  func schoolClassSpelledTheSame() {
    let e = WorkTimeEntry(
      start: date(3, 8), end: date(3, 9), activity: .preparation, schoolClassText: " 08 B ",
      createdAt: date(3, 8))
    let data = WorkTimeCSV.make(
      entries: [e], teaching: [], range: range, calendar: cal, labels: labels)
    #expect(String(decoding: data.dropFirst(3), as: UTF8.self).contains(";Vorbereitung;8b;"))
  }

  @Test("Notiz mit CRLF oder LF wird in Anführungszeichen gesetzt")
  func quotesLineBreaks() {
    func csv(_ note: String) -> String {
      let e = WorkTimeEntry(
        start: date(3, 8), end: date(3, 9), activity: .preparation, note: note,
        createdAt: date(3, 8))
      let data = WorkTimeCSV.make(
        entries: [e], teaching: [], range: range, calendar: cal, labels: labels)
      return String(decoding: data.dropFirst(3), as: UTF8.self)
    }
    #expect(csv("a\r\nb").contains(";\"a\r\nb\";"))
    #expect(csv("a\nb").contains(";\"a\nb\";"))
    #expect(csv("a\rb").contains(";\"a\rb\";"))
  }

  @Test("Zeilen nach Beginn sortiert, auch über Tage und Quellen")
  func sortedByStartAcrossDays() {
    func e(_ d: Int, _ h: Int) -> WorkTimeEntry {
      WorkTimeEntry(
        start: date(d, h), end: date(d, h + 1), activity: .preparation, createdAt: date(d, h))
    }
    let lesson = TeachingSession(
      day: CalendarDay(year: 2026, month: 12, day: 2),
      time: TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 8, minute: 45), minutes: 45,
      schoolClass: SchoolClass("8b"), subject: Subject("Mathe"))
    let data = WorkTimeCSV.make(
      entries: [e(3, 9), e(1, 15), e(2, 10), e(1, 8)], teaching: [lesson], range: range,
      calendar: cal, labels: labels)
    let lines = String(decoding: data.dropFirst(3), as: UTF8.self)
      .components(separatedBy: "\r\n").dropFirst().dropLast()
    #expect(
      lines.map { String($0.prefix(16)) } == [
        "01.12.2026;08:00", "01.12.2026;15:00", "02.12.2026;08:00", "02.12.2026;10:00",
        "03.12.2026;09:00",
      ])
  }
}
