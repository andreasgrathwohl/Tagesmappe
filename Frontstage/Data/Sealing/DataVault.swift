import Foundation
import FrontstageCore
import ObjectiveC
import SwiftData
import Synchronization

enum DataVaultError: Error, Equatable {
  /// Es gibt verschlüsselte Daten, aber dieses Gerät hat den Schlüssel nicht oder kann ihn gerade nicht lesen.
  /// Lieber nicht speichern als lesbar speichern (NFR-5).
  case keyMissing
}

/// Schlüssel des Datenbestands und alles Ver- und Entschlüsseln der App (ADR-0031).
///
/// Ein Schlüssel im Bund heißt zugleich „eingeschaltet“: Es gibt keinen zweiten Schalter, der davon abweichen könnte.
///
/// Swift-Hinweis: `Mutex` (Modul Synchronization) schützt den Zustand; damit ist die Klasse `Sendable`, und die Datensätze können sie
/// ohne Wechsel des Akteurs benutzen.
final class DataVault: Sendable {
  private struct CacheKey: Hashable {
    let id: UUID
    let sealed: Data
  }

  private struct State {
    var ring = KeyRing()
    var keys: [StoredDataKey] = []
    /// Der Schlüsselbund ließ sich nicht lesen (nicht: „enthält keinen Schlüssel“).
    var isUnavailable = false
    var missing: Set<DataKeyID> = []
    /// Nur gelungene Entschlüsselungen. Ein geänderter Inhalt hat andere Bytes, ein alter Eintrag kann also nie falsch sein.
    var cache: [CacheKey: any Sendable] = [:]
  }

  private static let cacheLimit = 8000
  private let state = Mutex(State())
  private let keys: any DataKeyStoring

  static let shared = DataVault(keys: defaultKeyStore())

  init(keys: any DataKeyStoring) {
    self.keys = keys
    reload()
  }

