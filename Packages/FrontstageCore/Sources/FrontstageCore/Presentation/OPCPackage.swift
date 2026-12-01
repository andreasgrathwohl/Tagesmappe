import Foundation

/// Fehler beim Lesen oder Schreiben eines OPC-Pakets (ZIP-Container einer `.pptx`).
public enum OPCError: Error, Equatable, Sendable {
  /// Kein Ende des Zentralverzeichnisses gefunden – keine ZIP-Datei.
  case notAZip
  /// Aufbau, Prüfsumme oder gepackte Daten passen nicht; der Text nennt die Stelle.
  case corrupt(String)
  /// Eintrag mit einer anderen Packmethode als 0 (ungepackt) oder 8 (Deflate).
  case unsupportedCompression(UInt16)
  /// ZIP64 (Datei > 4 GB oder > 65535 Einträge) wird nicht unterstützt.
  case zip64Unsupported
  /// Ein benötigter Teil fehlt im Paket (für Aufrufer, die einen Teil voraussetzen).
  case partMissing(String)
}

/// Ein OPC-Paket (Office Open XML, ZIP) zum Lesen einzelner Teile und zum Anfügen oder Ersetzen (FR-6.4).
///
/// Beim Schreiben bleiben unveränderte Einträge byte-genau (gepackte Daten werden kopiert, nur die
/// Köpfe neu geschrieben, ohne Data Descriptor); geänderte und neue Einträge werden ungepackt
/// (Methode 0) mit neuer CRC-32 geschrieben. Kein ZIP64, keine Verschlüsselung, keine mehrteiligen Archive.
public struct OPCPackage: Sendable {
  /// Ein Eintrag des Zentralverzeichnisses. Unveränderte Einträge verweisen in `bytes`,
  /// geänderte und neue tragen ihren Inhalt in `replacement`.
  private struct Entry: Sendable {
    var name: String
    var rawName: [UInt8]
    var versionMadeBy: UInt16
    var versionNeeded: UInt16
    var flags: UInt16
    var method: UInt16
    var modTime: UInt16
    var modDate: UInt16
    var crc: UInt32
    var compressedSize: Int
    var uncompressedSize: Int
    var extra: [UInt8]
    var comment: [UInt8]
    var internalAttributes: UInt16
    var externalAttributes: UInt32
    /// Beginn der gepackten Daten in `bytes` (hinter dem lokalen Kopf).
    var dataOffset: Int
    var replacement: Data?
  }

  private let bytes: [UInt8]
  private var entries: [Entry]
  private var archiveComment: [UInt8]

  /// Liest das Zentralverzeichnis und prüft jeden lokalen Kopf. Wirft bei jedem Formfehler.
  public init(data: Data) throws {
    let bytes = [UInt8](data)
    let reader = ByteReader(bytes: bytes)
    let end = try Self.findEndOfCentralDirectory(reader)

    // ZIP64-Locator direkt vor dem Ende des Zentralverzeichnisses.
    if end >= 20, try reader.u32(end - 20) == 0x0706_4B50 { throw OPCError.zip64Unsupported }
    let diskNumber = try reader.u16(end + 4)
    let centralDisk = try reader.u16(end + 6)
    let entriesOnDisk = try reader.u16(end + 8)
    let entryCount = try reader.u16(end + 10)
    let centralSize = try reader.u32(end + 12)
    let centralOffset = try reader.u32(end + 16)
    let commentLength = Int(try reader.u16(end + 20))
    if entryCount == 0xFFFF || centralSize == 0xFFFF_FFFF || centralOffset == 0xFFFF_FFFF {
      throw OPCError.zip64Unsupported
    }
    guard diskNumber == 0, centralDisk == 0, entriesOnDisk == entryCount else {
      throw OPCError.corrupt("mehrteiliges Archiv")
    }
    guard Int(centralOffset) + Int(centralSize) <= end else {
      throw OPCError.corrupt("Zentralverzeichnis außerhalb der Datei")
    }
    let comment = try reader.slice(end + 22, length: commentLength)

    var entries: [Entry] = []
    entries.reserveCapacity(Int(entryCount))
    var names = Set<String>()
    var offset = Int(centralOffset)
    let centralEnd = Int(centralOffset) + Int(centralSize)
    for _ in 0..<entryCount {
      let entry = try Self.readCentralEntry(reader, at: &offset, limit: centralEnd, localLimit: Int(centralOffset))
      guard names.insert(entry.name).inserted else { throw OPCError.corrupt("doppelter Teil \(entry.name)") }
      entries.append(entry)
    }
    self.bytes = bytes
    self.entries = entries
    self.archiveComment = comment
  }

