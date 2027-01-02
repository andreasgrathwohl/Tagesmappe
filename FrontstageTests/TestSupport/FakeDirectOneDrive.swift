import Foundation
import FrontstageCore

@testable import Frontstage

/// In-Memory-OneDrive für Tests der direkten Wege (FR-3.5): ein Laufwerk `drive-1` mit Ordnerbaum. Jede Änderung
/// einer Datei ergibt einen neuen eTag.
final class FakeDirectOneDrive: DirectOneDriveAccessing, @unchecked Sendable {
  struct Item {
    var id: String
    var name: String
    var parentID: String?
    var isFolder: Bool
    var data: Data
    var eTag: String
    var modified: Date?
  }

  static let driveID = "drive-1"
  static let rootID = "root"

  private let lock = NSLock()
  private var items: [String: Item] = [FakeDirectOneDrive.rootID: Item(
    id: FakeDirectOneDrive.rootID, name: "root", parentID: nil, isFolder: true, data: Data(), eTag: "r")]
  private var counter = 0
  /// Art des Laufwerks (`parentReference.driveType`).
  var driveType = "personal"
  /// Wird statt jeder Antwort geworfen, solange gesetzt.
  var failure: (any Error)?
  /// Wird nur beim Laden eines Inhalts geworfen.
  var contentFailure: (any Error)?
  /// Wird nur beim Hochladen und Löschen geworfen (z. B. fehlende Zustimmung zu `Files.ReadWrite`).
  var writeFailure: (any Error)?
  private(set) var contentCalls = 0
  /// Geladene Dateien in der Reihenfolge der Aufrufe.
  private(set) var contentIDs: [String] = []
  private(set) var uploadedPaths: [String] = []
  private(set) var deletedIDs: [String] = []

  // MARK: Aufbau

  /// Legt eine Datei unter `path` ab der Wurzel an (Ordner nach Bedarf); liefert ihre Kennung.
  @discardableResult
  func addFile(_ path: String, data: Data = Data("x".utf8)) -> String {
    locked { put(data, parentID: Self.rootID, path: path) }
  }

  func setData(_ data: Data, itemID: String) {
    locked {
      items[itemID]?.data = data
      items[itemID]?.eTag = nextTag()
    }
  }

  /// Änderungszeit, wie sie Graph in `fileSystemInfo` meldet (FR-3.9).
  func setModified(_ date: Date?, itemID: String) { locked { items[itemID]?.modified = date } }

  /// Verschiebt und benennt um (wie in OneDrive); die Kennung bleibt.
  func move(itemID: String, toFolderPath folder: String, name: String) {
    locked {
      let parent = folderID(atPath: folder, from: Self.rootID, create: true)!
      items[itemID]?.parentID = parent
      items[itemID]?.name = name
    }
  }

  func remove(itemID: String) { locked { removeTree(itemID) } }

  /// Pfad ab der Wurzel → Daten, alle Dateien (für Prüfungen).
  var files: [String: Data] {
    locked {
      var result: [String: Data] = [:]
      for item in items.values where !item.isFolder { result[path(of: item.id)] = item.data }
      return result
    }
  }

  /// Pfade aller Ordner ab der Wurzel.
  var folders: Set<String> {
    locked { Set(items.values.filter { $0.isFolder && $0.id != Self.rootID }.map { path(of: $0.id) }) }
  }

  // MARK: DirectOneDriveAccessing

  func children(driveID: String?, folderID: String?) async throws -> [OneDriveEntry] {
    try check()
    return locked { childEntries(of: folderID ?? Self.rootID) }
  }

  func children(atRootPath path: String) async throws -> [OneDriveEntry]? {
    try check()
    return locked {
      guard let id = self.folderID(atPath: path, from: Self.rootID, create: false) else { return nil }
      return childEntries(of: id)
    }
  }

  func children(driveID: String, folderID: String, path: String) async throws -> [OneDriveEntry]? {
    try check()
    return locked {
      guard let id = self.folderID(atPath: path, from: folderID, create: false) else { return nil }
      return childEntries(of: id)
    }
  }

