import Foundation
import Testing

@testable import FrontstageCore

/// Auftrag mit Personen gegebenen Geschlechts (Nummer 1 bis n in der Reihenfolge der Liste).
private func genderRequest(
  layout text: String, genders: [Gender?], rules: [SeatingRule], seed: UInt64 = 1,
  expansionLimit: Int = SeatingGenerator.defaultExpansionLimit
) -> SeatingRequest {
  let people = genders.enumerated().map { student($0.offset + 1, gender: $0.element) }
  return SeatingRequest(
    layout: layout(text), students: people, rules: rules, seed: seed, expansionLimit: expansionLimit)
}

/// 35 Personen in fünf Reihen mit vielen Regeln (ungerade Nummern `female`, gerade `male`).
private func classOf35(seed: UInt64, expansionLimit: Int = SeatingGenerator.defaultExpansionLimit)
  -> SeatingRequest
{
  var rules: [SeatingRule] = (1...6).map { .front(student: studentID($0)) }
  rules += [
    .apart(studentID(7), studentID(8)), .apart(studentID(9), studentID(10)),
    .apart(studentID(11), studentID(12)), .apart(studentID(13), studentID(14)),
    .alone(student: studentID(15)), .alone(student: studentID(16)), .alternateGender,
  ]
  let genders: [Gender?] = (1...35).map { $0 % 2 == 1 ? .female : .male }
  return genderRequest(
    layout: rows("xx.xx.xx.xx", 5), genders: genders, rules: rules, seed: seed, expansionLimit: expansionLimit)
}

@Suite("Seating Wishes") struct SeatingWishTests {
  @Test func alternateGenderMixesDoubleDesks() {
    let genders: [Gender?] = [.female, .female, .female, .female, .male, .male, .male, .male]
    for seed in UInt64(1)...20 {
      let req = genderRequest(layout: "xx.xx/xx.xx", genders: genders, rules: [.alternateGender], seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      #expect(result.unmetWishes.isEmpty)
      for table in req.layout.tables() {
        let tableGenders = Set(table.compactMap { result.arrangement.seats[$0] }.map { genders[Int($0.uuidString.suffix(12))! - 1] })
        #expect(tableGenders == [.female, .male])
      }
    }
  }

  @Test("„Vorne bis Reihe 2“: Reihe 2 kostet nichts, Reihe 3 eine Reihe Abstand")
  func frontPenaltyUsesSameDefinitionAsMiss() {
    let room = SeatingLayout(text: "xx/xx/xx", tablesText: nil, frontRows: 2)!
    let req = SeatingRequest(
      layout: room, students: students(1), rules: [.preferFront(student: A)], seed: 1)
    let second = SeatingArrangement(seats: [seat(1, 0): A])
    #expect(SeatingGenerator.wishMisses(of: second, request: req).isEmpty)
    #expect(SeatingGenerator.wishPenalty(of: second, request: req) == 0)
    let third = SeatingArrangement(seats: [seat(2, 0): A])
    #expect(SeatingGenerator.wishMisses(of: third, request: req) == [.notInFront(A)])
    #expect(SeatingGenerator.wishPenalty(of: third, request: req) == 3)
  }

  @Test func unknownGenderIsNeutral() {
    let req = genderRequest(layout: "xx", genders: [nil, nil], rules: [.alternateGender])
    let arrangement = SeatingArrangement(seats: [seat(0, 0): A, seat(0, 1): B])
    #expect(SeatingGenerator.wishPenalty(of: arrangement, request: req) == 0)
    #expect(SeatingGenerator.wishMisses(of: arrangement, request: req).isEmpty)
  }

  @Test func sameGenderWithoutWishIsNoMiss() {
    let req = genderRequest(layout: "xx", genders: [.female, .female], rules: [])
    let arrangement = SeatingArrangement(seats: [seat(0, 0): A, seat(0, 1): B])
    #expect(SeatingGenerator.wishPenalty(of: arrangement, request: req) == 0)
    #expect(SeatingGenerator.wishMisses(of: arrangement, request: req).isEmpty)
  }

  @Test func unevenGendersReportMisses() {
    let req = genderRequest(layout: "xx.xx", genders: [.female, .female, .female, .male], rules: [.alternateGender])
    let result = seated(SeatingGenerator.generate(req))
    let sameGender = result.unmetWishes.filter {
      if case .sameGenderNeighbors = $0 { return true }
      return false
    }
    #expect(sameGender.count == 1)
  }

  @Test func preferFrontMovesForward() {
    for seed in UInt64(1)...10 {
      let result = seated(
        SeatingGenerator.generate(request(layout: "x/x/x", count: 3, rules: [.preferFront(student: C)], seed: seed)))
      #expect(result.arrangement.seat(of: C) == seat(0, 0))
      #expect(result.unmetWishes.isEmpty)
    }
  }

  @Test func preferFrontMissReported() {
    let result = seated(
      SeatingGenerator.generate(request(layout: "x/x", count: 2, rules: [.front(student: A), .preferFront(student: B)])))
    #expect(result.unmetWishes == [.notInFront(B)])
  }

  @Test func wishNeverBreaksHardRule() {
    for seed in UInt64(1)...20 {
      let req = genderRequest(
        layout: "xx.xx", genders: [.female, .male, .female, .female], rules: [.apart(A, B), .alternateGender],
        seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      let seatOfA = try! #require(result.arrangement.seat(of: A))
      #expect(!req.layout.neighbors(of: seatOfA).contains { result.arrangement.seats[$0] == B })
      #expect(SeatingGenerator.violations(of: result.arrangement, request: req).isEmpty)
      #expect(result.unmetWishes.count == 1)
      if case .sameGenderNeighbors(let first, let second) = result.unmetWishes.first {
        #expect(first == A || second == A)
      } else {
        Issue.record("erwartet: ein Paar gleichen Geschlechts")
      }
    }
  }

  @Test func wishesAreDeterministic() {
    let first = SeatingGenerator.generate(classOf35(seed: 9))
    let second = SeatingGenerator.generate(classOf35(seed: 9))
    #expect(first == second)
  }

  @Test func unsatisfiableNamesBlockingRules() {
    let rules: [SeatingRule] = [.apart(A, B), .apart(A, C), .apart(A, D)]
    #expect(
      SeatingGenerator.generate(request(layout: "xx/xx", count: 4, rules: rules))
        == .impossible([.noArrangement(blocking: rules)]))
  }

  @Test func thirtyFiveStudentsWithinLimit() {
    for seed in UInt64(1)...10 {
      let req = classOf35(seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      #expect(SeatingGenerator.violations(of: result.arrangement, request: req).isEmpty)
      #expect(result.expansions <= 200_000)
      #expect(result.arrangement.seats.count == 35)
    }
  }

  @Test func expansionLimitEndsSearch() {
    #expect(SeatingGenerator.generate(classOf35(seed: 1, expansionLimit: 1)) == .impossible([.searchLimitReached]))
  }
}
