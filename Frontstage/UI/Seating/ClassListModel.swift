import Foundation
import FrontstageCore
import Observation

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

  /// Eine Zeile je Name; leere Zeilen und Doppelte in der Eingabe entfallen, zu lange Namen auch (Meldung
  /// `seating.error.name`). Namen, die schon in der Klassenliste stehen, entfallen ebenfalls, mit Hinweis
  /// (`seating.error.alreadyListed`): Dieselbe Datei zweimal übernommen verdoppelt sonst die ganze Klasse. Bei 35
  /// Personen ist Schluss (Meldung `seating.error.limit`). Liefert die Zahl der Übernommenen.
  @discardableResult func addStudents(fromText text: String, to classYear: ClassYear) -> Int {
    errorKey = nil
    let existing = students(of: classYear)
    // Vorhandene Namen gleich normalisiert wie die Eingabe (Kern: `Student.normalizedName`).
    let listed = Set(existing.map { Student.normalizedName($0.displayName) ?? $0.displayName })
    var seen = Set<String>()
    var names: [String] = []
    var hadInvalid = false
    var hadListed = false
    for line in text.components(separatedBy: .newlines) {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard !trimmed.isEmpty else { continue }
      guard let name = Student.normalizedName(trimmed) else {
        hadInvalid = true
        continue
      }
      if listed.contains(name) {
        hadListed = true
        continue
      }
      if seen.insert(name).inserted { names.append(name) }
    }
    var nextPosition = (existing.map(\.position).max() ?? -1) + 1
    var added = 0
    for name in names {
      do {
        try store.saveStudent(
          Student(displayName: name, position: nextPosition), classYear: classYear,
          displayClass: displayClass(of: classYear))
        nextPosition += 1
        added += 1
      } catch SeatingStoreError.studentLimitReached(limit: _) {
        errorKey = "seating.error.limit"
        break
      } catch {
        errorKey = "seating.error.save"
        break
      }
    }
    if errorKey == nil, hadInvalid { errorKey = "seating.error.name" }
    if errorKey == nil, hadListed { errorKey = "seating.error.alreadyListed" }
    reload()
    return added
  }

  /// `false` bei leerem oder zu langem Namen (Meldung `seating.error.name`).
  @discardableResult func rename(_ id: UUID, to name: String, in classYear: ClassYear) -> Bool {
    errorKey = nil
    guard let clean = Student.normalizedName(name) else {
      errorKey = "seating.error.name"
      return false
    }
    guard var student = students(of: classYear).first(where: { $0.id == id }) else { return false }
    student.displayName = clean
    return save(student, in: classYear)
  }

  func setGender(_ gender: Gender?, for id: UUID, in classYear: ClassYear) {
    guard var student = students(of: classYear).first(where: { $0.id == id }) else { return }
    student.gender = gender
    save(student, in: classYear)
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

  @discardableResult private func save(_ student: Student, in classYear: ClassYear) -> Bool {
    do {
      try store.saveStudent(student, classYear: classYear, displayClass: displayClass(of: classYear))
      reload()
      return true
    } catch {
      errorKey = "seating.error.save"
      return false
    }
  }
}
