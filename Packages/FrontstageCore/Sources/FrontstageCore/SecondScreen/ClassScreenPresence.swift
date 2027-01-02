/// Wann der Klassenbildschirm am Mac von selbst auf dem zweiten Bildschirm erscheint (FR-11.11).
public enum ClassScreenTiming: String, CaseIterable, Sendable {
  /// Rund um die Unterrichtsstunden; sonst bleibt der Bildschirm frei zum Arbeiten.
  case duringLessons
  /// Sobald ein Bildschirm verbunden ist.
  case always
  /// Nur, wenn die Lehrkraft ihn zeigt.
  case onRequest
}

/// Entscheidet am Mac, ob der zweite Bildschirm den Klassenbildschirm trägt oder frei bleibt (FR-11.11).
///
/// Die Wahl von Hand weicht von der Einstellung ab und gilt, bis die Einstellung von sich aus dasselbe ergäbe: Wer in der
/// Freistunde zeigt, behält das Bild bis zum Ende der nächsten Stunde; wer im Unterricht ausblendet, sieht ihn zur nächsten
/// Unterrichtszeit wieder.
public struct ClassScreenPresence: Equatable, Sendable {
  /// Eine neue Einstellung gilt sofort und hebt die Wahl von Hand auf.
  public var timing: ClassScreenTiming {
    didSet { if timing != oldValue { choice = nil } }
  }
  /// Zuletzt ermittelter Stand.
  public private(set) var isShown = false
  /// Wahl von Hand, solange sie von der Einstellung abweicht.
  private var choice: Bool?

  public init(timing: ClassScreenTiming) {
    self.timing = timing
  }

  /// „Klassenbildschirm zeigen“ oder „ausblenden“.
  public mutating func choose(shown: Bool) {
    choice = shown
    isShown = shown
  }

  /// Wertet neu aus; das Ergebnis steht in `isShown`.
  /// - Parameter hasOpenContent: Die Klasse sieht gerade Material, Tafel oder Sitzplan. Dann endet die Anzeige nicht von
  ///   selbst, auch wenn die Stunde überzogen wird.
  public mutating func update(isTeachingTime: Bool, hasOpenContent: Bool) {
    let isDue =
      switch timing {
      case .duringLessons: isTeachingTime
      case .always: true
      case .onRequest: false
      }
    if choice == isDue { choice = nil }
    isShown = choice ?? (isDue || (timing == .duringLessons && isShown && hasOpenContent))
  }

  /// Der Bildschirm ist weg: Die Wahl von Hand gilt nicht für den nächsten.
  public mutating func displayRemoved() {
    choice = nil
    isShown = false
  }

  /// Vorlauf vor einer Stunde in Minuten; zeigt „Gleich: …“ rechtzeitig.
  public static let minutesBefore = 15
  /// Nachlauf in Minuten. Mit dem Vorlauf bleibt das Bild in Pausen bis 25 Minuten stehen.
  public static let minutesAfter = 10

  /// Ob `now` in der Unterrichtszeit liegt: von 15 Minuten vor einer Stunde bis 10 Minuten nach ihrem Ende. Ausgefallene
  /// Stunden und Stunden ohne Uhrzeit zählen nicht.
  public static func isTeachingTime(now: TimeOfDay, lessons: [Lesson]) -> Bool {
    let minute = now.minutesSinceMidnight
    return lessons.contains { lesson in
      guard !lesson.isCancelled, let time = lesson.time else { return false }
      return minute >= time.lowerBound.minutesSinceMidnight - minutesBefore
        && minute < time.upperBound.minutesSinceMidnight + minutesAfter
    }
  }
}
