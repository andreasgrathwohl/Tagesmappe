/// Regeln fürs Verschieben der Vorbereitung auf eine andere Stunde (FR-8.1).
public enum PreparationMoveRule {
  public enum Rejection: Hashable, Sendable {
    case sameLesson
    case nothingPrepared
    /// Die Zielstunde fällt aus oder steht nicht (mehr) im Stundenplan.
    case targetNotTakingPlace
  }

  public enum Outcome: Hashable, Sendable {
    case move
    /// Auch die Zielstunde ist vorbereitet: Beide tauschen, damit nichts verloren geht und nichts ineinanderläuft.
    case swap
    case rejected(Rejection)
  }

  /// Klasse und Fach dürfen sich unterscheiden; das Ziel hat die Lehrkraft selbst gewählt.
  public static func outcome(
    from source: LessonKey, to target: LessonKey, sourceIsPrepared: Bool, targetIsPrepared: Bool,
    targetTakesPlace: Bool
  ) -> Outcome {
    guard source != target else { return .rejected(.sameLesson) }
    guard sourceIsPrepared else { return .rejected(.nothingPrepared) }
    guard targetTakesPlace else { return .rejected(.targetNotTakingPlace) }
    return targetIsPrepared ? .swap : .move
  }

  /// Stundenangaben beim Rückgängigmachen: Ein Feld bekommt seinen alten Wert nur, wenn es seit dem Verschieben unverändert
  /// ist. Was die Lehrkraft danach eingetragen hat, bleibt.
  public static func restored(current: LessonInfo, afterMove: LessonInfo, beforeMove: LessonInfo) -> LessonInfo {
    var result = current
    for field in LessonInfoField.allCases where current[field] == afterMove[field] {
      result[field] = beforeMove[field]
    }
    return result
  }
}
