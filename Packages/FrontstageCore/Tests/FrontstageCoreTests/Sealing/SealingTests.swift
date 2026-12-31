import Foundation
import Testing
@testable import FrontstageCore

@Suite("Verschlüsselung: Rahmen, Code, Schlüsselbund")
struct SealingTests {
  private let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
  private let other = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

  @Test("Rahmen hin und zurück; Fremdes, Lesbares und Abgeschnittenes ist kein Rahmen")
  func frame() throws {
    let keyID = try #require(DataKeyID(text: "0a1b2c3d"))
    #expect(keyID.text == "0a1b2c3d")
    let box = Data((0..<40).map { UInt8($0) })
    let data = SealedFrame(keyID: keyID, box: box).data
    #expect(SealedFrame(data)?.keyID == keyID)
    #expect(SealedFrame(data)?.box == box)
    // Ein Ausschnitt mit verschobenem Index liest sich gleich.
    #expect(SealedFrame((Data([9, 9]) + data).dropFirst(2))?.box == box)
    #expect(SealedFrame(data.prefix(35)) == nil)
    #expect(!SealedFrame.isSealed(Data(#"{"formatVersion":1,"id":"00000000-0000-0000-0000-000000000001"}"#.utf8)))
    #expect(!SealedFrame.isSealed(Data()))
    #expect(DataKeyID(text: "0a1b2c") == nil)
    #expect(DataKeyID(text: "zzzzzzzz") == nil)
  }

  @Test("Jede Stelle hat einen eigenen Kontext")
  func contexts() {
    let all: [SealingContext] = [
      .record(.student, id), .record(.student, other), .record(.seatingPlan, id), .attachment(id, field: "drawing"),
      .attachment(id, field: "backgroundImage"), .envelope(.student, id, updatedAt: "a", deviceID: "b"),
      .envelope(.student, id, updatedAt: "b", deviceID: "b"), .penNoteFile, .local("ledger"), .local("draft"),
    ]
    #expect(Set(all.map(\.bytes)).count == all.count)
  }

