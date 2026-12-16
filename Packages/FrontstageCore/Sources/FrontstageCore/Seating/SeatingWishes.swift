import Foundation

extension SeatingGenerator {
  /// Fehlbetrag je Nachbarpaar gleichen bekannten Geschlechts (nur mit `alternateGender`).
  static let sameGenderPenalty = 10
  /// Fehlbetrag je Reihe Abstand zum Bereich „vorne“ für jede Person mit `preferFront`.
  static let rowPenalty = 3
  /// Höchstzahl der Tausche in der Tauschsuche.
  static let swapLimit = 200

  /// Unerfüllte Wünsche: zuerst die Nachbarpaare gleichen Geschlechts (nach Platz), dann „möglichst vorne“ in der
  /// Reihenfolge der Regeln. Personen ohne Angabe zum Geschlecht zählen nie.
  public static func wishMisses(of arrangement: SeatingArrangement, request: SeatingRequest) -> [SeatingWishMiss] {
    let layout = request.layout
    let rules = request.applicableRules
    let genders = Dictionary(request.students.map { ($0.id, $0.gender) }, uniquingKeysWith: { first, _ in first })
    var misses: [SeatingWishMiss] = []
    if rules.contains(.alternateGender) {
      for (left, right) in neighborPairs(of: arrangement, layout: layout) {
        guard let g = genders[left] ?? nil, let h = genders[right] ?? nil, g == h else { continue }
        misses.append(
          left.uuidString < right.uuidString ? .sameGenderNeighbors(left, right) : .sameGenderNeighbors(right, left))
      }
    }
    var reported: Set<UUID> = []
    for rule in rules {
      guard case .preferFront(let student) = rule, reported.insert(student).inserted else { continue }
      if !(arrangement.seat(of: student).map { layout.isFront($0) } ?? false) {
        misses.append(.notInFront(student))
      }
    }
    return misses
  }

  /// 10 je Nachbarpaar gleichen bekannten Geschlechts (nur mit `alternateGender`); 3 je Reihe hinter dem Bereich
  /// „vorne“ (`isFront`) für jede Person mit `preferFront` (ohne Platz: gerechnet wie eine Reihe hinter der letzten).
  public static func wishPenalty(of arrangement: SeatingArrangement, request: SeatingRequest) -> Int {
    let layout = request.layout
    let rules = request.applicableRules
    let genders = Dictionary(request.students.map { ($0.id, $0.gender) }, uniquingKeysWith: { first, _ in first })
    var penalty = 0
    if rules.contains(.alternateGender) {
      for (left, right) in neighborPairs(of: arrangement, layout: layout) {
        if let g = genders[left] ?? nil, let h = genders[right] ?? nil, g == h { penalty += sameGenderPenalty }
      }
    }
    let front = layout.lastFrontRow
    var counted: Set<UUID> = []
    for rule in rules {
      guard case .preferFront(let student) = rule, counted.insert(student).inserted else { continue }
      let row = arrangement.seat(of: student)?.row ?? layout.rowCount
      penalty += rowPenalty * max(row - front, 0)
    }
    return penalty
  }

  /// Belegte Nachbarpaare (links, rechts), nach Platz sortiert.
  private static func neighborPairs(of arrangement: SeatingArrangement, layout: SeatingLayout) -> [(UUID, UUID)] {
    var pairs: [(UUID, UUID)] = []
    for seat in layout.seats {
      guard let left = arrangement.seats[seat] else { continue }
      // Jedes Paar einmal: vom früheren zum späteren Platz (ohne Tischangaben: von links nach rechts).
      for other in layout.neighbors(of: seat) where (other.row, other.column) > (seat.row, seat.column) {
        if let right = arrangement.seats[other] { pairs.append((left, right)) }
      }
    }
    return pairs
  }

  /// Tauschsuche nach der Rücksetzsuche: alle Paare aus Plätzen des Aufbaus (belegt mit belegt, belegt mit frei) in
  /// einer einmal gemischten, festen Reihenfolge. Ein Tausch gilt, wenn danach keine harte Regel verletzt ist und
  /// der Fehlbetrag echt sinkt; danach beginnt der Durchgang neu. Ende, wenn ein ganzer Durchgang keinen Tausch
  /// findet, spätestens nach `swapLimit` Tauschen.
  static func improveWishes(
    _ arrangement: SeatingArrangement, request: SeatingRequest, random: inout SplitMix64
  ) -> SeatingArrangement {
    guard request.applicableRules.contains(where: \.isWish) else { return arrangement }
    var board = WishBoard(arrangement: arrangement, request: request)
    var pairs: [(Int, Int)] = []
    for i in board.seats.indices {
      for j in board.seats.indices where j > i { pairs.append((i, j)) }
    }
    random.shuffle(&pairs)

    var penalty = board.penalty()
    var swaps = 0
    var improved = true
    while improved && swaps < swapLimit && penalty > 0 {
      improved = false
      for (i, j) in pairs where board.occupant[i] != nil || board.occupant[j] != nil {
        board.swap(i, j)
        let candidate = board.penalty()
        if candidate < penalty && board.satisfiesHardRules() {
          penalty = candidate
          swaps += 1
          improved = true
          break
        }
        board.swap(i, j)
      }
    }
    return board.arrangement()
  }
}

