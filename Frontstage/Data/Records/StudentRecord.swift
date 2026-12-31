import Foundation
import FrontstageCore
import SwiftData

/// Eine Person der Klassenliste (FR-22.1, ADR-0021).
///
/// Datenschutz: genau diese Felder und keine weiteren – kein Notizfeld, kein Freitext, kein Merkmal, keine
/// Leistungsangabe (Vorgabe vom 2026-12-08). `RecordSchemaTests.studentRecordHasOnlyAllowedFields` hält die
/// Feldliste fest. Den Anzeigenamen nie in `Logger` oder `print` ausgeben.
///
/// Swift-Hinweis: Alle Eigenschaften haben einen Vorgabewert oder sind optional (iCloud-Regeln, ADR-0002); keine
/// Beziehungen, Klasse und Schuljahr stehen als Werte im Datensatz.
@Model
final class StudentRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  /// Klasse wie im Stundenplan eingegeben; verglichen wird normalisiert (`SchoolClass`).
  var schoolClassText: String = ""
  var startYear: Int = 0
  var displayName: String = ""
  /// `Gender.rawValue`; `nil` = keine Angabe.
  var genderRaw: String?
  var position: Int = 0
  var updatedAt: Date = Date.now
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init() {}
}

extension StudentPayload {
  var classYear: ClassYear {
    ClassYear(schoolClass: SchoolClass(schoolClassText), startYear: startYear)
  }

  /// Ein unbekannter Rohwert beim Geschlecht gilt als keine Angabe.
  func makeStudent(id: UUID) -> Student {
    Student(
      id: id, displayName: displayName, gender: genderRaw.flatMap(Gender.init(rawValue:)), position: position)
  }

  /// Setzt den Inhalt; `id`, `createdAt`, Klasse, Schuljahr und `updatedAt` bleiben Sache des Aufrufers.
  mutating func apply(_ student: Student) {
    displayName = student.displayName
    genderRaw = student.gender?.rawValue
    position = student.position
  }
}

extension StudentRecord {
  var classYear: ClassYear { content.classYear }
  func makeStudent() -> Student { content.makeStudent(id: id) }
  func apply(_ student: Student) { content.apply(student) }
}
