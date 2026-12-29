import Foundation
import FrontstageCore
import Observation

/// Logik der Liste „Jahresplan“ (FR-15.2): Pläne je Schuljahr und „Neuer Jahresplan“.
@MainActor @Observable final class CoursePlanListModel {
  private let store: any CoursePlanStore
  private let today: CalendarDay

  /// Je Schuljahr; das laufende zuerst, dann die neueren (nächstes zuerst), dann die älteren.
  private(set) var groups: [(title: String, plans: [CoursePlanSummary])] = []
  /// `false`, solange „Einrichten › Schuljahre“ leer ist.
  private(set) var hasSchoolYear = false
  var selection: UUID? {
    didSet { isAutomaticSelection = false }
  }
  /// Die Auswahl stammt aus `preselect`, nicht von der Lehrkraft.
  @ObservationIgnored private var isAutomaticSelection = false

  private var years: [SchoolYear] = []

  init(store: any CoursePlanStore, today: CalendarDay) {
    self.store = store
    self.today = today
    reload()
  }

  func reload() {
    years = (try? store.schoolYears()) ?? []
    hasSchoolYear = !years.isEmpty
    let summaries = (try? store.coursePlanSummaries()) ?? []
    let byYear = Dictionary(grouping: summaries, by: { $0.key.startYear })

    // Laufendes Schuljahr: das, das heute enthält; sonst nach dem Kalender (ab August das neue).
    let current =
      years.first { $0.contains(today) }?.startYear ?? (today.month >= 8 ? today.year : today.year - 1)
    let startYears = byYear.keys.sorted()
    let newer = startYears.filter { $0 > current }
    let older = Array(startYears.filter { $0 < current }.reversed())
    let ordered: [Int] = (startYears.contains(current) ? [current] : []) + newer + older

    groups = ordered.map { startYear in
      let title = years.first { $0.startYear == startYear }?.title ?? Self.title(for: startYear)
      return (title: title, plans: byYear[startYear] ?? [])
    }
  }

  /// Vorauswahl (UI-35): der Plan zu Fach und Jahrgang der laufenden oder nächsten Stunde, sonst der erste der Liste.
  /// Eine Wahl der Lehrkraft bleibt immer stehen. Ob vorausgewählt wird, entscheidet die Ansicht (nur bei regulärer
  /// Breite); `reload()` ruft es nicht auf.
  /// - Parameter updatingAutomatic: Auch eine frühere Vorauswahl nachführen (beim Erscheinen des Bereichs).
  func preselect(for lesson: Lesson?, updatingAutomatic: Bool = false) {
    guard selection == nil || (updatingAutomatic && isAutomaticSelection) else { return }
    let plans = groups.flatMap(\.plans)
    let key = lesson.flatMap { planKey(for: $0) }
    let target = plans.first { $0.key == key }?.id ?? plans.first?.id
    if selection != target { selection = target }
    isAutomaticSelection = target != nil
  }

  /// Schlüssel des Plans, dem die Stunde folgt; `nil` außerhalb der Schuljahre oder ohne erkennbaren Jahrgang.
  private func planKey(for lesson: Lesson) -> CoursePlanKey? {
    guard let year = years.first(where: { $0.contains(lesson.key.date) }),
      let grade = GradeLevel.resolve(lesson.key.schoolClass, overrides: year.gradeOverrides)
    else { return nil }
    return CoursePlanKey(subject: lesson.key.subject, gradeLevel: grade, startYear: year.startYear)
  }

  /// Vorschläge für „Neuer Jahresplan“: Fächer und Jahrgänge aus dem Stundenplan, Schuljahre aus Einrichten.
  func newPlanOptions() -> (subjects: [Subject], grades: [GradeLevel], startYears: [Int]) {
    let subjects = (try? store.timetableSubjects()) ?? []
    // Jahrgang je Klasse: aus den Ziffern, sonst aus der Handeinstellung (neueres Schuljahr gewinnt).
    var overrides: [String: Int] = [:]
    for year in years { overrides.merge(year.gradeOverrides) { _, new in new } }
    let classes = (try? store.timetableClasses()) ?? []
    let grades = Set(classes.compactMap { GradeLevel.resolve($0, overrides: overrides) }).sorted()
    return (subjects, grades, years.map(\.startYear).sorted())
  }

  /// Legt den Plan an und wählt ihn; gibt es den Schlüssel schon, wird der vorhandene gewählt. `false`, wenn das
  /// Anlegen scheiterte – das Blatt bleibt dann offen und sagt es, statt lautlos zu schließen.
  @discardableResult func create(subject: Subject, grade: GradeLevel, startYear: Int) -> Bool {
    let key = CoursePlanKey(subject: subject, gradeLevel: grade, startYear: startYear)
    guard let id = try? store.createCoursePlan(key) else { return false }
    reload()
    selection = id
    return true
  }

  private static func title(for startYear: Int) -> String {
    String(format: "%d/%02d", startYear, (startYear + 1) % 100)
  }
}
