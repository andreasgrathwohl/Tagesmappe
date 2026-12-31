import Foundation
import FrontstageCore
import SwiftData

/// Eine Sitzregel oder ein Wunsch einer Klasse (FR-22.3, ADR-0021). Ohne Begründung und ohne Freitext.
/// Verweise auf Personen sind Kennungen, keine Beziehungen.
@Model
final class SeatingRuleRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  var schoolClassText: String = ""
  var startYear: Int = 0
  /// `fixedSeat`, `front`, `alone`, `apart`, `alternateGender` oder `preferFront`.
  var kindRaw: String = ""
  var studentID: UUID?
  /// Nur bei `apart`.
  var otherStudentID: UUID?
  /// Nur bei `fixedSeat`.
  var seatRow: Int?
  var seatColumn: Int?
  var isEnabled: Bool = true
  var updatedAt: Date = Date.now
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension SeatingRulePayload {
  var classYear: ClassYear {
    ClassYear(schoolClass: SchoolClass(schoolClassText), startYear: startYear)
  }

  /// `nil` bei unbekannter Art (etwa aus einer neueren App-Version) oder fehlenden Angaben.
  func makeRule(id: UUID) -> StoredSeatingRule? {
    guard
      let rule = SeatingRulePayload.rule(
        kindRaw: kindRaw, studentID: studentID, otherStudentID: otherStudentID, seatRow: seatRow,
        seatColumn: seatColumn)
    else { return nil }
    return StoredSeatingRule(id: id, rule: rule, isEnabled: isEnabled)
  }

  /// Setzt Regel und Schalter; `id`, `createdAt`, Klasse, Schuljahr und `updatedAt` bleiben Sache des Aufrufers.
  mutating func apply(_ stored: StoredSeatingRule) {
    let fields = SeatingRulePayload.fields(of: stored.rule)
    kindRaw = fields.kindRaw
    studentID = fields.studentID
    otherStudentID = fields.otherStudentID
    seatRow = fields.seatRow
    seatColumn = fields.seatColumn
    isEnabled = stored.isEnabled
  }
}

extension SeatingRuleRecord {
  var classYear: ClassYear { content.classYear }
  func makeRule() -> StoredSeatingRule? { content.makeRule(id: id) }
  func apply(_ stored: StoredSeatingRule) { content.apply(stored) }
}
