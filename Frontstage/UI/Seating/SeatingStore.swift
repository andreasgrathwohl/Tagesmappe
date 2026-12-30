import Foundation
import FrontstageCore

/// Fehler der Klassenliste, die die Oberfläche anzeigen kann (FR-22.1).
enum SeatingStoreError: Error, Equatable {
  /// Die Klassenliste hat schon `limit` Personen (`SeatingGenerator.studentLimit`).
  case studentLimitReached(limit: Int)
  /// Der Anzeigename ist leer oder zu lang (`Student.normalizedName`).
  case invalidName
}

/// Eine Klassenliste für die Übersicht (kein SwiftData-Objekt).
struct ClassListSummary: Identifiable, Hashable, Sendable {
  var classYear: ClassYear
  /// Klasse in der Schreibweise des ersten Datensatzes (sonst wie im Stundenplan).
  var displayClass: String
  var studentCount: Int

  var id: ClassYear { classYear }
}

/// Schnittstelle der Klassenlisten und Sitzpläne zwischen Oberfläche und Datenhaltung (FR-22, ADR-0021).
/// Die Oberfläche sieht nur Werte; so lässt sie sich mit `FakeSeatingStore` testen.
///
/// Datenschutz: Anzeigenamen gehen nie in `Logger`, `print`, Widgets oder Rückmeldungen.
@MainActor protocol SeatingStore: AnyObject {
  var revision: Int { get }
  /// Alle Klassenlisten mit mindestens einer Person, nach Startjahr und Klasse.
  func classLists() throws -> [ClassListSummary]
  /// Nach `position`, dann Name.
  func students(of classYear: ClassYear) throws -> [Student]
  /// Fügt nach `id` ein oder ersetzt; die 36. Person ergibt `studentLimitReached`, ein ungültiger Name `invalidName`.
  func saveStudent(_ student: Student, classYear: ClassYear, displayClass: String) throws
  /// Löscht auch die Regeln mit dieser Person; ihr Platz in Sitzplänen verschwindet beim Lesen.
  func removeStudent(id: UUID) throws
  /// Löscht Personen, Regeln und Sitzpläne der Klassenliste.
  func removeClassList(_ classYear: ClassYear) throws
  /// Ohne unlesbare Regeln.
  func rules(of classYear: ClassYear) throws -> [StoredSeatingRule]
  func saveRule(_ rule: StoredSeatingRule, classYear: ClassYear) throws
  func removeRule(id: UUID) throws
  /// Nach Name; ohne Sitzpläne mit unlesbarem Raumaufbau; Belegung nur mit Personen der Liste.
  func seatingPlans(of classYear: ClassYear) throws -> [SeatingPlan]
  /// Alle Klassen auf einmal, je Klasse wie `seatingPlans(of:)`; Klassen ohne Sitzplan fehlen. Für die Übersicht: Einzeln
  /// gefragt, läse sie für jede Klasse sämtliche Personen und Sitzpläne.
  func seatingPlansByClass() throws -> [ClassYear: [SeatingPlan]]
  func saveSeatingPlan(_ plan: SeatingPlan, classYear: ClassYear) throws
  func removeSeatingPlan(id: UUID) throws
  /// Der Sitzplan mit dem jüngsten `activatedAt`; `nil`, wenn keiner aktiviert ist.
  func currentSeatingPlan(of classYear: ClassYear) throws -> SeatingPlan?
  /// Startjahr des Schuljahrs von `today` (`ClassYear.startYear(for:schoolYears:)`).
  func currentStartYear(today: CalendarDay) throws -> Int
}

extension DataStore: SeatingStore {}

/// Wählt aus mehreren Sitzplänen den aktuellen: jüngstes `activatedAt`, bei Gleichstand die kleinere id
/// (gleiches Ergebnis auf jedem Gerät).
func latestActivatedPlan(_ plans: [SeatingPlan]) -> SeatingPlan? {
  let activated = plans.compactMap { plan in plan.activatedAt.map { (date: $0, plan: plan) } }
  return activated.max {
    ($0.date, $1.plan.id.uuidString) < ($1.date, $0.plan.id.uuidString)
  }?.plan
}

/// Der Sitzplan, den Übersicht, Klassenseite und Blatt zuerst zeigen: der aktuelle, sonst der erste.
func leadingPlan(_ plans: [SeatingPlan]) -> SeatingPlan? {
  latestActivatedPlan(plans) ?? plans.first
}

/// Reihenfolge der Klassenlisten: Startjahr, dann Klasse.
func classListOrder(_ lhs: ClassListSummary, _ rhs: ClassListSummary) -> Bool {
  (lhs.classYear.startYear, lhs.classYear.schoolClass.normalized)
    < (rhs.classYear.startYear, rhs.classYear.schoolClass.normalized)
}

/// Reihenfolge in der Klassenliste: `position`, dann Name, dann id.
func studentListOrder(_ lhs: Student, _ rhs: Student) -> Bool {
  (lhs.position, lhs.displayName, lhs.id.uuidString) < (rhs.position, rhs.displayName, rhs.id.uuidString)
}
