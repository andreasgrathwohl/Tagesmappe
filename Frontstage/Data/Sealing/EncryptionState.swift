import Foundation
import FrontstageCore

/// Stand der Verschlüsselung auf diesem Gerät (NFR-5), wie ihn die Oberfläche zeigt.
enum EncryptionState: Equatable, Sendable {
  /// Noch nicht eingeschaltet, und es liegt nichts Verschlüsseltes vor.
  case off
  /// Neues wird verschlüsselt. `isIncomplete`: Für einige Datensätze fehlt hier der Schlüssel.
  case on(isIncomplete: Bool)
  /// Die Daten sind verschlüsselt, und dieses Gerät hat keinen Schlüssel dafür.
  case keyMissing
}

enum RecoveryCodeError: Error, Equatable {
  /// Vertippt oder unvollständig (die Prüfzeichen passen nicht).
  case invalid
  /// Ein gültiger Code, aber nicht der dieser Daten.
  case otherData
  /// Der Schlüsselbund nahm den Schlüssel nicht an.
  case notSaved
}

enum EncryptionSetupError: Error, Equatable {
  /// Inzwischen hat ein anderes Gerät eingeschaltet; es gilt dessen Schlüssel.
  case replaced(by: RecoverySecret)
}

extension DataVault {
  var encryptionState: EncryptionState {
    let missing = missingKeys
    if isSealing { return .on(isIncomplete: !missing.isEmpty) }
    return missing.isEmpty ? .off : .keyMissing
  }

  /// Nimmt einen Wiederherstellungscode an, wenn er zu einem fehlenden Schlüssel gehört (`missingKeys` oder `folderKey`, der Schlüssel eines
  /// Datenordners, dem dieses Gerät beitreten will). Ein fremder Code wird nie gespeichert: Das Gerät schriebe sonst mit ihm.
  func unlock(with code: String, folderKey: DataKeyID? = nil) throws(RecoveryCodeError) {
    guard let secret = RecoverySecret(code: code) else { throw .invalid }
    let keyID = AESContentSealer(secret: secret).keyID
    guard missingKeys.contains(keyID) || folderKey == keyID else { throw .otherData }
    do { try adopt(secret) } catch { throw .notSaved }
  }
}
