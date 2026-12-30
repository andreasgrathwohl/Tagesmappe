import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

// Erfundene Namen und die Klassen 8b und 9c (Datenhygiene).
private let today = CalendarDay(year: 2026, month: 12, day: 12)  // Schuljahr 2026/27 ohne eingerichtetes Schuljahr
private let class8b = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026)

private func freshDefaults() -> UserDefaults {
  UserDefaults(suiteName: "test-\(UUID().uuidString)")!
}

@MainActor private func makeModel(
  store: FakeSeatingStore = FakeSeatingStore(), classes: [String] = ["8b", "9c"],
  defaults: UserDefaults = freshDefaults()
) -> ClassListModel {
  ClassListModel(
    store: store, timetableClasses: classes.map(SchoolClass.init), today: today, defaults: defaults)
}

@MainActor @Suite struct ClassListModelTests {
  @Test("FR-22.1: Klassen des Stundenplans stehen auch ohne Personen in der Liste")
  func listsTimetableClassesOfCurrentYear() {
    let model = makeModel()
    #expect(model.startYear == 2026)
    #expect(model.current.map(\.displayClass) == ["8b", "9c"])
    #expect(model.current.map(\.studentCount) == [0, 0])
    #expect(model.current.allSatisfy { $0.classYear.startYear == 2026 })
    #expect(model.expired.isEmpty)
  }

  @Test("UI-38: Die Übersicht zeigt je Klasse den aktuellen Sitzplan, sonst den ersten, ohne Sitzplan keinen")
  func previewsLeadingPlan() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    #expect(model.plans.isEmpty)
    let layout = try #require(SeatingLayout(text: "xx.xx"))
    let now = Date(timeIntervalSinceReferenceDate: 0)
    let first = SeatingPlan(name: "A", layout: layout, updatedAt: now)
    try store.saveSeatingPlan(first, classYear: class8b)
    model.reload()
    #expect(model.plans[class8b]?.id == first.id)
    let current = SeatingPlan(name: "B", layout: layout, activatedAt: now, updatedAt: now)
    try store.saveSeatingPlan(current, classYear: class8b)
    model.reload()
    #expect(model.plans[class8b]?.id == current.id)
    #expect(model.plans.count == 1)
  }

  @Test("FR-22.1: Eingefügter Text – eine Zeile je Name, leere und doppelte Zeilen entfallen")
  func addStudentsFromPastedText() {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    let added = model.addStudents(fromText: "Max M.\n\nLena K.\nMax M.\n", to: class8b)
    #expect(added == 2)
    #expect(model.errorKey == nil)
    #expect(model.students(of: class8b).map(\.displayName) == ["Max M.", "Lena K."])
    #expect(model.current.first { $0.classYear == class8b }?.studentCount == 2)
    // Weitere Namen kommen hinten dazu.
    model.addStudents(fromText: "Tom B.", to: class8b)
    #expect(model.students(of: class8b).map(\.displayName) == ["Max M.", "Lena K.", "Tom B."])
  }

  @Test("FR-22.1: Namen, die schon in der Liste stehen, kommen nicht doppelt dazu, mit Hinweis")
  func addStudentsSkipsAlreadyListed() {
    let model = makeModel()
    model.addStudents(fromText: "Max M.\nLena K.", to: class8b)
    // Dieselbe Eingabe noch einmal (etwa dieselbe Datei zweimal übernommen), dazu ein neuer Name.
    let added = model.addStudents(fromText: "Max M.\n Lena K. \nTom B.", to: class8b)
    #expect(added == 1)
    #expect(model.errorKey == "seating.error.alreadyListed")
    #expect(model.students(of: class8b).map(\.displayName) == ["Max M.", "Lena K.", "Tom B."])
  }

  @Test("FR-22.1: Bei 35 Personen ist Schluss, mit Meldung")
  func limitIsEnforced() throws {
    let store = FakeSeatingStore()
    for index in 0..<34 {
      try store.saveStudent(
        Student(displayName: "Person \(index + 1)", position: index), classYear: class8b, displayClass: "8b")
    }
    let model = makeModel(store: store)
    let added = model.addStudents(fromText: "Max M.\nLena K.\nTom B.", to: class8b)
    #expect(added == 1)
    #expect(model.errorKey == "seating.error.limit")
    #expect(model.students(of: class8b).count == 35)
  }

  @Test("FR-22.1: Zu lange Namen und leere Umbenennung werden abgelehnt")
  func invalidNamesAreRejected() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    let added = model.addStudents(fromText: "Mia S.\n" + String(repeating: "x", count: 41), to: class8b)
    #expect(added == 1)
    #expect(model.errorKey == "seating.error.name")
    let mia = try #require(model.students(of: class8b).first)
    #expect(!model.rename(mia.id, to: "   ", in: class8b))
    #expect(model.rename(mia.id, to: " Mia S. ", in: class8b))
    model.setGender(.female, for: mia.id, in: class8b)
    #expect(model.students(of: class8b).first?.gender == .female)
    #expect(model.students(of: class8b).first?.displayName == "Mia S.")
  }

  @Test("ADR-0021, E3: Der Datenschutz-Hinweis erscheint auf einem Gerät nur einmal")
  func privacyNoticeOnlyOnce() {
    let defaults = freshDefaults()
    let model = makeModel(defaults: defaults)
    #expect(model.needsPrivacyNotice)
    model.acknowledgePrivacyNotice()
    #expect(!model.needsPrivacyNotice)
    #expect(!makeModel(defaults: defaults).needsPrivacyNotice)
  }

  @Test("FR-22.7: Klassenlisten vergangener Schuljahre werden zum Löschen angeboten")
  func expiredListsAreOffered() throws {
    let store = FakeSeatingStore()
    let old = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2025)
    try store.saveStudent(Student(displayName: "Max M."), classYear: old, displayClass: "8b")
    let model = makeModel(store: store)
    #expect(model.expired.map(\.classYear) == [old])
    #expect(!model.current.contains { $0.classYear == old })
    model.removeClassList(old)
    #expect(model.expired.isEmpty)
    #expect(try store.students(of: old).isEmpty)
  }

  @Test("FR-22.1: Löschen einer Person nimmt ihre Regeln mit")
  func removeStudentRemovesRules() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    model.addStudents(fromText: "Max M.\nTom B.", to: class8b)
    let ids = model.students(of: class8b).map(\.id)
    try store.saveRule(StoredSeatingRule(rule: .apart(ids[0], ids[1])), classYear: class8b)
    model.remove(ids[0])
    #expect(model.students(of: class8b).map(\.displayName) == ["Tom B."])
    #expect(try store.rules(of: class8b).isEmpty)
  }
}
