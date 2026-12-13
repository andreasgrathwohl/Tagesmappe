import Foundation
import FrontstageCore
import SwiftData

/// Ein Sitzplan einer Klasse (FR-22.2, FR-22.4): Raumaufbau und Belegung als Text (Formate siehe
/// `SeatingLayout` und `SeatingArrangement`, ADR-0020). Name und Raumname sind der einzige Freitext.
/// Aktuell ist der Sitzplan der Klasse mit dem jüngsten `activatedAt`.
@Model
final class SeatingPlanRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  var schoolClassText: String = ""
  var startYear: Int = 0
  var name: String = ""
  var roomName: String?
  var layoutText: String = ""
  var assignmentsText: String = ""
  /// Startwert als Dezimaltext (JSON-Zahlen über 2^53 sind nicht sicher).
  var seedText: String?
  var activatedAt: Date?
  var updatedAt: Date = Date.now

  init() {}
}

extension SeatingPlanRecord {
  var classYear: ClassYear {
    ClassYear(schoolClass: SchoolClass(schoolClassText), startYear: startYear)
  }

  /// `nil`, wenn der Raumaufbau unlesbar ist.
  func makePlan() -> SeatingPlan? {
    guard let layout = SeatingLayout(text: layoutText) else { return nil }
    return SeatingPlan(
      id: id, name: name, roomName: roomName, layout: layout,
      arrangement: SeatingArrangement(text: assignmentsText), seed: seedText.flatMap { UInt64($0) },
      activatedAt: activatedAt, updatedAt: updatedAt)
  }

  /// Setzt den Inhalt; `id`, `createdAt`, Klasse und Schuljahr bleiben Sache des Aufrufers.
  func apply(_ plan: SeatingPlan) {
    name = plan.name
    roomName = plan.roomName
    layoutText = plan.layout.text
    assignmentsText = plan.arrangement.text
    seedText = plan.seed.map { String($0) }
    activatedAt = plan.activatedAt
    updatedAt = plan.updatedAt
  }
}
