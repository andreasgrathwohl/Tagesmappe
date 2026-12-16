import Foundation

/// Entpacken von rohem Deflate (RFC 1951, ohne zlib-Kopf) für Einträge mit ZIP-Methode 8 (FR-6.4).
///
/// Eigener Code statt `Compression`/zlib (ADR-0019): Foundation hat auf iOS kein öffentliches
/// Entpacken, und der Kern muss unter Windows testbar bleiben. Unterstützt gespeicherte, feste und
/// dynamische Huffman-Blöcke. Kaputte Eingaben werfen `OPCError.corrupt`, nie ein Absturz.
enum Inflate {
  /// Feste Obergrenze je entpacktem Eintrag: 256 MB. Die angegebene Größe stammt aus der Datei selbst (bis knapp
  /// 4 GB) und schützt allein nicht vor einer ZIP-Bombe. Entpackt werden nur XML-Teile (Folien, Beziehungen,
  /// Inhaltstypen, Tabellenblätter beim Namensimport) – die sind Kilobytes bis wenige Megabytes groß; Bilder und
  /// Videos werden beim Schreiben gepackt kopiert, nie entpackt.
  static let maxEntrySize = 256 << 20

  /// Entpackt `data`. Ist `expectedSize` gesetzt, muss das Ergebnis genau so groß sein; größere
  /// Ausgaben werden schon während des Entpackens abgebrochen (Schutz gegen ZIP-Bomben). Über `maxSize`
  /// (Vorgabe `maxEntrySize`) hinaus wird nie entpackt.
  static func decompress(_ data: Data, expectedSize: Int?, maxSize: Int = maxEntrySize) throws -> Data {
    try Data(decompress(bytes: [UInt8](data), expectedSize: expectedSize, maxSize: maxSize))
  }

  static func decompress(bytes: [UInt8], expectedSize: Int?, maxSize: Int = maxEntrySize) throws -> [UInt8] {
    if let expectedSize, expectedSize < 0 { throw corrupt("negative Größe") }
    if let expectedSize, expectedSize > maxSize { throw corrupt("Eintrag größer als \(maxSize) Bytes") }
    var reader = BitReader(bytes: bytes)
    var output: [UInt8] = []
    output.reserveCapacity(min(expectedSize ?? bytes.count * 4, 64 << 20, maxSize))
    let limit = min(expectedSize ?? maxSize, maxSize)

    var isFinal = false
    while !isFinal {
      isFinal = try reader.bits(1) == 1
      switch try reader.bits(2) {
      case 0:
        try copyStoredBlock(&reader, into: &output, limit: limit)
      case 1:
        try decodeBlock(&reader, literals: fixedTables.literals, distances: fixedTables.distances,
                        into: &output, limit: limit)
      case 2:
        let tables = try readDynamicTables(&reader)
        try decodeBlock(&reader, literals: tables.literals, distances: tables.distances,
                        into: &output, limit: limit)
      default:
        throw corrupt("reservierter Blocktyp")
      }
    }
    if let expectedSize, output.count != expectedSize {
      throw corrupt("Größe \(output.count) statt \(expectedSize)")
    }
    return output
  }

  private static func corrupt(_ reason: String) -> OPCError { .corrupt("Deflate: \(reason)") }

  // MARK: - Blöcke

  /// Gespeicherter Block: auf Bytegrenze springen, LEN und NLEN lesen, Bytes unverändert übernehmen.
  private static func copyStoredBlock(_ reader: inout BitReader, into output: inout [UInt8], limit: Int) throws {
    reader.alignToByte()
    let length = try reader.bits(16)
    let complement = try reader.bits(16)
    guard length == ~complement & 0xFFFF else { throw corrupt("LEN/NLEN passen nicht") }
    guard output.count + length <= limit else { throw corrupt("Ausgabe größer als erwartet") }
    try reader.copyBytes(length, into: &output)
  }

  /// Huffman-Block bis zum Endsymbol 256 entschlüsseln.
  private static func decodeBlock(
    _ reader: inout BitReader, literals: HuffmanTable, distances: HuffmanTable,
    into output: inout [UInt8], limit: Int
  ) throws {
    while true {
      let symbol = try literals.decode(&reader)
      if symbol < 256 {
        guard output.count < limit else { throw corrupt("Ausgabe größer als erwartet") }
        output.append(UInt8(symbol))
        continue
      }
      if symbol == 256 { return }
      let lengthIndex = symbol - 257
      guard lengthIndex < lengthBase.count else { throw corrupt("ungültiges Längensymbol") }
      let length = lengthBase[lengthIndex] + (try reader.bits(lengthExtra[lengthIndex]))
      let distanceSymbol = try distances.decode(&reader)
      guard distanceSymbol < distanceBase.count else { throw corrupt("ungültiges Abstandssymbol") }
      let distance = distanceBase[distanceSymbol] + (try reader.bits(distanceExtra[distanceSymbol]))
      guard distance <= output.count else { throw corrupt("Abstand vor dem Anfang") }
      guard output.count + length <= limit else { throw corrupt("Ausgabe größer als erwartet") }
      // Byteweise kopieren: Quelle und Ziel dürfen sich überlappen (Abstand < Länge wiederholt Muster).
      var source = output.count - distance
      for _ in 0..<length {
        output.append(output[source])
        source += 1
      }
    }
  }

