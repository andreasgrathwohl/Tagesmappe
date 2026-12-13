/// Wiederholbarer Zufallsgenerator (SplitMix64) für den Sitzplan: gleicher Startwert, gleiche Folge, auf jedem
/// Gerät und in jedem Prozess.
///
/// `SystemRandomNumberGenerator` ist nicht wiederholbar; deshalb ein eigener, kleiner Generator.
/// Swift-Hinweis: `&+` und `&*` rechnen mit Überlauf (modulo 2^64), ohne abzubrechen; `+` und `*` würden bei
/// Überlauf das Programm beenden.
public struct SplitMix64: Sendable {
  private var state: UInt64

  public init(seed: UInt64) {
    state = seed
  }

  public mutating func next() -> UInt64 {
    state = state &+ 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  /// Fisher-Yates von hinten: für `i` vom letzten Index bis 1 wird `i` mit `next() % (i + 1)` getauscht.
  public mutating func shuffle<T>(_ items: inout [T]) {
    guard items.count > 1 else { return }
    for i in stride(from: items.count - 1, to: 0, by: -1) {
      let j = Int(next() % UInt64(i + 1))
      items.swapAt(i, j)
    }
  }
}
