import Foundation

/// Geschlecht einer Person, wahlweise (ADR-0021, E2). Einziger Zweck: der Wunsch „Junge/Mädchen gemischt“.
public enum Gender: String, Sendable, CaseIterable {
  case female, male
}

/// Schülerin oder Schüler einer Klassenliste (Glossar). Genau diese Inhalte und keine weiteren: kein Notizfeld,
/// kein Freitext, kein Merkmal (ADR-0021, Vorgabe vom 2026-12-08).
public struct Student: Hashable, Identifiable, Sendable {
  public var id: UUID
  public var displayName: String
  public var gender: Gender?
  /// Reihenfolge in der Klassenliste.
  public var position: Int

  public static let nameLimit = 40

  public init(id: UUID = UUID(), displayName: String, gender: Gender? = nil, position: Int = 0) {
    self.id = id
    self.displayName = displayName
    self.gender = gender
    self.position = position
  }

  /// Getrimmt; `nil` bei leer oder länger als `nameLimit` Zeichen.
  public static func normalizedName(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= nameLimit else { return nil }
    return trimmed
  }
}

/// Sitzregel oder Wunsch (Glossar). Ohne Begründung und ohne Freitext (ADR-0021).
///
/// Hart (ein Sitzplan hält sie immer ein): `fixedSeat`, `front`, `alone`, `apart`.
/// Weich (so gut wie möglich, `isWish`): `alternateGender`, `preferFront`.
public enum SeatingRule: Sendable {
  case fixedSeat(student: UUID, seat: SeatPosition)
  case front(student: UUID)
  case alone(student: UUID)
  /// Nicht nebeneinander. Gleichheit und Hash hängen nicht von der Reihenfolge der beiden ab.
  case apart(UUID, UUID)
  case alternateGender
  case preferFront(student: UUID)

  public var isWish: Bool {
    switch self {
    case .alternateGender, .preferFront: true
    case .fixedSeat, .front, .alone, .apart: false
    }
  }

  /// Die genannten Personen, in der Reihenfolge des Falls.
  public var students: [UUID] {
    switch self {
    case .fixedSeat(let student, _), .front(let student), .alone(let student), .preferFront(let student):
      [student]
    case .apart(let first, let second): [first, second]
    case .alternateGender: []
    }
  }

  /// `apart` mit der kleineren Kennung (nach `uuidString`) zuerst; alle anderen unverändert.
  var canonical: SeatingRule {
    if case .apart(let first, let second) = self, second.uuidString < first.uuidString {
      return .apart(second, first)
    }
    return self
  }
}

// Swift-Hinweis: Eigene Gleichheit und eigener Hash statt der vom Compiler erzeugten, damit `apart(a, b)` und
// `apart(b, a)` dieselbe Regel sind (auch als Schlüssel in `Set` und `Dictionary`).
extension SeatingRule: Hashable {
  public static func == (lhs: SeatingRule, rhs: SeatingRule) -> Bool {
    switch (lhs.canonical, rhs.canonical) {
    case (.fixedSeat(let a, let s), .fixedSeat(let b, let t)): a == b && s == t
    case (.front(let a), .front(let b)): a == b
    case (.alone(let a), .alone(let b)): a == b
    case (.apart(let a1, let a2), .apart(let b1, let b2)): a1 == b1 && a2 == b2
    case (.alternateGender, .alternateGender): true
    case (.preferFront(let a), .preferFront(let b)): a == b
    default: false
    }
  }

  public func hash(into hasher: inout Hasher) {
    switch canonical {
    case .fixedSeat(let student, let seat):
      hasher.combine(0)
      hasher.combine(student)
      hasher.combine(seat)
    case .front(let student):
      hasher.combine(1)
      hasher.combine(student)
    case .alone(let student):
      hasher.combine(2)
      hasher.combine(student)
    case .apart(let first, let second):
      hasher.combine(3)
      hasher.combine(first)
      hasher.combine(second)
    case .alternateGender:
      hasher.combine(4)
    case .preferFront(let student):
      hasher.combine(5)
      hasher.combine(student)
    }
  }
}

