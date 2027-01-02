import Foundation
import FrontstageCore
import Observation

/// Warum eine Eingabe in der Klassenliste nicht oder nicht ganz übernommen wurde (UI-60). Die Tabelle zeigt es in der
/// Zeile, um die es geht.
enum StudentEntryIssue: Equatable {
  case empty, tooLong, alreadyListed, limit, notSaved

  /// Text in der Zeile der Tabelle (`Localizable.xcstrings`).
  var rowKey: String {
    switch self {
    case .empty: "seating.students.issue.empty"
    case .tooLong: "seating.students.issue.tooLong"
    case .alreadyListed: "seating.students.issue.alreadyListed"
    case .limit: "seating.error.limit"
    case .notSaved: "seating.error.save"
    }
  }

  /// Text oben auf der Seite, nach der Eingabe im Blatt: Dort ging es um mehrere Zeilen.
  var pageKey: String {
    switch self {
    case .empty, .tooLong: "seating.error.name"
    case .alreadyListed: "seating.error.alreadyListed"
    case .limit: "seating.error.limit"
    case .notSaved: "seating.error.save"
    }
  }
}

/// Logik der Klassenübersicht im Bereich „Sitzpläne“ (FR-22.1, FR-22.7, UI-31): Klassen des Stundenplans im
/// laufenden Schuljahr, ihre Klassenlisten und das Löschangebot für vergangene Schuljahre.
///
/// Datenschutz (ADR-0021): Namen gehen nie in `Logger` oder `print`; der Hinweis vor der ersten Namenseingabe
/// erscheint einmal je Gerät (`UserDefaults`, Schlüssel `seating.privacyNoticeAcknowledged`).
@MainActor @Observable final class ClassListModel {
  static let privacyNoticeKey = "seating.privacyNoticeAcknowledged"

  private let store: any SeatingStore
  private let timetableClasses: [SchoolClass]
  private let today: CalendarDay
  private let defaults: UserDefaults

  /// Klassen des Stundenplans im laufenden Schuljahr (auch leere), dazu Klassenlisten des laufenden oder eines
  /// späteren Schuljahrs ohne Klasse im Stundenplan; nach Startjahr und Klasse.
  private(set) var current: [ClassListSummary] = []
  /// Klassenlisten vergangener Schuljahre (Löschangebot, FR-22.7).
  private(set) var expired: [ClassListSummary] = []
  /// Je Klasse der Übersicht der Sitzplan für die Miniatur (UI-38): der aktuelle, sonst der erste. Enthält nur
  /// Kennungen, keine Namen; Klassen ohne Sitzplan fehlen.
  private(set) var plans: [ClassYear: SeatingPlan] = [:]
  /// Startjahr des laufenden Schuljahrs.
  private(set) var startYear: Int
  /// Schlüssel einer Meldung (`Localizable.xcstrings`), etwa `seating.error.limit`; `nil` ohne Meldung.
  private(set) var errorKey: String?
  private var privacyAcknowledged: Bool

  /// Bis `acknowledgePrivacyNotice()` wahr.
  var needsPrivacyNotice: Bool { !privacyAcknowledged }

  init(
    store: any SeatingStore, timetableClasses: [SchoolClass], today: CalendarDay,
    defaults: UserDefaults = .standard
  ) {
    self.store = store
    self.timetableClasses = timetableClasses
    self.today = today
    self.defaults = defaults
    self.startYear = ClassYear.startYear(for: today, schoolYears: [])
    self.privacyAcknowledged = defaults.bool(forKey: Self.privacyNoticeKey)
    reload()
  }

  /// Liest den Stand neu (auch nach Änderungen vom anderen Gerät).
  func reload() {
    startYear = (try? store.currentStartYear(today: today)) ?? ClassYear.startYear(for: today, schoolYears: [])
    let lists = (try? store.classLists()) ?? []
    var byKey: [ClassYear: ClassListSummary] = [:]
    for schoolClass in timetableClasses {
      let key = ClassYear(schoolClass: schoolClass, startYear: startYear)
      byKey[key] = ClassListSummary(classYear: key, displayClass: schoolClass.normalized, studentCount: 0)
    }
    for list in lists where list.classYear.startYear >= startYear {
      byKey[list.classYear] = list
    }
    current = byKey.values.sorted(by: classListOrder)
    let shown = Set(current.map(\.classYear))
    let byClass = (try? store.seatingPlansByClass()) ?? [:]
    plans = byClass.filter { shown.contains($0.key) }.compactMapValues(leadingPlan)
    expired = lists.filter { $0.classYear.startYear < startYear }.sorted(by: classListOrder)
  }

  func acknowledgePrivacyNotice() {
    defaults.set(true, forKey: Self.privacyNoticeKey)
    privacyAcknowledged = true
  }

