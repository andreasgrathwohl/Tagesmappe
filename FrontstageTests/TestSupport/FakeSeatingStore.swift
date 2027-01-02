import Foundation
import FrontstageCore

@testable import Frontstage

/// Attrappe der Klassenlisten und Sitzpläne für die Modell-Tests (Teilplan 21). Hält alles im Speicher und
/// prüft Grenze und Namen wie `DataStore`. Die Tests setzen `years` direkt.
@MainActor final class FakeSeatingStore: SeatingStore {
  private(set) var revision = 0
  var years: [SchoolYear] = []
  private(set) var studentsByList: [ClassYear: [Student]] = [:]
  private(set) var displayClasses: [ClassYear: String] = [:]
  private(set) var rulesByList: [ClassYear: [StoredSeatingRule]] = [:]
  private(set) var plansByList: [ClassYear: [SeatingPlan]] = [:]
  /// Anzahl der Aufrufe von `saveSeatingPlan`.
  private(set) var savedPlanCount = 0
  /// Anzahl der gelungenen Aufrufe von `saveStudent`.
  private(set) var savedStudentCount = 0
  /// Lässt `saveStudent` scheitern wie ein volles oder gesperrtes Gerät.
  var failsToSaveStudents = false
  private struct SaveFailure: Error {}

  private func bump() { revision += 1 }

  func classLists() throws -> [ClassListSummary] {
    studentsByList.compactMap { key, students in
      students.isEmpty
        ? nil
        : ClassListSummary(
          classYear: key, displayClass: displayClasses[key] ?? key.schoolClass.normalized,
          studentCount: students.count)
    }.sorted(by: classListOrder)
  }

  func students(of classYear: ClassYear) throws -> [Student] {
    (studentsByList[classYear] ?? []).sorted(by: studentListOrder)
  }

  func saveStudent(_ student: Student, classYear: ClassYear, displayClass: String) throws {
    guard let name = Student.normalizedName(student.displayName) else { throw SeatingStoreError.invalidName }
    if failsToSaveStudents { throw SaveFailure() }
    var cleaned = student
    cleaned.displayName = name
    var list = studentsByList[classYear] ?? []
    if let index = list.firstIndex(where: { $0.id == student.id }) {
      list[index] = cleaned
    } else {
      guard list.count < SeatingGenerator.studentLimit else {
        throw SeatingStoreError.studentLimitReached(limit: SeatingGenerator.studentLimit)
      }
      list.append(cleaned)
    }
    studentsByList[classYear] = list
    if displayClasses[classYear] == nil { displayClasses[classYear] = displayClass }
    savedStudentCount += 1
    bump()
  }

  func removeStudent(id: UUID) throws {
    for key in studentsByList.keys { studentsByList[key]?.removeAll { $0.id == id } }
    for key in rulesByList.keys { rulesByList[key]?.removeAll { $0.rule.students.contains(id) } }
    bump()
  }

  func removeClassList(_ classYear: ClassYear) throws {
    studentsByList[classYear] = nil
    displayClasses[classYear] = nil
    rulesByList[classYear] = nil
    plansByList[classYear] = nil
    bump()
  }

  func rules(of classYear: ClassYear) throws -> [StoredSeatingRule] { rulesByList[classYear] ?? [] }

  func saveRule(_ rule: StoredSeatingRule, classYear: ClassYear) throws {
    var list = rulesByList[classYear] ?? []
    if let index = list.firstIndex(where: { $0.id == rule.id }) {
      list[index] = rule
    } else {
      list.append(rule)
    }
    rulesByList[classYear] = list
    bump()
  }

  func removeRule(id: UUID) throws {
    for key in rulesByList.keys { rulesByList[key]?.removeAll { $0.id == id } }
    bump()
  }

  func seatingPlansByClass() throws -> [ClassYear: [SeatingPlan]] {
    var result: [ClassYear: [SeatingPlan]] = [:]
    for key in plansByList.keys {
      let plans = try seatingPlans(of: key)
      if !plans.isEmpty { result[key] = plans }
    }
    return result
  }

  func seatingPlans(of classYear: ClassYear) throws -> [SeatingPlan] {
    let present = Set((studentsByList[classYear] ?? []).map(\.id))
    return (plansByList[classYear] ?? []).map { plan in
      var plan = plan
      plan.arrangement = plan.arrangement.restricted(to: plan.layout, students: present)
      return plan
    }.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
  }

  func saveSeatingPlan(_ plan: SeatingPlan, classYear: ClassYear) throws {
    var list = plansByList[classYear] ?? []
    if let index = list.firstIndex(where: { $0.id == plan.id }) {
      list[index] = plan
    } else {
      list.append(plan)
    }
    plansByList[classYear] = list
    savedPlanCount += 1
    bump()
  }

  func removeSeatingPlan(id: UUID) throws {
    for key in plansByList.keys { plansByList[key]?.removeAll { $0.id == id } }
    bump()
  }

  func currentSeatingPlan(of classYear: ClassYear) throws -> SeatingPlan? {
    latestActivatedPlan(try seatingPlans(of: classYear))
  }

  func currentStartYear(today: CalendarDay) throws -> Int {
    ClassYear.startYear(for: today, schoolYears: years)
  }
}
