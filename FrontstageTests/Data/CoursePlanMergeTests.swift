import Foundation
import FrontstageCore
import SwiftData
import Testing

@testable import Frontstage

@MainActor @Suite struct CoursePlanMergeTests {
  private let early = Date(timeIntervalSince1970: 1_800_000_000)
  private let late = Date(timeIntervalSince1970: 1_800_003_600)

  @discardableResult
  private func addPlan(_ context: ModelContext, createdAt: Date) -> CoursePlanRecord {
    let plan = CoursePlanRecord()
    plan.createdAt = createdAt
    plan.content.subjectText = "Englisch"
    plan.content.gradeLevel = 8
    plan.content.startYear = 2026
    context.insert(plan)
    return plan
  }

  @discardableResult
  private func addWeek(
    _ context: ModelContext, to plan: CoursePlanRecord, monday: String, topic: String?,
    createdAt: Date, updatedAt: Date
  ) -> PlanWeekRecord {
    let week = PlanWeekRecord()
    week.coursePlan = plan
    week.content.mondayText = monday
    week.content.topic = topic
    week.createdAt = createdAt
    week.updatedAt = updatedAt
    context.insert(week)
    return week
  }

  @Test("Zwei Jahrespläne Englisch 8 2026 nach dem Abgleich → einer, beide Wochen daran")
  func mergeDuplicatesCollapsesCoursePlans() throws {
    let store = try makeStore()
    let context = store.modelContext
    let keeper = addPlan(context, createdAt: early)
    let dropped = addPlan(context, createdAt: late)
    addWeek(context, to: keeper, monday: "2026-11-16", topic: "A", createdAt: early, updatedAt: early)
    addWeek(context, to: dropped, monday: "2026-11-23", topic: "B", createdAt: late, updatedAt: late)
    try context.save()

    try store.mergeDuplicates()

    let plans = try context.fetch(FetchDescriptor<CoursePlanRecord>())
    #expect(plans.map(\.id) == [keeper.id])
    let weeks = try context.fetch(FetchDescriptor<PlanWeekRecord>())
    #expect(weeks.count == 2)
    #expect(weeks.allSatisfy { $0.coursePlan?.id == keeper.id })
  }

  @Test("Gleiche Woche zweimal → eine, Thema der zuletzt geänderten")
  func mergeDuplicatesTakesLatestWeekContent() throws {
    let store = try makeStore()
    let context = store.modelContext
    let keeper = addPlan(context, createdAt: early)
    let dropped = addPlan(context, createdAt: late)
    addWeek(context, to: keeper, monday: "2026-11-16", topic: "Alt", createdAt: early, updatedAt: early)
    addWeek(context, to: dropped, monday: "2026-11-16", topic: "Neu", createdAt: late, updatedAt: late)
    try context.save()

    try store.mergeDuplicates()

    let weeks = try context.fetch(FetchDescriptor<PlanWeekRecord>())
    #expect(weeks.count == 1)
    #expect(weeks.first?.content.topic == "Neu")
    #expect(weeks.first?.updatedAt == late)
    #expect(weeks.first?.coursePlan?.id == keeper.id)
  }

  @Test("FR-21.2: Doppelter Leistungsnachweis → der behaltene übernimmt den Notenschlüssel des Duplikats")
  func mergeTransfersGradingKey() throws {
    let store = try makeStore()
    let context = store.modelContext
    let plan = addPlan(context, createdAt: early)
    let key = try #require(GradingKey.standard(maxQuarterPoints: 160))

    func addAssessment(createdAt: Date, gradingKey: GradingKey?) -> AssessmentRecord {
      let record = AssessmentRecord()
      record.coursePlan = plan
      record.createdAt = createdAt
      record.apply(
        Assessment(
          id: record.id, monday: CalendarDay(year: 2026, month: 11, day: 16),
          day: CalendarDay(year: 2026, month: 11, day: 18), kind: .classTest, title: "KA 1",
          updatedAt: createdAt, gradingKey: gradingKey))
      context.insert(record)
      return record
    }
    let keeper = addAssessment(createdAt: early, gradingKey: nil)
    _ = addAssessment(createdAt: late, gradingKey: key)
    try context.save()

    try store.mergeDuplicates()

    let assessments = try context.fetch(FetchDescriptor<AssessmentRecord>())
    #expect(assessments.map(\.id) == [keeper.id])
    #expect(assessments.first?.makeAssessment()?.gradingKey == key)
    // Geänderter Inhalt bekommt einen neuen Zeitpunkt (`.now`), damit der Abgleich ihn hinausschreibt.
    #expect(assessments.first?.updatedAt != early)
  }

  @Test("Nur Jahrespläne doppelt: Zusammenführen läuft trotz leerem MergePlan")
  func coursePlanMergeRunsWhenTimetableMergeIsEmpty() throws {
    let store = try makeStore()
    let context = store.modelContext
    addPlan(context, createdAt: early)
    addPlan(context, createdAt: late)
    try context.save()

    let plan = try store.mergeDuplicates()

    #expect(plan.isEmpty)
    #expect(try context.fetchCount(FetchDescriptor<CoursePlanRecord>()) == 1)
  }
}
