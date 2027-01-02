import Foundation
import FrontstageCore
import OSLog
import Observation

/// Material im Schnellzugriff: Name, darunter Klasse, Fach und Tag.
struct QuickAccessMaterial: Identifiable, Hashable {
  let item: MaterialLinkItem
  let key: LessonKey
  let subtitle: String
  var id: UUID { item.id }
  var title: String { item.reference.displayName }
}

/// Unterrichtsstunde als Kachel oder Treffer.
struct QuickAccessLesson: Identifiable, Hashable {
  let lesson: Lesson
  let title: String
  let subtitle: String
  var id: LessonKey { lesson.key }
}

/// Laufende oder nächste Stunde mit Material und Jetzt-Moment.
struct QuickAccessFocus: Hashable {
  let row: LessonRow
  /// `nil`, wenn die Stunde weder läuft noch bald beginnt (oder keine Uhrzeit hat).
  let moment: LessonMoment?
}

/// Treffer einer Suche, je Gruppe höchstens acht.
struct QuickAccessResults: Hashable {
  var materials: [QuickAccessMaterial] = []
  var lessons: [QuickAccessLesson] = []
  var sections: [AppSection] = []

  var isEmpty: Bool { materials.isEmpty && lessons.isEmpty && sections.isEmpty }
}

