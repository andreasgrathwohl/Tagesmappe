import Foundation
import Testing

@testable import FrontstageCore

/// ZIP/OPC lesen und schreiben für Präsentationen (FR-6.4) an der synthetischen Testpräsentation.
@Suite("OPCPackage") struct OPCPackageTests {
  /// `Resources/Praesentation-Test.pptx`: 3 Folien, Folie 2 ausgeblendet, gepackt (Methode 8).
  static func fixtureData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    // Datei, Presentation -> FrontstageCoreTests
    for _ in 0..<2 { url.deleteLastPathComponent() }
    url.appendPathComponent("Resources/Praesentation-Test.pptx")
    return try Data(contentsOf: url)
  }

  /// Mit Python über einen nicht suchbaren Strom gepackt: beide Einträge mit Data Descriptor (Bit 3),
  /// lokale Köpfe ohne CRC und Größen.
  static let dataDescriptorZip =
    "UEsDBBQACAAIAAAAIQAAAAAAAAAAAAAAAAAVAAAAcHB0L3NsaWRlcy9zbGlkZTEueG1ss7GvyM1RKEstKs7Mz7NVMtQzULK3symwKs5JsXPLz8lMVTC00YdwAVBLBwhYavb6KAAAACsAAABQSwMEFAAIAAgAAAAhAAAAAAAAAAAAAAAAAAUAAABhLnR4dPPOSSwuTlWwSPKmNgMAUEsHCPGcV5IOAAAAWgAAAFBLAQIUABQACAAIAAAAIQBYavb6KAAAACsAAAAVAAAAAAAAAAAAAACAAQAAAABwcHQvc2xpZGVzL3NsaWRlMS54bWxQSwECFAAUAAgACAAAACEA8ZxXkg4AAABaAAAABQAAAAAAAAAAAAAAgAFrAAAAYS50eHRQSwUGAAAAAAIAAgB2AAAArAAAAAAA"

  @Test("Liest die Testpräsentation")
  func readsFixturePresentation() throws {
    let package = try OPCPackage(data: Self.fixtureData())
    #expect(package.partNames.contains("ppt/presentation.xml"))
    #expect(package.partNames.contains("ppt/slides/slide2.xml"))
    #expect(package.partNames.first == "[Content_Types].xml")
    #expect(package.partNames.count == 42)
    let presentation = try #require(try package.data(of: "ppt/presentation.xml"))
    #expect(presentation.count == 3315)
    #expect(String(decoding: presentation.prefix(5), as: UTF8.self) == "<?xml")
    // Führender Schrägstrich (Teilname nach OPC) wird akzeptiert.
    #expect(try package.data(of: "/ppt/presentation.xml") == presentation)
    #expect(try package.data(of: "ppt/slides/slide9.xml") == nil)
  }

  @Test("Ohne Änderung serialisiert: lesbar, jeder Teil gleich, gepackte Daten byte-genau")
  func roundTripUnchangedKeepsEntriesByteExact() throws {
    let original = try OPCPackage(data: Self.fixtureData())
    let copy = try OPCPackage(data: original.serialized())
    #expect(copy.partNames == original.partNames)
    for name in original.partNames {
      #expect(try copy.data(of: name) == original.data(of: name), "Teil \(name)")
      #expect(copy.compressedBytes(of: name) == original.compressedBytes(of: name), "Teil \(name)")
      #expect(copy.compressionMethod(of: name) == 8)
    }
  }

  @Test("set hängt neue Teile an und ersetzt vorhandene, andere bleiben gleich")
  func setAddsAndReplaces() throws {
    let original = try OPCPackage(data: Self.fixtureData())
    var package = original
    let ink = Data("<inkml:ink xmlns:inkml=\"http://www.w3.org/2003/InkML\"/>".utf8)
    let slide = Data("<?xml version=\"1.0\"?><p:sld>Folie 2 geändert</p:sld>".utf8)
    package.set(ink, for: "ppt/ink/ink1.xml")
    package.set(slide, for: "/ppt/slides/slide2.xml")
    #expect(package.partNames.last == "ppt/ink/ink1.xml")
    #expect(package.partNames.count == original.partNames.count + 1)
    #expect(try package.data(of: "ppt/ink/ink1.xml") == ink)

    let reread = try OPCPackage(data: package.serialized())
    #expect(reread.partNames == package.partNames)
    #expect(try reread.data(of: "ppt/ink/ink1.xml") == ink)
    #expect(try reread.data(of: "ppt/slides/slide2.xml") == slide)
    #expect(reread.compressionMethod(of: "ppt/slides/slide2.xml") == 0)
    #expect(reread.compressionMethod(of: "ppt/ink/ink1.xml") == 0)
    for name in original.partNames where name != "ppt/slides/slide2.xml" {
      #expect(try reread.data(of: name) == original.data(of: name), "Teil \(name)")
      #expect(reread.compressedBytes(of: name) == original.compressedBytes(of: name), "Teil \(name)")
    }
  }

  @Test("Einträge mit Data Descriptor: Größen aus dem Zentralverzeichnis, neu geschrieben ohne")
  func readsDataDescriptorEntries() throws {
    let data = try #require(Data(base64Encoded: Self.dataDescriptorZip))
    let package = try OPCPackage(data: data)
    #expect(package.partNames == ["ppt/slides/slide1.xml", "a.txt"])
    #expect(try package.data(of: "a.txt") == Data(String(repeating: "Klasse 8b", count: 10).utf8))
    let slide = try #require(try package.data(of: "ppt/slides/slide1.xml"))
    #expect(String(decoding: slide, as: UTF8.self) == "<?xml version=\"1.0\"?><p:sld>Folie 1</p:sld>")
    let reread = try OPCPackage(data: package.serialized())
    #expect(try reread.data(of: "a.txt") == package.data(of: "a.txt"))
    #expect(try reread.data(of: "ppt/slides/slide1.xml") == slide)
  }

  @Test("Keine ZIP-Datei oder kaputtes ZIP wird abgelehnt, ohne Absturz")
  func rejectsNonZip() throws {
    #expect(throws: OPCError.notAZip) { try OPCPackage(data: Data()) }
    #expect(throws: OPCError.notAZip) { try OPCPackage(data: Data("Folie 1, Klasse 8b".utf8)) }
    #expect(throws: OPCError.notAZip) { try OPCPackage(data: Data(repeating: 0, count: 200)) }

    let fixture = try Self.fixtureData()
    // Abgeschnitten (Ende des Zentralverzeichnisses fehlt).
    #expect(throws: OPCError.self) { try OPCPackage(data: fixture.prefix(fixture.count - 10)) }
    // Vorne abgeschnitten: Offsets zeigen ins Leere.
    #expect(throws: OPCError.self) { try OPCPackage(data: fixture.suffix(fixture.count / 2)) }
    // Einzelne Bytes verfälscht: werfen oder lesen, aber nie ein Absturz.
    var state: UInt32 = 0x0BAD_F00D
    for _ in 0..<100 {
      var bytes = [UInt8](fixture)
      for _ in 0..<4 {
        state = state &* 1_664_525 &+ 1_013_904_223
        let index = Int(state >> 8) % bytes.count
        bytes[index] = UInt8(truncatingIfNeeded: state)
      }
      if let package = try? OPCPackage(data: Data(bytes)) {
        for name in package.partNames { _ = try? package.data(of: name) }
        _ = try? package.serialized()
      }
    }
  }

  @Test("Verfälschte gepackte Daten fallen bei der CRC-Prüfung auf")
  func detectsCorruptedPayload() throws {
    let fixture = try Self.fixtureData()
    let package = try OPCPackage(data: fixture)
    let raw = try #require(package.compressedBytes(of: "ppt/presentation.xml"))
    // Gespeicherte Daten des Eintrags in der Datei finden und ein Byte in der Mitte kippen.
    let range = try #require(fixture.range(of: raw))
    var bytes = [UInt8](fixture)
    bytes[range.lowerBound + raw.count / 2] ^= 0x01
    let broken = try OPCPackage(data: Data(bytes))
    #expect(throws: OPCError.self) { try broken.data(of: "ppt/presentation.xml") }
  }
}
