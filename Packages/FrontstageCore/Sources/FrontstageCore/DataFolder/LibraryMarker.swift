import Foundation

/// Inhalt von `library.json`: kennzeichnet einen Datenordner eindeutig (FR-14.1).
public struct LibraryMarker: Codable, Hashable, Sendable {
  public var formatVersion: Int
  public var libraryID: UUID
  public var createdAt: Date
  /// Schlüssel, mit dem der Datenordner verschlüsselt ist; `nil` = nicht verschlüsselt.
  public var keyID: DataKeyID?

  public init(libraryID: UUID, createdAt: Date) {
    self.formatVersion = RecordEnvelope.plainFormatVersion
    self.libraryID = libraryID
    self.createdAt = createdAt
  }

  /// Ab jetzt lehnen Geräte mit einer älteren App das Beitreten ab („neuere Version nötig“).
  public mutating func markSealed(with keyID: DataKeyID) {
    formatVersion = RecordEnvelope.sealedFormatVersion
    self.keyID = keyID
  }

  public var isSealed: Bool { formatVersion >= RecordEnvelope.sealedFormatVersion }
}