  /// Codelängen-Code und die beiden Tabellen eines dynamischen Blocks lesen.
  private static func readDynamicTables(_ reader: inout BitReader) throws -> (literals: HuffmanTable, distances: HuffmanTable) {
    let literalCount = try reader.bits(5) + 257
    let distanceCount = try reader.bits(5) + 1
    let codeLengthCount = try reader.bits(4) + 4
    guard literalCount <= 286, distanceCount <= 30 else { throw corrupt("zu viele Codes") }

    var codeLengthLengths = [UInt8](repeating: 0, count: 19)
    for index in 0..<codeLengthCount {
      codeLengthLengths[codeLengthOrder[index]] = UInt8(try reader.bits(3))
    }
    let codeLengthTable = try HuffmanTable(lengths: codeLengthLengths)

    let total = literalCount + distanceCount
    var lengths: [UInt8] = []
    lengths.reserveCapacity(total)
    while lengths.count < total {
      let symbol = try codeLengthTable.decode(&reader)
      switch symbol {
      case 0...15:
        lengths.append(UInt8(symbol))
      case 16:
        guard let previous = lengths.last else { throw corrupt("Wiederholung ohne Vorgänger") }
        let repeatCount = 3 + (try reader.bits(2))
        guard lengths.count + repeatCount <= total else { throw corrupt("zu viele Codelängen") }
        lengths.append(contentsOf: repeatElement(previous, count: repeatCount))
      case 17, 18:
        let repeatCount = symbol == 17 ? 3 + (try reader.bits(3)) : 11 + (try reader.bits(7))
        guard lengths.count + repeatCount <= total else { throw corrupt("zu viele Codelängen") }
        lengths.append(contentsOf: repeatElement(0, count: repeatCount))
      default:
        throw corrupt("ungültiges Codelängensymbol")
      }
    }
    guard lengths[256] != 0 else { throw corrupt("Endsymbol fehlt") }
    let literals = try HuffmanTable(lengths: Array(lengths[0..<literalCount]))
    let distances = try HuffmanTable(lengths: Array(lengths[literalCount...]))
    return (literals, distances)
  }

  // MARK: - Konstanten aus RFC 1951

  private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
  private static let lengthBase = [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
  ]
  private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
  private static let distanceBase = [
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097,
    6145, 8193, 12289, 16385, 24577,
  ]
  private static let distanceExtra = [
    0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
  ]

  /// Feste Huffman-Tabellen (BTYPE 01); einmal gebaut.
  /// Swift-Hinweis: `static let` wird beim ersten Zugriff threadsicher und genau einmal initialisiert.
  private static let fixedTables: (literals: HuffmanTable, distances: HuffmanTable) = {
    var literalLengths = [UInt8](repeating: 8, count: 288)
    for index in 144..<256 { literalLengths[index] = 9 }
    for index in 256..<280 { literalLengths[index] = 7 }
    // Die Längen sind fest und vollständig – das Bauen kann nicht scheitern.
    // swiftlint:disable:next force_try
    let literals = try! HuffmanTable(lengths: literalLengths)
    // swiftlint:disable:next force_try
    let distances = try! HuffmanTable(lengths: [UInt8](repeating: 5, count: 30))
    return (literals, distances)
  }()
}

// MARK: - Bits lesen

/// Liest Bits LSB-zuerst, wie Deflate sie packt, über einen 64-Bit-Puffer.
private struct BitReader {
  let bytes: [UInt8]
  /// Nächstes noch nicht in den Puffer geladene Byte.
  var position = 0
  var buffer: UInt64 = 0
  var bitCount = 0

  init(bytes: [UInt8]) { self.bytes = bytes }

  /// Füllt den Puffer auf mindestens 57 Bits auf, soweit Eingabe vorhanden ist.
  mutating func refill() {
    while bitCount <= 56, position < bytes.count {
      buffer |= UInt64(bytes[position]) << UInt64(bitCount)
      position += 1
      bitCount += 8
    }
  }

  /// Liest `count` Bits (0…16). Wirft, wenn die Eingabe vorher endet.
  mutating func bits(_ count: Int) throws -> Int {
    if count == 0 { return 0 }
    if bitCount < count { refill() }
    guard bitCount >= count else { throw OPCError.corrupt("Deflate: Daten abgeschnitten") }
    let value = Int(buffer & ((1 << UInt64(count)) - 1))
    consume(count)
    return value
  }