  @Test("Mehrere Schlüssel: gelesen wird mit jedem, geschrieben mit dem ersten")
  func ring() throws {
    let old = try KeyRing([TestSealer(2)]).seal(Data("8b".utf8), as: .penNoteFile)
    let ring = KeyRing([TestSealer(1), TestSealer(2)])
    #expect(try ring.open(old, as: .penNoteFile) == Data("8b".utf8))
    let new = try ring.seal(Data("8b".utf8), as: .penNoteFile)
    #expect(SealedFrame(new)?.keyID == TestSealer(1).keyID)
    #expect(throws: SealingError.unknownKey(TestSealer(1).keyID)) {
      try KeyRing([TestSealer(2)]).open(new, as: .penNoteFile)
    }
    #expect(throws: SealingError.cannotSeal) { try KeyRing().seal(Data(), as: .penNoteFile) }
    #expect(throws: SealingError.notSealed) { try ring.open(Data("{}".utf8), as: .penNoteFile) }
  }

  // MARK: - Wiederherstellungscode

  @Test("Code: 7 Vierergruppen, hin und zurück, tolerant beim Abtippen")
  func recoveryCode() throws {
    let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ-")
    for _ in 0..<50 {
      let secret = RecoverySecret.random()
      let code = secret.code
      #expect(code.split(separator: "-").map(\.count) == Array(repeating: 4, count: 7))
      #expect(Set(code).isSubset(of: alphabet))
      #expect(RecoverySecret(code: code) == secret)
      let sloppy = code.lowercased().replacing("-", with: " ").replacing("0", with: "o").replacing("1", with: "l")
      #expect(RecoverySecret(code: " \(sloppy)\n") == secret)
    }
    #expect(RecoverySecret.random() != RecoverySecret.random())
    let groups = RecoverySecret.random().codeGroups
    #expect(groups.count == 7 && groups.allSatisfy { $0.count == 4 })
    #expect(RecoverySecret.normalized(" oi-l7 ab ") == "0117AB")
    #expect(RecoverySecret(bytes: Data(count: 15)) == nil)
  }

  @Test("Code: jeder falsche, vertauschte oder fehlende Buchstabe fällt auf")
  func recoveryCodeRejectsTypos() throws {
    let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    let secret = try #require(RecoverySecret(bytes: Data((0..<16).map { UInt8($0 * 13 + 7) })))
    let characters = Array(secret.code.replacing("-", with: ""))
    for position in characters.indices {
      for replacement in alphabet where replacement != characters[position] {
        var wrong = characters
        wrong[position] = replacement
        #expect(RecoverySecret(code: String(wrong)) == nil)
      }
      for second in characters.indices where second > position && characters[second] != characters[position] {
        var swapped = characters
        swapped.swapAt(position, second)
        #expect(RecoverySecret(code: String(swapped)) == nil)
      }
    }
    #expect(RecoverySecret(code: String(characters.dropLast())) == nil)
    #expect(RecoverySecret(code: "") == nil)
    #expect(RecoverySecret(code: secret.code.replacing("-", with: "/")) == nil)
  }

  @Test("Das Geheimnis steht in keiner Beschreibung")
  func secretStaysOutOfLogs() throws {
    let secret = RecoverySecret.random()
    let pairing = PairingPayload(dataLocation: .iCloud).withSecret(secret, now: Date(timeIntervalSince1970: 0))
    var dumped = ""
    dump(pairing, to: &dumped)
    for text in ["\(secret)", String(reflecting: secret), "\(pairing)", String(reflecting: pairing)] {
      #expect(!text.contains(secret.code))
      #expect(!text.contains(secret.code.prefix(9)))
    }
    #expect(!dumped.contains(secret.code))
  }

  // MARK: - Inhalt

  private let student = StudentPayload(
    createdAt: Date(timeIntervalSinceReferenceDate: 812_345_678.123456), schoolClassText: "8b", startYear: 2026,
    displayName: "Beispielkind", genderRaw: nil, position: 3, updatedAt: Date(timeIntervalSinceReferenceDate: 0.1))

  @Test("Inhalt: kein Klartext, Zeitpunkte ohne Rundung, gebunden an den Datensatz")
  func payloadRoundTrip() throws {
    let sealed = try SealedPayload.seal(OpenedPayload(payload: student), as: .record(.student, id), with: .test)
    #expect(sealed.range(of: Data("Beispielkind".utf8)) == nil)
    #expect(sealed.range(of: Data("displayName".utf8)) == nil)
    let opened = try SealedPayload.open(StudentPayload.self, from: sealed, as: .record(.student, id), with: .test)
    #expect(opened == OpenedPayload(payload: student))
    #expect(throws: SealingError.notAuthentic) {
      try SealedPayload.open(StudentPayload.self, from: sealed, as: .record(.student, other), with: .test)
    }
  }

  @Test("Inhalt: Felder einer neueren Version überleben Lesen, Ändern und Schreiben; geleerte Felder kommen nicht zurück")
  func payloadKeepsUnknownFields() throws {
    var withGender = student
    withGender.genderRaw = "f"
    var fields = try JSONDecoder().decode([String: LosslessJSONValue].self, from: JSONEncoder().encode(withGender))
    fields["futureField"] = .object(["a": .integer(9_007_199_254_740_993)])
    let context = SealingContext.record(.student, id)
    let newer = try KeyRing.test.seal(JSONEncoder().encode(fields), as: context)

    var opened = try SealedPayload.open(StudentPayload.self, from: newer, as: context, with: .test)
    opened.payload.genderRaw = nil
    opened.payload.position = 9
    let written = try SealedPayload.seal(opened, as: context, with: .test)

    let plain = try KeyRing.test.open(written, as: context)
    let result = try JSONDecoder().decode([String: LosslessJSONValue].self, from: plain)
    #expect(result["futureField"] == .object(["a": .integer(9_007_199_254_740_993)]))
    #expect(result["position"] == .integer(9))
    #expect(result["genderRaw"] == nil)
  }
}

#if canImport(CryptoKit)
  @Suite("Verschlüsselung: AES-256-GCM")
  struct AESContentSealerTests {
    private let secret = RecoverySecret(bytes: Data((0..<16).map { UInt8($0) }))!

    /// Unabhängig berechnet mit Python `cryptography` (HKDF-SHA256, AESGCM).
    @Test("Feste Prüfwerte: Ableitung und Format ändern sich nie")
    func knownValues() throws {
      let sealer = AESContentSealer(secret: secret)
      #expect(sealer.keyID.text == "6c5bd7d6")
      let hex =
        "000102030405060708090a0b60481f206ba59fe93b804ddf78e42c409ad7ee124a886f39a94e426d91"
      let box = Data(
        stride(from: 0, to: hex.count, by: 2).map { offset in
          let start = hex.index(hex.startIndex, offsetBy: offset)
          return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
        })
      let plain = try sealer.open(SealedFrame(keyID: sealer.keyID, box: box).data, as: .local("test"))
      #expect(String(decoding: plain, as: UTF8.self) == "Testinhalt 8b")
    }

    @Test("Falscher Schlüssel, vertauschter Kontext und jedes veränderte Byte werden abgelehnt")
    func rejectsTampering() throws {
      let sealer = AESContentSealer(secret: secret)
      let sealed = try sealer.seal(Data("Beispielkind".utf8), as: .local("a"))
      #expect(sealed != (try sealer.seal(Data("Beispielkind".utf8), as: .local("a"))))
      #expect(throws: SealingError.notAuthentic) { try sealer.open(sealed, as: .local("b")) }
      let stranger = AESContentSealer(secret: .random())
      #expect(throws: SealingError.unknownKey(sealer.keyID)) { try stranger.open(sealed, as: .local("a")) }
      for position in 8..<sealed.count {
        var changed = sealed
        changed[position] ^= 1
        #expect(throws: SealingError.notAuthentic) { try sealer.open(changed, as: .local("a")) }
      }
    }
  }
#endif
