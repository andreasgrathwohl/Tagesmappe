import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

// Erfundene Namen und die Klassen 8b und 9c (Datenhygiene).
private let class8b2026 = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026)
private let class8b2025 = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2025)
private let class9c2026 = ClassYear(schoolClass: SchoolClass("9c"), startYear: 2026)

private func plan(_ name: String, activatedAt: Date?) -> SeatingPlan {
  SeatingPlan(
    name: name, roomName: nil, layout: SeatingLayout(text: "xx.xx/xx.xx")!, arrangement: SeatingArrangement(),
    seed: nil, activatedAt: activatedAt, updatedAt: Date(timeIntervalSince1970: 0))
}

@MainActor @Suite struct SeatingStoreTests {
  @Test("ADR-0021: Wer aus der Liste geht, nimmt seine Regeln mit, sein Platz verschwindet beim Lesen")
  func removeStudentRemovesRules() throws {
    let store = try makeStore()
    let maxM = Student(displayName: "Max M.", position: 0)
    let tom = Student(displayName: "Tom B.", position: 1)
    try store.saveStudent(maxM, classYear: class8b2026, displayClass: "8b")
    try store.saveStudent(tom, classYear: class8b2026, displayClass: "8b")
    try store.saveRule(StoredSeatingRule(rule: .apart(maxM.id, tom.id)), classYear: class8b2026)
    try store.saveRule(StoredSeatingRule(rule: .front(student: maxM.id)), classYear: class8b2026)
    let front = StoredSeatingRule(rule: .front(student: tom.id))
    try store.saveRule(front, classYear: class8b2026)
    var seated = plan("Ab Herbst", activatedAt: nil)
    seated.arrangement = SeatingArrangement(seats: [
      SeatPosition(row: 0, column: 0): maxM.id, SeatPosition(row: 0, column: 1): tom.id,
    ])
    try store.saveSeatingPlan(seated, classYear: class8b2026)

    try store.removeStudent(id: maxM.id)

    #expect(try store.students(of: class8b2026).map(\.displayName) == ["Tom B."])
    #expect(try store.rules(of: class8b2026) == [front])
    let stored = try #require(try store.seatingPlans(of: class8b2026).first)
    #expect(stored.arrangement.seats == [SeatPosition(row: 0, column: 1): tom.id])
  }

  @Test("Sitzplan mit U-Tischen: Tischangaben und Vorne-Reihen überstehen Speichern und Lesen")
  func testSeatingPlanRecordRoundTripsTables() throws {
    let store = try makeStore()
    let base = SeatingLayout(text: "xxx/x.x/x.x")!
    let tables = [
      SeatingTable(seats: [SeatPosition(row: 0, column: 0), SeatPosition(row: 0, column: 1)], orientation: .horizontal, kind: .double),
      SeatingTable(seats: [SeatPosition(row: 0, column: 2), SeatPosition(row: 1, column: 2)], orientation: .vertical, kind: .double),
      SeatingTable(seats: [SeatPosition(row: 1, column: 0), SeatPosition(row: 2, column: 0)], orientation: .vertical, kind: .double),
      SeatingTable(seats: [SeatPosition(row: 2, column: 2)], orientation: .horizontal, kind: .single),
    ]
    let layout = base.withTables(tables, frontRows: 2)
    var original = plan("U-Form", activatedAt: nil)
    original.layout = layout
    try store.saveSeatingPlan(original, classYear: class8b2026)

    let stored = try #require(try store.seatingPlans(of: class8b2026).first)
    #expect(stored.layout == original.layout)
    #expect(stored.layout.tablesText != nil)
    #expect(stored.layout.frontRows == 2)
  }

  @Test("FR-22.7: Klassenliste löschen nimmt Personen, Regeln und Sitzpläne mit, die 9c bleibt")
  func removeClassListRemovesEverything() throws {
    let store = try makeStore()
    let lena = Student(displayName: "Lena K.")
    let mia = Student(displayName: "Mia S.")
    try store.saveStudent(lena, classYear: class8b2026, displayClass: "8b")
    try store.saveStudent(mia, classYear: class9c2026, displayClass: "9c")
    try store.saveRule(StoredSeatingRule(rule: .alone(student: lena.id)), classYear: class8b2026)
    try store.saveRule(StoredSeatingRule(rule: .alone(student: mia.id)), classYear: class9c2026)
    try store.saveSeatingPlan(plan("A", activatedAt: nil), classYear: class8b2026)
    try store.saveSeatingPlan(plan("B", activatedAt: nil), classYear: class9c2026)

    try store.removeClassList(class8b2026)

    #expect(try store.students(of: class8b2026).isEmpty)
    #expect(try store.rules(of: class8b2026).isEmpty)
    #expect(try store.seatingPlans(of: class8b2026).isEmpty)
    #expect(try store.students(of: class9c2026).map(\.displayName) == ["Mia S."])
    #expect(try store.rules(of: class9c2026).count == 1)
    #expect(try store.seatingPlans(of: class9c2026).map(\.name) == ["B"])
    #expect(try store.modelContext.fetchCount(FetchDescriptor<StudentRecord>()) == 1)
  }

