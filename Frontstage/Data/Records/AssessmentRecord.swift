import Foundation
import SwiftData

/// Leistungsnachweis eines Jahresplans (Test oder Klassenarbeit).
///
/// Datenschutz (Vorgabe „keine Leistungsdaten zu Personen“): Hier stehen nie Namen, Ergebnisse oder
/// Verteilungen, nur der Notenschlüssel. `RecordSchemaTests.assessmentRecordHasNoResultFields` hält die
/// Feldliste fest.
@Model
final class AssessmentRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  var coursePlan: CoursePlanRecord?
  var mondayText: String?
  var dayText: String?
  /// `AssessmentKind.rawValue`.
  var kindRaw: String = "test"
  var title: String = ""
  var updatedAt: Date = Date.now
  // Notenschlüssel (FR-21.2), seit Schemaversion 2: fünf optionale Felder ohne Vorgabe (ADR-0002,
  // ADR-0020), gleiche Namen wie in `AssessmentPayload`. Alle `nil` = kein Schlüssel. Lesen und
  // schreiben über `makeAssessment()`/`apply(_:)`.
  /// Höchstpunktzahl in Viertelpunkten.
  var gradingMaxQuarterPoints: Int?
  /// `GradingScheme.rawValue`.
  var gradingSchemeRaw: String?
  /// `GradingKey.thresholdsText`: Grenzen in Hundertstel Prozent, absteigend, mit `;` getrennt.
  var gradingThresholdsText: String?
  /// `PointStep.rawValue`.
  var gradingStepRaw: Int?
  /// `GradeFormat.rawValue`.
  var gradingFormatRaw: String?
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}
