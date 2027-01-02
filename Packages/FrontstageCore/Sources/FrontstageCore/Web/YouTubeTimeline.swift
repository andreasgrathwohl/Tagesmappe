/// Bereich und Stelle eines YouTube-Videos. Der Player wird einmal geladen; Ausschnitte sind Sprünge, und ihr Ende
/// überwacht die App an den gemeldeten Zeiten (FR-26).
public struct YouTubeTimeline: Equatable, Sendable {
  /// So weit darf die erste Meldung nach einem Sprung vom Ziel entfernt sein: Der Player landet auf einem
  /// Schlüsselbild davor.
  private static let jumpTolerance = 3.0
  /// Liegt ein Sprungziel so dicht vor dem Ende, darf schon die erste Meldung dahinter liegen. Kleiner als der
  /// kürzeste Ausschnitt (1 s), damit ein Sprung an dessen Anfang nicht darunter fällt.
  private static let endMargin = 0.5

  private let duration: Double
  /// Ziel eines Sprungs, den der Player noch nicht bestätigt hat.
  private var awaitedTarget: Double?
  public private(set) var range: VideoRange
  public private(set) var currentTime: Double

  public init(duration: Double) {
    self.duration = duration
    range = VideoRange(start: 0, end: duration)
    currentTime = 0
  }

  // Swift-Hinweis: `mutating` heißt, die Methode ändert den Wert selbst; sie geht nur an einer `var`.
  public mutating func select(_ range: VideoRange) {
    self.range = range
    currentTime = range.clamped(currentTime)
    awaitedTarget = nil
  }

  public mutating func jump(to time: Double) {
    currentTime = range.clamped(time)
    awaitedTarget = currentTime
  }

  /// Nimmt eine gemeldete Zeit an; `true`, wenn das Ende des Bereichs erreicht ist. Reicht der Bereich bis zum Ende
  /// des Videos, meldet das der Player selbst (Zustand `ended`).
  /// Liefert für jede weitere Meldung am oder hinter dem Ende wieder `true`: Vor dem nächsten Abspielen muss der
  /// Aufrufer zurückspringen.
  public mutating func report(_ seconds: Double) -> Bool {
    guard seconds.isFinite else { return false }
    if let target = awaitedTarget {
      // Nach einem Sprung kommt noch kurz die alte Stelle.
      guard abs(seconds - target) <= Self.jumpTolerance else { return false }
      // Bei kurzen Ausschnitten liegt die alte Stelle auch nah am Ziel, aber schon hinter dem Ende. Das darf nur
      // gelten, wenn der Sprung selbst ans Ende ging oder der Bereich bis zum Ende des Videos reicht.
      if seconds >= range.end, target < range.end - Self.endMargin, range.end < duration { return false }
      awaitedTarget = nil
    }
    currentTime = range.clamped(seconds)
    return range.end < duration && seconds >= range.end
  }
}
