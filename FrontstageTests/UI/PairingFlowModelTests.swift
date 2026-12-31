import CoreGraphics
import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// Attrappe des Controllers: merkt sich die Aufrufe, wechselt aber nichts.
@MainActor private final class FakePairingController: PairingControlling {
  var location: DataLocation = .iCloud
  var dataFolder: DataFolder?
  var verdict: PairingVerdict = .ok
  var error: (any Error)?
  private(set) var oneDriveCalls: [PairingPayload?] = []
  private(set) var iCloudCalls = 0
  var lastSwitchLeftPendingChanges = false
  var activeSecret: RecoverySecret?
  private(set) var adoptedSecrets: [RecoverySecret] = []

  func adoptPairedKey(_ secret: RecoverySecret) { adoptedSecrets.append(secret) }

  func switchToOneDrive(anchor: AuthPresentationAnchor, expected: PairingPayload?) async throws
    -> PairingVerdict
  {
    oneDriveCalls.append(expected)
    if let error { throw error }
    if verdict == .ok { location = .oneDrive }
    return verdict
  }

  func switchToICloud(with secret: RecoverySecret?) async throws {
    iCloudCalls += 1
    if let error { throw error }
    location = .iCloud
  }
}

/// Attrappe der Kamera-Rückfrage: zählt Aufrufe und antwortet mit einstellbarem Wert.
@MainActor private final class CameraStub {
  var answer = false
  private(set) var asked = 0

  func prepare() -> Bool {
    asked += 1
    return answer
  }
}

@MainActor private func makeAnchor() -> AuthPresentationAnchor {
  #if os(iOS)
    UIViewController()
  #else
    NSViewController()
  #endif
}

private let libraryID = UUID()

private func oneDrivePayload() -> PairingPayload {
  PairingPayload(
    dataLocation: .oneDrive, libraryID: libraryID, driveID: "drive-1", folderItemID: "item-1",
    accountHint: "m…@example.com")
}

