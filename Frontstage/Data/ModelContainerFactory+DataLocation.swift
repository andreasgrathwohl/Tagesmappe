import Foundation
import FrontstageCore
import SwiftData

/// Container je Datenort (ADR-0012): iCloud spiegelt, OneDrive hält eine eigene lokale Datei ohne Spiegelung.
extension ModelContainerFactory {
  /// Application Support/Frontstage-onedrive.store
  static var oneDriveStoreURL: URL {
    URL.applicationSupportDirectory.appending(path: "Frontstage-onedrive.store", directoryHint: .notDirectory)
  }

  /// Eigene Datei, ausdrücklich ohne CloudKit-Spiegelung.
  static func makeOneDriveContainer(url: URL = oneDriveStoreURL) throws -> ModelContainer {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let schema = Self.schema
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    return try ModelContainer(
      for: schema, migrationPlan: FrontstageMigrationPlan.self, configurations: [configuration])
  }

  /// Liefert `makeContainer(for: .iCloud)` einen dauerhaften Speicher? Unter Tests und mit Beispieldaten ist alles
  /// bewusst flüchtig (dann `true`); sonst braucht es die Container-Kennung. Ohne sie fiele `makeContainer` auf einen
  /// Speicher im Arbeitsspeicher zurück – richtig für Vorschau und Start, aber kein Ziel für einen Umzug.
  static var isICloudStoreAvailable: Bool {
    let underTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    if underTest { return true }
    #if DEBUG
      if DebugLaunch.demoData { return true }
    #endif
    return cloudKitContainerIdentifier() != nil
  }

  /// Unter Tests: im Speicher wie `makeDefault`; sonst je nach Datenort.
  static func makeContainer(for location: DataLocation) throws -> ModelContainer {
    let underTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    if underTest { return try makeInMemoryContainer() }
    #if DEBUG
      // Beispieldaten für Bildschirmfotos (DebugLaunch): flüchtig, ohne CloudKit-Spiegelung. Der unsignierte
      // CI-Bau hat die Container-Kennung, aber keine iCloud-Berechtigung; die Spiegelung dort ist die
      // wahrscheinlichste Ursache für den Start ohne Fenster.
      if DebugLaunch.demoData { return try makeInMemoryContainer() }
    #endif
    switch location {
    case .iCloud:
      guard let identifier = cloudKitContainerIdentifier() else { return try makeInMemoryContainer() }
      return try makeCloudContainer(identifier: identifier)
    case .oneDrive:
      return try makeOneDriveContainer()
    }
  }

  /// Löscht die OneDrive-Datei samt `-shm`/`-wal` und dem verborgenen Ordner `.<Name>_SUPPORT` daneben, in dem
  /// SwiftData große Werte mit `@Attribute(.externalStorage)` ablegt (Tafelbilder, Zeichnungen) – sonst bliebe
  /// er bei jedem erneuten Beitreten liegen und wüchse. Fehlende Dateien sind kein Fehler.
  static func removeOneDriveStore(url: URL = oneDriveStoreURL) throws {
    try removeStoreFiles(at: url)
  }

  /// Entfernt den örtlichen Spiegel der iCloud-Daten; in iCloud bleibt alles. Es verschwindet die Datei, kein
  /// Datensatz: Gelöschte Datensätze würde die Spiegelung auf allen Geräten löschen. Nur aufrufen, solange kein
  /// Container diese Datei offen hat (beim Start mit Datenort OneDrive, ADR-0025).
  static func removeICloudMirror() throws {
    guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
    #if DEBUG
      if DebugLaunch.demoData { return }
    #endif
    guard let identifier = cloudKitContainerIdentifier() else { return }
    try removeStoreFiles(at: cloudConfiguration(identifier: identifier).url)
  }

  static func removeStoreFiles(at url: URL) throws {
    let manager = FileManager.default
    for suffix in ["", "-shm", "-wal"] {
      let file = URL(fileURLWithPath: url.path + suffix)
      if manager.fileExists(atPath: file.path) { try manager.removeItem(at: file) }
    }
    let support = externalStorageFolder(for: url)
    if manager.fileExists(atPath: support.path) { try manager.removeItem(at: support) }
    // Zwischenablage der iCloud-Spiegelung für große Werte; gibt es nur neben der gespiegelten Datei.
    let assets = url.deletingLastPathComponent().appending(
      path: url.deletingPathExtension().lastPathComponent + "_ckAssets", directoryHint: .isDirectory)
    if manager.fileExists(atPath: assets.path) { try manager.removeItem(at: assets) }
  }

  /// `Frontstage-onedrive.store` → `.Frontstage-onedrive_SUPPORT` im selben Ordner (Ablage von Core Data,
  /// auf der SwiftData aufsetzt).
  static func externalStorageFolder(for url: URL) -> URL {
    let name = url.deletingPathExtension().lastPathComponent
    return url.deletingLastPathComponent().appending(path: ".\(name)_SUPPORT", directoryHint: .isDirectory)
  }
}
