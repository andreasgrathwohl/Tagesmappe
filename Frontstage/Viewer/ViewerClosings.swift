import Foundation

/// Anzeigen, die schon zu sind, aber im Hintergrund noch ihre Notizen schreiben. So schließt „Fertig“ sofort, auch wenn
/// die Ablage langsam antwortet; öffnet man dasselbe Material gleich wieder, wartet das Laden auf das Schreiben – sonst
/// fehlten die letzten Striche und der nächste Strich überschriebe sie.
@MainActor final class ViewerClosings {
  private var running: [UUID: Task<Void, Never>] = [:]

  /// Führt `work` aus, nach einem noch laufenden Schließen derselben Zuordnung.
  @discardableResult
  func run(_ linkID: UUID, _ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
    let previous = running[linkID]
    let task = Task {
      await previous?.value
      await work()
    }
    running[linkID] = task
    Task {
      await task.value
      if running[linkID] == task { running[linkID] = nil }
    }
    return task
  }

  func wait(for linkID: UUID) async {
    await running[linkID]?.value
  }
}
