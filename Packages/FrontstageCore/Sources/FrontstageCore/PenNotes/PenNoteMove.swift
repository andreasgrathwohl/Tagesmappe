import Foundation

/// Umzug einer Notizseite mit Folienkennung beim Schreiben (FR-6.5): Ihr Index geht an eine neue Notizseite ohne
/// Kennung. Den Zielindex bestimmt `PenNoteFile.merged(…moves:)` gegen den Plattenstand.
public struct PenNotePageMove: Hashable, Sendable {
  /// Bisheriger Index der Seite.
  public let from: Int
  /// Stand der Seite im Speicher; gilt, wenn sie auf der Platte fehlt oder im Speicher geändert wurde.
  public var page: PenNotePage
  /// Im Speicher geändert (in diesem Schreibvorgang): Dann zieht dieser Stand um, nicht der der Platte.
  public var isEdited: Bool

  public init(from: Int, page: PenNotePage, isEdited: Bool = false) {
    self.from = from
    self.page = page
    self.isEdited = isEdited
  }

  /// Index der umgezogenen Seite im geschriebenen Stand: der höchste Index außer `from` mit derselben Kennung
  /// (neu angehängt ist er der höchste; ein schon von einem anderen Gerät umgezogener ist der einzige).
  public func destination(in file: PenNoteFile) -> Int? {
    guard let slideID = page.slideID else { return nil }
    return file.pages.filter { $0.slideID == slideID && $0.index != from }.map(\.index).max()
  }
}
