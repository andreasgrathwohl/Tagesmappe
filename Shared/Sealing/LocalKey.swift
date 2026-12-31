import Foundation
import FrontstageCore
import Security
import Synchronization

/// Der Geräteschlüssel: 32 Zufallsbyte im Schlüsselbund, nur auf diesem Gerät, für App und Widget gemeinsam.
///
/// Swift-Hinweis: `Mutex` (Modul Synchronization) schützt den gemerkten Schlüssel; Widget und App fragen von verschiedenen Threads.
final class LocalKey: Sendable {
  /// Schlüssel im Info.plist von App und Erweiterungen.
  static let infoKey = "FrontstageKeychainGroup"
  private static let service = "frontstage.local-key"
  private static let account = "v1"

  private let cached = Mutex<AESContentSealer?>(nil)

  func sealer() -> (any ContentSealer)? {
    cached.withLock { cached in
      if let cached { return cached }
      guard let key = Self.load() else { return nil }
      cached = AESContentSealer(localKey: key)
      return cached
    }
  }

  private static func load() -> Data? {
    // Unter Tests nie der Schlüsselbund.
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return randomKey() }
    // Ohne passende gemeinsame Gruppe bleibt der App ihr eigener Schlüsselbund; nur das Widget sieht dann nichts.
    var groups: [String?] = [nil]
    if let group = group(Bundle.main.object(forInfoDictionaryKey: infoKey) as? String) { groups.insert(group, at: 0) }
    for group in groups {
      let (status, key) = loadOrCreate(group: group)
      if let key { return key }
      // Nur „keine Berechtigung für diese Gruppe“ führt zum nächsten Versuch; ein gesperrter Schlüsselbund ist vorübergehend.
      if status != errSecMissingEntitlement { return nil }
    }
    // Unsignierter Bau ohne Schlüsselbund: gilt nur bis zum Beenden.
    return randomKey()
  }

  static func group(_ raw: String?) -> String? {
    guard let raw, !raw.isEmpty, !raw.contains("$("), !raw.hasPrefix(".") else { return nil }
    return raw
  }

  private static func query(group: String?) -> [String: Any] {
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecUseDataProtectionKeychain as String: true,
    ]
    if let group { query[kSecAttrAccessGroup as String] = group }
    return query
  }

  private static func loadOrCreate(group: String?) -> (OSStatus, Data?) {
    let found = read(group: group)
    guard found.0 == errSecItemNotFound else { return found }
    var item = query(group: group)
    item[kSecValueData as String] = randomKey()
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let status = SecItemAdd(item as CFDictionary, nil)
    // Danach lesen statt den eigenen Wert nehmen: App und Widget können gleichzeitig anlegen, dann gilt der erste.
    guard status == errSecSuccess || status == errSecDuplicateItem else { return (status, nil) }
    return read(group: group)
  }

  private static func read(group: String?) -> (OSStatus, Data?) {
    var query = query(group: group)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    return (status, status == errSecSuccess ? item as? Data : nil)
  }

  private static func randomKey() -> Data {
    Data((0..<32).map { _ in UInt8.random(in: .min ... .max) })
  }
}