@MainActor @Suite struct PairingFlowModelTests {
  @Test("AK-44: OneDrive-Code scannen, bestätigen → Wechsel mit erwarteter Bibliothek")
  func scanAndConfirmOneDrive() async {
    let controller = FakePairingController()
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })
    let payload = oneDrivePayload()

    model.startScanning()
    #expect(model.step == .scanning)
    model.scanned(payload.text)
    #expect(model.step == .confirm(payload))

    await model.confirm(anchor: makeAnchor())
    #expect(controller.oneDriveCalls == [payload])
    #expect(controller.location == .oneDrive)
    #expect(model.step == .done)
  }

  @Test("AK-44: iCloud-Code stellt auf iCloud um")
  func scanICloudSwitchesToICloud() async {
    let controller = FakePairingController()
    controller.location = .oneDrive
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })

    model.startScanning()
    model.scanned(PairingPayload(dataLocation: .iCloud).text)
    await model.confirm(anchor: makeAnchor())

    #expect(controller.iCloudCalls == 1)
    #expect(controller.oneDriveCalls.isEmpty)
    #expect(controller.location == .iCloud)
    #expect(model.step == .done)
  }

  @Test("Verschlüsselt: Der eigene Code bringt das Geheimnis mit, gilt fünf Minuten und lässt sich erneuern")
  func ownCodeCarriesSecret() {
    let controller = FakePairingController()
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    let model = PairingFlowModel(controller: controller, accountUsername: { nil }, now: { now })
    #expect(model.ownPayload?.secret == nil)

    controller.activeSecret = TestVault.secret
    #expect(model.ownPayload?.secret == TestVault.secret)
    #expect(model.ownPayload?.isExpired(now: now) == false)
    now += 301
    #expect(model.ownPayload?.isExpired(now: now) == true)
    model.renewCode()
    #expect(model.ownPayload?.isExpired(now: now) == false)
  }

  @Test("iCloud-Code mit Geheimnis: Der Schlüssel wird nach dem Wechsel übernommen; abgelaufen wird er abgelehnt")
  func scannedSecretIsAdopted() async {
    let controller = FakePairingController()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let text = PairingPayload(dataLocation: .iCloud).withSecret(TestVault.secret, now: start).text

    let late = PairingFlowModel(controller: controller, accountUsername: { nil }, now: { start + 301 })
    late.startScanning()
    late.scanned(text)
    #expect(late.step == .expired)

    let model = PairingFlowModel(controller: controller, accountUsername: { nil }, now: { start + 60 })
    model.startScanning()
    model.scanned(text)
    await model.confirm(anchor: makeAnchor())
    #expect(model.step == .done)
    #expect(controller.adoptedSecrets == [TestVault.secret])
  }

  @Test("Datenordner verschlüsselt, Code ohne Schlüssel: eigene Meldung")
  func missingKeyHasOwnMessage() async {
    let controller = FakePairingController()
    controller.error = DataLocationError.keyMissing
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })
    model.startScanning()
    model.scanned(oneDrivePayload().text)
    await model.confirm(anchor: makeAnchor())
    #expect(model.step == .keyMissing)
  }

  @Test("Review Focus 4: Code eines anderen Kontos → rejected, Datenort unverändert")
  func pairingWithOtherAccountChangesNothing() async {
    let controller = FakePairingController()
    controller.verdict = .differentAccount
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })

    model.startScanning()
    model.scanned(oneDrivePayload().text)
    await model.confirm(anchor: makeAnchor())

    #expect(model.step == .rejected(.differentAccount))
    #expect(controller.location == .iCloud)
  }

  @Test("Fremder Text → invalidCode, kein Wechsel")
  func invalidCodeDoesNothing() {
    let controller = FakePairingController()
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })

    model.startScanning()
    model.scanned("https://example.com")

    #expect(model.step == .invalidCode)
    #expect(controller.oneDriveCalls.isEmpty)
    #expect(controller.iCloudCalls == 0)
  }

  @Test("AK-44: Beim Scannen wird zuerst die Kamera erfragt, das Ergebnis bleibt im Modell")
  func scanningAsksForCameraFirst() async {
    let controller = FakePairingController()
    let camera = CameraStub()
    let model = PairingFlowModel(
      controller: controller, accountUsername: { nil },
      prepareCamera: { camera.prepare() })

    model.startScanning()
    #expect(model.cameraReady == nil)
    await model.checkCamera()
    #expect(camera.asked == 1)
    #expect(model.cameraReady == false)

    // Neuer Anlauf nach Freigabe in den Einstellungen: wieder prüfen, dann bereit.
    camera.answer = true
    model.cancel()
    model.startScanning()
    #expect(model.cameraReady == nil)
    await model.checkCamera()
    #expect(model.cameraReady == true)
  }

  @Test("Eigener Code enthält Datenordner und gekürztes Konto")
  func ownPayloadFromDataFolder() {
    let controller = FakePairingController()
    let model = PairingFlowModel(controller: controller, accountUsername: { nil })
    #expect(model.ownPayload == PairingPayload(dataLocation: .iCloud))

    controller.location = .oneDrive
    #expect(model.ownPayload == nil)  // OneDrive ohne Datenordner: erst Datenort wählen

    controller.dataFolder = DataFolder(
      driveID: "drive-1", folderItemID: "item-1", libraryID: libraryID,
      accountUsername: "max@example.com")
    #expect(
      model.ownPayload
        == PairingPayload(
          dataLocation: .oneDrive, libraryID: libraryID, driveID: "drive-1",
          folderItemID: "item-1", accountHint: "m…@example.com"))
  }

  @Test("QR-Bild entsteht für einen Code")
  func rendererProducesImage() throws {
    let image = try #require(QRCodeRenderer.image(for: oneDrivePayload().text, scale: 8))
    #expect(image.width > 0)
    #expect(image.width % 8 == 0)
  }
}