  func search(_ query: String) async throws -> [OneDriveEntry] {
    try check()
    return locked {
      items.values.filter { $0.id != Self.rootID && $0.name.lowercased().contains(query.lowercased()) }
        .map { entry(for: $0) }
    }
  }

  func entry(driveID: String, itemID: String) async throws -> OneDriveEntry? {
    try check()
    return locked { items[itemID].map { entry(for: $0) } }
  }

  func content(driveID: String, itemID: String) async throws -> Data {
    try check()
    if let contentFailure { throw contentFailure }
    return try locked {
      contentCalls += 1
      contentIDs.append(itemID)
      guard let item = items[itemID], !item.isFolder else { throw GraphError.httpStatus(404) }
      return item.data
    }
  }

  func upload(_ data: Data, driveID: String, parentID: String, path: String) async throws {
    try check()
    if let writeFailure { throw writeFailure }
    locked {
      _ = put(data, parentID: parentID, path: path)
      uploadedPaths.append(path)
    }
  }

  func delete(driveID: String, itemID: String) async throws {
    try check()
    if let writeFailure { throw writeFailure }
    locked {
      deletedIDs.append(itemID)
      removeTree(itemID)
    }
  }

  // MARK: Intern (unter Sperre)

  private func check() throws {
    if let failure { throw failure }
  }

  private func locked<T>(_ body: () throws -> T) rethrows -> T {
    lock.lock()
    defer { lock.unlock() }
    return try body()
  }

  private func nextTag() -> String {
    counter += 1
    return "\"{T\(counter)},1\""
  }

  private func put(_ data: Data, parentID: String, path: String) -> String {
    var parts = path.split(separator: "/").map(String.init)
    let name = parts.removeLast()
    let folder = folderID(atPath: parts.joined(separator: "/"), from: parentID, create: true)!
    if let existing = items.values.first(where: { $0.parentID == folder && $0.name == name }) {
      items[existing.id]?.data = data
      items[existing.id]?.eTag = nextTag()
      return existing.id
    }
    counter += 1
    let id = "item-\(counter)"
    items[id] = Item(id: id, name: name, parentID: folder, isFolder: false, data: data, eTag: nextTag())
    return id
  }

  private func folderID(atPath path: String, from start: String, create: Bool) -> String? {
    var current = start
    for part in path.split(separator: "/").map(String.init) {
      if let child = items.values.first(where: { $0.parentID == current && $0.name == part && $0.isFolder }) {
        current = child.id
      } else if create {
        counter += 1
        let id = "folder-\(counter)"
        items[id] = Item(id: id, name: part, parentID: current, isFolder: true, data: Data(), eTag: nextTag())
        current = id
      } else {
        return nil
      }
    }
    return current
  }

  private func removeTree(_ id: String) {
    for child in items.values where child.parentID == id { removeTree(child.id) }
    items[id] = nil
  }

  private func childEntries(of folder: String) -> [OneDriveEntry] {
    items.values.filter { $0.parentID == folder }.sorted { $0.name < $1.name }.map { entry(for: $0) }
  }

  private func path(of id: String) -> String {
    var parts: [String] = []
    var current = items[id]
    while let item = current, item.id != Self.rootID {
      parts.insert(item.name, at: 0)
      current = item.parentID.flatMap { items[$0] }
    }
    return parts.joined(separator: "/")
  }

  private func entry(for item: Item) -> OneDriveEntry {
    let parentPath = item.parentID.map { parent -> String in
      let folder = path(of: parent)
      return folder.isEmpty ? "/drive/root:" : "/drive/root:/" + folder
    }
    return OneDriveEntry(
      id: item.id, name: item.name, isFolder: item.isFolder, childCount: nil, size: item.data.count,
      eTag: item.isFolder ? nil : item.eTag, webUrl: "https://onedrive.example.com/\(item.id)",
      parentDriveID: Self.driveID, parentID: item.parentID, parentPath: parentPath,
      parentDriveType: driveType, modified: item.modified)
  }
}
