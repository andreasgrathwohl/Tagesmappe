import Foundation
import Testing

@testable import FrontstageCore

@Suite("Seating Precheck") struct SeatingPrecheckTests {
  @Test func tooFewSeats() {
    #expect(SeatingGenerator.precheck(request(layout: "xx/xx", count: 5)) == [.tooFewSeats(students: 5, seats: 4)])
  }

  @Test func tooManyStudents() {
    let problems = SeatingGenerator.precheck(request(layout: rows("xx.xx.xx.xx", 5), count: 36))
    #expect(problems.contains(.tooManyStudents(count: 36, limit: 35)))
  }

  @Test func frontOverbookedReported() {
    let fronts = (1...5).map { SeatingRule.front(student: studentID($0)) }
    let problems = SeatingGenerator.precheck(request(layout: "xxxx/xxxx", count: 8, rules: fronts))
    #expect(problems == [.frontOverbooked(required: 5, available: 4, rules: fronts)])
  }

  @Test func fixedFrontSeatCountsAsFront() {
    let rules: [SeatingRule] = [.front(student: A), .front(student: B), .fixedSeat(student: C, seat: seat(0, 0))]
    let problems = SeatingGenerator.precheck(request(layout: "xx/xx", count: 4, rules: rules))
    #expect(problems == [.frontOverbooked(required: 3, available: 2, rules: rules)])
  }

  @Test func aloneOverbooked() {
    let rules: [SeatingRule] = [.alone(student: A), .alone(student: B)]
    let problems = SeatingGenerator.precheck(request(layout: "xx", count: 2, rules: rules))
    #expect(problems == [.aloneOverbooked(required: 2, available: 1, rules: rules)])
  }

  @Test func seatMissing() {
    let rule = SeatingRule.fixedSeat(student: A, seat: seat(0, 1))
    #expect(SeatingGenerator.precheck(request(layout: "x.", count: 1, rules: [rule])) == [.seatMissing(rule: rule)])
  }

  @Test func contradictions() {
    let fixedA = SeatingRule.fixedSeat(student: A, seat: seat(0, 0))
    let fixedB = SeatingRule.fixedSeat(student: B, seat: seat(0, 1))
    let apart = SeatingRule.apart(A, B)
    #expect(
      SeatingGenerator.precheck(request(layout: "xx", count: 2, rules: [fixedA, fixedB, apart]))
        == [.contradiction(rules: [fixedA, fixedB, apart])])

    let front = SeatingRule.front(student: A)
    let back = SeatingRule.fixedSeat(student: A, seat: seat(1, 0))
    #expect(
      SeatingGenerator.precheck(request(layout: "x/x", count: 2, rules: [front, back]))
        == [.contradiction(rules: [front, back])])

    let sameB = SeatingRule.fixedSeat(student: B, seat: seat(0, 0))
    #expect(
      SeatingGenerator.precheck(request(layout: "xx", count: 2, rules: [fixedA, sameB]))
        == [.contradiction(rules: [fixedA, sameB])])
  }

  @Test func rulesWithUnknownStudentsAreIgnored() {
    let stranger = studentID(99)
    let rules: [SeatingRule] = [.front(student: stranger), .fixedSeat(student: stranger, seat: seat(5, 5))]
    #expect(SeatingGenerator.precheck(request(layout: "xx", count: 2, rules: rules)).isEmpty)
  }

  @Test func cleanRequestHasNoProblems() {
    let rules: [SeatingRule] = [.front(student: A), .apart(A, B)]
    #expect(SeatingGenerator.precheck(request(layout: "xx.xx/xx.xx", count: 8, rules: rules)).isEmpty)
  }

  @Test func frontCountsFrontRows() {
    let two = SeatingLayout(text: "xxxx/xxxx/xxxx", tablesText: nil, frontRows: 2)!
    let nine = (1...9).map { SeatingRule.front(student: studentID($0)) }
    let overbooked = SeatingRequest(layout: two, students: students(12), rules: nine, seed: 1)
    #expect(SeatingGenerator.precheck(overbooked) == [.frontOverbooked(required: 9, available: 8, rules: nine)])
    let eight = Array(nine.prefix(8))
    let fine = SeatingRequest(layout: two, students: students(12), rules: eight, seed: 1)
    #expect(SeatingGenerator.precheck(fine).isEmpty)
  }

  @Test func aloneCapacityUpperBound() {
    let rules: [SeatingRule] = [.alone(student: A), .alone(student: B)]
    let group = SeatingLayout(text: "xx/xx", tablesText: "gh:0.0,0.1,1.0,1.1", frontRows: nil)!
    let grouped = SeatingRequest(layout: group, students: students(2), rules: rules, seed: 1)
    #expect(SeatingGenerator.precheck(grouped) == [.aloneOverbooked(required: 2, available: 1, rules: rules)])
    // Reihe aus vier Plätzen ohne Tischangaben: wie bisher zwei
    #expect(SeatingGenerator.precheck(request(layout: "xxxx", count: 2, rules: rules)).isEmpty)
    let three = rules + [.alone(student: C)]
    #expect(
      SeatingGenerator.precheck(request(layout: "xxxx", count: 3, rules: three))
        == [.aloneOverbooked(required: 3, available: 2, rules: three)])
  }
}
