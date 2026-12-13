/// Form der Stundenansicht am iPad (UI-30.4): Stundenbühne (`LessonStage`) oder Regieansicht
/// (`ControlRoom`). Reine Entscheidung ohne UI-Bezug, damit sie ohne Gerät testbar ist.
public enum LessonDetailMode: Equatable, Sendable {
  case stage
  case controlRoom

  /// Regieansicht nur, wenn der Zweitbildschirm ein eigenes Bild zeigt (`isSecondScreenConnected`
  /// ist bei reiner Spiegelung `false`, FR-6.2) und die Breite nicht schmal ist (Split View,
  /// Hochformat). Sonst die Bühne.
  public static func make(isSecondScreenConnected: Bool, isCompactWidth: Bool) -> LessonDetailMode {
    isSecondScreenConnected && !isCompactWidth ? .controlRoom : .stage
  }
}