  /// Teilnamen ohne führenden „/“, in der Reihenfolge des Zentralverzeichnisses, neue am Ende.
  public var partNames: [String] { entries.map(\.name) }

  /// Entpackter Inhalt eines Teils; `nil`, wenn es den Teil nicht gibt. Prüft Größe und CRC-32.
  public func data(of part: String) throws -> Data? {
    guard let entry = entries.first(where: { $0.name == Self.normalized(part) }) else { return nil }
    if let replacement = entry.replacement { return replacement }
    let raw = Array(bytes[entry.dataOffset..<(entry.dataOffset + entry.compressedSize)])
    let content: [UInt8]
    switch entry.method {
    case 0:
      guard entry.compressedSize == entry.uncompressedSize else {
        throw OPCError.corrupt("Größen passen nicht: \(entry.name)")
      }
      content = raw
    case 8:
      content = try Inflate.decompress(bytes: raw, expectedSize: entry.uncompressedSize)
    default:
      throw OPCError.unsupportedCompression(entry.method)
    }
    guard CRC32.checksum(content) == entry.crc else { throw OPCError.corrupt("CRC-32 falsch: \(entry.name)") }
    return Data(content)
  }

  /// Ersetzt den Inhalt eines vorhandenen Teils oder hängt einen neuen an; geschrieben wird ungepackt.
  public mutating func set(_ data: Data, for part: String) {
    let name = Self.normalized(part)
    if let index = entries.firstIndex(where: { $0.name == name }) {
      entries[index].replacement = data
      return
    }
    entries.append(
      Entry(
        name: name, rawName: Array(name.utf8), versionMadeBy: 20, versionNeeded: 20,
        flags: name.utf8.contains(where: { $0 >= 0x80 }) ? 0x0800 : 0, method: 0,
        modTime: 0, modDate: 0x0021,  // 1980-01-01, fest für reproduzierbare Ausgabe
        crc: 0, compressedSize: 0, uncompressedSize: 0, extra: [], comment: [],
        internalAttributes: 0, externalAttributes: 0, dataOffset: 0, replacement: data))
  }

  /// Schreibt das Paket neu: unveränderte Einträge mit ihren gepackten Bytes, geänderte und neue
  /// ungepackt. Wirft `zip64Unsupported`, wenn Größen oder Anzahl die ZIP-Grenzen sprengen.
  public func serialized() throws -> Data {
    guard entries.count < 0xFFFF else { throw OPCError.zip64Unsupported }
    var output: [UInt8] = []
    output.reserveCapacity(bytes.count + entries.reduce(0) { $0 + ($1.replacement?.count ?? 0) })
    var central: [UInt8] = []

    for entry in entries {
      // Swift-Hinweis: `var written = entry` kopiert den Struct; Änderungen bleiben lokal.
      var written = entry
      let payload: ArraySlice<UInt8>
      if let replacement = entry.replacement {
        let content = [UInt8](replacement)
        written.method = 0
        written.crc = CRC32.checksum(content)
        written.compressedSize = content.count
        written.uncompressedSize = content.count
        written.flags = entry.flags & 0x0800
        written.versionNeeded = 20
        payload = content[...]
      } else {
        // Größen stehen jetzt im lokalen Kopf, ein Data Descriptor folgt nicht mehr.
        written.flags = entry.flags & ~0x0008
        payload = bytes[entry.dataOffset..<(entry.dataOffset + entry.compressedSize)]
      }
      let localOffset = output.count
      guard written.compressedSize <= 0xFFFF_FFFE, written.uncompressedSize <= 0xFFFF_FFFE,
            localOffset <= 0xFFFF_FFFE else { throw OPCError.zip64Unsupported }

      Self.append(u32: 0x0403_4B50, to: &output)
      Self.append(u16: written.versionNeeded, to: &output)
      Self.append(u16: written.flags, to: &output)
      Self.appendSharedFields(written, to: &output)
      Self.append(u16: UInt16(written.rawName.count), to: &output)
      Self.append(u16: 0, to: &output)  // lokales Extra-Feld entfällt
      output.append(contentsOf: written.rawName)
      output.append(contentsOf: payload)

      Self.append(u32: 0x0201_4B50, to: &central)
      Self.append(u16: written.versionMadeBy, to: &central)
      Self.append(u16: written.versionNeeded, to: &central)
      Self.append(u16: written.flags, to: &central)
      Self.appendSharedFields(written, to: &central)
      Self.append(u16: UInt16(written.rawName.count), to: &central)
      Self.append(u16: UInt16(written.extra.count), to: &central)
      Self.append(u16: UInt16(written.comment.count), to: &central)
      Self.append(u16: 0, to: &central)  // Startdisk
      Self.append(u16: written.internalAttributes, to: &central)
      Self.append(u32: written.externalAttributes, to: &central)
      Self.append(u32: UInt32(localOffset), to: &central)
      central.append(contentsOf: written.rawName)
      central.append(contentsOf: written.extra)
      central.append(contentsOf: written.comment)
    }

    let centralOffset = output.count
    guard centralOffset <= 0xFFFF_FFFE, central.count <= 0xFFFF_FFFE else { throw OPCError.zip64Unsupported }
    output.append(contentsOf: central)
    Self.append(u32: 0x0605_4B50, to: &output)
    Self.append(u16: 0, to: &output)
    Self.append(u16: 0, to: &output)
    Self.append(u16: UInt16(entries.count), to: &output)
    Self.append(u16: UInt16(entries.count), to: &output)
    Self.append(u32: UInt32(central.count), to: &output)
    Self.append(u32: UInt32(centralOffset), to: &output)
    Self.append(u16: UInt16(archiveComment.count), to: &output)
    output.append(contentsOf: archiveComment)
    return Data(output)
  }

