import Foundation
import Testing

@testable import FrontstageCore

/// Auftrag aus `sameSeedSameArrangement` und `goldenSeed42`: 28 Personen, vier Reihen.
private func classOf28(seed: UInt64) -> SeatingRequest {
  var rules: [SeatingRule] = (1...4).map { .front(student: studentID($0)) }
  rules.append(.apart(studentID(5), studentID(6)))
  rules.append(.alone(student: studentID(7)))
  return request(layout: rows("xx.xx.xx.xx", 4), count: 28, rules: rules, seed: seed)
}

/// Goldwert für Startwert 42 (Review Focus 1). Ändert er sich, hängt das Ergebnis an der Reihenfolge einer
/// Hash-Sammlung oder der Generator hat sich geändert: Ursache suchen, nicht den Wert anpassen.
/// Kurzform je Platz „Reihe,Spalte=Personennummer“.
private let golden42 = [
  "0,0=8", "0,1=3", "0,3=2", "0,4=4", "0,6=18", "0,7=24", "0,9=1", "0,10=20", "1,0=28", "1,1=23", "1,4=7",
  "1,6=25", "1,7=22", "1,9=15", "1,10=16", "2,0=6", "2,1=19", "2,3=27", "2,4=21", "2,6=17", "2,9=5",
  "2,10=12", "3,0=9", "3,1=13", "3,3=11", "3,4=26", "3,6=10", "3,9=14"
].map { item -> String in
  let parts = item.split(separator: "=")
  return "\(parts[0])=\(studentID(Int(parts[1])!).uuidString)"
}.joined(separator: ";")

@Suite("Seating Generator") struct SeatingGeneratorTests {
  @Test func everyStudentGetsOneSeat() {
    let layout = layout("xx.xx/xx.xx")
    for seed in UInt64(1)...20 {
      let result = seated(SeatingGenerator.generate(request(layout: "xx.xx/xx.xx", count: 6, seed: seed)))
      #expect(result.arrangement.seats.count == 6)
      #expect(Set(result.arrangement.seats.values) == Set(students(6).map(\.id)))
      #expect(result.arrangement.seats.keys.allSatisfy { layout.hasSeat(at: $0) })
    }
  }

  @Test func frontRuleForcesFrontRow() {
    for seed in UInt64(1)...20 {
      let rules: [SeatingRule] = [.front(student: A), .front(student: B)]
      let result = seated(SeatingGenerator.generate(request(layout: "xx/xx", count: 4, rules: rules, seed: seed)))
      #expect(result.arrangement.seat(of: A)?.row == 0)
      #expect(result.arrangement.seat(of: B)?.row == 0)
    }
  }

  @Test func apartNeverAdjacent() {
    for seed in UInt64(1)...50 {
      let req = request(
        layout: "xx.xx/xx.xx", count: 8, rules: [.apart(A, B), .apart(A, C), .apart(B, C)], seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      #expect(SeatingGenerator.violations(of: result.arrangement, request: req).isEmpty)
    }
  }

  @Test func aloneForcedToSingleDesk() {
    for seed in UInt64(1)...10 {
      let result = seated(
        SeatingGenerator.generate(request(layout: "xx.x", count: 3, rules: [.alone(student: A)], seed: seed)))
      #expect(result.arrangement.seat(of: A) == seat(0, 3))
    }
  }

  @Test func aloneKeepsNeighborFree() {
    let layout = layout("xx.xx")
    for seed in UInt64(1)...20 {
      let result = seated(
        SeatingGenerator.generate(request(layout: "xx.xx", count: 3, rules: [.alone(student: A)], seed: seed)))
      let own = try! #require(result.arrangement.seat(of: A))
      #expect(layout.neighbors(of: own).allSatisfy { result.arrangement.seats[$0] == nil })
    }
  }

  @Test func fixedSeatRespected() {
    for seed in UInt64(1)...20 {
      let rules: [SeatingRule] = [.fixedSeat(student: D, seat: seat(1, 3))]
      let result = seated(
        SeatingGenerator.generate(request(layout: "xx.xx/xx.xx", count: 8, rules: rules, seed: seed)))
      #expect(result.arrangement.seat(of: D) == seat(1, 3))
    }
  }

  @Test func violationsOfManualSwap() {
    let req = request(layout: "xx.xx/xx.xx", count: 8, rules: [.apart(A, B), .apart(A, C), .apart(B, C)], seed: 3)
    var arrangement = seated(SeatingGenerator.generate(req)).arrangement
    let seatOfB = try! #require(arrangement.seat(of: B))
    let neighborOfB = try! #require(req.layout.neighbors(of: seatOfB).first)
    arrangement.swap(try! #require(arrangement.seat(of: A)), neighborOfB)
    #expect(SeatingGenerator.violations(of: arrangement, request: req) == [.apart(A, B)])
  }

  @Test func violationsOfUnseatedStudents() {
    let req = request(
      layout: "xx", count: 2, rules: [.front(student: A), .fixedSeat(student: B, seat: seat(0, 1)), .alone(student: B)])
    #expect(
      SeatingGenerator.violations(of: SeatingArrangement(), request: req)
        == [.front(student: A), .fixedSeat(student: B, seat: seat(0, 1))])
  }

  @Test func sameSeedSameArrangement() {
    let first = seated(SeatingGenerator.generate(classOf28(seed: 42)))
    let second = seated(SeatingGenerator.generate(classOf28(seed: 42)))
    #expect(first == second)
    #expect(SeatingGenerator.violations(of: first.arrangement, request: classOf28(seed: 42)).isEmpty)
    let others = (UInt64(43)...47).map { seated(SeatingGenerator.generate(classOf28(seed: $0))).arrangement }
    #expect(others.contains { $0 != first.arrangement })
  }

  @Test func arrangementIndependentOfInputOrder() {
    let forward = classOf28(seed: 42)
    var backward = forward
    backward.students.reverse()
    backward.rules.reverse()
    #expect(
      seated(SeatingGenerator.generate(forward)).arrangement
        == seated(SeatingGenerator.generate(backward)).arrangement)
  }

  @Test func goldenSeed42() {
    let text = seated(SeatingGenerator.generate(classOf28(seed: 42))).arrangement.text
    #expect(text == golden42)
  }

  @Test func apartRespectedOnUShapeSide() {
    let u = SeatingLayout(
      text: "..../x..x/x..x/xxxx", tablesText: "dv:1.0,2.0;dv:1.3,2.3;dh:3.0,3.1;dh:3.2,3.3", frontRows: nil)!
    let rules: [SeatingRule] = [.apart(A, B), .fixedSeat(student: A, seat: seat(1, 0))]
    for seed in UInt64(1)...20 {
      let req = SeatingRequest(layout: u, students: students(6), rules: rules, seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      #expect(result.arrangement.seat(of: B) != seat(2, 0))
      #expect(SeatingGenerator.violations(of: result.arrangement, request: req).isEmpty)
    }
  }

  @Test func frontUsesFrontRows() {
    let two = SeatingLayout(text: "xxxx/xxxx/xxxx", tablesText: nil, frontRows: 2)!
    // acht Personen mit „vorne“ passen nur, wenn beide ersten Reihen zählen
    let rules = (1...8).map { SeatingRule.front(student: studentID($0)) }
    for seed in UInt64(1)...20 {
      let req = SeatingRequest(layout: two, students: students(10), rules: rules, seed: seed)
      let result = seated(SeatingGenerator.generate(req))
      for n in 1...8 { #expect((result.arrangement.seat(of: studentID(n))?.row ?? 9) < 2) }
    }
  }
}
