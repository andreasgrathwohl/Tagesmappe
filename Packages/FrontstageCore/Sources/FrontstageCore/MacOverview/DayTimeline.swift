import Foundation

/// Zeitstrahl eines Schultags für die Mac-Übersicht (UI-29): Lage jeder Stunde und der Jetzt-Linie als Anteil 0…1.
///
/// Hat mindestens eine Stunde eine Glockenzeit, reicht der Strahl von der frühesten Anfangszeit bis zur spätesten
/// Endzeit dieser Stunden; eine Stunde ohne Zeit bekommt dann keinen Block. Hat keine Stunde eine Zeit, wird jede
/// Stunde ein gleich breiter Block und es gibt keine Jetzt-Linie – lieber keine Aussage als eine falsche. Wie Stunden
/// ohne Block dargestellt werden, entscheidet die Ansicht.
///
/// Überschneiden sich Stunden (etwa Ausfall und Vertretung in derselben Stunde), teilen sie sich die Höhe als Spuren:
/// jede bleibt ein eigener, anklickbarer Block.
public struct DayTimeline: Equatable, Sendable {
  /// Ein Block im Strahl; `index` ist die Position der Stunde in der übergebenen Liste.
  public struct Block: Equatable, Sendable {
    public let index: Int
    public let start: Double
    public let end: Double
    /// Spur 0…`laneCount`-1 in einer Gruppe sich überschneidender Blöcke, in Eingabereihenfolge.
    public let lane: Int
    /// Anzahl der Blöcke der Gruppe, die sich die Höhe teilen; 1 ohne Überschneidung.
    public let laneCount: Int

    public init(index: Int, start: Double, end: Double, lane: Int = 0, laneCount: Int = 1) {
      self.index = index
      self.start = start
      self.end = end
      self.lane = lane
      self.laneCount = laneCount
    }
  }

  public let blocks: [Block]
  /// Lage der Jetzt-Linie; `nil`, wenn `now` fehlt, außerhalb des Schultags liegt oder keine Zeiten bekannt sind.
  public let nowFraction: Double?

  public init(blocks: [Block], nowFraction: Double?) {
    self.blocks = blocks
    self.nowFraction = nowFraction
  }

  /// Baut den Strahl aus den Zeitspannen der Stunden des Tages (in Tagesreihenfolge).
  public static func make(slots: [ClosedRange<TimeOfDay>?], now: TimeOfDay?) -> DayTimeline {
    // Swift-Hinweis: `enumerated()` liefert Paare (offset, element); `compactMap` verwirft die `nil`-Ergebnisse,
    // hier also die Stunden ohne Glockenzeit.
    let timed = slots.enumerated().compactMap { offset, slot in slot.map { (index: offset, range: $0) } }

    guard let first = timed.map({ $0.range.lowerBound.minutesSinceMidnight }).min(),
      let last = timed.map({ $0.range.upperBound.minutesSinceMidnight }).max(),
      last > first
    else {
      // Keine (brauchbaren) Glockenzeiten: gleich breite Blöcke, keine Jetzt-Linie.
      let width = slots.isEmpty ? 0 : 1.0 / Double(slots.count)
      let blocks = slots.indices.map { Block(index: $0, start: Double($0) * width, end: Double($0 + 1) * width) }
      return DayTimeline(blocks: blocks, nowFraction: nil)
    }

    let span = Double(last - first)
    func fraction(_ time: TimeOfDay) -> Double { Double(time.minutesSinceMidnight - first) / span }

    let blocks = assignLanes(
      timed.map { Block(index: $0.index, start: fraction($0.range.lowerBound), end: fraction($0.range.upperBound)) })
    var nowFraction: Double?
    if let now, (first...last).contains(now.minutesSinceMidnight) {
      nowFraction = fraction(now)
    }
    return DayTimeline(blocks: blocks, nowFraction: nowFraction)
  }

  /// Fasst sich überschneidende Blöcke zu Gruppen zusammen (auch über eine Kette: A mit B, B mit C) und vergibt je
  /// Gruppe Spuren in Eingabereihenfolge. Aneinanderstoßende Blöcke (Ende = Anfang) überschneiden sich nicht.
  private static func assignLanes(_ blocks: [Block]) -> [Block] {
    // Gruppennummer je Block; eine neue Überschneidung verschmilzt zwei Gruppen zur kleineren Nummer.
    var group = Array(blocks.indices)
    for i in blocks.indices {
      for j in blocks.indices where j > i {
        guard blocks[i].start < blocks[j].end, blocks[j].start < blocks[i].end else { continue }
        let (keep, drop) = (min(group[i], group[j]), max(group[i], group[j]))
        for k in group.indices where group[k] == drop { group[k] = keep }
      }
    }
    var counts: [Int: Int] = [:]
    for g in group { counts[g, default: 0] += 1 }
    var nextLane: [Int: Int] = [:]
    return blocks.indices.map { i in
      let lane = nextLane[group[i], default: 0]
      nextLane[group[i]] = lane + 1
      let block = blocks[i]
      return Block(
        index: block.index, start: block.start, end: block.end, lane: lane, laneCount: counts[group[i]] ?? 1)
    }
  }
}
