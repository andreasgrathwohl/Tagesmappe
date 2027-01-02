import Foundation

/// Ein Eintrag der OneDrive-Auswahl (FR-3.5): Ausschnitt eines Graph-driveItem mit Ordner- oder Datei-Kennzeichen.
/// Nur zum Anzeigen und Wählen; gespeichert wird daraus ein `MaterialReference` (`directReference`).
public struct OneDriveEntry: Hashable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var isFolder: Bool
  /// Anzahl der Kinder eines Ordners, wenn Graph sie nennt.
  public var childCount: Int?
  public var size: Int?
  public var eTag: String?
  public var webUrl: String?
  public var parentDriveID: String?
  public var parentID: String?
  /// `parentReference.path`, z. B. `/drive/root:/Englisch`; fehlt bei Suchtreffern mitunter.
  public var parentPath: String?
  /// Art des Laufwerks: `personal`, `business` oder `documentLibrary` (FR-3.9).
  public var parentDriveType: String?
  /// Änderungszeit, wie sie das hochladende Gerät gemeldet hat (`fileSystemInfo`); entspricht der Zeit der lokalen Datei.
  public var modified: Date?

  public init(
    id: String, name: String, isFolder: Bool, childCount: Int?, size: Int?, eTag: String?, webUrl: String?,
    parentDriveID: String?, parentID: String?, parentPath: String?, parentDriveType: String? = nil,
    modified: Date? = nil
  ) {
    self.id = id
    self.name = name
    self.isFolder = isFolder
    self.childCount = childCount
    self.size = size
    self.eTag = eTag
    self.webUrl = webUrl
    self.parentDriveID = parentDriveID
    self.parentID = parentID
    self.parentPath = parentPath
    self.parentDriveType = parentDriveType
    self.modified = modified
  }

  /// Dateiart aus der Endung; Ordner sind `.other`.
  public var fileKind: MaterialFileKind {
    isFolder ? .other : MaterialFileKind(fileExtension: (name as NSString).pathExtension)
  }

  /// Direkter Verweis auf diese Datei; `nil` für Ordner oder ohne Laufwerk.
  public var directReference: MaterialReference? {
    guard !isFolder, let drive = parentDriveID else { return nil }
    return DirectOneDrive.reference(driveID: drive, itemID: id, name: name, parentPath: parentPath)
  }
}

extension OneDriveEntry: Decodable {
  private enum CodingKeys: String, CodingKey {
    case id, name, folder, size, eTag, webUrl, parentReference, fileSystemInfo
  }

  private struct Folder: Decodable { let childCount: Int? }

  private struct Parent: Decodable {
    let driveId: String?
    let id: String?
    let path: String?
    let driveType: String?
  }

  private struct FileSystemInfo: Decodable { let lastModifiedDateTime: String? }

  /// Graph liefert ISO 8601 mit oder ohne Sekundenbruchteile.
  private static func date(_ text: String) -> Date? {
    (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
      ?? (try? Date.ISO8601FormatStyle().parse(text))
  }

  /// Swift-Hinweis: Ein eigener `init(from:)` in einer Erweiterung lässt den mitgliedweisen Initialisierer der
  /// Struktur bestehen. Graph kennzeichnet Ordner durch das Vorhandensein von `folder` (auch leer `{}`).
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let folder = try container.decodeIfPresent(Folder.self, forKey: .folder)
    let parent = try container.decodeIfPresent(Parent.self, forKey: .parentReference)
    self.init(
      id: try container.decode(String.self, forKey: .id),
      name: try container.decode(String.self, forKey: .name),
      isFolder: folder != nil,
      childCount: folder?.childCount,
      size: try container.decodeIfPresent(Int.self, forKey: .size),
      eTag: try container.decodeIfPresent(String.self, forKey: .eTag),
      webUrl: try container.decodeIfPresent(String.self, forKey: .webUrl),
      parentDriveID: parent?.driveId, parentID: parent?.id, parentPath: parent?.path, parentDriveType: parent?.driveType,
      modified: try container.decodeIfPresent(FileSystemInfo.self, forKey: .fileSystemInfo)?.lastModifiedDateTime
        .flatMap(Self.date))
  }
}

/// Eine Seite einer Graph-Liste (`value` und `@odata.nextLink`).
public struct OneDriveEntryPage: Decodable, Sendable {
  public var value: [OneDriveEntry]
  public var nextLink: String?

  private enum CodingKeys: String, CodingKey {
    case value
    case nextLink = "@odata.nextLink"
  }
}

/// Ordnet die Einträge der Auswahl (UI-25).
public enum OneDriveListing {
  /// Ordner zuerst, dann Dateien, je nach Name ohne Groß-/Kleinschreibung, Zahlen numerisch („Unit 2“ vor
  /// „Unit 10“). Notiz-Ordner (`.frontstage-notizen`, ADR-0011) sind abgeleitet und werden ausgeblendet. Mit `kinds`
  /// bleiben nur Dateien dieser Arten (Ordner immer).
  public static func sorted(_ entries: [OneDriveEntry], kinds: Set<MaterialFileKind>?) -> [OneDriveEntry] {
    let visible = entries.filter { entry in
      if entry.isFolder { return !entry.name.hasSuffix(PenNoteFileLayout.folderSuffix) }
      guard let kinds else { return true }
      return kinds.contains(entry.fileKind)
    }
    return visible.sorted { a, b in
      if a.isFolder != b.isFolder { return a.isFolder }
      return orderedBefore(a.name, b.name)
    }
  }

  /// Namensvergleich ohne Groß-/Kleinschreibung; Ziffernfolgen zählen als Zahl. Eigene Umsetzung statt
  /// `localizedStandardCompare`, damit der Kern unter Windows dasselbe ergibt.
  static func orderedBefore(_ a: String, _ b: String) -> Bool {
    let x = tokens(a)
    let y = tokens(b)
    for (left, right) in zip(x, y) where left != right {
      switch (left, right) {
      case (.number(let l), .number(let r)): return l < r
      case (.text(let l), .text(let r)): return l < r
      case (.number, .text): return true
      case (.text, .number): return false
      }
    }
    if x.count != y.count { return x.count < y.count }
    return a < b
  }

  private enum Token: Equatable {
    case text(String)
    case number(Int)
  }

  private static func tokens(_ name: String) -> [Token] {
    var result: [Token] = []
    var current = ""
    var inDigits = false
    func flush() {
      guard !current.isEmpty else { return }
      if inDigits, let value = Int(current) { result.append(.number(value)) } else { result.append(.text(current)) }
      current = ""
    }
    for character in name.precomposedStringWithCanonicalMapping.lowercased() {
      let isDigit = character.isASCII && character.isNumber
      if isDigit != inDigits { flush() }
      inDigits = isDigit
      current.append(character)
    }
    flush()
    return result
  }
}
