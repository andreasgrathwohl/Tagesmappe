import Foundation
import FrontstageCore
import Observation

/// Schmale Sicht auf den Controller für Tests.
@MainActor protocol PairingControlling: AnyObject {
  var location: DataLocation { get }
  var dataFolder: DataFolder? { get }
  func switchToOneDrive(anchor: AuthPresentationAnchor, expected: PairingPayload?) async throws
    -> PairingVerdict
  func switchToICloud(with secret: RecoverySecret?) async throws
  /// Nach dem letzten Wechsel auf iCloud: Hatten nicht alle Änderungen OneDrive erreicht? (A7)
  var lastSwitchLeftPendingChanges: Bool { get }
  /// Geheimnis des verschlüsselten Bestands; `nil`, solange nicht eingeschaltet.
  var activeSecret: RecoverySecret? { get }
  func adoptPairedKey(_ secret: RecoverySecret) throws
}

extension DataLocationController: PairingControlling {}

/// Ablauf des Koppelns (FR-14.1): eigenen Code zeigen, fremden scannen, bestätigen, übernehmen.
///
/// Swift-Hinweis: `@Observable` ersetzt `ObservableObject`/`@Published`; SwiftUI beobachtet jede gelesene
/// Eigenschaft automatisch. `private(set)` hält den Zustand von außen schreibgeschützt.
@MainActor @Observable final class PairingFlowModel {
  enum Step: Equatable {
    case showCode, scanning, confirm(PairingPayload), working, done
    case rejected(PairingVerdict), invalidCode, failed
    /// Der Code enthielt das Geheimnis und ist älter als fünf Minuten.
    case expired
    /// Die Daten sind verschlüsselt, der Code brachte den Schlüssel aber nicht mit.
    case keyMissing
  }

  private(set) var step: Step = .showCode
  /// Ob beim Scannen die Kamera bereitsteht; `nil` = wird noch geprüft (z. B. läuft die Rückfrage des Systems).
  private(set) var cameraReady: Bool?
  /// Nach gelungenem Wechsel auf iCloud: Nicht alle Änderungen haben OneDrive erreicht (Hinweis, kein Fehler; A7).
  private(set) var switchLeftPendingChanges = false
  /// Beginn der Gültigkeit des eigenen Codes.
  private(set) var codeDate: Date

  @ObservationIgnored private let controller: any PairingControlling
  @ObservationIgnored private let accountUsername: () -> String?
  @ObservationIgnored private let prepareCamera: @MainActor () async -> Bool
  @ObservationIgnored private let now: () -> Date

  /// `prepareCamera`: fragt beim ersten Mal nach dem Kamerazugriff und meldet, ob gescannt werden kann
  /// (in der App `PairingScannerView.prepareCamera`).
  init(
    controller: any PairingControlling, accountUsername: @escaping () -> String?,
    prepareCamera: @escaping @MainActor () async -> Bool = { true }, now: @escaping () -> Date = { .now }
  ) {
    self.controller = controller
    self.accountUsername = accountUsername
    self.prepareCamera = prepareCamera
    self.now = now
    self.codeDate = now()
  }

  /// Code dieses Geräts (nil bei OneDrive ohne Datenordner – dann erst Datenort wählen). Sind die Daten verschlüsselt, bringt er das
  /// Geheimnis mit und gilt nur kurz.
  var ownPayload: PairingPayload? {
    guard let payload = plainPayload, let secret = controller.activeSecret else { return plainPayload }
    return payload.withSecret(secret, now: codeDate)
  }

  /// Vor dem Ablauf aufrufen, solange der Code zu sehen ist.
  func renewCode() { codeDate = now() }

  private var plainPayload: PairingPayload? {
    switch controller.location {
    case .iCloud:
      return PairingPayload(dataLocation: .iCloud)
    case .oneDrive:
      guard let folder = controller.dataFolder else { return nil }
      let name = folder.accountUsername.isEmpty ? (accountUsername() ?? "") : folder.accountUsername
      return PairingPayload(
        dataLocation: .oneDrive, libraryID: folder.libraryID, driveID: folder.driveID,
        folderItemID: folder.folderItemID,
        accountHint: name.isEmpty ? nil : PairingPayload.maskedAccount(name))
    }
  }

  func startScanning() {
    guard step != .working else { return }
    cameraReady = nil
    step = .scanning
  }

  /// Beim Erscheinen des Scan-Schritts: Kamerazugriff erfragen (falls noch nie gefragt) und das Ergebnis
  /// merken. Ohne diese Rückfrage meldet VisionKit den Scanner auf einem frisch installierten iPad als nicht
  /// verfügbar, und die Systemabfrage erschiene nie.
  func checkCamera() async {
    guard step == .scanning else { return }
    let ready = await prepareCamera()
    guard step == .scanning else { return }
    cameraReady = ready
  }

  /// Nur während des Scannens; spätere Treffer derselben Kamera werden ignoriert.
  func scanned(_ text: String) {
    guard step == .scanning else { return }
    if let payload = PairingPayload(text: text) {
      step = payload.isExpired(now: now()) ? .expired : .confirm(payload)
    } else {
      step = .invalidCode
    }
  }

  func confirm(anchor: AuthPresentationAnchor) async {
    guard case .confirm(let payload) = step else { return }
    step = .working
    do {
      switch payload.dataLocation {
      case .iCloud:
        try await controller.switchToICloud(with: payload.secret)
        switchLeftPendingChanges = controller.lastSwitchLeftPendingChanges
        // Für ein Gerät, das schon in iCloud ist. Bei OneDrive übernimmt ihn der Controller, nachdem er den Datenordner geprüft hat.
        if let secret = payload.secret { try controller.adoptPairedKey(secret) }
        step = .done
      case .oneDrive:
        let verdict = try await controller.switchToOneDrive(anchor: anchor, expected: payload)
        step = verdict == .ok ? .done : .rejected(verdict)
      }
    } catch DataLocationError.keyMissing {
      step = .keyMissing
    } catch {
      step = .failed
    }
  }

  func cancel() {
    guard step != .working else { return }
    step = .showCode
  }
}
