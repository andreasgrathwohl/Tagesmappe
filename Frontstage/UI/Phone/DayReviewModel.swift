import Foundation
import FrontstageCore
import Observation

/// Logik des Tagesrückblicks (FR-20.10, UI-33): Band und Lücken eines Tages, Vorschläge, ein Tipp füllt. Gerechnet wird
/// im Kern (`DayReview`, `DayBand`); geschrieben wird ein gewöhnlicher Eintrag mit Herkunft `manual`.
@MainActor @Observable final class DayReviewModel {
  /// Letzter Schritt, solange der Hinweis „Rückgängig“ ihn anbietet.
  enum LastAction: Equatable {
    case filled(WorkTimeEntry)
    case dismissed(DayGap)

    var id: String {
      switch self {
      case .filled(let entry): entry.id.uuidString
      case .dismissed(let gap): gap.id
      }
    }
  }

  /// Alles, was die Seite eines Tages zeigt. Alle sieben Tage liegen fertig nebeneinander, damit beim Wischen der
  /// Nachbartag schon zu sehen ist (UI-37).
  struct DayPage: Identifiable {
    let day: CalendarDay
    var gaps: [DayGap] = []
    /// Der Tag als Band (UI-33).
    var band = DayBand.empty
    /// Arbeitszeit des Tages, gerechnet wie in der Auswertung.
    var workedMinutes = 0
    /// Gehaltene Stunden des Tages und ihre Minuten; `0`, wenn Unterricht nicht gezählt wird.
    var teachingCount = 0
    var teachingMinutes = 0
    /// Ob an dem Tag Unterricht stattfindet (auch später am Tag).
    var hasTeaching = false
    /// Einer Stunde des Tages fehlt die Uhrzeit im Zeitraster; dann lassen sich keine Lücken bestimmen.
    var missesTimes = false

    /// Der Tag selbst, damit `scrollPosition(id:)` ihn als Ziel kennt.
    var id: CalendarDay { day }
  }

  /// Ein Tag der Wochenleiste.
  struct WeekDay: Hashable, Identifiable {
    let day: CalendarDay
    let hasGaps: Bool
    var id: String { day.storageText }
  }

  /// So viele Tage vor heute lassen sich nachholen.
  static let daysBack = 6
  /// Wahl der Dauer nach der letzten Stunde, in Minuten.
  static let durations = [30, 60, 90, 120, 180]

  private(set) var day: CalendarDay
  /// Die sechs Tage vor heute und heute, der älteste zuerst.
  private(set) var pages: [DayPage] = []
  /// Die sechs Tage vor heute und heute, der älteste zuerst.
  private(set) var week: [WeekDay] = []
  private(set) var hasTimetable = false
  /// Frühere Tage mit Lücken, der jüngste zuerst.
  private(set) var openDays: [CalendarDay] = []
  private(set) var lastAction: LastAction?
  /// Schlüssel in `Localizable.xcstrings`; `nil` ohne Fehler.
  private(set) var errorMessageKey: String?

  private let store: any WorkTimeStore
  private let defaults: UserDefaults
  private let now: @MainActor () -> Date
  private let calendar: Calendar
  private var facts: DayReviewFacts
  private var dismissed: DismissedGaps
  /// Von Hand gewählte Dauer je Lücke (`DayGap.id`).
  private var chosenMinutes: [String: Int] = [:]
  private var loadedToday: CalendarDay
  /// Im Band angetippte Lücke; gibt es sie nicht mehr, gilt die erste offene.
  private var focusedGapID: String?
  /// Zuletzt beantwortete Lücke, damit „Rückgängig“ wieder zu ihr führt, auch von einem anderen Tag aus.
  private var answeredGap: DayGap?

  init(
    store: any WorkTimeStore, defaults: UserDefaults = .standard, now: @escaping @MainActor () -> Date = { Date() },
    calendar: Calendar = .current
  ) {
    self.store = store
    self.defaults = defaults
    self.now = now
    self.calendar = calendar
    let today = CalendarDay(now(), calendar: calendar)
    day = today
    loadedToday = today
    facts = DayReviewFacts(store: store)
    dismissed = .load(from: defaults)
    reload()
  }

