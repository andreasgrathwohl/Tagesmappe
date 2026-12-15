import Foundation

// Datenordner-Inhalte des Sitzplans (FR-22, ADR-0021). Alle Felder auf oberster Ebene (ADR-0020).
//
// Datenschutz: Hier stehen genau die Felder unten und keine weiteren – kein Notizfeld, kein Freitext je Person,
// keine Begründung an Regeln, keine Leistungsangabe (ADR-0021, Vorgabe vom 2026-12-08). Der Test
// `studentPayloadHasOnlyAllowedFields` hält die Feldlisten fest.

/// Inhalt einer Person der Klassenliste.
public struct StudentPayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  /// Klasse wie im Stundenplan eingegeben; verglichen wird normalisiert (`SchoolClass`).
  public var schoolClassText: String
  public var startYear: Int
  public var displayName: String
  /// `Gender.rawValue`; `nil` = keine Angabe.
  public var genderRaw: String?
  public var position: Int
  public var updatedAt: Date

  public init(
    createdAt: Date, schoolClassText: String, startYear: Int, displayName: String, genderRaw: String?,
    position: Int, updatedAt: Date
  ) {
    self.createdAt = createdAt
    self.schoolClassText = schoolClassText
    self.startYear = startYear
    self.displayName = displayName
    self.genderRaw = genderRaw
    self.position = position
    self.updatedAt = updatedAt
  }

  /// Die Person; ein unbekannter Rohwert beim Geschlecht gilt als keine Angabe.
  public func student(id: UUID) -> Student {
    Student(id: id, displayName: displayName, gender: genderRaw.flatMap(Gender.init(rawValue:)), position: position)
  }
}

/// Inhalt einer Sitzregel oder eines Wunschs.
public struct SeatingRulePayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  public var schoolClassText: String
  public var startYear: Int
  /// `fixedSeat`, `front`, `alone`, `apart`, `alternateGender` oder `preferFront`.
  public var kindRaw: String
  public var studentID: UUID?
  /// Nur bei `apart`.
  public var otherStudentID: UUID?
  /// Nur bei `fixedSeat`.
  public var seatRow: Int?
  public var seatColumn: Int?
  public var isEnabled: Bool
  public var updatedAt: Date

  public init(
    createdAt: Date, schoolClassText: String, startYear: Int, kindRaw: String, studentID: UUID?,
    otherStudentID: UUID?, seatRow: Int?, seatColumn: Int?, isEnabled: Bool, updatedAt: Date
  ) {
    self.createdAt = createdAt
    self.schoolClassText = schoolClassText
    self.startYear = startYear
    self.kindRaw = kindRaw
    self.studentID = studentID
    self.otherStudentID = otherStudentID
    self.seatRow = seatRow
    self.seatColumn = seatColumn
    self.isEnabled = isEnabled
    self.updatedAt = updatedAt
  }

  /// Die Regel; `nil` bei unbekanntem `kindRaw` (etwa aus einer neueren App-Version) oder fehlenden Angaben.
  public var rule: SeatingRule? {
    Self.rule(kindRaw: kindRaw, studentID: studentID, otherStudentID: otherStudentID, seatRow: seatRow,
      seatColumn: seatColumn)
  }

  /// Setzt Art und Angaben; nicht gebrauchte Felder werden geleert.
  public mutating func setRule(_ rule: SeatingRule) {
    let fields = Self.fields(of: rule)
    kindRaw = fields.kindRaw
    studentID = fields.studentID
    otherStudentID = fields.otherStudentID
    seatRow = fields.seatRow
    seatColumn = fields.seatColumn
  }

  /// Gemeinsam mit dem Datensatz der App (`SeatingRuleRecord`), damit beide dieselben Rohwerte lesen.
  public static func rule(
    kindRaw: String, studentID: UUID?, otherStudentID: UUID?, seatRow: Int?, seatColumn: Int?
  ) -> SeatingRule? {
    switch kindRaw {
    case "fixedSeat":
      guard let studentID, let seatRow, let seatColumn, seatRow >= 0, seatColumn >= 0 else { return nil }
      return .fixedSeat(student: studentID, seat: SeatPosition(row: seatRow, column: seatColumn))
    case "front":
      return studentID.map { .front(student: $0) }
    case "alone":
      return studentID.map { .alone(student: $0) }
    case "apart":
      guard let studentID, let otherStudentID else { return nil }
      return .apart(studentID, otherStudentID)
    case "alternateGender":
      return .alternateGender
    case "preferFront":
      return studentID.map { .preferFront(student: $0) }
    default:
      return nil
    }
  }

  /// Rohwerte einer Regel.
  public static func fields(of rule: SeatingRule) -> (
    kindRaw: String, studentID: UUID?, otherStudentID: UUID?, seatRow: Int?, seatColumn: Int?
  ) {
    switch rule {
    case .fixedSeat(let student, let seat): ("fixedSeat", student, nil, seat.row, seat.column)
    case .front(let student): ("front", student, nil, nil, nil)
    case .alone(let student): ("alone", student, nil, nil, nil)
    case .apart(let first, let second): ("apart", first, second, nil, nil)
    case .alternateGender: ("alternateGender", nil, nil, nil, nil)
    case .preferFront(let student): ("preferFront", student, nil, nil, nil)
    }
  }
}

/// Inhalt eines Sitzplans: Raumaufbau und Belegung als Text (Formate siehe `SeatingLayout`, `SeatingArrangement`).
public struct SeatingPlanPayload: Codable, Hashable, Sendable {
  public var createdAt: Date
  public var schoolClassText: String
  public var startYear: Int
  public var name: String
  public var roomName: String?
  public var layoutText: String
  public var assignmentsText: String
  /// Startwert als Dezimaltext, weil JSON-Zahlen über 2^53 nicht sicher sind.
  public var seedText: String?
  public var activatedAt: Date?
  public var updatedAt: Date
  /// Tischangaben des Raumaufbaus (Format siehe `SeatingLayout.tablesText`); fehlt bei Plänen ohne Tische.
  public var tablesText: String?
  /// „vorne bis Reihe n“ (`SeatingLayout.frontRows`); `nil` = erste Reihe mit Platz.
  public var frontRows: Int?

  public init(
    createdAt: Date, schoolClassText: String, startYear: Int, name: String, roomName: String?, layoutText: String,
    assignmentsText: String, seedText: String?, activatedAt: Date?, updatedAt: Date, tablesText: String? = nil,
    frontRows: Int? = nil
  ) {
    self.createdAt = createdAt
    self.schoolClassText = schoolClassText
    self.startYear = startYear
    self.name = name
    self.roomName = roomName
    self.layoutText = layoutText
    self.assignmentsText = assignmentsText
    self.seedText = seedText
    self.activatedAt = activatedAt
    self.updatedAt = updatedAt
    self.tablesText = tablesText
    self.frontRows = frontRows
  }

  /// Der Sitzplan; `nil`, wenn der Raumaufbau unlesbar ist.
  public func plan(id: UUID) -> SeatingPlan? {
    guard let layout = SeatingLayout(text: layoutText, tablesText: tablesText, frontRows: frontRows) else { return nil }
    return SeatingPlan(
      id: id, name: name, roomName: roomName, layout: layout, arrangement: SeatingArrangement(text: assignmentsText),
      seed: seedText.flatMap { UInt64($0) }, activatedAt: activatedAt, updatedAt: updatedAt)
  }
}
