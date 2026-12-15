import Foundation

extension SeatingGenerator {
  /// Vorprüfung durch Zählen; sie sucht nicht. Leer heißt nicht, dass es einen Sitzplan gibt, nur dass nichts
  /// offensichtlich dagegen spricht. Regeln mit unbekannten Personen und Wünsche zählen nicht.
  public static func precheck(_ request: SeatingRequest) -> [SeatingProblem] {
    var problems: [SeatingProblem] = []
    let layout = request.layout
    let seats = layout.seats
    let hard = request.hardRules

    if request.students.count > studentLimit {
      problems.append(.tooManyStudents(count: request.students.count, limit: studentLimit))
    }
    if request.students.count > seats.count {
      problems.append(.tooFewSeats(students: request.students.count, seats: seats.count))
    }

    // Feste Plätze, die es im Aufbau nicht gibt.
    var validFixed: [(rule: SeatingRule, student: UUID, seat: SeatPosition)] = []
    for rule in hard {
      guard case .fixedSeat(let student, let seat) = rule else { continue }
      if layout.hasSeat(at: seat) {
        validFixed.append((rule, student, seat))
      } else {
        problems.append(.seatMissing(rule: rule))
      }
    }
    let fixedStudents = Set(validFixed.map(\.student))

    // Vorne: Personen mit „vorne“ ohne festen Platz, dazu jeder belegte feste Platz in der ersten Reihe.
    var frontRules: [SeatingRule] = []
    var frontStudents: Set<UUID> = []
    var frontFixedSeats: Set<SeatPosition> = []
    var hasFrontRule = false
    for rule in hard {
      switch rule {
      case .front(let student):
        hasFrontRule = true
        if !fixedStudents.contains(student), frontStudents.insert(student).inserted {
          frontRules.append(rule)
        }
      case .fixedSeat(let student, let seat):
        if layout.isFront(seat), validFixed.contains(where: { $0.student == student && $0.seat == seat }) {
          frontFixedSeats.insert(seat)
          frontRules.append(rule)
        }
      default:
        continue
      }
    }
    let frontAvailable = seats.filter { layout.isFront($0) }.count
    let frontRequired = frontStudents.count + frontFixedSeats.count
    if hasFrontRule, frontRequired > frontAvailable {
      problems.append(.frontOverbooked(required: frontRequired, available: frontAvailable, rules: frontRules))
    }

    // Einzelplatz: obere Schranke je Zusammenhangskomponente des Nachbargraphen.
    var aloneRules: [SeatingRule] = []
    var aloneStudents: Set<UUID> = []
    for rule in hard {
      if case .alone(let student) = rule, aloneStudents.insert(student).inserted {
        aloneRules.append(rule)
      }
    }
    let aloneAvailable = aloneCapacity(of: layout)
    if aloneStudents.count > aloneAvailable {
      problems.append(
        .aloneOverbooked(required: aloneStudents.count, available: aloneAvailable, rules: aloneRules))
    }

    problems.append(contentsOf: contradictions(hard: hard, validFixed: validFixed, layout: layout))
    return problems
  }

  /// Wie viele Personen höchstens allein sitzen können (obere Schranke): je Zusammenhangskomponente des
  /// Nachbargraphen bei vollständigem Graphen 1, bei Grad höchstens 2 (Pfad oder Ring) `(n + 1) / 2`, sonst `n`.
  private static func aloneCapacity(of layout: SeatingLayout) -> Int {
    let neighborsOf = Dictionary(
      uniqueKeysWithValues: layout.seats.map { seat in (seat, layout.neighbors(of: seat)) })
    var visited: Set<SeatPosition> = []
    var total = 0
    for start in layout.seats where !visited.contains(start) {
      var component: [SeatPosition] = []
      var stack = [start]
      visited.insert(start)
      while let seat = stack.popLast() {
        component.append(seat)
        for next in neighborsOf[seat] ?? [] where visited.insert(next).inserted { stack.append(next) }
      }
      let count = component.count
      let degrees = component.map { (neighborsOf[$0] ?? []).count }
      if degrees.allSatisfy({ $0 == count - 1 }) {
        total += 1
      } else if degrees.allSatisfy({ $0 <= 2 }) {
        total += (count + 1) / 2
      } else {
        total += count
      }
    }
    return total
  }

  /// Regeln, die sich direkt ausschließen; je Widerspruch die beteiligten Regeln in der Reihenfolge der Eingabe.
  private static func contradictions(
    hard: [SeatingRule], validFixed: [(rule: SeatingRule, student: UUID, seat: SeatPosition)],
    layout: SeatingLayout
  ) -> [SeatingProblem] {
    var found: [[SeatingRule]] = []
    func inInputOrder(_ rules: [SeatingRule]) -> [SeatingRule] {
      hard.filter { rule in rules.contains(rule) }
    }

    // Zwei Personen auf demselben festen Platz, oder eine Person mit zwei festen Plätzen.
    for (i, first) in validFixed.enumerated() {
      for second in validFixed[(i + 1)...] {
        if first.seat == second.seat && first.student != second.student
          || first.student == second.student && first.seat != second.seat
        {
          found.append(inInputOrder([first.rule, second.rule]))
        }
      }
    }

    // Erster fester Platz je Person (für die übrigen Prüfungen).
    var seatOf: [UUID: (rule: SeatingRule, seat: SeatPosition)] = [:]
    for item in validFixed where seatOf[item.student] == nil {
      seatOf[item.student] = (item.rule, item.seat)
    }

    for rule in hard {
      switch rule {
      case .front(let student):
        if let fixed = seatOf[student], !layout.isFront(fixed.seat) {
          found.append(inInputOrder([rule, fixed.rule]))
        }
      case .apart(let first, let second):
        if first != second, let a = seatOf[first], let b = seatOf[second],
          layout.neighbors(of: a.seat).contains(b.seat)
        {
          found.append(inInputOrder([rule, a.rule, b.rule]))
        }
      case .alone(let student):
        guard let own = seatOf[student] else { continue }
        let neighborSeats = layout.neighbors(of: own.seat)
        for other in validFixed where other.student != student && neighborSeats.contains(other.seat) {
          found.append(inInputOrder([rule, own.rule, other.rule]))
        }
      default:
        continue
      }
    }
    return found.map { .contradiction(rules: $0) }
  }
}