  var today: CalendarDay { CalendarDay(now(), calendar: calendar) }
  var isToday: Bool { day == today }

  /// Der gezeigte Tag.
  var page: DayPage { pages.first { $0.day == day } ?? DayPage(day: day) }
  var gaps: [DayGap] { page.gaps }
  var band: DayBand { page.band }
  var workedMinutes: Int { page.workedMinutes }
  var teachingCount: Int { page.teachingCount }
  var teachingMinutes: Int { page.teachingMinutes }
  var hasTeaching: Bool { page.hasTeaching }
  var missesTimes: Bool { page.missesTimes }

  /// Die Lücke, nach der gerade gefragt wird.
  var focusedGap: DayGap? { focusedGap(on: page) }

  /// Die Lücke, nach der die Seite eines Tages fragt.
  func focusedGap(on page: DayPage) -> DayGap? { page.gaps.first { $0.id == focusedGapID } ?? page.gaps.first }

  func reload() {
    let today = self.today
    // Tageswechsel: Wer „heute“ ansah, sieht jetzt den neuen Tag.
    if loadedToday != today, day == loadedToday { day = today }
    loadedToday = today
    // Über Nacht aus den sieben Tagen gefallen: Dafür gibt es keine Seite mehr.
    if day < today.adding(days: -Self.daysBack) { day = today }
    facts = DayReviewFacts(store: store)
    hasTimetable = facts.timetable != nil
    pages = (0...Self.daysBack).reversed().map { makePage(today.adding(days: -$0), today: today) }
    openDays = pages.reversed().filter { $0.day != today && !$0.gaps.isEmpty }.map(\.day)
    week = pages.map { WeekDay(day: $0.day, hasGaps: !$0.gaps.isEmpty) }
  }

  private func makePage(_ day: CalendarDay, today: CalendarDay) -> DayPage {
    var page = DayPage(day: day)
    page.missesTimes = facts.missesTimes(on: day)
    page.hasTeaching = page.missesTimes || !facts.blocks(on: day).isEmpty
    page.gaps = gaps(on: day)
    page.band = DayBand.make(
      day: day, lessons: facts.lessons(on: day), entries: facts.entries, dismissed: dismissed, gaps: page.gaps,
      gapEnds: Dictionary(uniqueKeysWithValues: page.gaps.map { ($0.id, self.end(for: $0)) }), now: now(),
      calendar: calendar)

    let sessions = WorkTimeModel.teachingSessions(
      day...day, timetable: facts.settings.countsTeaching ? facts.timetable : nil,
      nonTeaching: facts.nonTeachingPeriods, changes: facts.changes,
      now: (day: today, time: TimeOfDay(now(), calendar: calendar)))
    page.teachingCount = sessions.count
    page.teachingMinutes = sessions.reduce(0) { $0 + $1.minutes }
    page.workedMinutes =
      WorkTimeReport.make(
        WorkTimeReportInput(
          entries: facts.entries, teaching: sessions, range: day...day, now: now(), calendar: calendar,
          nonTeachingPeriods: facts.nonTeachingPeriods, assessmentMondays: [])
      ).totalMinutes
    return page
  }

  /// Heute oder einer der Tage davor; andere Tage werden ignoriert. Rechnet nichts neu: Beim Wischen kommt der Aufruf
  /// mitten in der Bewegung, und die Seiten liegen schon bereit.
  func select(_ newDay: CalendarDay) {
    guard newDay != day, pages.contains(where: { $0.day == newDay }) else { return }
    day = newDay
    focusedGapID = nil
  }

  /// Fragt als Nächstes nach dieser Lücke (Tipp im Band).
  func focus(_ gap: DayGap) { focusedGapID = gap.id }

  /// Drei Vorschläge aus Gewohnheit, dann der Rest für „Andere“.
  func activities(for gap: DayGap) -> (suggested: [WorkActivity], others: [WorkActivity]) {
    let all = DayReview.suggestions(
      for: gap, entries: facts.entries, countsTeaching: facts.settings.countsTeaching, now: now(),
      calendar: calendar, limit: WorkActivity.allCases.count)
    return (Array(all.prefix(3)), Array(all.dropFirst(3)))
  }

