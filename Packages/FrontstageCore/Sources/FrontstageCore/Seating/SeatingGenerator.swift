import Foundation

/// Auftrag an den Generator: Raumaufbau, Personen, Regeln (nur eingeschaltete) und Startwert.
public struct SeatingRequest: Hashable, Sendable {
  public var layout: SeatingLayout
  public var students: [Student]
  public var rules: [SeatingRule]
  public var seed: UInt64
  /// Höchstzahl der Setzversuche, danach endet die Suche mit `.searchLimitReached`.
  public var expansionLimit: Int

  public init(
    layout: SeatingLayout, students: [Student], rules: [SeatingRule], seed: UInt64,
    expansionLimit: Int = SeatingGenerator.defaultExpansionLimit
  ) {
    self.layout = layout
    self.students = students
    self.rules = rules
    self.seed = seed
    self.expansionLimit = expansionLimit
  }

  /// Regeln, deren Personen alle im Auftrag stehen; Regeln mit unbekannten Personen werden überall übergangen.
  var applicableRules: [SeatingRule] {
    let known = Set(students.map(\.id))
    return rules.filter { rule in rule.students.allSatisfy { known.contains($0) } }
  }

  /// Anwendbare harte Regeln in der Reihenfolge der Eingabe.
  var hardRules: [SeatingRule] { applicableRules.filter { !$0.isWish } }
}

/// Warum es keinen Sitzplan gibt (FR-22.3). Nennt Zahlen und Regeln statt „geht nicht“.
public enum SeatingProblem: Hashable, Sendable {
  case tooManyStudents(count: Int, limit: Int)
  case tooFewSeats(students: Int, seats: Int)
  /// Mehr Personen müssen nach vorne (Regel „vorne“ oder fester Platz vorne), als vorne Plätze sind.
  case frontOverbooked(required: Int, available: Int, rules: [SeatingRule])
  /// Mehr Einzelplätze verlangt, als die Tische hergeben (je Tisch die Hälfte der Plätze, aufgerundet).
  case aloneOverbooked(required: Int, available: Int, rules: [SeatingRule])
  /// Der feste Platz fehlt im Aufbau.
  case seatMissing(rule: SeatingRule)
  /// Regeln, die sich direkt ausschließen.
  case contradiction(rules: [SeatingRule])
  /// Vollständig gesucht, kein Sitzplan; `blocking` sind die Regeln, ohne die es einen gäbe (kann leer sein).
  case noArrangement(blocking: [SeatingRule])
  case searchLimitReached
}

/// Ein unerfüllter Wunsch.
public enum SeatingWishMiss: Hashable, Sendable {
  /// Zwei Personen gleichen Geschlechts nebeneinander; die kleinere Kennung (`uuidString`) zuerst.
  case sameGenderNeighbors(UUID, UUID)
  case notInFront(UUID)
}

public struct SeatingResult: Hashable, Sendable {
  public let arrangement: SeatingArrangement
  public let unmetWishes: [SeatingWishMiss]
  /// Zahl der Setzversuche der Suche.
  public let expansions: Int

  public init(arrangement: SeatingArrangement, unmetWishes: [SeatingWishMiss], expansions: Int) {
    self.arrangement = arrangement
    self.unmetWishes = unmetWishes
    self.expansions = expansions
  }
}

public enum SeatingOutcome: Hashable, Sendable {
  case seated(SeatingResult)
  case impossible([SeatingProblem])
}

/// Erzeugt Sitzpläne (FR-22.3, FR-22.4). Deterministisch: gleicher Auftrag und gleicher Startwert ergeben denselben
/// Sitzplan, auf jedem Gerät und unabhängig von der Reihenfolge der Eingabe.
///
/// Ablauf: Vorprüfung durch Zählen, dann Rücksetzsuche (die am stärksten eingeschränkte Person zuerst), dann
/// Tauschsuche für die Wünsche. Nirgends wird über ein `Set` oder `Dictionary` gelaufen, ohne vorher zu sortieren:
/// deren Reihenfolge wechselt in Swift je Prozess.
public enum SeatingGenerator {
  public static let studentLimit = 35
  public static let defaultExpansionLimit = 200_000
  /// Suchgrenze je weggelassener Regel bei der Suche nach den verantwortlichen Regeln.
  static let blockingExpansionLimit = 20_000