  // MARK: - Für Tests

  /// Gepackte Bytes eines Eintrags, wie sie im Archiv stehen (geänderte: ungepackter Inhalt).
  func compressedBytes(of part: String) -> Data? {
    guard let entry = entries.first(where: { $0.name == Self.normalized(part) }) else { return nil }
    if let replacement = entry.replacement { return replacement }
    return Data(bytes[entry.dataOffset..<(entry.dataOffset + entry.compressedSize)])
  }

  /// Packmethode eines Eintrags (0 ungepackt, 8 Deflate); geänderte gelten als 0.
  func compressionMethod(of part: String) -> UInt16? {
    guard let entry = entries.first(where: { $0.name == Self.normalized(part) }) else { return nil }
    return entry.replacement == nil ? entry.method : 0
  }

  // MARK: - Lesen

  private static func normalized(_ part: String) -> String {
    part.hasPrefix("/") ? String(part.dropFirst()) : part
  }

  /// Sucht die Signatur des Endes des Zentralverzeichnisses rückwärts (höchstens 64 KB Kommentar).
  private static func findEndOfCentralDirectory(_ reader: ByteReader) throws -> Int {
    let count = reader.bytes.count
    guard count >= 22 else { throw OPCError.notAZip }
    let lowest = max(0, count - 22 - 0xFFFF)
    var position = count - 22
    while position >= lowest {
      if try reader.u32(position) == 0x0605_4B50,
         position + 22 + Int(try reader.u16(position + 20)) == count {
        return position
      }
      position -= 1
    }
    throw OPCError.notAZip
  }

  /// Liest einen Eintrag des Zentralverzeichnisses ab `offset` (danach hinter dem Eintrag)
  /// und prüft den zugehörigen lokalen Kopf, der vor `localLimit` liegen muss.
  private static func readCentralEntry(
    _ reader: ByteReader, at offset: inout Int, limit: Int, localLimit: Int
  ) throws -> Entry {
    guard offset + 46 <= limit, try reader.u32(offset) == 0x0201_4B50 else {
      throw OPCError.corrupt("Eintrag des Zentralverzeichnisses bei \(offset)")
    }
    let nameLength = Int(try reader.u16(offset + 28))
    let extraLength = Int(try reader.u16(offset + 30))
    let commentLength = Int(try reader.u16(offset + 32))
    let recordEnd = offset + 46 + nameLength + extraLength + commentLength
    guard recordEnd <= limit else { throw OPCError.corrupt("Eintrag des Zentralverzeichnisses zu lang") }

    let flags = try reader.u16(offset + 8)
    let compressedSize = try reader.u32(offset + 20)
    let uncompressedSize = try reader.u32(offset + 24)
    let localOffset = try reader.u32(offset + 42)
    if compressedSize == 0xFFFF_FFFF || uncompressedSize == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
      throw OPCError.zip64Unsupported
    }
    guard flags & 0x0001 == 0 else { throw OPCError.corrupt("verschlüsselter Eintrag") }
    let rawName = try reader.slice(offset + 46, length: nameLength)
    // Bit 11 kennzeichnet UTF-8; Office schreibt ASCII. Ohne gültiges UTF-8 als Latin-1 lesen.
    let decoded = String(validating: rawName, as: UTF8.self)
      ?? String(rawName.map { Character(Unicode.Scalar($0)) })
    let name = normalized(decoded)
    guard !name.isEmpty else { throw OPCError.corrupt("leerer Teilname") }