  /// Ende, das ein Tipp einträgt: die gewählte Dauer, höchstens bis zum spätesten sinnvollen Ende.
  func end(for gap: DayGap) -> Date {
    guard gap.kind == .afterTeaching, let minutes = chosenMinutes[gap.id] else { return gap.end }
    return min(gap.start.addingTimeInterval(TimeInterval(minutes * 60)), gap.latestEnd)
  }

  /// Dauern, die vor dem spätesten Ende liegen; nur für die Lücke nach der letzten Stunde.
  func durations(for gap: DayGap) -> [Int] {
    guard gap.kind == .afterTeaching else { return [] }
    let longest = gap.latestEnd.timeIntervalSince(gap.start) / 60
    return Self.durations.filter { Double($0) <= longest }
  }

  func setMinutes(_ minutes: Int, for gap: DayGap) {
    chosenMinutes[gap.id] = minutes
    // Das Band zeigt die gewählte Dauer.
    reload()
  }

  /// Trägt die Tätigkeit für die Lücke ein. Eine Lücke, die es inzwischen nicht mehr gibt (zweiter Tipp, Eintrag vom
  /// anderen Gerät), tut nichts.
  func fill(_ gap: DayGap, with activity: WorkActivity) {
    let end = self.end(for: gap)
    reload()
    guard gaps(on: gap.day).contains(where: { $0.id == gap.id && $0.latestEnd >= end }) else { return }
    let entry = WorkTimeEntry(start: gap.start, end: end, activity: activity, origin: .manual, createdAt: now())
    do {
      try store.saveWorkTimeEntry(entry)
      errorMessageKey = nil
      lastAction = .filled(entry)
      advance(after: gap)
    } catch {
      errorMessageKey = "workTime.error.save"
    }
    reload()
  }

  /// „Frei“: Die Lücke war keine Arbeitszeit.
  func dismiss(_ gap: DayGap) {
    dismissed.prune(before: today.adding(days: -14))
    // Mit der gewählten Dauer, wie Frage und Band sie zeigen.
    dismissed.dismiss(
      DayGap(day: gap.day, start: gap.start, end: end(for: gap), latestEnd: gap.latestEnd, kind: gap.kind))
    dismissed.save(to: defaults)
    lastAction = .dismissed(gap)
    advance(after: gap)
    reload()
  }

  /// Weiter zur nächsten Lücke des Tages; nach der letzten wieder zur ersten offenen.
  private func advance(after gap: DayGap) {
    answeredGap = gap
    focusedGapID = gaps(on: gap.day).first { $0.start > gap.start }?.id
  }

  func undoLast() {
    switch lastAction {
    case .filled(let entry):
      // Nur zurücknehmen, was noch so dasteht: Inzwischen bearbeitet (hier oder am iPad), bliebe die Änderung sonst
      // ohne Rückfrage auf der Strecke.
      do {
        if let current = try store.workTimeEntries().first(where: { $0.id == entry.id }),
          Self.isUnchanged(current, since: entry)
        {
          try store.removeWorkTimeEntry(id: entry.id)
        }
      } catch {
        errorMessageKey = "workTime.error.save"
      }
    case .dismissed(let gap):
      dismissed.restore(gap)
      dismissed.save(to: defaults)
    case nil: return
    }
    lastAction = nil
    // Zurück zu der Lücke, auch wenn inzwischen ein anderer Tag zu sehen ist.
    if let answeredGap { day = answeredGap.day }
    focusedGapID = answeredGap?.id
    reload()
  }

  private static func isUnchanged(_ current: WorkTimeEntry, since entry: WorkTimeEntry) -> Bool {
    current.start == entry.start && current.end == entry.end && current.activity == entry.activity
      && current.schoolClassText == entry.schoolClassText && current.subjectText == entry.subjectText
      && current.note == entry.note
  }

  func forgetLastAction() { lastAction = nil }
  func clearError() { errorMessageKey = nil }

  private func gaps(on day: CalendarDay) -> [DayGap] {
    facts.gaps(on: day, dismissed: dismissed, now: now(), calendar: calendar)
  }
}
