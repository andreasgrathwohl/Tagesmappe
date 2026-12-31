import Foundation
import FrontstageCore
import Security

/// Ein Geheimnis des Datenbestands, wie es im Schlüsselbund liegt.
struct StoredDataKey: Codable, Equatable, Sendable {
  let secret: RecoverySecret
  /// Bestimmt, welcher von mehreren Schlüsseln schreibt: der älteste.
  let createdAt: Date

  init(secret: RecoverySecret, createdAt: Date) {
    self.secret = secret
    self.createdAt = createdAt
  }

  private enum CodingKeys: String, CodingKey { case secret, createdAt }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    guard let secret = RecoverySecret(bytes: try container.decode(Data.self, forKey: .secret)) else {
      throw DecodingError.dataCorruptedError(forKey: .secret, in: container, debugDescription: "Länge")
    }
    self.secret = secret
    createdAt = try container.decode(Date.self, forKey: .createdAt)
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(secret.bytes, forKey: .secret)
    try container.encode(createdAt, forKey: .createdAt)
  }
}

/// Ablage der Geheimnisse. Ein Protokoll, weil der Schlüsselbund im unsignierten Testlauf nicht zur Verfügung steht.
protocol DataKeyStoring: Sendable {
  /// Wirft, wenn der Schlüsselbund gerade nicht lesbar ist (etwa vor dem ersten Entsperren) – das ist etwas anderes als „kein Schlüssel“.
  func load() throws -> [StoredDataKey]
  func add(_ key: StoredDataKey) throws
}

struct DataKeyStoreError: Error, Equatable {
  let status: OSStatus
}

/// Geheimnisse im iCloud-Schlüsselbund (ADR-0031, E3): Geräte derselben Apple-ID bekommen sie von selbst. Ist er ausgeschaltet, bleiben
/// sie auf diesem Gerät, und „Gerät koppeln“ oder der Wiederherstellungscode überträgt sie.
struct KeychainDataKeyStore: DataKeyStoring {
  private let service: String

  init(service: String = "frontstage.data-key") { self.service = service }

  private var baseQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrSynchronizable as String: true,
      kSecUseDataProtectionKeychain as String: true,
    ]
  }

  func load() throws -> [StoredDataKey] {
    // Erst die Konten, dann je Konto den Wert: „alle Werte auf einmal“ lehnt der Schlüsselbund je nach Plattform ab.
    var query = baseQuery
    query[kSecMatchLimit as String] = kSecMatchLimitAll
    query[kSecReturnAttributes as String] = true
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return [] }
    guard status == errSecSuccess else { throw DataKeyStoreError(status: status) }
    let accounts = (found as? [[String: Any]] ?? []).compactMap { $0[kSecAttrAccount as String] as? String }
    return try accounts.compactMap { account in
      var query = baseQuery
      query[kSecAttrAccount as String] = account
      query[kSecReturnData as String] = true
      query[kSecMatchLimit as String] = kSecMatchLimitOne
      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      if status == errSecItemNotFound { return nil }
      guard status == errSecSuccess, let data = item as? Data else { throw DataKeyStoreError(status: status) }
      return try? JSONDecoder().decode(StoredDataKey.self, from: data)
    }
  }

  func add(_ key: StoredDataKey) throws {
    var query = baseQuery
    query[kSecAttrAccount as String] = AESContentSealer(secret: key.secret).keyID.text
    query[kSecValueData as String] = try JSONEncoder().encode(key)
    // Auch gesperrt lesbar: Widget-Knöpfe und der Abgleich im Hintergrund brauchen den Schlüssel.
    query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    let status = SecItemAdd(query as CFDictionary, nil)
    // Schon da: derselbe Schlüssel, nichts zu tun.
    guard status == errSecSuccess || status == errSecDuplicateItem else { throw DataKeyStoreError(status: status) }
  }
}