/// Eine gespeicherte Sitzregel: Kennung, Regel und ob sie gilt (ausgeschaltet, ohne sie zu löschen).
public struct StoredSeatingRule: Hashable, Identifiable, Sendable {
  public var id: UUID
  public var rule: SeatingRule
  public var isEnabled: Bool

  public init(id: UUID = UUID(), rule: SeatingRule, isEnabled: Bool = true) {
    self.id = id
    self.rule = rule
    self.isEnabled = isEnabled
  }
}

/// Wer auf welchem Platz sitzt.
///
/// Textformat (Teil des Dateiformats, ändert sich nie, ADR-0020): `Reihe,Spalte=UUID`, getrennt durch `;`,
/// sortiert nach Reihe und Spalte, beide ab 0.
public struct SeatingArrangement: Hashable, Sendable {
  public var seats: [SeatPosition: UUID]

  public init(seats: [SeatPosition: UUID] = [:]) {
    self.seats = seats
  }

  /// Liest das Textformat. Unlesbare Einträge werden ausgelassen; steht eine Person oder ein Platz mehrfach da,
  /// gilt der erste Eintrag.
  public init(text: String) {
    var seats: [SeatPosition: UUID] = [:]
    var placed: Set<UUID> = []
    for item in text.split(separator: ";") {
      let parts = item.split(separator: "=", omittingEmptySubsequences: false)
      guard parts.count == 2 else { continue }
      let coordinates = parts[0].split(separator: ",", omittingEmptySubsequences: false)
      guard coordinates.count == 2,
        let row = Int(coordinates[0]), let column = Int(coordinates[1]), row >= 0, column >= 0,
        let id = UUID(uuidString: String(parts[1]))
      else { continue }
      let position = SeatPosition(row: row, column: column)
      guard seats[position] == nil, !placed.contains(id) else { continue }
      seats[position] = id
      placed.insert(id)
    }
    self.seats = seats
  }

  public var text: String {
    seats.keys.sorted()
      .map { "\($0.row),\($0.column)=\(seats[$0]!.uuidString)" }
      .joined(separator: ";")
  }

  /// Platz einer Person; bei mehrfacher Belegung der vorderste.
  public func seat(of student: UUID) -> SeatPosition? {
    seats.keys.sorted().first { seats[$0] == student }
  }

  /// Tauscht die Belegung zweier Plätze, auch eines belegten mit einem leeren.
  public mutating func swap(_ a: SeatPosition, _ b: SeatPosition) {
    guard a != b else { return }
    let first = seats[a]
    let second = seats[b]
    seats[a] = second
    seats[b] = first
  }

  /// Nur Plätze, die es im Aufbau gibt, und nur bekannte Personen.
  public func restricted(to layout: SeatingLayout, students: Set<UUID>) -> SeatingArrangement {
    SeatingArrangement(seats: seats.filter { layout.hasSeat(at: $0.key) && students.contains($0.value) })
  }
}

/// Ein Sitzplan (Glossar): Name, Raumname, Raumaufbau und Belegung. Aktuell ist der mit dem jüngsten
/// `activatedAt` (FR-22.4).
public struct SeatingPlan: Hashable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var roomName: String?
  public var layout: SeatingLayout
  public var arrangement: SeatingArrangement
  /// Startwert des letzten Erzeugens; `nil` bei einem nie erzeugten Plan.
  public var seed: UInt64?
  public var activatedAt: Date?
  public var updatedAt: Date

  public init(
    id: UUID = UUID(), name: String, roomName: String? = nil, layout: SeatingLayout,
    arrangement: SeatingArrangement = SeatingArrangement(), seed: UInt64? = nil, activatedAt: Date? = nil,
    updatedAt: Date
  ) {
    self.id = id
    self.name = name
    self.roomName = roomName
    self.layout = layout
    self.arrangement = arrangement
    self.seed = seed
    self.activatedAt = activatedAt
    self.updatedAt = updatedAt
  }
}