  public static func generate(_ request: SeatingRequest) -> SeatingOutcome {
    let problems = precheck(request)
    guard problems.isEmpty else { return .impossible(problems) }

    var random = SplitMix64(seed: request.seed)
    var order = request.students.sorted { $0.id.uuidString < $1.id.uuidString }
    random.shuffle(&order)
    var seats = request.layout.seats
    random.shuffle(&seats)

    let hard = request.hardRules
    var search = SeatingSearch(layout: request.layout, students: order, seats: seats, rules: hard)
    switch search.run(limit: request.expansionLimit) {
    case .found(let arrangement):
      let improved = improveWishes(arrangement, request: request, random: &random)
      return .seated(
        SeatingResult(
          arrangement: improved, unmetWishes: wishMisses(of: improved, request: request),
          expansions: search.expansions))
    case .limitReached:
      return .impossible([.searchLimitReached])
    case .exhausted:
      let blocking = blockingRules(request: request, order: order, seats: seats, hard: hard)
      return .impossible([.noArrangement(blocking: blocking)])
    }
  }

  /// Nur nach vollständiger Suche ohne Lösung: Jede harte Regel wird einmal weggelassen (gleiche Reihenfolge,
  /// Grenze `blockingExpansionLimit`); ergibt sich dann ein Sitzplan, gehört die Regel zu den verantwortlichen.
  static func blockingRules(
    request: SeatingRequest, order: [Student], seats: [SeatPosition], hard: [SeatingRule]
  ) -> [SeatingRule] {
    var blocking: [SeatingRule] = []
    for index in hard.indices {
      var reduced = hard
      reduced.remove(at: index)
      var search = SeatingSearch(layout: request.layout, students: order, seats: seats, rules: reduced)
      if case .found = search.run(limit: blockingExpansionLimit) {
        blocking.append(hard[index])
      }
    }
    return blocking
  }

  /// Verletzte harte Regeln eines (auch von Hand geänderten) Sitzplans, in der Reihenfolge von `request.rules`.
  /// Eine Person ohne Platz verletzt „fester Platz“ und „vorne“, aber nicht „Einzelplatz“ oder „nicht nebeneinander“.
  public static func violations(of arrangement: SeatingArrangement, request: SeatingRequest) -> [SeatingRule] {
    let layout = request.layout
    let arrangement = arrangement.restricted(to: layout, students: Set(request.students.map(\.id)))
    return request.hardRules.filter { rule in
      switch rule {
      case .fixedSeat(let student, let seat):
        return arrangement.seat(of: student) != seat
      case .front(let student):
        guard let seat = arrangement.seat(of: student) else { return true }
        return seat.row != layout.frontRow
      case .alone(let student):
        guard let seat = arrangement.seat(of: student) else { return false }
        return layout.neighbors(of: seat).contains { arrangement.seats[$0] != nil }
      case .apart(let first, let second):
        guard first != second, let seat = arrangement.seat(of: first) else { return false }
        return layout.neighbors(of: seat).contains { arrangement.seats[$0] == second }
      case .alternateGender, .preferFront:
        return false
      }
    }
  }
}

/// Rücksetzsuche über Indizes (Personen in der gemischten Reihenfolge, Plätze in der gemischten Reihenfolge).
struct SeatingSearch {
  enum Outcome {
    case found(SeatingArrangement)
    case exhausted
    case limitReached
  }

  private let students: [Student]
  private let seats: [SeatPosition]
  private let neighbors: [[Int]]
  private let isFront: [Bool]
  private let fixedSeat: [Int?]
  private let mustFront: [Bool]
  private let alone: [Bool]
  private let apart: [[Bool]]
  /// Platz → Person mit festem Platz dort.
  private let reservedFor: [Int?]
  private var occupant: [Int?]
  private var seatOf: [Int?]
  private(set) var expansions = 0
  private var limit = 0

