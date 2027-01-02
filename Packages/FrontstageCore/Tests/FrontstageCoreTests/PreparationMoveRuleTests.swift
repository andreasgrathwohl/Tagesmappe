import Testing

@testable import FrontstageCore

/// FR-8.1: Vorbereitung einer Stunde auf eine andere verschieben.
@Suite("PreparationMoveRule")
struct PreparationMoveRuleTests {
  private let tuesday = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Englisch"),
    ordinal: 1)
  private let thursday = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 19), schoolClass: SchoolClass("9c"), subject: Subject("Mathe"),
    ordinal: 1)

  private func outcome(
    source: Bool = true, target: Bool = false, takesPlace: Bool = true, same: Bool = false
  ) -> PreparationMoveRule.Outcome {
    PreparationMoveRule.outcome(
      from: tuesday, to: same ? tuesday : thursday, sourceIsPrepared: source, targetIsPrepared: target,
      targetTakesPlace: takesPlace)
  }

  @Test("Leeres Ziel: verschieben, auch in eine andere Klasse; vorbereitetes Ziel: tauschen")
  func movesOrSwaps() {
    #expect(outcome() == .move)
    #expect(outcome(target: true) == .swap)
  }

  @Test("Abgelehnt: gleiche Stunde, nichts vorbereitet, Zielstunde findet nicht statt")
  func rejects() {
    #expect(outcome(same: true) == .rejected(.sameLesson))
    #expect(outcome(source: false, target: true) == .rejected(.nothingPrepared))
    #expect(outcome(takesPlace: false) == .rejected(.targetNotTakingPlace))
  }

  @Test("Rückgängig stellt nur Felder her, die seit dem Verschieben unverändert sind")
  func restoresUntouchedFields() {
    let before = LessonInfo(topic: "Passiv", toPrepare: "Karten")
    let after = LessonInfo(homework: "S. 12")
    #expect(PreparationMoveRule.restored(current: after, afterMove: after, beforeMove: before) == before)
    // Das Thema wurde nach dem Verschieben neu eingetragen und bleibt.
    let edited = LessonInfo(topic: "Vertretung", homework: "S. 12")
    #expect(
      PreparationMoveRule.restored(current: edited, afterMove: after, beforeMove: before)
        == LessonInfo(topic: "Vertretung", toPrepare: "Karten"))
  }
}
