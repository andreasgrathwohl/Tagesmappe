import Foundation

/// Wozu ein verschlüsselter Inhalt gehört. Geht als Zusatzdaten in den Prüfwert ein: Wer einen Inhalt an eine andere Stelle
/// kopiert, macht ihn unlesbar.
public enum SealingContext: Hashable, Sendable {
  /// Inhalt eines Datensatzes in der Datenbank (lokal und iCloud).
  case record(SyncModel, UUID)
  /// Anhang eines Datensatzes (Zeichnung, Bild), in Datenbank und Datenordner gleich.
  case attachment(UUID, field: String)
  /// Hülle im Datenordner; `updatedAt` als Text, genau wie er in der Datei steht.
  case envelope(SyncModel, UUID, updatedAt: String, deviceID: String)
  /// Notiz-Datei neben dem Material. Ohne Ort: Sie zieht mit dem Dokument um.
  case penNoteFile
  /// Ablage nur auf diesem Gerät.
  case local(String)

  public var bytes: Data {
    let parts: [String] =
      switch self {
      case .record(let model, let id): ["record", model.rawValue, id.uuidString]
      case .attachment(let id, let field): ["attachment", id.uuidString, field]
      case .envelope(let model, let id, let updatedAt, let deviceID):
        ["envelope", model.rawValue, id.uuidString, updatedAt, deviceID]
      case .penNoteFile: ["penNoteFile"]
      case .local(let name): ["local", name]
      }
    return Data((["frontstage", "1"] + parts).joined(separator: "|").utf8)
  }
}

public enum SealingError: Error, Equatable, Sendable {
  /// Kein verschlüsselter Inhalt dieser App.
  case notSealed
  /// Mit einem Schlüssel verschlüsselt, den dieses Gerät nicht hat.
  case unknownKey(DataKeyID)
  /// Verändert, an die falsche Stelle kopiert oder falscher Schlüssel.
  case notAuthentic
  case cannotSeal
}

/// Ver- und Entschlüsseln mit genau einem Schlüssel. Als Protokoll, weil CryptoKit unter Windows fehlt und der Kern dort getestet
/// wird.
public protocol ContentSealer: Sendable {
  var keyID: DataKeyID { get }
  func seal(_ plain: Data, as context: SealingContext) throws(SealingError) -> Data
  func open(_ sealed: Data, as context: SealingContext) throws(SealingError) -> Data
}