  @Test("FR-22.1: Die 36. Person wird abgelehnt, Umbenennen geht weiter")
  func thirtySixthStudentIsRejected() throws {
    let store = try makeStore()
    var first: Student?
    for index in 0..<SeatingGenerator.studentLimit {
      let student = Student(displayName: "Person \(index + 1)", position: index)
      if index == 0 { first = student }
      try store.saveStudent(student, classYear: class8b2026, displayClass: "8b")
    }
    #expect(throws: SeatingStoreError.studentLimitReached(limit: 35)) {
      try store.saveStudent(Student(displayName: "Tom B."), classYear: class8b2026, displayClass: "8b")
    }
    var renamed = try #require(first)
    renamed.displayName = "  Max M.  "
    try store.saveStudent(renamed, classYear: class8b2026, displayClass: "8b")
    #expect(try store.students(of: class8b2026).first?.displayName == "Max M.")
    #expect(try store.students(of: class8b2026).count == 35)
    #expect(throws: SeatingStoreError.invalidName) {
      try store.saveStudent(Student(displayName: "   "), classYear: class9c2026, displayClass: "9c")
    }
  }

  @Test("FR-22.5: Aktuell ist der zuletzt aktivierte Sitzplan")
  func currentPlanIsLatestActivated() throws {
    let store = try makeStore()
    try store.saveStudent(Student(displayName: "Lena K."), classYear: class8b2026, displayClass: "8b")
    #expect(try store.currentSeatingPlan(of: class8b2026) == nil)
    let older = plan("Herbst", activatedAt: Date(timeIntervalSince1970: 1_000))
    let newer = plan("Winter", activatedAt: Date(timeIntervalSince1970: 2_000))
    try store.saveSeatingPlan(newer, classYear: class8b2026)
    try store.saveSeatingPlan(older, classYear: class8b2026)
    try store.saveSeatingPlan(plan("Entwurf", activatedAt: nil), classYear: class8b2026)
    #expect(try store.currentSeatingPlan(of: class8b2026)?.id == newer.id)
    var reactivated = older
    reactivated.activatedAt = Date(timeIntervalSince1970: 3_000)
    try store.saveSeatingPlan(reactivated, classYear: class8b2026)
    #expect(try store.currentSeatingPlan(of: class8b2026)?.id == older.id)
    #expect(try store.seatingPlans(of: class8b2026).map(\.name) == ["Entwurf", "Herbst", "Winter"])
  }

  @Test("UI-38: Alle Klassen auf einmal gelesen ergibt je Klasse dasselbe wie einzeln, gelöschte Personen fehlen")
  func plansByClassMatchSingleReads() throws {
    let store = try makeStore()
    let lena = Student(displayName: "Lena K.", position: 0)
    let tom = Student(displayName: "Tom B.", position: 1)
    try store.saveStudent(lena, classYear: class8b2026, displayClass: "8b")
    try store.saveStudent(tom, classYear: class8b2026, displayClass: "8b")
    try store.saveStudent(Student(displayName: "Max M."), classYear: class9c2026, displayClass: "9c")
    var winter = plan("Winter", activatedAt: nil)
    winter.arrangement = SeatingArrangement(seats: [
      SeatPosition(row: 0, column: 0): lena.id, SeatPosition(row: 0, column: 1): tom.id,
    ])
    try store.saveSeatingPlan(winter, classYear: class8b2026)
    try store.saveSeatingPlan(plan("Herbst", activatedAt: nil), classYear: class8b2026)
    try store.saveSeatingPlan(plan("Alt", activatedAt: nil), classYear: class8b2025)
    try store.removeStudent(id: tom.id)
    let all = try store.seatingPlansByClass()
    #expect(Set(all.keys) == [class8b2026, class8b2025])
    #expect(try all[class8b2026] == store.seatingPlans(of: class8b2026))
    #expect(all[class8b2026]?.last?.arrangement.seats.values.sorted { $0.uuidString < $1.uuidString } == [lena.id])
  }

  @Test("FR-22.1: 8b in 2025 und 8b in 2026 sind zwei Klassenlisten")
  func classListsAreSeparatedByYear() throws {
    let store = try makeStore()
    try store.saveStudent(Student(displayName: "Max M."), classYear: class8b2025, displayClass: "8b")
    try store.saveStudent(Student(displayName: "Lena K."), classYear: class8b2026, displayClass: "8b")
    try store.saveStudent(Student(displayName: "Tom B."), classYear: class8b2026, displayClass: "8b")
    let lists = try store.classLists()
    #expect(lists.map(\.classYear) == [class8b2025, class8b2026])
    #expect(lists.map(\.studentCount) == [1, 2])
    #expect(lists.map(\.displayClass) == ["8b", "8b"])
    #expect(try store.students(of: class8b2025).map(\.displayName) == ["Max M."])
  }

  @Test("Schuljahr: eingerichtetes Schuljahr zählt, sonst ab August das Kalenderjahr")
  func currentStartYearUsesSchoolYears() throws {
    let store = try makeStore()
    #expect(try store.currentStartYear(today: CalendarDay(year: 2026, month: 12, day: 12)) == 2026)
    #expect(try store.currentStartYear(today: CalendarDay(year: 2027, month: 3, day: 1)) == 2026)
    try store.saveSchoolYear(
      SchoolYear(
        firstDay: CalendarDay(year: 2026, month: 9, day: 14),
        secondTermStart: CalendarDay(year: 2027, month: 2, day: 1),
        lastDay: CalendarDay(year: 2027, month: 7, day: 28)))
    #expect(try store.currentStartYear(today: CalendarDay(year: 2027, month: 7, day: 28)) == 2026)
  }
}
