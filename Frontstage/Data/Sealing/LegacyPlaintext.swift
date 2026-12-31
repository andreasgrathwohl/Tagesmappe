import Foundation

/// Räumt beim Start weg, was Versionen vor der Verschlüsselung oder das System lesbar auf dem Gerät hinterlassen haben (NFR-5).
enum LegacyPlaintext {
  @MainActor static func cleanUpAtLaunch() {
    guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
    keepResponsesOffDisk()
    removeSharedCopies(in: FileManager.default.temporaryDirectory)
    FeedbackDraftStore.shared.sealLegacyFiles()
    DirectPenNoteCache().removeLegacyFiles()
  }

  /// `URLSession.shared` legt Antworten sonst in `Cache.db` ab, auch Datensätze aus OneDrive. Muss vor der ersten Anfrage laufen.
  private static func keepResponsesOffDisk() {
    URLCache.shared.removeAllCachedResponses()
    URLCache.shared.diskCapacity = 0
  }

  /// Kopien für das Teilen-Menü (CSV, Tafelbild, Rückmeldung) liegen in eigenen Ordnern mit einer Kennung als Namen.
  static func removeSharedCopies(in directory: URL) {
    let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    for item in items {
      let name = item.lastPathComponent
      let identifier = ["Feedback-", "template-"].first { name.hasPrefix($0) }.map { String(name.dropFirst($0.count)) } ?? name
      if UUID(uuidString: identifier) != nil { try? FileManager.default.removeItem(at: item) }
    }
  }
}