/// Logik des Schnellzugriffs (`QuickAccess`, FR-23). Liest gebündelt in `reload()`; die Ansicht ruft es beim Erscheinen
/// und bei neuem Stand des Speichers (nicht schon das `init`, sonst läse das erste Erscheinen doppelt). Den
/// Suchbestand baut erst die erste Eingabe.
@MainActor @Observable final class QuickAccessModel {
  /// Suchbereich des Materials: 60 Tage zurück, 28 voraus; Stunden heute bis 28 Tage voraus.
  static let daysBack = 60
  static let daysAhead = 28

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "QuickAccess")

  private(set) var focus: QuickAccessFocus?
  private(set) var pinned: [QuickAccessMaterial] = []
  private(set) var recent: [QuickAccessMaterial] = []
  /// Je Klasse ihre laufende oder nächste Stunde.
  private(set) var classes: [QuickAccessLesson] = []
  private(set) var results = QuickAccessResults()
  /// Die Eingabe enthält ein Wort; dann stehen Treffer statt der Startseite.
  private(set) var isSearching = false
  private(set) var loadFailed = false

  private let environment: AppEnvironment
  private let historyStore: QuickAccessHistoryStore
  @ObservationIgnored private var query = ""
  @ObservationIgnored private var plan: Plan?
  @ObservationIgnored private var index: SearchIndex?
  @ObservationIgnored private var today: CalendarDay

  /// Stand des Stundenplans aus dem letzten Lesen.
  private struct Plan {
    let timetable: Timetable
    let periods: [NonTeachingPeriod]
    let changes: [ScheduleChange]
    /// Fach in Originalschreibweise je normalisiertem Namen: Der gespeicherte Schlüssel kennt nur die normalisierte.
    let subjects: [String: String]
  }

  private struct SearchIndex {
    let materials: [UUID: QuickAccessMaterial]
    let materialEntries: [QuickAccessEntry<UUID>]
    let lessons: [LessonKey: QuickAccessLesson]
    let lessonEntries: [QuickAccessEntry<LessonKey>]
    let sectionEntries: [QuickAccessEntry<AppSection>]
  }

  init(environment: AppEnvironment, history: QuickAccessHistoryStore) {
    self.environment = environment
    self.historyStore = history
    self.today = environment.today()
  }

  // MARK: Lesen

  func reload() {
    let store = environment.store
    today = environment.today()
    index = nil
    do {
      if let timetable = try store.timetable() {
        let subjects = Dictionary(
          timetable.entries.map { ($0.subject.normalized, $0.subject.display) }, uniquingKeysWith: { first, _ in first })
        plan = Plan(
          timetable: timetable, periods: try store.nonTeachingPeriods(), changes: try store.scheduleChanges(),
          subjects: subjects)
      } else {
        plan = nil
      }
      loadFailed = false
    } catch {
      Self.logger.error("Schnellzugriff laden gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      plan = nil
      loadFailed = true
    }
    updateFocus(rereading: true)
    updateClasses()
    updateHistory()
    if isSearching { runSearch() }
  }

  /// Takt: Restzeit und Wechsel zur nächsten Stunde; liest den Speicher nur, wenn die Stunde wechselt.
  func tick() {
    if environment.today() != today {
      reload()
      return
    }
    let before = focus?.row.lesson.key
    updateFocus(rereading: false)
    if focus?.row.lesson.key != before { updateClasses() }
  }

  /// Angeheftet und zuletzt geöffnet neu auflösen. Zuordnungen, die es (hier) nicht gibt, fehlen; ihre Kennung bleibt
  /// gemerkt, weil sie nach einem Wechsel des Datenorts oder dem nächsten Abgleich wieder da sein kann.
  func updateHistory() {
    let history = historyStore.history
    pinned = history.pinned.compactMap { material(linkID: $0) }
    recent = history.recent.compactMap { material(linkID: $0) }
  }

  private var nowTime: TimeOfDay { TimeOfDay(environment.now(), calendar: .current) }

  private func updateFocus(rereading: Bool) {
    guard let plan,
      let lesson = UpcomingLessons.currentOrNext(
        from: today, now: nowTime, timetable: plan.timetable, nonTeachingPeriods: plan.periods,
        changes: plan.changes)
    else {
      if focus != nil { focus = nil }
      return
    }
    let row: LessonRow?
    if !rereading, let current = focus?.row, current.lesson == lesson {
      row = current
    } else {
      // Derselbe Zeilenbau wie in der Tagesansicht: Material, Thema und Verfügbarkeit aus einer Hand.
      let content = DayViewModel.content(
        for: lesson.key.date, store: environment.store, storage: environment.storage
      ).content
      row = Self.row(for: lesson.key, in: content)
    }
    let moment = lesson.key.date == today ? LessonMoment.make(for: lesson, now: nowTime) : nil
    let new = row.map { QuickAccessFocus(row: $0, moment: moment) }
    // Nur bei echter Änderung: `@Observable` meldet jede Zuweisung.
    if focus != new { focus = new }
  }

  private static func row(for key: LessonKey, in content: DayContent) -> LessonRow? {
    guard case .rows(let rows) = content else { return nil }
    for case .lesson(let lesson) in rows where lesson.lesson.key == key { return lesson }
    return nil
  }

  private func updateClasses() {
    guard let plan else {
      classes = []
      return
    }
    classes = UpcomingLessons.nextPerClass(
      from: today, now: nowTime, timetable: plan.timetable, nonTeachingPeriods: plan.periods, changes: plan.changes
    ).map { lesson in
      QuickAccessLesson(
        lesson: lesson, title: lesson.key.schoolClass.normalized,
        subtitle: [lesson.key.subject.display, dayText(lesson.key.date), Self.periodText(lesson)]
          .joined(separator: " · "))
    }
  }

  // MARK: Texte

  /// „Heute“, „Morgen“, sonst „Do., 19. Nov.“.
  func dayText(_ day: CalendarDay) -> String {
    switch day.dayNumber - today.dayNumber {
    case 0: String(localized: "dayView.today")
    case 1: String(localized: "quickAccess.tomorrow")
    default: PreparationFormat.shortDate(day)
    }
  }

  /// „2. Stunde · 08:35 – 09:20“, ohne Zeitraster nur „2. Stunde“.
  static func periodText(_ lesson: Lesson) -> String {
    guard let time = lesson.time else { return String(localized: "dayView.period \(lesson.period)") }
    return String(
      localized: "dayView.row.periodTime \(lesson.period) \(LessonTimeFormat.range(time, on: lesson.key.date))")
  }

  private func classAndSubject(_ key: LessonKey) -> String {
    let name = key.subject.normalized
    // Fach, das der Stundenplan nicht mehr kennt: wenigstens groß beginnen.
    let subject = plan?.subjects[name] ?? (name.prefix(1).uppercased() + String(name.dropFirst()))
    return "\(key.schoolClass.normalized) · \(subject)"
  }

  private func material(_ item: MaterialLinkItem) -> QuickAccessMaterial? {
    guard let key = item.lessonKey else { return nil }
    return QuickAccessMaterial(
      item: item, key: key, subtitle: "\(classAndSubject(key)) · \(dayText(key.date))")
  }

  private func material(linkID: UUID) -> QuickAccessMaterial? {
    guard let item = try? environment.store.materialLinkItem(id: linkID) else { return nil }
    return material(item)
  }

  // MARK: Suche (FR-23.3)

  func search(_ text: String) {
    query = text
    let hasWord = !HelpText.words(text).isEmpty
    if isSearching != hasWord { isSearching = hasWord }
    if hasWord {
      runSearch()
    } else if !results.isEmpty {
      results = QuickAccessResults()
    }
  }

  private func runSearch() {
    let index = self.index ?? makeIndex()
    self.index = index
    results = QuickAccessResults(
      materials: QuickAccessSearch.matches(for: query, in: index.materialEntries).compactMap { index.materials[$0] },
      lessons: QuickAccessSearch.matches(for: query, in: index.lessonEntries).compactMap { index.lessons[$0] },
      sections: QuickAccessSearch.matches(for: query, in: index.sectionEntries))
  }

  private func makeIndex() -> SearchIndex {
    let store = environment.store
    var materials: [QuickAccessMaterial] = []
    var lessons: [QuickAccessLesson] = []
    do {
      materials = try store.materialLinkItems(
        from: today.adding(days: -Self.daysBack), through: today.adding(days: Self.daysAhead)
      ).compactMap { material($0) }
      lessons = try upcomingLessons(store: store)
    } catch {
      Self.logger.error("Suchbestand laden gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      loadFailed = true
    }
    return SearchIndex(
      materials: Dictionary(materials.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
      materialEntries: materials.map {
        QuickAccessEntry(id: $0.id, title: $0.title, subtitle: $0.subtitle, dayDistance: distance($0.key.date))
      },
      lessons: Dictionary(lessons.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
      lessonEntries: lessons.map {
        QuickAccessEntry(id: $0.id, title: $0.title, subtitle: $0.subtitle, dayDistance: distance($0.id.date))
      },
      sectionEntries: AppSection.allCases.map { QuickAccessEntry(id: $0, title: $0.title, subtitle: "") })
  }

  private func distance(_ day: CalendarDay) -> Int { day.dayNumber - today.dayNumber }

  /// Stattfindende Stunden heute bis 28 Tage voraus, im Untertitel Tag, Stunde und Thema.
  private func upcomingLessons(store: any PreparationStore) throws -> [QuickAccessLesson] {
    guard let plan else { return [] }
    var lessons: [Lesson] = []
    for offset in 0...Self.daysAhead {
      lessons += TimetableCalculator.lessons(
        on: today.adding(days: offset), timetable: plan.timetable, nonTeachingPeriods: plan.periods,
        changes: plan.changes
      ).filter { !$0.isCancelled }
    }
    let topics = try store.lessonTopics(for: lessons)
    return lessons.map { lesson in
      var parts = [dayText(lesson.key.date), String(localized: "dayView.period \(lesson.period)")]
      if let topic = topics[lesson.key] { parts.append(topic) }
      return QuickAccessLesson(
        lesson: lesson, title: "\(lesson.key.schoolClass.normalized) · \(lesson.key.subject.display)",
        subtitle: parts.joined(separator: " · "))
    }
  }

  // MARK: Anheften und in die laufende Stunde legen (FR-23.2)

  func isPinned(_ material: QuickAccessMaterial) -> Bool { historyStore.history.isPinned(material.id) }

  /// Alle Plätze sind mit vorhandenem Material belegt.
  var isPinnedFull: Bool { pinned.count >= QuickAccessHistory.limit }

  func togglePin(_ material: QuickAccessMaterial) {
    if isPinned(material) {
      historyStore.unpin(material.id)
    } else {
      historyStore.pin(material.id, known: Set(historyStore.history.pinned.filter { exists($0) }))
    }
    updateHistory()
  }

  /// Bei einem Lesefehler gilt die Zuordnung als vorhanden: lieber kein Platz als ein verlorenes Material.
  private func exists(_ linkID: UUID) -> Bool {
    do {
      return try environment.store.materialLinkItem(id: linkID) != nil
    } catch {
      return true
    }
  }

  /// Die Stunde, die gerade läuft; `nil` in Pausen und an freien Tagen.
  var runningKey: LessonKey? {
    guard let focus, case .running? = focus.moment else { return nil }
    return focus.row.lesson.key
  }

  /// Ordnet das Material der laufenden Stunde zu (samt Lösung, ohne Stiftnotizen wie in FR-3.2) und liefert den Wunsch,
  /// es dort zu öffnen; `nil`, wenn inzwischen keine Stunde mehr läuft. Liegt es schon dort, wird nur geöffnet.
  func placeInRunningLesson(_ material: QuickAccessMaterial) throws(AssignError) -> QuickAccessRequest? {
    tick()
    guard let key = runningKey else { return nil }
    if material.key == key { return .material(linkID: material.id, key: key) }
    let created: MaterialLinkItem
    do {
      if let link = material.item.webLink {
        let added = try environment.store.addWebLinkItem(link, to: key)
        return .material(linkID: added.id, key: key)
      }
      created = try environment.store.assignItem(material.item.reference, to: key, at: nil)
      if let solution = material.item.solution, created.solution == nil {
        try environment.store.setSolution(solution, forLinkID: created.id)
      }
    } catch {
      Self.logger.error("Zuordnen gescheitert: \(LogSafeError.describe(error), privacy: .public)")
      throw .saveFailed
    }
    // Bereithalten läuft nebenher: Das Öffnen soll nicht auf das Netz warten.
    let storage = environment.storage
    let reference = created.reference
    Task { await storage.didAssign([reference]) }
    return .material(linkID: created.id, key: key)
  }
}
