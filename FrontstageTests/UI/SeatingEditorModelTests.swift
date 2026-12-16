import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

// Erfundene Namen und die Klasse 8b (Datenhygiene).
private let class8b = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026)
private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
private let names = ["Max M.", "Lena K.", "Tom B.", "Mia S.", "Ben A.", "Ida F.", "Leo P.", "Ella R."]

/// Eine Klassenliste mit `count` Personen in der Reihenfolge von `names`.
@MainActor private func storeWithStudents(_ count: Int = 8) throws -> (FakeSeatingStore, [Student]) {
  let store = FakeSeatingStore()
  for index in 0..<count {
    try store.saveStudent(
      Student(displayName: names[index], position: index), classYear: class8b, displayClass: "8b")
  }
  return (store, try store.students(of: class8b))
}

@MainActor private func makeModel(_ store: FakeSeatingStore, planID: UUID? = nil) -> SeatingEditorModel {
  SeatingEditorModel(store: store, classYear: class8b, planID: planID, now: { fixedNow }, makeSeed: { 42 })
}

/// Drei Reihen aus je zwei Doppeltischen: vorne vier Plätze.
private let smallRoom = SeatingPlan(
  name: "Klein", layout: SeatingLayout(text: "xx.xx/xx.xx/xx.xx")!, updatedAt: fixedNow)

@MainActor @Suite struct SeatingEditorModelTests {
  @Test("FR-22.4: Erzeugen setzt alle, ohne Regelverletzung, und speichert den Plan")
  func generateSeatsEveryone() throws {
    let (store, _) = try storeWithStudents()
    let model = makeModel(store)
    #expect(model.unseated.count == 8)
    #expect(model.plan.layout.seats.count == 32)
    model.generate()
    #expect(model.unseated.isEmpty)
    #expect(model.violations.isEmpty)
    #expect(model.problems.isEmpty)
    #expect(model.plan.seed == 42)
    #expect(try store.seatingPlans(of: class8b).map(\.id) == [model.plan.id])
    #expect(try store.seatingPlans(of: class8b).first?.arrangement.seats.count == 8)
  }

  @Test("FR-22.3: Unerfüllbar – der Plan bleibt, der Grund nennt die Zahlen")
  func generateKeepsPlanWhenImpossible() throws {
    let (store, students) = try storeWithStudents(5)
    let model = makeModel(store)
    model.copyLayout(from: smallRoom)
    model.generate()
    let before = model.plan.arrangement
    #expect(before.seats.count == 5)
    for student in students { model.addRule(.front(student: student.id)) }
    model.generate()
    #expect(model.plan.arrangement == before)
    #expect(try store.seatingPlans(of: class8b).first?.arrangement == before)
    let problem = try #require(model.problems.first)
    guard case .frontOverbooked(let required, let available, _) = problem else {
      Issue.record("erwartet frontOverbooked, war \(problem)")
      return
    }
    #expect(required == 5)
    #expect(available == 4)
    let text = model.problemText(problem)
    #expect(text.contains("5"))
    #expect(text.contains("4"))
  }

  @Test("FR-22.4: Ein Tausch von Hand, der eine Regel bricht, bleibt und zeigt die Regel")
  func manualSwapShowsViolation() throws {
    let (store, students) = try storeWithStudents()
    let maxM = students[0].id
    let tom = students[2].id
    let model = makeModel(store)
    model.addRule(.apart(maxM, tom))
    model.generate()
    #expect(model.violations.isEmpty)
    let seatOfMax = try #require(model.plan.arrangement.seat(of: maxM))
    let seatOfTom = try #require(model.plan.arrangement.seat(of: tom))
    let neighbor = try #require(model.plan.layout.neighbors(of: seatOfMax).first)
    model.swap(seatOfTom, neighbor)
    #expect(model.plan.arrangement.seats[neighbor] == tom)
    #expect(model.violations == [.apart(tom, maxM)])
    #expect(model.flaggedSeats == [seatOfMax, neighbor])
  }

