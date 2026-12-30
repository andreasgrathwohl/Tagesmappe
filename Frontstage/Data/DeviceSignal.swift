import CloudKit
import Foundation
import OSLog

/// Weckt die anderen Geräte derselben Lehrkraft (ADR-0027). Hinter einem Protokoll, damit Tests ohne iCloud mitzählen.
protocol DeviceSignaling: Sendable {
  /// Meldet dieses Gerät für Signale an.
  func subscribe() async
  /// „Es gibt Neues“ – ohne Inhalt.
  func send() async
}

/// Das Gerätesignal über die private iCloud-Datenbank der Lehrkraft (ADR-0027).
///
/// Liegen die Daten in OneDrive, erfährt ein Gerät im Hintergrund nichts von einer Änderung. Deshalb schreibt das Gerät,
/// das die Arbeitszeit geändert hat, einen Datensatz mit nichts als einem Zeitpunkt; iCloud schickt daraufhin den anderen
/// Geräten eine stille Mitteilung, und sie gleichen mit OneDrive ab. Ohne iCloud bleibt es bei der Abfrage der offenen
/// App; Fehler werden nur protokolliert.
///
/// Swift-Hinweis: Die Methoden sind keinem Akteur zugeordnet. Alle CloudKit-Objekte entstehen und enden in ihnen, es
/// wandert also keines über eine Akteurgrenze.
struct CloudDeviceSignal: DeviceSignaling {
  let containerIdentifier: String

  static let recordType = "DeviceSignal"
  private static let zoneName = "DeviceSignal"
  private static let subscriptionID = "device-signal"
  private static let fallbackZoneKey = "deviceSignal.zone"

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "DeviceSignal")

  /// `nil` ohne iCloud-Container und in Tests.
  static func makeDefault() -> CloudDeviceSignal? {
    guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
      let identifier = ModelContainerFactory.cloudKitContainerIdentifier()
    else { return nil }
    return CloudDeviceSignal(containerIdentifier: identifier)
  }

  func subscribe() async {
    do {
      // Eigene Zone: Änderungen in der Standardzone lösen kein Datenbank-Abonnement aus.
      _ = try await database.save(CKRecordZone(zoneName: Self.zoneName))
      let subscription = CKDatabaseSubscription(subscriptionID: Self.subscriptionID)
      let info = CKSubscription.NotificationInfo()
      // Nur dieses Feld setzen: Mit jedem weiteren wäre die Mitteilung sichtbar und bräuchte eine Erlaubnis.
      info.shouldSendContentAvailable = true
      subscription.notificationInfo = info
      // Mit gleicher Kennung ersetzt das Speichern das vorhandene Abonnement.
      _ = try await database.save(subscription)
    } catch {
      Self.logger.notice("Gerätesignal nicht angemeldet: \(LogSafeError.describe(error), privacy: .public)")
    }
  }

  func send() async {
    do {
      do {
        try await saveRecord()
      } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
        _ = try await database.save(CKRecordZone(zoneName: Self.zoneName))
        try await saveRecord()
      }
    } catch let error as CKError where Self.isTemporary(error.code) {
      Self.logger.notice("Gerätesignal nicht gesendet: \(LogSafeError.describe(error), privacy: .public)")
    } catch {
      await replaceZone()
    }
  }

  private var database: CKDatabase { CKContainer(identifier: containerIdentifier).privateCloudDatabase }

  private func saveRecord() async throws {
    let zone = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
    let record = CKRecord(
      recordType: Self.recordType, recordID: CKRecord.ID(recordName: "work-time", zoneID: zone))
    record["sentAt"] = Date.now
    // `.allKeys` überschreibt, ohne den Stand vom Server zu kennen.
    let result = try await database.modifyRecords(
      saving: [record], deleting: [], savePolicy: .allKeys, atomically: false)
    for saved in result.saveResults.values { _ = try saved.get() }
  }

  /// Ausweg, solange die Produktionsumgebung den Record-Typ nicht kennt (`docs/release/README.md`, Abschnitt 7): eine neue
  /// leere Zone, die vorige dieses Geräts fällt weg. Zonen brauchen kein Schema. Ob iCloud auch dafür eine Mitteilung
  /// schickt, sagt Apples Dokumentation nicht ausdrücklich.
  private func replaceZone() async {
    let defaults = UserDefaults.standard
    let previous = defaults.string(forKey: Self.fallbackZoneKey)
    let name = "\(Self.zoneName)-\(UUID().uuidString)"
    do {
      _ = try await database.save(CKRecordZone(zoneName: name))
      defaults.set(name, forKey: Self.fallbackZoneKey)
      if let previous {
        _ = try await database.deleteRecordZone(
          withID: CKRecordZone.ID(zoneName: previous, ownerName: CKCurrentUserDefaultName))
      }
    } catch {
      Self.logger.notice("Gerätesignal nicht gesendet: \(LogSafeError.describe(error), privacy: .public)")
    }
  }

  /// Netz, Anmeldung oder Auslastung: Der Ausweg über eine Zone scheiterte genauso.
  static func isTemporary(_ code: CKError.Code) -> Bool {
    switch code {
    case .networkUnavailable, .networkFailure, .serverResponseLost, .serviceUnavailable, .requestRateLimited, .zoneBusy,
      .notAuthenticated, .accountTemporarilyUnavailable, .managedAccountRestricted, .quotaExceeded,
      .operationCancelled, .missingEntitlement, .badContainer:
      true
    default: false
    }
  }
}

/// Bringt die stille Mitteilung vom App-Delegate zum Abgleich; `FrontstageApp` setzt `handler` beim Start.
@MainActor final class DeviceSignalReceiver {
  static let shared = DeviceSignalReceiver()

  /// `true`, wenn der Abgleich Neues brachte.
  var handler: (@MainActor () async -> Bool)?

  /// Höchstens 20 Sekunden: iOS gibt für eine stille Mitteilung 30 und weckt eine App, die überzieht, seltener.
  func received() async -> Bool {
    guard let handler else { return false }
    let work = Task { await handler() }
    return await BackgroundWork.wait(for: work, atMost: .seconds(20)) ?? false
  }
}
