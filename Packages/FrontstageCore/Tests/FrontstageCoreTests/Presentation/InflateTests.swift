import Foundation
import Testing

@testable import FrontstageCore

/// Rohes Deflate (RFC 1951) und CRC-32 für das Lesen von Präsentationen (FR-6.4).
/// Die Vektoren sind mit Python erzeugt: `zlib.compressobj(level, zlib.DEFLATED, -15)`.
@Suite("Inflate") struct InflateTests {
  /// Stufe 0 → ein gespeicherter Block (BTYPE 00).
  static let storedSource = "Folie 1 – Gespeicherter Block, Klasse 8b."
  static let storedVector = "ASsA1P9Gb2xpZSAxIOKAkyBHZXNwZWljaGVydGVyIEJsb2NrLCBLbGFzc2UgOGIu"

  /// Kurzer Text, Stufe 9 → feste Huffman-Codes (BTYPE 01).
  static let fixedSource = "Folie 1: Hallo 8b"
  static let fixedVector = "c8vPyUxVMLRS8EjMyclXsEgCAA=="

  /// 4 KB wiederholter deutscher Text, Stufe 9 → dynamische Huffman-Codes (BTYPE 10).
  static let paragraph =
    "Die Klasse 8b übt heute Bruchrechnung. Übungen zu Brüchen, Größen und Maßstäben für Folie 2. "
  static let dynamicVector =
    "7c2xDcIwEAXQVf4AKAUVNYqgQAwROwdGioxk+xpmQUqTGVK5u8W4LWh+dfr3pf/Gl+C2TLUKTgHWQ0MSbYJz0ZiKxJQ1PwfYN/iVjI96ZT0myQdci+22+lfzjPtka222Bc8P6wWX9+LrxwEjESJEiBAhQoQIESJEiBAhQuSfyA8="

  /// Abwechslungsreicher Text (viele verschiedene Abstände und Längen), dynamisch.
  static var variedSource: String {
    (0..<300).map { "Zeile \($0): Wert \($0 * $0 % 977), Klasse 8b\n" }.joined()
  }
  static let variedVector =
    "bZpLrh03DETnWcVdQAYt6stsIQsI4FkCvIEBj+zsHwmCq0MH74wJSa3ir4rqLx9fv328nt9ef3x8//v1/Pr6/dufP358vM5fv3z5z9TepvbZFG/T+Gzqb1N+No274fpsm29bzM+29bZ1Wbfvl8h5521b8pn5th25XbugtMdgAZewtReaNuTU1oFAvrcBUMpNGxAZRm0BoK29MMWxcy9QPeybE/gtEi5Ww7CKi9UYtpYwOnJuXKxmyDfHxWpuuW9crJZhFRerpWsvVlvPvVht/WbCyu7bL1ZpWPWLVRrOHay2GAmrFmIlrLZcqBNW44iV3Gu29kLV0869UI1l33yhmpYo48GBXawXqv3Y2sBFcu64WJ0t3zwuVjmtgF2stnhoLHLbNiYDp0TkIAOnRMZIskguNB+AtLraKIK2Fqjs3AlU9s0TqOy+80KV4qFJsXpsY6KqSUROoqpLZEyiyi60iCorv4uoSlt7ocom564LleXuIgGPXGhNriseWgvf29oL1bQ+tqhV1nEXtWrKhTY9UDy0aYHWbPZFKlJQ3p0LSWRsynrKhTb5N8RD+0J1dO2m6Ivx0Fslljcd0AroIf+6eOiQfwbGuVAdy6FDB5TbnotUWNgcguqIh84iS2wtDbDbuYcmJpFxEuok1nygIUbJIAvL1gaFTGBOSpVVhRzUDDHSALv4IMk/a0RJUFmG5YFkSkAmUaUUFKjMCe0BK18NWN0Y3VNoGR18BjFrVvDax8wAplTzIbieMDPRZVHdHsLLArdB3LsRuwZzn6mrScZQ2k+Jt2vD3SONnUPep1Js2PueunrD78xK8Rp6a9jD6aZXHuiuOSSKlepqar2R5QaHH9uuDYnfLqXgENscAo0PlVpR0tC8XUR+6r3JTrPC5MNaTYPKT90bLn+subZi849BDp3vigp8fmluQ+iz6Wpo6mOxVJRedTOcfk/LkSL1djSkvpt2arD6pRkErc9HlXV1SzWTno9+OOmZurrS0/wJuR8KOex+Pxans0LNrICmbWJWH7BQguCnUZcGww8teVD8ufXDoWNHVxNp6k9o/tQwnkVeLU4h+i3tbJj+1GiA6p9h6QvXb6YTGmx/aguD7h+t1qukkW4O4VeHwviPegzKH2FmOP80jtxg/alJUrRfa/0uhWSY71KTOr+Cz2qkQv2Xko7i/pafkP+hfR/2vzXMTwklHa0Rarp5CQBtziiAsIlDQwMsRaVEgB4NUXt0b4iauhMZ0GyM0k5NdwwVhEBqIGZVNdscKbC13qIFmlH2lpWfBgty4GitzxqI6eZFby2MUQTNJ62gFjpqLdRs1vpUA7XRJJpg2yQo0AT/5pqZQe2EmSdjb7OWiNK9N3LkmBl+q+NaNMHKbhNo8rPb2aUJrJEEmsAujSIYYYgiCc40UFplp54M5+i6OZzDb83bhyVYoAmsNQeSYOq9fpIEuppJtWnPiJq/2ngdSdCHmpkApZ5N97SqFD+N9i0WkARhxDuQBMv4a6AJmrGGQBMs3bw0gV0bSTA1lJAEmvgogtn0ZALNjIioo3dGrptuDfTAUDN6IDVSRs04zNcIgtRiOSo59fkIvmGTm0AQDM2fUSpKNwc1rTkIgrTGHDXut7lfIAhSMwRFMLZ5G0WQ/m5WI0dzyazsNCuBNvRoAs0iDT0wU29dndMcgh5YQx/8yE17Eoqa/BuzDfRAaPahB7ZWNPRA10AsPTD1bFqnPe0FeiD93qgoLTroAZvtxC65bkfXI8DSV1Tohgny2MVszSPIgWNEKUoOpJ5NeirVQQ7M0HsTakaMAz2w1GHogbA3ikAPHN0cPdA1UNEDaYOlQA9MbUHogabpiyDYNrsPBEH3L0d6amFBEAw1IwhsphzogWUaK9ADYfou6m1A62k9DmhbRw8oo0AOLE0h5EBoaagHgq0/E4DZ/x9R/wE="