/// Belegung über Indizes für die Tauschsuche: schnell genug für viele Bewertungen.
private struct WishBoard {
  let seats: [SeatPosition]
  private let ids: [UUID]
  /// Nachbarplätze mit größerem Index (jedes Paar einmal).
  private let laterNeighbors: [[Int]]
  private let neighbors: [[Int]]
  private let rowDistance: [Int]
  private let isFront: [Bool]
  private let gender: [Gender?]
  private let alternate: Bool
  private let preferFront: [Int]
  private let fixed: [(student: Int, seat: Int?)]
  private let mustFront: [Int]
  private let alone: [Int]
  private let apart: [(Int, Int)]
  private(set) var occupant: [Int?]
  private var seatOf: [Int?]

  init(arrangement: SeatingArrangement, request: SeatingRequest) {
    let layout = request.layout
    seats = layout.seats
    var seatIndex: [SeatPosition: Int] = [:]
    for (index, seat) in seats.enumerated() { seatIndex[seat] = index }
    let students = request.students.sorted { $0.id.uuidString < $1.id.uuidString }
    ids = students.map(\.id)
    gender = students.map(\.gender)
    var studentIndex: [UUID: Int] = [:]
    for (index, id) in ids.enumerated() where studentIndex[id] == nil { studentIndex[id] = index }

    neighbors = seats.map { seat in layout.neighbors(of: seat).compactMap { seatIndex[$0] } }
    laterNeighbors = neighbors.enumerated().map { p, list in list.filter { $0 > p } }
    let front = layout.lastFrontRow
    rowDistance = seats.map { max($0.row - front, 0) }
    isFront = seats.map { layout.isFront($0) }

    var alternate = false
    var preferFront: [Int] = []
    var fixed: [(student: Int, seat: Int?)] = []
    var mustFront: [Int] = []
    var alone: [Int] = []
    var apart: [(Int, Int)] = []
    for rule in request.applicableRules {
      switch rule {
      case .alternateGender: alternate = true
      case .preferFront(let s): if let i = studentIndex[s], !preferFront.contains(i) { preferFront.append(i) }
      case .fixedSeat(let s, let seat): if let i = studentIndex[s] { fixed.append((i, seatIndex[seat])) }
      case .front(let s): if let i = studentIndex[s] { mustFront.append(i) }
      case .alone(let s): if let i = studentIndex[s] { alone.append(i) }
      case .apart(let a, let b):
        if let i = studentIndex[a], let j = studentIndex[b], i != j { apart.append((i, j)) }
      }
    }
    self.alternate = alternate
    self.preferFront = preferFront
    self.fixed = fixed
    self.mustFront = mustFront
    self.alone = alone
    self.apart = apart

    occupant = [Int?](repeating: nil, count: seats.count)
    seatOf = [Int?](repeating: nil, count: ids.count)
    for (position, id) in arrangement.seats {
      guard let p = seatIndex[position], let s = studentIndex[id] else { continue }
      occupant[p] = s
      seatOf[s] = p
    }
  }

  mutating func swap(_ i: Int, _ j: Int) {
    let first = occupant[i]
    let second = occupant[j]
    occupant[i] = second
    occupant[j] = first
    if let first { seatOf[first] = j }
    if let second { seatOf[second] = i }
  }

  func penalty() -> Int {
    var total = 0
    if alternate {
      for (p, later) in laterNeighbors.enumerated() {
        guard let a = occupant[p], let g = gender[a] else { continue }
        for q in later {
          if let b = occupant[q], g == gender[b] { total += SeatingGenerator.sameGenderPenalty }
        }
      }
    }
    for s in preferFront {
      if let p = seatOf[s] { total += SeatingGenerator.rowPenalty * rowDistance[p] }
    }
    return total
  }

  func satisfiesHardRules() -> Bool {
    for (s, seat) in fixed where seatOf[s] != seat { return false }
    for s in mustFront {
      guard let p = seatOf[s], isFront[p] else { return false }
    }
    for s in alone {
      guard let p = seatOf[s] else { continue }
      if neighbors[p].contains(where: { occupant[$0] != nil }) { return false }
    }
    for (a, b) in apart {
      guard let p = seatOf[a], let q = seatOf[b] else { continue }
      if neighbors[p].contains(q) { return false }
    }
    return true
  }

  func arrangement() -> SeatingArrangement {
    var result = SeatingArrangement()
    for (p, s) in occupant.enumerated() {
      if let s { result.seats[seats[p]] = ids[s] }
    }
    return result
  }
}