  func clearError() { errorKey = nil }

  /// Meldung aus einer Ansicht, die selbst speichert (etwa „Sitzplan löschen“).
  func showError(_ key: String) { errorKey = key }

  func students(of classYear: ClassYear) -> [Student] {
    (try? store.students(of: classYear)) ?? []
  }

  /// Ergebnis einer Eingabe neuer Namen: Zahl der Übernommenen und, wenn etwas entfiel, der Grund.
  struct EntryResult: Equatable {
    var added = 0
    var issue: StudentEntryIssue?
  }

  /// Eingabe im Blatt „Namen hinzufügen“: wie `enter(_:in:)`, die Meldung steht danach oben auf der Seite (`errorKey`).
  @discardableResult func addStudents(fromText text: String, to classYear: ClassYear) -> Int {
    let result = enter(text, in: classYear)
    errorKey = result.issue?.pageKey
    return result.added
  }

  /// Nimmt neue Namen auf, eine Zeile je Name; die leere Zeile der Tabelle (UI-60) gibt genau einen, eine eingefügte
  /// Liste mehrere. Leere Zeilen und Doppelte in der Eingabe entfallen, zu lange Namen auch (`tooLong`). Namen, die
  /// schon in der Klassenliste stehen, entfallen ebenfalls, mit Hinweis (`alreadyListed`): Dieselbe Datei zweimal
  /// übernommen verdoppelt sonst die ganze Klasse. Bei 35 Personen ist Schluss (`limit`).
  func enter(_ text: String, in classYear: ClassYear) -> EntryResult {
    var result = EntryResult()
    // Ohne lesbare Liste wären Doppelte nicht zu erkennen: nichts aufnehmen, der Text bleibt beim Aufrufer.
    guard let existing = try? store.students(of: classYear) else {
      result.issue = .notSaved
      return result
    }
    let batch = StudentNameBatch(text: text, listed: existing.map(\.displayName))
    var nextPosition = (existing.map(\.position).max() ?? -1) + 1
    for name in batch.names {
      do {
        try store.saveStudent(
          Student(displayName: name, position: nextPosition), classYear: classYear,
          displayClass: displayClass(of: classYear))
        nextPosition += 1
        result.added += 1
      } catch SeatingStoreError.studentLimitReached(limit: _) {
        result.issue = .limit
        break
      } catch {
        result.issue = .notSaved
        break
      }
    }
    if result.issue == nil, batch.hasTooLong { result.issue = .tooLong }
    if result.issue == nil, batch.hasListed { result.issue = .alreadyListed }
    reload()
    return result
  }

  /// Ändert den Anzeigenamen; `nil`, wenn er gesichert oder unverändert ist. Steht die Person nicht mehr in der Liste
  /// (am anderen Gerät gelöscht), passiert nichts: Ein noch offenes Feld legt sie nicht neu an.
  func rename(_ id: UUID, to name: String, in classYear: ClassYear) -> StudentEntryIssue? {
    guard let clean = Student.normalizedName(name) else {
      return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .empty : .tooLong
    }
    return update(id, in: classYear) { $0.displayName = clean }
  }

  /// Setzt das Geschlecht; `nil` als Angabe heißt „keine Angabe“. Rückgabe wie `rename`.
  func setGender(_ gender: Gender?, for id: UUID, in classYear: ClassYear) -> StudentEntryIssue? {
    update(id, in: classYear) { $0.gender = gender }
  }

  func remove(_ id: UUID) {
    do {
      try store.removeStudent(id: id)
    } catch {
      errorKey = "seating.error.save"
    }
    reload()
  }

  func removeClassList(_ classYear: ClassYear) {
    do {
      try store.removeClassList(classYear)
    } catch {
      errorKey = "seating.error.save"
    }
    reload()
  }

  /// Schreibweise der Klasse für eine neue Person: wie in der Übersicht.
  private func displayClass(of classYear: ClassYear) -> String {
    (current + expired).first { $0.classYear == classYear }?.displayClass ?? classYear.schoolClass.normalized
  }

  /// Liest die Person frisch und schreibt nur bei einer echten Änderung; so bleibt stehen, was ein anderes Gerät
  /// inzwischen an ihren übrigen Angaben geändert hat.
  private func update(
    _ id: UUID, in classYear: ClassYear, change: (inout Student) -> Void
  ) -> StudentEntryIssue? {
    do {
      guard let stored = try store.students(of: classYear).first(where: { $0.id == id }) else { return nil }
      var student = stored
      change(&student)
      guard student != stored else { return nil }
      try store.saveStudent(student, classYear: classYear, displayClass: displayClass(of: classYear))
    } catch {
      return .notSaved
    }
    reload()
    return nil
  }
}
