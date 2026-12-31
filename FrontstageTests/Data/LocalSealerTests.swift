import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Ablagen nur auf diesem Gerät (NFR-5): verschlüsselt mit dem Geräteschlüssel, ohne Einschalten.
@MainActor @Suite struct LocalSealerTests {
  private let sealer = LocalSealer(sealer: AESContentSealer(localKey: Data(repeating: 7, count: 32)))
  private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("local-\(UUID().uuidString)", isDirectory: true)

  private func contains(_ text: String, _ url: URL) throws -> Bool {
    try Data(contentsOf: url).range(of: Data(text.utf8)) != nil
  }

  private func makeDirectory() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  @Test("Hin und zurück, gebunden an die Ablage; Lesbares aus älteren Versionen kommt unverändert durch")
  func roundTrip() throws {
    let plain = Data("Max Mustermann".utf8)
    let sealed = try sealer.seal(plain, name: "a")
    #expect(sealed.range(of: plain) == nil)
    #expect(sealer.open(sealed, name: "a") == plain)
    #expect(sealer.open(sealed, name: "b") == nil)
    #expect(sealer.open(plain, name: "a") == plain)
  }

  @Test("Ohne Schlüssel wird nichts lesbar geschrieben, die alte Datei bleibt")
  func withoutKeyNothingIsWritten() throws {
    try makeDirectory()
    let url = directory.appendingPathComponent("x")
    try sealer.write(Data("alt".utf8), to: url, name: "a")
    let before = try Data(contentsOf: url)
    let locked = LocalSealer(sealer: nil)
    #expect(throws: LocalSealer.Failure.self) { try locked.write(Data("neu".utf8), to: url, name: "a") }
    #expect(locked.read(url, name: "a") == nil)
    #expect(try Data(contentsOf: url) == before)
  }

  @Test("Buch des Abgleichs: alte lesbare Datei wird gelesen und beim nächsten Schreiben ersetzt")
  func ledger() throws {
    try makeDirectory()
    let url = directory.appendingPathComponent("ledger.json")
    let book = SyncLedger(deviceID: "Beispielgeraet", appFolderID: "01APPROOT")
    try JSONEncoder().encode(book).write(to: url)
    let store = LedgerStore(fileURL: url, sealer: sealer)
    #expect(store.ledger == book)
    #expect(try contains("Beispielgeraet", url))
    store.ledger = book
    #expect(try !contains("Beispielgeraet", url))
    #expect(LedgerStore(fileURL: url, sealer: sealer).ledger == book)
  }

  @Test("Wartende Vorschau des Stundenplans: ebenso")
  func pendingImport() throws {
    try makeDirectory()
    let url = directory.appendingPathComponent("pending-import.json")
    let entry = TimetableEntry(weekday: .monday, period: 1, schoolClass: SchoolClass("8b"), subject: Subject("Englisch"))
    let day = CalendarDay(year: 2026, month: 11, day: 16)
    let snapshot = SourceSnapshot(
      kind: .schulmanager, fetchedAt: Date(timeIntervalSince1970: 1_795_000_000), range: day...day,
      timetable: .derived(DerivedTimetable(entries: [entry], weekVariantCount: 1, referenceWeekA: day)), bellSchedule: nil, changes: [])
    try JSONEncoder().encode(snapshot).write(to: url)
    let store = PendingImportStore(directory: directory, sealer: sealer)
    #expect(store.load() == snapshot)
    #expect(try contains("Englisch", url))
    try store.save(snapshot)
    #expect(try !contains("Englisch", url))
    #expect(store.load() == snapshot)
  }

  @Test("Entwurf der Rückmeldung: Text, Bild und Zeichnung verschlüsselt")
  func feedbackDraft() throws {
    let store = FeedbackDraftStore(directory: directory, sealer: sealer)
    let id = UUID()
    let bytes = Data("Beispielbild".utf8)
    try store.storeImage(bytes, for: id)
    try store.storeMarkup(bytes, for: id)
    for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) {
      #expect(try !contains("Beispielbild", directory.appendingPathComponent(name)))
    }
    #expect(store.imageData(for: id) == bytes)
    #expect(store.markupData(for: id) == bytes)
  }

  @Test("Schnappschuss für das Widget: verschlüsselt in der App-Gruppe, alter lesbarer Stand bleibt lesbar")
  func widgetSnapshot() throws {
    let defaults = try #require(UserDefaults(suiteName: "test.sealer.\(UUID().uuidString)"))
    let snapshot = WorkTimeSnapshot(
      running: .init(id: UUID(), activityRaw: "grading", start: Date(timeIntervalSince1970: 1_795_000_000), schoolClassText: "8b"),
      todayMinutes: 60, weekMinutes: 120, weekTargetMinutes: 2460, quickActivities: [], updatedAt: Date(timeIntervalSince1970: 1_795_000_100))
    let group = WorkTimeAppGroup(defaults: defaults, sealer: sealer)
    defaults.set(try snapshot.encoded(), forKey: WorkTimeSnapshot.defaultsKey)
    #expect(group.readSnapshot() == snapshot)
    group.write(snapshot)
    let stored = try #require(defaults.data(forKey: WorkTimeSnapshot.defaultsKey))
    #expect(SealedFrame.isSealed(stored))
    #expect(group.readSnapshot() == snapshot)
    // Das Widget ohne Schlüssel zeigt nichts, statt abzustürzen.
    #expect(WorkTimeAppGroup(defaults: defaults, sealer: LocalSealer(sealer: nil)).readSnapshot() == nil)
  }

  @Test("Gemeinsame Schlüsselbund-Gruppe: nur ein aufgelöster Wert gilt")
  func keychainGroup() {
    #expect(LocalKey.group(nil) == nil)
    #expect(LocalKey.group("$(AppIdentifierPrefix)x") == nil)
    #expect(LocalKey.group("ABCDE.com.example.frontstage.shared") == "ABCDE.com.example.frontstage.shared")
  }
}
