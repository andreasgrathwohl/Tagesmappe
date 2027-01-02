import Foundation
import Testing
@testable import FrontstageCore

@Suite("SyncScope")
struct SyncScopeTests {
  private let now = Date(timeIntervalSince1970: 200 * 24 * 3600)
  private let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

  private func ledger(paths: [String]) -> SyncLedger {
    var ledger = SyncLedger(deviceID: "dev-A", appFolderID: "ROOT")
    var items: [RemoteItem] = []
    for path in paths {
      let parts = path.split(separator: "/").map(String.init)
      if parts.count == 2 {
        items.append(
          RemoteItem(
            id: "F-\(parts[0])", name: parts[0], parentID: "ROOT", isFolder: true, isDeleted: false, eTag: nil,
            size: nil, lastModified: nil))
      }
      items.append(
        RemoteItem(
          id: "I-\(path)", name: parts.last, parentID: parts.count == 2 ? "F-\(parts[0])" : "ROOT",
          isFolder: false, isDeleted: false, eTag: "e", size: 1, lastModified: Date(timeIntervalSince1970: 0)))
    }
    ledger.applyRemote(items)
    return ledger
  }

  @Test func workTimeScopeCoversExactlyTheAgreedModels() {
    let excluded = Set(SyncModel.allCases).subtracting(SyncScope.workTime.models)
    #expect(excluded == [.materialLink, .penNote, .lessonInfo, .boardPage, .student, .seatingRule, .seatingPlan, .webLink])
    #expect(SyncScope.full.models == Set(SyncModel.allCases))
  }

  @Test("Eltern und Kinder liegen auf derselben Seite des Umfangs")
  func scopeIsClosedUnderParentChild() {
    let pairs: [(SyncModel, SyncModel)] = [
      (.timetable, .timetableEntry), (.coursePlan, .planWeek), (.coursePlan, .assessment), (.materialLink, .penNote),
    ]
    for (parent, child) in pairs {
      #expect(SyncScope.workTime.contains(parent) == SyncScope.workTime.contains(child))
    }
  }

  @Test func pathsFollowTheModel() {
    #expect(SyncScope.workTime.contains(path: "library.json"))
    #expect(SyncScope.workTime.contains(path: RemoteLayout.recordPath(model: .workTimeEntry, id: id)))
    #expect(!SyncScope.workTime.contains(path: RemoteLayout.recordPath(model: .student, id: id)))
    #expect(
      !SyncScope.workTime.contains(
        path: RemoteLayout.attachmentPath(model: .penNote, id: id, field: "drawing", hash: "ab")))
    #expect(!SyncScope.full.contains(path: "Notizen.txt"))
  }

  @Test func plannerReadsOnlyFilesInScope() {
    let paths = [
      RemoteLayout.recordPath(model: .workTimeEntry, id: id), RemoteLayout.recordPath(model: .student, id: id),
      RemoteLayout.recordPath(model: .materialLink, id: id),
    ]
    let ledger = ledger(paths: paths)
    #expect(DataFolderPlanner.filesToRead(ledger: ledger).count == 3)
    #expect(DataFolderPlanner.filesToRead(ledger: ledger, scope: .workTime).map(\.path) == [paths[0]])
  }

  @Test("Ein Gerät mit kleinem Umfang räumt nichts weg, was es nicht kennt")
  func resolverLeavesExcludedFilesAlone() {
    // Verwaister Anhang (älter als die Schonfrist) und fremde Kopie eines Anhangs.
    let ledger = ledger(paths: [
      RemoteLayout.attachmentPath(model: .penNote, id: id, field: "drawing", hash: "ab"),
      "PenNote/\(id.uuidString)-Kopie.bin",
    ])
    #expect(IncomingResolver.resolve(read: [], ledger: ledger, now: now).removeFiles.count == 2)
    #expect(IncomingResolver.resolve(read: [], ledger: ledger, now: now, scope: .workTime).removeFiles.isEmpty)
  }
}
