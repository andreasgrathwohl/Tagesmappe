import Foundation

/// Ausschnitt eines Videos an einer Zuordnung (Glossar `VideoClip`, FR-25.1): Anfang und Ende in Sekunden. Die Videodatei
/// bleibt unverändert.
///
/// Verschachtelter Typ im Datenordner: nie erweitern, neue Angaben kommen in ein eigenes Feld (ADR-0020).
public struct VideoClip: Codable, Hashable, Sendable, Identifiable {
  /// Kürzester Ausschnitt in Sekunden.
  public static let minimumLength: Double = 1
  /// Länge eines neuen Ausschnitts in Sekunden.
  public static let suggestedLength: Double = 30

  public var id: UUID
  /// Name; leer = die Zeiten stehen für sich.
  public var title: String
  public var start: Double
  public var end: Double

  public init(id: UUID = UUID(), title: String = "", start: Double, end: Double) {
    self.id = id
    self.title = title
    self.start = start
    self.end = end
  }

  /// „0:30 – 1:45“.
  public var timeText: String { "\(VideoTime.text(start)) – \(VideoTime.text(end))" }

  /// Name, sonst die Zeiten.
  public var label: String {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? timeText : name
  }

  /// Abspielbarer Bereich in einem Video der Länge `duration`; `nil`, wenn der Ausschnitt dahinter liegt (die Datei
  /// wurde durch eine kürzere ersetzt).
  public func range(in duration: Double) -> VideoRange? {
    guard start.isFinite, end.isFinite, duration.isFinite else { return nil }
    let from = max(0, start)
    let to = min(end, duration)
    guard to - from >= min(Self.minimumLength, duration) else { return nil }
    return VideoRange(start: from, end: to)
  }

  /// Neuer Ausschnitt ab `time`; nah am Ende rückt der Anfang so weit vor, dass er noch hineinpasst.
  public static func suggestion(at time: Double, duration: Double) -> VideoClip {
    let from = max(0, min(time, duration - minimumLength))
    return VideoClip(start: from, end: max(from, min(from + suggestedLength, duration)))
  }

  /// Setzt den Anfang. Läge er hinter dem Ende, rückt das Ende mit.
  public func settingStart(_ time: Double, duration: Double) -> VideoClip {
    var clip = self
    clip.start = max(0, min(time, duration - Self.minimumLength))
    if clip.end - clip.start < Self.minimumLength {
      clip.end = min(clip.start + Self.suggestedLength, duration)
    }
    clip.end = min(clip.end, duration)
    return clip
  }

  /// Setzt das Ende. Läge es vor dem Anfang, rückt der Anfang mit.
  public func settingEnd(_ time: Double, duration: Double) -> VideoClip {
    var clip = self
    clip.end = max(min(Self.minimumLength, duration), min(time, duration))
    if clip.end - clip.start < Self.minimumLength {
      clip.start = max(0, clip.end - Self.suggestedLength)
    }
    return clip
  }
}

/// Bereich, in dem das Abspielen bleibt: ein Ausschnitt oder das ganze Video.
public struct VideoRange: Hashable, Sendable {
  public var start: Double
  public var end: Double

  public init(start: Double, end: Double) {
    self.start = start
    self.end = end
  }

  /// Zeit nach einem Sprung um `seconds`, nie außerhalb des Bereichs.
  public func skipping(from time: Double, by seconds: Double) -> Double { clamped(time + seconds) }

  public func clamped(_ time: Double) -> Double { max(start, min(time, end)) }

  /// Steht `time` am Ende? Mit einem Zehntel Spielraum: Der Player hält auf einem Bild knapp davor.
  public func isAtEnd(_ time: Double) -> Bool { time >= end - 0.1 }
}

/// Ausschnitte einer Zuordnung: ordnen und speichern.
public enum VideoClips {
  /// Reihenfolge bleibt, wie die Lehrkraft sie gesetzt hat; Namen ohne Leerraum am Rand; unbrauchbare Zeiten und doppelte Kennungen entfallen.
  public static func normalized(_ clips: [VideoClip]) -> [VideoClip] {
    var seen: Set<UUID> = []
    return clips.compactMap { clip -> VideoClip? in
      guard clip.start.isFinite, clip.end.isFinite, clip.start >= 0, clip.end > clip.start,
        seen.insert(clip.id).inserted
      else { return nil }
      var tidy = clip
      tidy.title = clip.title.trimmingCharacters(in: .whitespacesAndNewlines)
      return tidy
    }
  }

  /// Reiht einen neuen Ausschnitt nach der Zeit ein. Hat die Lehrkraft selbst sortiert, kommt er ans Ende.
  public static func adding(_ clip: VideoClip, to clips: [VideoClip]) -> [VideoClip] {
    let isByTime = zip(clips, clips.dropFirst()).allSatisfy { $0.start <= $1.start }
    guard isByTime, let index = clips.firstIndex(where: { $0.start > clip.start }) else { return clips + [clip] }
    var result = clips
    result.insert(clip, at: index)
    return result
  }

  /// JSON für die Datenbank; `nil` ohne Ausschnitte.
  public static func encode(_ clips: [VideoClip]) -> Data? {
    let tidy = normalized(clips)
    guard !tidy.isEmpty else { return nil }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try? encoder.encode(tidy)
  }

  /// Unlesbares gilt als „keine Ausschnitte“.
  public static func decode(_ data: Data?) -> [VideoClip] {
    guard let data, let clips = try? JSONDecoder().decode([VideoClip].self, from: data) else { return [] }
    return normalized(clips)
  }
}

public enum VideoTime {
  /// „0:05“, „12:03“, „1:02:03“; angefangene Sekunden zählen nicht.
  public static func text(_ seconds: Double) -> String {
    let total = seconds.isFinite ? max(0, Int(seconds)) : 0
    let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
    let tail = rest < 10 ? "0\(rest)" : "\(rest)"
    guard hours > 0 else { return "\(minutes):\(tail)" }
    return "\(hours):\(minutes < 10 ? "0" : "")\(minutes):\(tail)"
  }
}
