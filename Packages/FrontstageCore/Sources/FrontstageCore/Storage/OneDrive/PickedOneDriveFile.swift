import Foundation

/// Datei aus dem Finder, die im synchronisierten OneDrive-Ordner des Macs liegt (FR-3.9).
///
/// Der Pfad `…/Library/CloudStorage/OneDrive-<Konto>/Ordner/Datei` nennt Ordner und Name ab der OneDrive-Wurzel, aber weder
/// Kennung noch Konto. Beides kommt aus der Ordnerliste von Graph; `entry(among:size:modified:)` nimmt einen Eintrag nur, wenn
/// er nachweislich dieselbe Datei ist. Im Zweifel `nil` – dann gilt der bisherige Weg über die Ordnerfreigabe.
public struct PickedOneDriveFile: Hashable, Sendable {
  /// Privates Konto („OneDrive-Personal“, auf deutschen Macs „OneDrive-Persönlich“), sonst Schule oder Arbeit.
  public let isPersonal: Bool
  /// Ordner ab der OneDrive-Wurzel, NFC, mit `/` getrennt; `""` = Wurzel.
  public let folderPath: String
  /// Dateiname, NFC.
  public let fileName: String

  /// So weit dürfen die Änderungszeiten auseinanderliegen; Graph rundet mitunter auf ganze Sekunden.
  private static let tolerance: TimeInterval = 2

  /// `nil`, wenn der Pfad nicht im eigenen OneDrive liegt.
  public init?(path: String) {
    let components = StoragePath.normalizedComponents(path)
    guard let index = components.firstIndex(of: "CloudStorage"), components.count > index + 2 else { return nil }
    let root = components[index + 1]
    guard root.hasPrefix("OneDrive-") else { return nil }
    let account = root.dropFirst("OneDrive-".count).lowercased()
    // Bibliotheken anderer liegen neben dem eigenen OneDrive und stehen nicht unter dessen Wurzel.
    guard !account.hasPrefix("sharedlibraries"), !account.hasPrefix("freigegebene") else { return nil }
    isPersonal = account == "personal" || account == "persönlich"
    folderPath = components[(index + 2)..<(components.count - 1)].joined(separator: "/")
    fileName = components[components.count - 1]
  }

  /// Der Eintrag zu dieser Datei unter den Kindern ihres Ordners.
  ///
  /// Verlangt: eindeutiger Name, passende Kontoart und gleiche Größe **oder** gleiche Änderungszeit. Die Zeit zählt, weil SharePoint
  /// Office-Dateien beim Hochladen ergänzt und die Größe dann abweicht.
  public func entry(among entries: [OneDriveEntry], size: Int?, modified: Date?) -> OneDriveEntry? {
    let files = entries.filter { !$0.isFolder }
    guard let name = StoragePath.matchName(fileName, among: files.map(\.name)),
      let match = files.first(where: { $0.name == name }),
      match.parentDriveType == (isPersonal ? "personal" : "business")
    else { return nil }
    if let size, size == match.size { return match }
    if let modified, let online = match.modified, abs(modified.timeIntervalSince(online)) <= Self.tolerance {
      return match
    }
    return nil
  }
}