  init(layout: SeatingLayout, students: [Student], seats: [SeatPosition], rules: [SeatingRule]) {
    self.students = students
    self.seats = seats
    var seatIndex: [SeatPosition: Int] = [:]
    for (index, seat) in seats.enumerated() { seatIndex[seat] = index }
    var studentIndex: [UUID: Int] = [:]
    for (index, student) in students.enumerated() { studentIndex[student.id] = index }

    neighbors = seats.map { seat in layout.neighbors(of: seat).compactMap { seatIndex[$0] } }
    isFront = seats.map { $0.row == layout.frontRow }

    var fixedSeat = [Int?](repeating: nil, count: students.count)
    var mustFront = [Bool](repeating: false, count: students.count)
    var alone = [Bool](repeating: false, count: students.count)
    var apart = [[Bool]](
      repeating: [Bool](repeating: false, count: students.count), count: students.count)
    var reservedFor = [Int?](repeating: nil, count: seats.count)
    for rule in rules {
      switch rule {
      case .fixedSeat(let student, let seat):
        guard let s = studentIndex[student], let p = seatIndex[seat] else { continue }
        fixedSeat[s] = p
        reservedFor[p] = s
      case .front(let student):
        if let s = studentIndex[student] { mustFront[s] = true }
      case .alone(let student):
        if let s = studentIndex[student] { alone[s] = true }
      case .apart(let first, let second):
        guard let a = studentIndex[first], let b = studentIndex[second], a != b else { continue }
        apart[a][b] = true
        apart[b][a] = true
      case .alternateGender, .preferFront:
        continue
      }
    }
    self.fixedSeat = fixedSeat
    self.mustFront = mustFront
    self.alone = alone
    self.apart = apart
    self.reservedFor = reservedFor
    occupant = [Int?](repeating: nil, count: seats.count)
    seatOf = [Int?](repeating: nil, count: students.count)
  }

  mutating func run(limit: Int) -> Outcome {
    self.limit = limit
    expansions = 0
    switch place(remaining: students.count) {
    case .some(true):
      var arrangement = SeatingArrangement()
      for (s, p) in seatOf.enumerated() {
        if let p { arrangement.seats[seats[p]] = students[s].id }
      }
      return .found(arrangement)
    case .some(false): return .exhausted
    case .none: return .limitReached
    }
  }

  /// `true` = alle gesetzt, `false` = kein Weg, `nil` = Suchgrenze erreicht.
  private mutating func place(remaining: Int) -> Bool? {
    if remaining == 0 { return true }
    // Die am stärksten eingeschränkte Person zuerst; bei Gleichstand die frühere in der gemischten Reihenfolge.
    var chosen = -1
    var chosenOptions: [Int] = []
    for s in students.indices where seatOf[s] == nil {
      let options = admissibleSeats(for: s)
      if chosen < 0 || options.count < chosenOptions.count {
        chosen = s
        chosenOptions = options
        if options.isEmpty { break }
      }
    }
    if chosenOptions.isEmpty { return false }
    for p in chosenOptions {
      expansions += 1
      if expansions > limit { return nil }
      occupant[p] = chosen
      seatOf[chosen] = p
      let result = place(remaining: remaining - 1)
      if result != false { return result }
      occupant[p] = nil
      seatOf[chosen] = nil
    }
    return false
  }

  private func admissibleSeats(for s: Int) -> [Int] {
    if let fixed = fixedSeat[s] {
      return isAdmissible(s, fixed) ? [fixed] : []
    }
    return seats.indices.filter { isAdmissible(s, $0) }
  }

  private func isAdmissible(_ s: Int, _ p: Int) -> Bool {
    guard occupant[p] == nil else { return false }
    if let reserved = reservedFor[p], reserved != s { return false }
    if mustFront[s] && !isFront[p] { return false }
    for q in neighbors[p] {
      guard let other = occupant[q] else { continue }
      if alone[s] || alone[other] || apart[s][other] { return false }
    }
    return true
  }
}
