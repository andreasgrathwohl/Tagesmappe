#if os(macOS)
  import Foundation

  /// Eine Ebene einer Ordnerfreigabe für das Materialregal (UI-29.3, FR-4.3): Unterordner und Dateien, ohne
  /// versteckte, je nach Namen sortiert wie im Finder („Blatt 2“ vor „Blatt 10“). Mit `folders` öffnet das Regal
  /// Unterordner der Freigabe, damit auch Material in „Unterricht/8b/…“ erreichbar ist.
  ///
  /// Liest selbst, weil `StorageService.files(in:)` nur die oberste Ebene und nur Dateien liefert. Der Zugriff folgt
  /// demselben Muster: Bookmark der Freigabe auflösen, Zugriff nur während des Auflistens öffnen. Das spätere
  /// Zuordnen geht wie bisher über `reference(forPickedFile:)` und braucht ihn nicht. Ein veraltetes Bookmark
  /// (`isStale`) löst trotzdem auf; erneuert wird es wie bisher von `FolderGrantStore` beim nächsten eigenen Auflösen.
  struct MaterialShelfListing: Equatable {
    /// Namen der Unterordner dieser Ebene.
    var folders: [String]
    /// Dateien dieser Ebene.
    var files: [URL]

    /// Liest die Ebene `folders` (Pfad von der Wurzel der Freigabe aus; leer = Wurzel). Wirft
    /// `StorageReadError.unresolvable`, wenn die Freigabe auf diesem Gerät nicht auflöst, sonst den Lesefehler.
    static func read(grant: FolderGrant, folders path: [String]) throws -> MaterialShelfListing {
      var isStale = false
      // Swift-Hinweis: `.withSecurityScope` liefert eine URL, deren Zugriff `startAccessingSecurityScopedResource()`
      // für die Sandbox öffnet – wie `FolderGrantStore.resolvedURL(for:)` am Mac. Der Zugriff auf den Ordner der
      // Freigabe gilt auch für alles darunter.
      guard
        let root = try? URL(
          resolvingBookmarkData: grant.bookmark, options: [.withSecurityScope], relativeTo: nil,
          bookmarkDataIsStale: &isStale)
      else { throw StorageReadError.unresolvable }
      let accessing = root.startAccessingSecurityScopedResource()
      defer { if accessing { root.stopAccessingSecurityScopedResource() } }
      var folder = root
      for name in path {
        folder = folder.appending(path: name, directoryHint: .isDirectory)
      }
      return try list(folder)
    }

    /// Listet `folder` eine Ebene tief: Ordner (ohne Pakete wie `.key`, die der Finder als Datei zeigt) und reguläre
    /// Dateien, je nach Namen sortiert.
    ///
    /// Swift-Hinweis: Die Schlüssel in `includingPropertiesForKeys` holt das Auflisten gleich mit; `resourceValues`
    /// liest sie danach ohne weiteren Zugriff auf jede Datei.
    static func list(_ folder: URL) throws -> MaterialShelfListing {
      let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isPackageKey]
      let entries = try FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
      var folders: [String] = []
      var files: [URL] = []
      for entry in entries {
        guard let values = try? entry.resourceValues(forKeys: keys) else { continue }
        if values.isRegularFile == true {
          files.append(entry)
        } else if values.isDirectory == true && values.isPackage != true {
          folders.append(entry.lastPathComponent)
        }
      }
      return MaterialShelfListing(
        folders: folders.sorted { $0.localizedStandardCompare($1) == .orderedAscending },
        files: files.sorted {
          $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        })
    }
  }
#endif