    // Lokaler Kopf: Signatur prüfen, Länge von Name und Extra-Feld bestimmen den Datenbeginn.
    let local = Int(localOffset)
    guard local + 30 <= localLimit, try reader.u32(local) == 0x0403_4B50 else {
      throw OPCError.corrupt("lokaler Kopf fehlt: \(name)")
    }
    let dataOffset = local + 30 + Int(try reader.u16(local + 26)) + Int(try reader.u16(local + 28))
    guard dataOffset + Int(compressedSize) <= localLimit else {
      throw OPCError.corrupt("Daten außerhalb der Datei: \(name)")
    }

    let entry = Entry(
      name: name, rawName: rawName,
      versionMadeBy: try reader.u16(offset + 4), versionNeeded: try reader.u16(offset + 6),
      flags: flags, method: try reader.u16(offset + 10),
      modTime: try reader.u16(offset + 12), modDate: try reader.u16(offset + 14),
      crc: try reader.u32(offset + 16),
      compressedSize: Int(compressedSize), uncompressedSize: Int(uncompressedSize),
      extra: try reader.slice(offset + 46 + nameLength, length: extraLength),
      comment: try reader.slice(offset + 46 + nameLength + extraLength, length: commentLength),
      internalAttributes: try reader.u16(offset + 36), externalAttributes: try reader.u32(offset + 38),
      dataOffset: dataOffset, replacement: nil)
    offset = recordEnd
    return entry
  }

  // MARK: - Schreiben

  /// Felder ab „Methode“ bis vor die Namenslänge – im lokalen Kopf und im Zentralverzeichnis gleich.
  private static func appendSharedFields(_ entry: Entry, to output: inout [UInt8]) {
    append(u16: entry.method, to: &output)
    append(u16: entry.modTime, to: &output)
    append(u16: entry.modDate, to: &output)
    append(u32: entry.crc, to: &output)
    append(u32: UInt32(entry.compressedSize), to: &output)
    append(u32: UInt32(entry.uncompressedSize), to: &output)
  }

  private static func append(u16 value: UInt16, to output: inout [UInt8]) {
    output.append(UInt8(truncatingIfNeeded: value))
    output.append(UInt8(truncatingIfNeeded: value >> 8))
  }

  private static func append(u32 value: UInt32, to output: inout [UInt8]) {
    for shift in stride(from: 0, to: 32, by: 8) {
      output.append(UInt8(truncatingIfNeeded: value >> UInt32(shift)))
    }
  }
}

/// Little-Endian-Zugriffe mit Bereichsprüfung: außerhalb der Daten wird geworfen, nie abgestürzt.
private struct ByteReader {
  let bytes: [UInt8]

  func u16(_ offset: Int) throws -> UInt16 {
    guard offset >= 0, offset + 2 <= bytes.count else { throw OPCError.corrupt("Lesen außerhalb bei \(offset)") }
    return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
  }

  func u32(_ offset: Int) throws -> UInt32 {
    guard offset >= 0, offset + 4 <= bytes.count else { throw OPCError.corrupt("Lesen außerhalb bei \(offset)") }
    return UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8
      | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
  }

  func slice(_ offset: Int, length: Int) throws -> [UInt8] {
    guard offset >= 0, length >= 0, offset + length <= bytes.count else {
      throw OPCError.corrupt("Lesen außerhalb bei \(offset)")
    }
    return Array(bytes[offset..<(offset + length)])
  }
}