  @Test("FR-22.2: Ein entfernter Platz macht die Person dort zu „ohne Platz“")
  func removedSeatUnseatsStudent() throws {
    let (store, students) = try storeWithStudents()
    let model = makeModel(store)
    model.generate()
    let lena = students[1].id
    let seat = try #require(model.plan.arrangement.seat(of: lena))
    model.setMode(.layout)
    model.tap(seat)
    #expect(!model.plan.layout.hasSeat(at: seat))
    #expect(model.unseated.map(\.id) == [lena])
    // Zurück in der Belegung: Person wählen, dann einen freien Platz antippen.
    model.setMode(.seating)
    let free = try #require(model.plan.layout.seats.first { model.plan.arrangement.seats[$0] == nil })
    model.selectUnseated(lena)
    model.tap(free)
    #expect(model.unseated.isEmpty)
    #expect(model.plan.arrangement.seats[free] == lena)
  }

  @Test("FR-22.4: Festhalten legt die Regel „fester Platz“ an, erneutes Erzeugen hält sie ein")
  func pinCreatesFixedSeatRule() throws {
    let (store, students) = try storeWithStudents()
    var seeds: [UInt64] = [7, 99]
    let model = SeatingEditorModel(
      store: store, classYear: class8b, planID: nil, now: { fixedNow }, makeSeed: { seeds.removeFirst() })
    model.generate()
    let mia = students[3].id
    let seat = try #require(model.plan.arrangement.seat(of: mia))
    model.pin(seat)
    #expect(model.rules.map(\.rule) == [.fixedSeat(student: mia, seat: seat)])
    #expect(model.isPinned(seat))
    model.generate()
    #expect(model.plan.seed == 99)
    #expect(model.plan.arrangement.seat(of: mia) == seat)
  }

  @Test("UI-24: Der Grund für „unerfüllbar“ verfällt, sobald sich Sitzregeln oder Aufbau ändern")
  func problemsExpireWhenInputsChange() throws {
    let (store, students) = try storeWithStudents(5)
    let model = makeModel(store)
    model.copyLayout(from: smallRoom)
    for student in students { model.addRule(.front(student: student.id)) }
    model.generate()
    #expect(!model.problems.isEmpty)
    let last = try #require(model.rules.last)
    model.setRuleEnabled(last.id, false)
    #expect(model.problems.isEmpty)
    // Erneut unerfüllbar machen, dann den Aufbau ändern.
    model.setRuleEnabled(last.id, true)
    model.generate()
    #expect(!model.problems.isEmpty)
    model.toggleSeat(at: SeatPosition(row: 2, column: 0))
    #expect(model.problems.isEmpty)
  }

  @Test("FR-22.3: Eine ausgeschaltete Regel zählt nicht")
  func disabledRuleIsIgnored() throws {
    let (store, students) = try storeWithStudents(5)
    let model = makeModel(store)
    model.copyLayout(from: smallRoom)
    for student in students { model.addRule(.front(student: student.id)) }
    model.generate()
    #expect(!model.problems.isEmpty)
    let last = try #require(model.rules.last)
    model.setRuleEnabled(last.id, false)
    model.generate()
    #expect(model.problems.isEmpty)
    #expect(model.unseated.isEmpty)
    #expect(model.violations.isEmpty)
    #expect(try store.rules(of: class8b).count == 5)
  }

  @Test("FR-22.4: Aktivieren macht den Sitzplan zum aktuellen der Klasse")
  func activateMakesPlanCurrent() throws {
    let (store, _) = try storeWithStudents()
    let other = SeatingPlan(
      name: "Alt", layout: SeatingLayout(text: "xx")!, activatedAt: Date(timeIntervalSince1970: 0),
      updatedAt: fixedNow)
    try store.saveSeatingPlan(other, classYear: class8b)
    let model = makeModel(store)
    #expect(!model.isCurrent)
    model.activate()
    #expect(model.isCurrent)
    #expect(model.plan.activatedAt == fixedNow)
    #expect(try store.currentSeatingPlan(of: class8b)?.id == model.plan.id)
    #expect(model.otherPlans.map(\.id) == [other.id])
  }

