import Foundation
import SwiftData
import Testing

@testable import Frontstage

/// Nach dem Einschalten steht nichts Lesbares mehr in der Datenbankdatei (NFR-5).
@MainActor @Suite struct StoreCompactorTests {
  /// Alle Dateien neben der Datenbank, auch `-wal` und der verborgene Ordner für große Werte.
  private func files(containing text: String, in directory: URL) throws -> [String] {
    let needle = Data(text.utf8)
    let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey]))
    return try enumerator.compactMap { $0 as? URL }
      .filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
      .filter { try Data(contentsOf: $0).range(of: needle) != nil }
      .map(\.lastPathComponent)
  }

  /// Eigene Funktion: Der Container soll danach freigegeben und die Datei geschlossen sein.
  private func withStore(_ url: URL, vault: DataVault, _ body: (DataStore) throws -> Void) throws {
    let container = try ModelContainerFactory.makeOneDriveContainer(url: url)
    try body(DataStore(modelContext: ModelContext(container), vault: vault))
  }

  @Test("Name und großer Anhang verschwinden aus allen Dateien der Datenbank, der Inhalt bleibt")
  func nothingReadableRemains() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "compact-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Test.store", directoryHint: .notDirectory)
    let drawing = Data(String(repeating: "Beispielzeichnung ", count: 20_000).utf8)
    let vault = TestVault.plain
    try withStore(url, vault: vault) { store in
      let student = StudentRecord()
      store.modelContext.insert(student)
      student.content.displayName = "Max Mustermann"
      let page = BoardPageRecord()
      store.modelContext.insert(page)
      page.drawing = drawing
      try store.saveAndBump()
    }
    // Gegenprobe: Die Suche findet beides, solange es lesbar gespeichert ist.
    #expect(try !files(containing: "Max Mustermann", in: directory).isEmpty)
    #expect(try !files(containing: "Beispielzeichnung", in: directory).isEmpty)

    try vault.add(TestVault.secret)
    try withStore(url, vault: vault) { store in
      while try store.sealRemaining() > 0 {}
    }
    #expect(StoreCompactor.compact(url))
    #expect(try files(containing: "Max Mustermann", in: directory) == [])
    #expect(try files(containing: "Beispielzeichnung", in: directory) == [])
    try withStore(url, vault: vault) { store in
      // `try` außerhalb des Makros: Stünde es nur in `#expect`, hielte der Compiler die Closure für nicht werfend.
      let names = try store.modelContext.fetch(FetchDescriptor<StudentRecord>()).map(\.content.displayName)
      let drawings = try store.modelContext.fetch(FetchDescriptor<BoardPageRecord>()).map(\.drawing)
      #expect(names == ["Max Mustermann"])
      #expect(drawings == [drawing])
    }
  }
}

@Suite struct CompactionScheduleTests {
  @Test("Zwei Wochen lang höchstens täglich, danach nur noch auf Anforderung")
  func schedule() throws {
    let name = "compaction-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let day: TimeInterval = 86_400
    #expect(!CompactionSchedule.isDue(defaults: defaults, now: start))
    CompactionSchedule.noteSealing(defaults: defaults, now: start)
    #expect(CompactionSchedule.isDue(defaults: defaults, now: start))
    CompactionSchedule.noteCompacted(defaults: defaults, now: start)
    #expect(!CompactionSchedule.isDue(defaults: defaults, now: start + day / 2))
    #expect(CompactionSchedule.isDue(defaults: defaults, now: start + 2 * day))
    #expect(!CompactionSchedule.isDue(defaults: defaults, now: start + 15 * day))
  }
}
