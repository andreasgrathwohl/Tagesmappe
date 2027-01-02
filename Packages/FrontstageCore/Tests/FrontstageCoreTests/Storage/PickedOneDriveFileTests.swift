import Foundation
import Testing

@testable import FrontstageCore

/// FR-3.9: Datei aus dem Finder → Eintrag im eigenen OneDrive, ohne zu raten.
@Suite("PickedOneDriveFile")
struct PickedOneDriveFileTests {
  private static let stamp = Date(timeIntervalSince1970: 1_790_000_000)

  private func file(_ root: String = "OneDrive-Personal", _ rest: [String] = ["Englisch", "Blatt.pdf"])
    -> PickedOneDriveFile?
  {
    PickedOneDriveFile(path: (["", "Users", "x", "Library", "CloudStorage", root] + rest).joined(separator: "/"))
  }

  private func entry(
    _ name: String = "Blatt.pdf", id: String = "1", size: Int? = 100, driveType: String? = "personal",
    modified: Date? = nil, isFolder: Bool = false
  ) -> OneDriveEntry {
    OneDriveEntry(
      id: id, name: name, isFolder: isFolder, childCount: nil, size: size, eTag: nil, webUrl: nil, parentDriveID: "d",
      parentID: "p", parentPath: "/drive/root:/Englisch", parentDriveType: driveType, modified: modified)
  }

  @Test("Pfad: Ordner und Name ab der Wurzel, Umlaute als NFC")
  func parsesPath() throws {
    let nested = try #require(file("OneDrive-Personal", ["Mathe", "U\u{0308}bungen", "Bru\u{0308}che.pdf"]))
    #expect(nested.folderPath == "Mathe/Übungen")
    #expect(Array(nested.folderPath.unicodeScalars) == Array("Mathe/\u{DC}bungen".unicodeScalars))
    #expect(nested.fileName == "Brüche.pdf")
    #expect(try #require(file("OneDrive-Personal", ["Blatt.pdf"])).folderPath == "")
  }

  @Test("Art des Kontos aus dem Ordnernamen", arguments: [
    ("OneDrive-Personal", true), ("OneDrive-Persönlich", true), ("OneDrive-Perso\u{0308}nlich", true),
    ("OneDrive-Musterschule", false),
  ])
  func accountKind(root: String, isPersonal: Bool) throws {
    #expect(try #require(file(root)).isPersonal == isPersonal)
  }

  @Test("Andere Orte, freigegebene Bibliotheken und die Wurzel selbst passen nicht")
  func rejectsOtherLocations() {
    #expect(PickedOneDriveFile(path: "/Users/x/Documents/Blatt.pdf") == nil)
    #expect(file("Dropbox-Personal") == nil)
    #expect(file("OneDrive-SharedLibraries-Musterschule") == nil)
    #expect(file("OneDrive-FreigegebeneBibliotheken–Musterschule") == nil)
    #expect(file("OneDrive-Personal", []) == nil)
  }

  @Test("Gleicher Name und gleiche Größe: derselbe Verweis wie aus dem Regal")
  func matchesBySize() throws {
    let wanted = entry()
    let match = try #require(file()).entry(among: [entry("Anderes.pdf", id: "2"), wanted], size: 100, modified: nil)
    #expect(match == wanted)
    #expect(match?.directReference == wanted.directReference)
    #expect(match?.directReference?.isDirectOneDrive == true)
  }

  @Test("Andere Größe zählt nur mit gleicher Änderungszeit (SharePoint verändert Office-Dateien)")
  func matchesByModificationDate() throws {
    let picked = try #require(file("OneDrive-Musterschule"))
    let online = entry(size: 140, driveType: "business", modified: Self.stamp)
    #expect(picked.entry(among: [online], size: 100, modified: Self.stamp.addingTimeInterval(0.6)) == online)
    #expect(picked.entry(among: [online], size: 100, modified: Self.stamp.addingTimeInterval(60)) == nil)
    #expect(picked.entry(among: [online], size: nil, modified: nil) == nil)
    #expect(picked.entry(among: [entry(size: nil, driveType: "business")], size: 100, modified: Self.stamp) == nil)
  }

  @Test("Anderes Konto, unbekannte Kontoart, Ordner und mehrdeutige Namen: kein Treffer")
  func neverGuesses() throws {
    let picked = try #require(file())
    #expect(picked.entry(among: [entry(driveType: "business")], size: 100, modified: nil) == nil)
    #expect(picked.entry(among: [entry(driveType: nil)], size: 100, modified: nil) == nil)
    #expect(picked.entry(among: [entry(isFolder: true)], size: 100, modified: nil) == nil)
    let twins = [entry("BLATT.pdf", id: "1"), entry("blatt.pdf", id: "2")]
    #expect(picked.entry(among: twins, size: 100, modified: nil) == nil)
    #expect(picked.entry(among: [], size: 100, modified: nil) == nil)
  }

  @Test("Graph-Antwort liefert Kontoart und Änderungszeit, mit und ohne Sekundenbruchteile")
  func decodesFingerprint() throws {
    func decode(_ date: String) throws -> OneDriveEntry {
      try JSONDecoder().decode(
        OneDriveEntry.self,
        from: Data(
          #"{"id":"1","name":"Blatt.pdf","size":5,"file":{},"parentReference":{"driveId":"d","driveType":"business"},"fileSystemInfo":{"lastModifiedDateTime":"\#(date)"}}"#
            .utf8))
    }
    let whole = try decode("2026-11-17T08:00:00Z")
    #expect(whole.parentDriveType == "business")
    let modified = try #require(whole.modified)
    #expect(try abs(#require(decode("2026-11-17T08:00:00.5Z").modified).timeIntervalSince(modified) - 0.5) < 0.01)
    #expect(try decode("unlesbar").modified == nil)
  }
}