  @Test("FR-22.10: Ein neuer Sitzplan beginnt mit der Vorlage „Reihen“, vier Reihen aus Doppeltischen")
  func newPlanStartsWithRowsTemplate() throws {
    let (store, _) = try storeWithStudents()
    let model = makeModel(store)
    #expect(model.plan.layout.text == "xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx")
    #expect(model.plan.layout.tablesText != nil)
    #expect(model.plan.layout == SeatingTemplate.rows(rowCount: 4, tablesPerRow: 4).layout(kind: .double))
  }

  @Test("FR-22.10: Eine Vorlage ersetzt den Aufbau, leert die Belegung und behält die Regeln")
  func applyTemplateClearsAssignmentsKeepsRules() throws {
    let (store, students) = try storeWithStudents()
    let model = makeModel(store)
    model.generate()
    let maxM = students[0].id
    let tom = students[2].id
    model.addRule(.apart(maxM, tom))
    let seat = try #require(model.plan.arrangement.seat(of: maxM))
    model.pin(seat)
    let rulesBefore = model.rules
    #expect(rulesBefore.count == 2)
    let layout = try #require(SeatingTemplate.groups(groupCount: 4, seatsPerGroup: 4).layout(kind: .double))
    #expect(model.templateImpact(of: layout).clearsAssignments)

    model.applyTemplate(layout)

    #expect(model.plan.layout == layout)
    #expect(model.plan.arrangement.seats.isEmpty)
    #expect(model.unseated.count == 8)
    #expect(model.rules == rulesBefore)
    let stored = try #require(try store.seatingPlans(of: class8b).first(where: { $0.id == model.plan.id }))
    #expect(stored.layout == layout)
    #expect(stored.arrangement.seats.isEmpty)
    #expect(try store.rules(of: class8b).count == 2)
    #expect(model.templateImpact(of: layout).clearsAssignments == false)
  }

  @Test("FR-22.10: Die Rückfrage zählt feste Plätze, die es im neuen Aufbau nicht gibt")
  func templateImpactCountsLostFixedSeats() throws {
    let (store, students) = try storeWithStudents()
    let model = makeModel(store)
    let first = SeatPosition(row: 0, column: 0)
    let second = SeatPosition(row: 3, column: 10)
    // Beide Plätze gibt es im Startaufbau (vier Reihen Doppeltische, elf Spalten).
    #expect(model.plan.layout.hasSeat(at: first))
    #expect(model.plan.layout.hasSeat(at: second))
    model.addRule(.fixedSeat(student: students[0].id, seat: first))
    model.addRule(.fixedSeat(student: students[1].id, seat: second))
    // Ausgeschaltete Regeln zählen nicht.
    model.addRule(.fixedSeat(student: students[2].id, seat: SeatPosition(row: 3, column: 9)))
    let disabled = try #require(model.rules.last)
    model.setRuleEnabled(disabled.id, false)

    let layout = try #require(SeatingTemplate.uShape(backTables: 3, sideTables: 1).layout(kind: .double))
    let missing = [first, second].filter { !layout.hasSeat(at: $0) }.count
    // Die Vorlage ist so gewählt, dass genau einer der beiden festen Plätze fehlt.
    #expect(missing == 1)
    #expect(!layout.hasSeat(at: SeatPosition(row: 3, column: 9)))

    let impact = model.templateImpact(of: layout)
    #expect(impact == SeatingEditorModel.TemplateImpact(clearsAssignments: false, fixedSeatsWithoutSeat: missing))
    #expect(!impact.isEmpty)
    #expect(model.templateImpact(of: model.plan.layout).isEmpty)
  }
}
