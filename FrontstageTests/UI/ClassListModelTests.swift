import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

// Erfundene Namen und die Klassen 8b und 9c (Datenhygiene).
private let today = CalendarDay(year: 2026, month: 12, day: 12)  // Schuljahr 2026/27 ohne eingerichtetes Schuljahr
private let class8b = ClassYear(schoolClass: SchoolClass("8b"), startYear: 2026)

private typealias EntryResult = ClassListModel.EntryResult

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
    #expect(model.rename(mia.id, to: "   ", in: class8b) == .empty)
    #expect(model.rename(mia.id, to: String(repeating: "x", count: 41), in: class8b) == .tooLong)
    #expect(model.rename(mia.id, to: " Mia S. ", in: class8b) == nil)
    #expect(model.setGender(.female, for: mia.id, in: class8b) == nil)
    #expect(model.students(of: class8b).first?.gender == .female)
    #expect(model.students(of: class8b).first?.displayName == "Mia S.")
  }

  @Test("UI-60: Neue Namen kommen einzeln ans Ende der Tabelle, Abgelehntes meldet die Zeile statt der Seite")
  func enterAppendsOneByOne() {
    let model = makeModel()
    #expect(model.enter("Max M.", in: class8b) == EntryResult(added: 1, issue: nil))
    #expect(model.enter(" Lena K. ", in: class8b) == EntryResult(added: 1, issue: nil))
    #expect(model.enter("Max M.", in: class8b) == EntryResult(added: 0, issue: .alreadyListed))
    #expect(model.enter("  ", in: class8b) == EntryResult(added: 0, issue: nil))
    #expect(model.enter(String(repeating: "x", count: 41), in: class8b) == EntryResult(added: 0, issue: .tooLong))
    #expect(model.students(of: class8b).map(\.displayName) == ["Max M.", "Lena K."])
    #expect(model.students(of: class8b).map(\.position) == [0, 1])
    #expect(model.errorKey == nil)
  }

  @Test("UI-60: Die 36. Person lehnt die Zeile ab")
  func enterStopsAtLimit() {
    let model = makeModel()
    let names = (1...35).map { "Person \($0)" }.joined(separator: "\n")
    #expect(model.enter(names, in: class8b) == EntryResult(added: 35, issue: nil))
    #expect(model.enter("Max M.", in: class8b) == EntryResult(added: 0, issue: .limit))
    #expect(model.students(of: class8b).count == 35)
  }

  @Test("UI-60: Unverändertes wird nicht geschrieben")
  func unchangedIsNotWritten() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    model.addStudents(fromText: "Max M.", to: class8b)
    let max = try #require(model.students(of: class8b).first)
    let before = store.savedStudentCount
    #expect(model.rename(max.id, to: "Max M. ", in: class8b) == nil)
    #expect(model.setGender(nil, for: max.id, in: class8b) == nil)
    #expect(store.savedStudentCount == before)
    #expect(model.setGender(.male, for: max.id, in: class8b) == nil)
    #expect(store.savedStudentCount == before + 1)
  }

  @Test("UI-60: Umbenennen und Geschlecht lassen stehen, was ein anderes Gerät geändert hat")
  func editsKeepRemoteChanges() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    model.addStudents(fromText: "Max M.", to: class8b)
    var remote = try #require(model.students(of: class8b).first)
    remote.gender = .male
    // Das andere Gerät setzt das Geschlecht, hier ist noch der Name in Arbeit.
    try store.saveStudent(remote, classYear: class8b, displayClass: "8b")
    #expect(model.rename(remote.id, to: "Max Mu.", in: class8b) == nil)
    let max = try #require(model.students(of: class8b).first)
    #expect(max.displayName == "Max Mu.")
    #expect(max.gender == .male)
  }

  @Test("UI-60: Eine am anderen Gerät gelöschte Person entsteht durch ein offenes Feld nicht neu")
  func editsDoNotReviveRemovedStudent() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    model.addStudents(fromText: "Max M.\nTom B.", to: class8b)
    let max = try #require(model.students(of: class8b).first)
    try store.removeStudent(id: max.id)
    #expect(model.rename(max.id, to: "Max Mu.", in: class8b) == nil)
    #expect(model.setGender(.male, for: max.id, in: class8b) == nil)
    #expect(model.students(of: class8b).map(\.displayName) == ["Tom B."])
  }

  @Test("UI-60: Scheitert das Sichern, meldet es die Zeile, und der alte Stand bleibt")
  func failedSaveIsReported() throws {
    let store = FakeSeatingStore()
    let model = makeModel(store: store)
    model.addStudents(fromText: "Max M.", to: class8b)
    let max = try #require(model.students(of: class8b).first)
    store.failsToSaveStudents = true
    #expect(model.rename(max.id, to: "Max Mu.", in: class8b) == .notSaved)
    #expect(model.setGender(.male, for: max.id, in: class8b) == .notSaved)
    #expect(model.enter("Tom B.", in: class8b) == EntryResult(added: 0, issue: .notSaved))
    #expect(model.students(of: class8b) == [max])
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