  mutating func consume(_ count: Int) {
    buffer >>= UInt64(count)
    bitCount -= count
  }

  /// Verwirft die Bits bis zur nächsten Bytegrenze. Im Puffer liegen danach nur ganze Bytes.
  mutating func alignToByte() {
    consume(bitCount % 8)
  }

  /// Kopiert `count` ganze Bytes (nach `alignToByte`): erst aus dem Puffer, dann direkt aus der Eingabe.
  mutating func copyBytes(_ count: Int, into output: inout [UInt8]) throws {
    var remaining = count
    while remaining > 0, bitCount >= 8 {
      output.append(UInt8(truncatingIfNeeded: buffer))
      consume(8)
      remaining -= 1
    }
    guard remaining <= bytes.count - position else { throw OPCError.corrupt("Deflate: Daten abgeschnitten") }
    output.append(contentsOf: bytes[position..<(position + remaining)])
    position += remaining
  }
}

// MARK: - Huffman-Tabelle

/// Kanonischer Huffman-Code als vollständige Nachschlagetabelle: Index sind die nächsten `bits`
/// Eingabebits (LSB-zuerst), Eintrag `symbol << 4 | Codelänge`; Länge 0 heißt „kein gültiger Code“.
/// Ein Nachschlagen je Symbol statt eines Baumabstiegs Bit für Bit.
private struct HuffmanTable {
  private var entries: [UInt32]
  private let bits: Int

  init(lengths: [UInt8]) throws {
    var counts = [Int](repeating: 0, count: 16)
    for length in lengths {
      guard length <= 15 else { throw OPCError.corrupt("Deflate: Codelänge > 15") }
      counts[Int(length)] += 1
    }
    counts[0] = 0
    // Überbelegte Codes (mehr Codes als Platz) sind ungültig; unvollständige sind erlaubt
    // (z. B. ein einziger Abstandscode), ihre Lücken bleiben Einträge der Länge 0.
    var left = 1
    for length in 1...15 {
      left <<= 1
      left -= counts[length]
      guard left >= 0 else { throw OPCError.corrupt("Deflate: überbelegter Huffman-Code") }
    }
    var nextCode = [Int](repeating: 0, count: 16)
    var code = 0
    for length in 1...15 {
      code = (code + counts[length - 1]) << 1
      nextCode[length] = code
    }
    let maxLength = max(1, Int(lengths.max() ?? 0))
    bits = maxLength
    entries = [UInt32](repeating: 0, count: 1 << maxLength)
    for (symbol, lengthByte) in lengths.enumerated() where lengthByte > 0 {
      let length = Int(lengthByte)
      let canonical = nextCode[length]
      nextCode[length] += 1
      // Deflate speichert Huffman-Codes MSB-zuerst im LSB-zuerst-Bitstrom: Code umdrehen.
      var reversed = 0
      for bit in 0..<length where canonical & (1 << bit) != 0 {
        reversed |= 1 << (length - 1 - bit)
      }
      let entry = UInt32(symbol << 4 | length)
      var index = reversed
      while index < entries.count {
        entries[index] = entry
        index += 1 << length
      }
    }
  }

  func decode(_ reader: inout BitReader) throws -> Int {
    if reader.bitCount < bits { reader.refill() }
    // Am Eingabeende sind die oberen Pufferbits 0; ob der Code wirklich vollständig da war,
    // prüft der Vergleich mit `bitCount`.
    let entry = entries[Int(reader.buffer & ((1 << UInt64(bits)) - 1))]
    let length = Int(entry & 0xF)
    guard length > 0 else { throw OPCError.corrupt("Deflate: ungültiger Huffman-Code") }
    guard length <= reader.bitCount else { throw OPCError.corrupt("Deflate: Daten abgeschnitten") }
    reader.consume(length)
    return Int(entry >> 4)
  }
}

// MARK: - CRC-32

/// CRC-32 (IEEE 802.3, Polynom 0xEDB88320), wie ZIP sie je Eintrag speichert.
enum CRC32 {
  private static let table: [UInt32] = (0..<256).map { index in
    var value = UInt32(index)
    for _ in 0..<8 {
      value = value & 1 == 1 ? (value >> 1) ^ 0xEDB8_8320 : value >> 1
    }
    return value
  }

  static func checksum(_ data: Data) -> UInt32 {
    // Swift-Hinweis: `withUnsafeBytes` liefert einen Puffer ohne Kopie, unabhängig davon, ob `data`
    // ein Ausschnitt mit `startIndex != 0` ist.
    data.withUnsafeBytes { checksum($0) }
  }

  static func checksum(_ bytes: some Sequence<UInt8>) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in bytes {
      crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
    }
    return crc ^ 0xFFFF_FFFF
  }
}
