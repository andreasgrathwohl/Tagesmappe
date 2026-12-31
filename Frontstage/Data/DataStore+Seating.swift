import Foundation
import FrontstageCore
import SwiftData

/// Klassenlisten, Sitzregeln und Sitzpläne (FR-22, ADR-0021). Nach außen gehen nur Werte.
///
/// Swift-Hinweis: Wie in den übrigen `DataStore`-Erweiterungen wird vollständig geladen und im Speicher
/// gefiltert (höchstens einige hundert Datensätze). Jede Schreibmethode speichert genau einmal über
/// `saveAndBump()`. Anzeigenamen nie in `Logger` oder `print` ausgeben.
extension DataStore {
  // MARK: - Klassenlisten

  func classLists() throws -> [ClassListSummary] {
    var summaries: [ClassYear: ClassListSummary] = [:]
    for record in try allStudentRecords() {
      let key = record.classYear
      if var summary = summaries[key] {
        summary.studentCount += 1
        summaries[key] = summary
      } else {
        summaries[key] = ClassListSummary(
          classYear: key, displayClass: record.content.schoolClassText, studentCount: 1)
      }
    }
    return summaries.values.sorted(by: classListOrder)
  }

  func students(of classYear: ClassYear) throws -> [Student] {
    try studentRecords(of: classYear).map { $0.makeStudent() }.sorted(by: studentListOrder)
  }

  func saveStudent(_ student: Student, classYear: ClassYear, displayClass: String) throws {
    guard let name = Student.normalizedName(student.displayName) else { throw SeatingStoreError.invalidName }
    var cleaned = student
    cleaned.displayName = name
    let records = try studentRecords(of: classYear)
    let record: StudentRecord
    if let existing = try allStudentRecords().first(where: { $0.id == student.id }) {
      record = existing
    } else {
      guard records.count < SeatingGenerator.studentLimit else {
        throw SeatingStoreError.studentLimitReached(limit: SeatingGenerator.studentLimit)
      }
      record = StudentRecord()
      record.id = student.id
      modelContext.insert(record)
    }
    record.content.schoolClassText = displayClass
    record.content.startYear = classYear.startYear
    record.apply(cleaned)
    record.updatedAt = Date.now
    try saveAndBump()
  }

  func removeStudent(id: UUID) throws {
    let matches = try allStudentRecords().filter { $0.id == id }
    guard !matches.isEmpty else { return }
    for record in matches { modelContext.delete(record) }
    for record in try allRuleRecords() where record.content.studentID == id || record.content.otherStudentID == id {
      modelContext.delete(record)
    }
    try saveAndBump()
  }

  func removeClassList(_ classYear: ClassYear) throws {
    for record in try studentRecords(of: classYear) { modelContext.delete(record) }
    for record in try allRuleRecords() where record.classYear == classYear { modelContext.delete(record) }
    for record in try allPlanRecords() where record.classYear == classYear { modelContext.delete(record) }
    try saveAndBump()
  }

  // MARK: - Sitzregeln

  func rules(of classYear: ClassYear) throws -> [StoredSeatingRule] {
    try allRuleRecords().filter { $0.classYear == classYear }.compactMap { $0.makeRule() }
  }

  func saveRule(_ rule: StoredSeatingRule, classYear: ClassYear) throws {
    let record: SeatingRuleRecord
    if let existing = try allRuleRecords().first(where: { $0.id == rule.id }) {
      record = existing
    } else {
      record = SeatingRuleRecord()
      record.id = rule.id
      let displayClass = try displayClass(of: classYear)
      modelContext.insert(record)
      record.content.schoolClassText = displayClass
      record.content.startYear = classYear.startYear
    }
    record.apply(rule)
    record.updatedAt = Date.now
    try saveAndBump()
  }

  func removeRule(id: UUID) throws {
    let matches = try allRuleRecords().filter { $0.id == id }
    guard !matches.isEmpty else { return }
    for record in matches { modelContext.delete(record) }
    try saveAndBump()
  }

  // MARK: - Sitzpläne

  func seatingPlans(of classYear: ClassYear) throws -> [SeatingPlan] {
    let present = Set(try studentRecords(of: classYear).map(\.id))
    return makePlans(try allPlanRecords().filter { $0.classYear == classYear }, present: present)
  }

  func seatingPlansByClass() throws -> [ClassYear: [SeatingPlan]] {
    let present = Dictionary(grouping: try allStudentRecords(), by: \.classYear).mapValues { Set($0.map(\.id)) }
    var result: [ClassYear: [SeatingPlan]] = [:]
    for (classYear, records) in Dictionary(grouping: try allPlanRecords(), by: \.classYear) {
      let plans = makePlans(records, present: present[classYear] ?? [])
      if !plans.isEmpty { result[classYear] = plans }
    }
    return result
  }

  /// Lesbare Sitzpläne nach Name; belegt nur mit Personen, die es noch gibt.
  private func makePlans(_ records: [SeatingPlanRecord], present: Set<UUID>) -> [SeatingPlan] {
    records.compactMap { record in
      guard var plan = record.makePlan() else { return nil }
      plan.arrangement = plan.arrangement.restricted(to: plan.layout, students: present)
      return plan
    }.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
  }

  func saveSeatingPlan(_ plan: SeatingPlan, classYear: ClassYear) throws {
    let record: SeatingPlanRecord
    if let existing = try allPlanRecords().first(where: { $0.id == plan.id }) {
      record = existing
    } else {
      record = SeatingPlanRecord()
      record.id = plan.id
      let displayClass = try displayClass(of: classYear)
      modelContext.insert(record)
      record.content.schoolClassText = displayClass
      record.content.startYear = classYear.startYear
    }
    record.apply(plan)
    try saveAndBump()
  }

  func removeSeatingPlan(id: UUID) throws {
    let matches = try allPlanRecords().filter { $0.id == id }
    guard !matches.isEmpty else { return }
    for record in matches { modelContext.delete(record) }
    try saveAndBump()
  }

  func currentSeatingPlan(of classYear: ClassYear) throws -> SeatingPlan? {
    latestActivatedPlan(try seatingPlans(of: classYear))
  }

  func currentStartYear(today: CalendarDay) throws -> Int {
    ClassYear.startYear(for: today, schoolYears: try schoolYears())
  }

  // MARK: - Hilfen

  /// Schreibweise der Klasse aus der Klassenliste; ohne Personen die normalisierte Form.
  private func displayClass(of classYear: ClassYear) throws -> String {
    try studentRecords(of: classYear).first?.content.schoolClassText ?? classYear.schoolClass.normalized
  }

  /// Älteste zuerst, damit bei doppelter id (vor dem Zusammenführen) die älteste gilt.
  private func allStudentRecords() throws -> [StudentRecord] {
    try modelContext.fetchReadable(FetchDescriptor<StudentRecord>())
      .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
  }

  private func studentRecords(of classYear: ClassYear) throws -> [StudentRecord] {
    try allStudentRecords().filter { $0.classYear == classYear }
  }

  private func allRuleRecords() throws -> [SeatingRuleRecord] {
    try modelContext.fetchReadable(FetchDescriptor<SeatingRuleRecord>())
      .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
  }

  private func allPlanRecords() throws -> [SeatingPlanRecord] {
    try modelContext.fetchReadable(FetchDescriptor<SeatingPlanRecord>())
      .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
  }
}
