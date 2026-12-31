import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Ablauf „Daten verschlüsseln“ (FR-29).
@MainActor @Suite struct EncryptionSetupModelTests {
  private struct Failed: Error {}

  @MainActor private final class Recorder {
    var hasKey = false
    var fails = false
    /// Schlüssel eines Geräts, das während des Ablaufs eingeschaltet hat.
    var other: RecoverySecret?
    private(set) var secrets: [RecoverySecret?] = []

    func turnOn(_ secret: RecoverySecret?, _ progress: @MainActor (Double) -> Void) throws {
      secrets.append(secret)
      progress(0.5)
      if fails { throw Failed() }
      if let other, secret != other { throw EncryptionSetupError.replaced(by: other) }
    }
  }

  private func makeModel(_ recorder: Recorder) -> EncryptionSetupModel {
    EncryptionSetupModel(
      secret: TestVault.secret, findsExistingKey: { recorder.hasKey },
      turnOn: { try recorder.turnOn($0, $1) }, pickGroups: { _ in [1, 5] })
  }

  @Test("Hinweis, Code, zwei Gruppen, fertig; vor der Bestätigung wird nichts abgelegt")
  func fullFlow() async {
    let recorder = Recorder()
    let model = makeModel(recorder)
    await model.begin()
    #expect(model.step == .code)
    model.codeIsSaved()
    #expect(model.step == .confirm)
    #expect(model.askedGroups == [1, 5])
    #expect(!model.canConfirm)
    #expect(recorder.secrets.isEmpty)

    model.entries = [TestVault.secret.codeGroups[1].lowercased() + " ", TestVault.secret.codeGroups[5]]
    #expect(model.canConfirm)
    await model.confirm()
    #expect(model.step == .done)
    #expect(recorder.secrets == [TestVault.secret])
  }

  @Test("Schaltet währenddessen ein anderes Gerät ein, zeigt das Blatt dessen Code und lässt ihn neu bestätigen")
  func replacedCode() async {
    let recorder = Recorder()
    recorder.other = TestVault.otherSecret
    let model = makeModel(recorder)
    await model.begin()
    model.codeIsSaved()
    model.entries = [TestVault.secret.codeGroups[1], TestVault.secret.codeGroups[5]]
    await model.confirm()
    #expect(model.step == .code)
    #expect(model.isReplaced)
    #expect(model.secret == TestVault.otherSecret)

    model.codeIsSaved()
    model.entries = [TestVault.otherSecret.codeGroups[1], TestVault.otherSecret.codeGroups[5]]
    await model.confirm()
    #expect(model.step == .done)
    #expect(recorder.secrets == [TestVault.secret, TestVault.otherSecret])
  }

  @Test("Falsch abgetippt oder vertauscht: Meldung, kein Schlüssel abgelegt, neuer Versuch möglich")
  func mismatch() async {
    let recorder = Recorder()
    let model = makeModel(recorder)
    await model.begin()
    model.codeIsSaved()
    model.entries = [TestVault.secret.codeGroups[5], TestVault.secret.codeGroups[1]]
    await model.confirm()
    #expect(model.step == .confirm)
    #expect(model.isMismatch)
    #expect(recorder.secrets.isEmpty)

    model.showCodeAgain()
    #expect(model.step == .code)
    model.codeIsSaved()
    #expect(!model.isMismatch)
    #expect(model.entries == ["", ""])
  }

  @Test("Ein anderes Gerät hat schon eingeschaltet: kein zweiter Code, die Umstellung läuft mit dem vorhandenen Schlüssel")
  func existingKey() async {
    let recorder = Recorder()
    recorder.hasKey = true
    let model = makeModel(recorder)
    await model.begin()
    #expect(model.step == .done)
    #expect(recorder.secrets == [nil])
  }

  @Test("Scheitert die Umstellung, geht es mit demselben Schlüssel weiter")
  func retryAfterFailure() async {
    let recorder = Recorder()
    recorder.fails = true
    let model = makeModel(recorder)
    await model.begin()
    model.codeIsSaved()
    model.entries = model.askedGroups.map { TestVault.secret.codeGroups[$0] }
    await model.confirm()
    #expect(model.step == .failed)
    recorder.fails = false
    await model.retry()
    #expect(model.step == .done)
    #expect(recorder.secrets == [TestVault.secret, TestVault.secret])
  }

  @Test("Die zufällige Wahl nennt zwei verschiedene der sieben Gruppen")
  func randomGroups() async {
    let model = EncryptionSetupModel(findsExistingKey: { false }, turnOn: { _, _ in })
    await model.begin()
    for _ in 0..<50 {
      model.codeIsSaved()
      #expect(Set(model.askedGroups).count == 2)
      #expect(model.askedGroups.allSatisfy { (0..<7).contains($0) })
      model.showCodeAgain()
    }
  }
}

/// Stand der Verschlüsselung und Eingabe des Wiederherstellungscodes (FR-29.1).
@Suite struct EncryptionStateTests {
  private let missingID = AESContentSealer(secret: TestVault.secret).keyID

  @Test("Aus, eingeschaltet, Schlüssel fehlt, Schlüssel fehlt für einen Teil")
  func states() {
    let vault = TestVault.plain
    #expect(vault.encryptionState == .off)
    vault.noteMissing([missingID])
    #expect(vault.encryptionState == .keyMissing)

    let sealing = TestVault.sealing(TestVault.otherSecret)
    #expect(sealing.encryptionState == .on(isIncomplete: false))
    sealing.noteMissing([missingID])
    #expect(sealing.encryptionState == .on(isIncomplete: true))
  }

  @Test("Vertippter und fremder Code werden abgelehnt und nicht gespeichert; der richtige öffnet")
  func unlock() throws {
    let vault = TestVault.plain
    vault.noteMissing([missingID])
    var typo = Array(TestVault.secret.code)
    typo[0] = typo[0] == "7" ? "8" : "7"
    #expect(throws: RecoveryCodeError.invalid) { try vault.unlock(with: String(typo)) }
    #expect(throws: RecoveryCodeError.otherData) { try vault.unlock(with: TestVault.otherSecret.code) }
    #expect(vault.encryptionState == .keyMissing)

    try vault.unlock(with: TestVault.secret.code.lowercased())
    #expect(vault.encryptionState == .on(isIncomplete: false))
  }

  @Test("Beitritt zu einem verschlüsselten Datenordner: Der Code passt zum Schlüssel des Ordners")
  func unlockForFolder() throws {
    let vault = TestVault.plain
    #expect(throws: RecoveryCodeError.otherData) { try vault.unlock(with: TestVault.secret.code) }
    try vault.unlock(with: TestVault.secret.code, folderKey: missingID)
    #expect(vault.keyIDs == [missingID])
  }
}