  private static func vector(_ base64: String) throws -> Data {
    try #require(Data(base64Encoded: base64))
  }

  @Test("Gespeicherte, feste und dynamische Blöcke ergeben das Original")
  func inflateStoredFixedDynamic() throws {
    let stored = try Inflate.decompress(Self.vector(Self.storedVector), expectedSize: nil)
    #expect(stored == Data(Self.storedSource.utf8))

    let fixed = try Inflate.decompress(Self.vector(Self.fixedVector), expectedSize: 17)
    #expect(fixed == Data(Self.fixedSource.utf8))

    let dynamicSource = Data(String(repeating: Self.paragraph, count: 50).utf8).prefix(4096)
    let dynamic = try Inflate.decompress(Self.vector(Self.dynamicVector), expectedSize: 4096)
    #expect(dynamic == Data(dynamicSource))

    let varied = try Inflate.decompress(Self.vector(Self.variedVector), expectedSize: nil)
    #expect(varied == Data(Self.variedSource.utf8))
  }

  @Test("Abweichende erwartete Größe wird als Fehler gemeldet")
  func inflateChecksExpectedSize() throws {
    #expect(throws: OPCError.self) {
      try Inflate.decompress(Self.vector(Self.fixedVector), expectedSize: 16)
    }
    #expect(throws: OPCError.self) {
      try Inflate.decompress(Self.vector(Self.fixedVector), expectedSize: 18)
    }
  }

  @Test("Feste Obergrenze: größere Ausgabe wird abgebrochen, auch ohne erwartete Größe")
  func inflateRespectsFixedCap() throws {
    // 4096 Bytes Ausgabe gegen eine Grenze von 1000: Abbruch während des Entpackens.
    #expect(throws: OPCError.self) {
      try Inflate.decompress(Self.vector(Self.dynamicVector), expectedSize: nil, maxSize: 1000)
    }
    // Angegebene Größe über der Grenze: Fehler, bevor überhaupt entpackt wird.
    #expect(throws: OPCError.self) {
      try Inflate.decompress(Self.vector(Self.fixedVector), expectedSize: Inflate.maxEntrySize + 1)
    }
    // Unter der Grenze unverändert.
    #expect(try Inflate.decompress(Self.vector(Self.dynamicVector), expectedSize: nil, maxSize: 4096).count == 4096)
    #expect(Inflate.maxEntrySize == 256 * 1024 * 1024)
  }

  @Test("Unsinn, abgeschnittene und ungültige Daten werfen, statt abzustürzen")
  func inflateRejectsGarbage() throws {
    // Blocktyp 11 ist reserviert.
    #expect(throws: OPCError.self) { try Inflate.decompress(Data([0x07, 0x00]), expectedSize: nil) }
    // Leere Eingabe.
    #expect(throws: OPCError.self) { try Inflate.decompress(Data(), expectedSize: nil) }
    // Gespeicherter Block mit falschem NLEN.
    #expect(throws: OPCError.self) {
      try Inflate.decompress(Data([0x01, 0x03, 0x00, 0x00, 0x00, 0x41, 0x42, 0x43]), expectedSize: nil)
    }
    // Jedes Präfix eines gültigen Stroms ist abgeschnitten.
    let dynamic = try Self.vector(Self.dynamicVector)
    for length in [1, 5, 20, dynamic.count / 2, dynamic.count - 1] {
      #expect(throws: OPCError.self) { try Inflate.decompress(dynamic.prefix(length), expectedSize: 4096) }
    }
    // Pseudozufälliger Unsinn: werfen oder irgendein Ergebnis, aber nie ein Absturz.
    var state: UInt32 = 0x1234_5678
    for _ in 0..<200 {
      var bytes: [UInt8] = []
      for _ in 0..<64 {
        state = state &* 1_664_525 &+ 1_013_904_223
        bytes.append(UInt8(truncatingIfNeeded: state >> 24))
      }
      _ = try? Inflate.decompress(Data(bytes), expectedSize: nil)
    }
  }

  @Test("CRC-32 stimmt mit bekannten Werten überein")
  func crcMatches() {
    #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
    #expect(CRC32.checksum(Data()) == 0)
    #expect(CRC32.checksum(Data("Folie 1".utf8)) == 0xD3BF_2D24)
  }
}