  /// Unter Tests und mit Beispieldaten nie der Schlüsselbund.
  private static func defaultKeyStore() -> any DataKeyStoring {
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return InMemoryDataKeyStore() }
    #if DEBUG
      if DebugLaunch.demoData {
        return InMemoryDataKeyStore(
          DebugLaunch.encryption == .on ? [StoredDataKey(secret: DebugLaunch.encryptionSecret, createdAt: .now)] : [])
      }
    #endif
    return KeychainDataKeyStore()
  }

  // MARK: - Schlüssel

  /// Liest den Schlüsselbund neu; `true`, wenn seither ein Schlüssel dazugekommen ist (iCloud-Schlüsselbund, Koppeln, Code).
  @discardableResult
  func reload() -> Bool {
    let loaded = Result { try keys.load() }
    return state.withLock { state in
      switch loaded {
      case .success(let loaded):
        // Ein Schlüssel, den es im Schlüsselbund nicht mehr gibt, gilt bis zum Beenden weiter: Ohne ihn würde Verschlüsseltes mitten in
        // der Arbeit unlesbar.
        let stored = loaded + state.keys.filter { known in !loaded.contains { $0.secret == known.secret } }
        state.keys = stored
        // Der älteste schreibt; bei gleicher Zeit entscheidet die Kennung, damit alle Geräte denselben nehmen.
        let sealers = stored.map { (date: $0.createdAt, sealer: AESContentSealer(secret: $0.secret)) }
          .sorted { ($0.date, $0.sealer.keyID.text) < ($1.date, $1.sealer.keyID.text) }
        let ring = KeyRing(sealers.map(\.sealer))
        let isNew = !ring.keyIDs.isSubset(of: state.ring.keyIDs)
        state.ring = ring
        state.isUnavailable = false
        state.missing.subtract(ring.keyIDs)
        return isNew
      case .failure:
        // Vorhandene Schlüssel im Arbeitsspeicher gelten weiter.
        state.isUnavailable = state.ring.active == nil
        return false
      }
    }
  }

  /// Legt ein Geheimnis ab und benutzt es.
  func add(_ secret: RecoverySecret, createdAt: Date = .now) throws {
    try keys.add(StoredDataKey(secret: secret, createdAt: createdAt))
    reload()
    guard keyIDs.contains(AESContentSealer(secret: secret).keyID) else { throw DataVaultError.keyMissing }
  }

  /// Übernimmt den Schlüssel eines vorhandenen Bestands (Koppeln, Wiederherstellungscode) vor einem eigenen, der hier inzwischen
  /// entstanden ist: Sonst schriebe dieses Gerät etwas, das die anderen nicht lesen können.
  func adopt(_ secret: RecoverySecret) throws {
    try add(secret, createdAt: Date(timeIntervalSince1970: 0))
  }

  var ring: KeyRing { state.withLock { $0.ring } }
  var keyIDs: Set<DataKeyID> { ring.keyIDs }
  /// Neuer Inhalt wird verschlüsselt geschrieben.
  var isSealing: Bool { ring.active != nil }
  /// Schlüssel, die beim Lesen gefehlt haben.
  var missingKeys: Set<DataKeyID> { state.withLock { $0.missing } }

  func noteMissing(_ ids: Set<DataKeyID>) {
    state.withLock { $0.missing.formUnion(ids.subtracting($0.ring.keyIDs)) }
  }

  /// Der Inhalt `sealed` lässt sich gerade nicht neu schreiben; `requireWritable()` lehnt das Speichern dann ab.
  func noteMissing(sealedBy sealed: Data) {
    if let keyID = SealedFrame(sealed)?.keyID { noteMissing([keyID]) }
  }

  /// Geheimnis des schreibenden Schlüssels, für Wiederherstellungscode und Koppeln.
  func activeSecret() throws -> RecoverySecret? {
    guard let active = ring.activeKeyID else { return nil }
    return try keys.load().map(\.secret).first { AESContentSealer(secret: $0).keyID == active }
  }

  /// Vor dem Speichern: Ohne Schlüssel darf nichts Lesbares neben verschlüsselten Daten entstehen.
  func requireWritable() throws {
    if state.withLock({ $0.isUnavailable }) { reload() }
    let blocked = state.withLock { $0.isUnavailable || ($0.ring.active == nil && !$0.missing.isEmpty) }
    if blocked { throw DataVaultError.keyMissing }
  }

  // MARK: - Inhalt

  /// `nil`, wenn sich der Inhalt nicht öffnen lässt (Schlüssel fehlt oder Bytes verändert).
  func open<Payload: Codable & Hashable & Sendable>(
    _ type: Payload.Type, from sealed: Data, model: SyncModel, id: UUID
  ) -> OpenedPayload<Payload>? {
    let key = CacheKey(id: id, sealed: sealed)
    let (hit, ring) = state.withLock { ($0.cache[key] as? OpenedPayload<Payload>, $0.ring) }
    if let hit { return hit }
    do {
      let opened = try SealedPayload.open(type, from: sealed, as: .record(model, id), with: ring)
      state.withLock {
        if $0.cache.count >= Self.cacheLimit { $0.cache.removeAll(keepingCapacity: true) }
        $0.cache[key] = opened
      }
      return opened
    } catch SealingError.unknownKey(let missing) {
      noteMissing([missing])
      return nil
    } catch {
      return nil
    }
  }

  func seal<Payload: Codable & Hashable & Sendable>(
    _ opened: OpenedPayload<Payload>, model: SyncModel, id: UUID
  ) throws -> Data {
    try SealedPayload.seal(opened, as: .record(model, id), with: ring)
  }

  /// Notiz-Datei neben dem Material. Fehlt der Schlüssel, zählt das nicht als fehlender Schlüssel des Bestands: In einem geteilten
  /// Ordner kann eine Kollegin mit eigenem Schlüssel schreiben.
  func openPenNotes(_ stored: Data) throws -> Data {
    guard SealedFrame.isSealed(stored) else { return stored }
    do {
      return try ring.open(stored, as: .penNoteFile)
    } catch SealingError.unknownKey(let id) {
      // Vielleicht ist er inzwischen über den iCloud-Schlüsselbund angekommen.
      guard reload() else { throw SealingError.unknownKey(id) }
      return try ring.open(stored, as: .penNoteFile)
    }
  }

  /// Vor dem Einschalten unverändert, danach verschlüsselt.
  func sealPenNotes(_ plain: Data) throws -> Data {
    try requireWritable()
    return isSealing ? try ring.seal(plain, as: .penNoteFile) : plain
  }

  func openAttachment(_ sealed: Data, id: UUID, field: String) throws -> Data {
    do {
      return try ring.open(sealed, as: .attachment(id, field: field))
    } catch SealingError.unknownKey(let missing) {
      noteMissing([missing])
      throw SealingError.unknownKey(missing)
    }
  }

  func sealAttachment(_ data: Data, id: UUID, field: String) throws -> Data {
    try ring.seal(data, as: .attachment(id, field: field))
  }
}

/// Nur für Tests, Vorschau und Beispieldaten.
final class InMemoryDataKeyStore: DataKeyStoring {
  private let stored: Mutex<[StoredDataKey]>

  init(_ keys: [StoredDataKey] = []) { stored = Mutex(keys) }

  func load() -> [StoredDataKey] { stored.withLock { $0 } }

  func add(_ key: StoredDataKey) {
    stored.withLock { keys in
      if !keys.contains(where: { $0.secret == key.secret }) { keys.append(key) }
    }
  }
}

// MARK: - Zuordnung zum Kontext

/// Swift-Hinweis: Ein „Associated Object“ der Objective-C-Laufzeit hängt einen Wert an ein fremdes Objekt; so findet jeder Datensatz über
/// seinen `modelContext` den richtigen `DataVault`. Nötig nur, weil Tests mehrere Geräte in einem Prozess nachbilden.
extension ModelContext {
  private nonisolated(unsafe) static let vaultKey = UnsafeRawPointer(UnsafeMutablePointer<UInt8>.allocate(capacity: 1))

  var vault: DataVault {
    get { objc_getAssociatedObject(self, Self.vaultKey) as? DataVault ?? .shared }
    set { objc_setAssociatedObject(self, Self.vaultKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
  }
}
