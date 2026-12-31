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
  /// Tischangaben des Raumaufbaus (Format siehe `SeatingLayout.tablesText`); `nil` = ohne Tischangaben (Schema V5).
  var tablesText: String?
  /// „vorne bis Reihe n“ (`SeatingLayout.frontRows`); `nil` = erste Reihe mit Platz (Schema V5).
  var frontRows: Int?
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension SeatingPlanPayload {
  var classYear: ClassYear {
    ClassYear(schoolClass: SchoolClass(schoolClassText), startYear: startYear)
  }

  /// `nil`, wenn der Raumaufbau unlesbar ist.
  func makePlan(id: UUID) -> SeatingPlan? {
    guard let layout = SeatingLayout(text: layoutText, tablesText: tablesText, frontRows: frontRows) else { return nil }
    return SeatingPlan(
      id: id, name: name, roomName: roomName, layout: layout,
      arrangement: SeatingArrangement(text: assignmentsText), seed: seedText.flatMap { UInt64($0) },
      activatedAt: activatedAt, updatedAt: updatedAt)
  }

  /// Setzt den Inhalt; `id`, `createdAt`, Klasse und Schuljahr bleiben Sache des Aufrufers.
  mutating func apply(_ plan: SeatingPlan) {
    name = plan.name
    roomName = plan.roomName
    layoutText = plan.layout.text
    tablesText = plan.layout.tablesText
    frontRows = plan.layout.frontRows
    assignmentsText = plan.arrangement.text
    seedText = plan.seed.map { String($0) }
    activatedAt = plan.activatedAt
    updatedAt = plan.updatedAt
  }
}

extension SeatingPlanRecord {
  var classYear: ClassYear { content.classYear }
  func makePlan() -> SeatingPlan? { content.makePlan(id: id) }
  func apply(_ plan: SeatingPlan) { content.apply(plan) }
}
