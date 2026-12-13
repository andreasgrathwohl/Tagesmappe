import Foundation
import Testing
@testable import FrontstageCore

@Suite("Mac-Übersicht: Zeitstrahl, Fachfarbe, nächste Ferien")
struct MacOverviewTests {
  // MARK: DayTimeline

  @Test("Zeitstrahl reicht von der ersten Anfangs- bis zur letzten Endzeit")
  func timelineSpansFirstStartToLastEnd() {
    let timeline = DayTimeline.make(
      slots: [t(7, 45)...t(8, 30), t(8, 35)...t(9, 20)], now: t(8, 30))
    #expect(timeline.blocks.count == 2)
    #expect(timeline.blocks[0].index == 0)
    #expect(timeline.blocks[0].start == 0)
    #expect(timeline.blocks[1].index == 1)
    #expect(timeline.blocks[1].end == 1)
    #expect(abs(timeline.blocks[0].end - 45.0 / 95.0) < 1e-9)
    #expect(abs(timeline.blocks[1].start - 50.0 / 95.0) < 1e-9)
    #expect(timeline.nowFraction.map { abs($0 - 45.0 / 95.0) < 1e-9 } == true)
  }

  @Test("Ohne Glockenzeiten: gleich breite Blöcke, keine Jetzt-Linie")
  func timelineWithoutTimesUsesEqualBlocks() {
    let timeline = DayTimeline.make(slots: [nil, nil, nil], now: t(8, 0))
    #expect(timeline.blocks.count == 3)
    for (i, block) in timeline.blocks.enumerated() {
      #expect(block.index == i)
      #expect(abs(block.start - Double(i) / 3) < 1e-9)
      #expect(abs(block.end - Double(i + 1) / 3) < 1e-9)
    }
    #expect(timeline.nowFraction == nil)
  }

  @Test("Jetzt außerhalb des Schultags ergibt keine Jetzt-Linie")
  func timelineNowOutsideDayIsNil() {
    let slots: [ClosedRange<TimeOfDay>?] = [t(7, 45)...t(8, 30), t(8, 35)...t(9, 20)]
    #expect(DayTimeline.make(slots: slots, now: t(6, 0)).nowFraction == nil)
    #expect(DayTimeline.make(slots: slots, now: t(10, 0)).nowFraction == nil)
    #expect(DayTimeline.make(slots: slots, now: nil).nowFraction == nil)
  }

  @Test("Leere Stundenliste ergibt einen leeren Zeitstrahl")
  func timelineEmpty() {
    let timeline = DayTimeline.make(slots: [], now: t(8, 0))
    #expect(timeline.blocks.isEmpty)
    #expect(timeline.nowFraction == nil)
  }

  @Test("Gemischt mit und ohne Zeit: Stunden ohne Zeit fallen aus dem Strahl, Indizes bleiben")
  func timelineMixedSkipsUntimedSlots() {
    let timeline = DayTimeline.make(
      slots: [t(8, 0)...t(9, 0), nil, t(9, 0)...t(10, 0)], now: nil)
    #expect(timeline.blocks.map(\.index) == [0, 2])
    #expect(timeline.blocks[0].start == 0)
    #expect(timeline.blocks[1].end == 1)
  }

  // MARK: SubjectTint

  @Test("Fachfarbe ist stabil, unabhängig von Groß-/Kleinschreibung und Leerraum, und im Bereich")
  func subjectTintIsStableAndInRange() {
    #expect(SubjectTint.count == 6)
    #expect(SubjectTint.index(for: "Mathe") == SubjectTint.index(for: " mathe "))
    for subject in ["Mathe", "Englisch", "Deutsch", "Physik", "Kunst", "Sport", "", "Ä"] {
      #expect((0..<SubjectTint.count).contains(SubjectTint.index(for: subject)))
    }
    // Bei sechs Farben teilen sich Fächer zwangsläufig Farben: Mit FNV-1a landen „Mathe“ und „Englisch“ beide auf 4.
    // Geprüft wird deshalb ein Paar, das sich unterscheidet.
    #expect(SubjectTint.index(for: "Mathe") == 4)
    #expect(SubjectTint.index(for: "Deutsch") == 3)
    #expect(SubjectTint.index(for: "Mathe") != SubjectTint.index(for: "Deutsch"))
  }

  @Test("Fachfarbe: FNV-1a 32 Bit über bekannte Werte")
  func subjectTintMatchesFnv1a() {
    // FNV-1a 32 Bit von "" = 2166136261 (Offset-Basis); 2166136261 % 6 == 1.
    #expect(SubjectTint.index(for: "") == 2_166_136_261 % 6)
    // FNV-1a 32 Bit von "a" = 0xE40C292C = 3826002220; % 6 == 4.
    #expect(SubjectTint.index(for: "A") == 3_826_002_220 % 6)
  }

  // MARK: NonTeachingOutlook

  private var periods: [NonTeachingPeriod] {
    [
      NonTeachingPeriod(from: d(2027, 2, 10), to: d(2027, 2, 14), title: "Winterferien"),
      NonTeachingPeriod(from: d(2026, 12, 22), to: d(2027, 1, 6), title: "Weihnachtsferien"),
    ]
  }

  @Test("Nächste Ferien vor heute: erster künftiger Zeitraum mit Tagen bis Beginn")
  func outlookFindsNextPeriod() {
    let result = NonTeachingOutlook.next(in: periods, after: d(2026, 12, 15))
    #expect(result?.period.title == "Weihnachtsferien")
    #expect(result?.days == 7)
  }

  @Test("Heute mitten in Ferien: dieser Zeitraum, null Tage")
  func outlookTodayInsidePeriodIsZero() {
    let result = NonTeachingOutlook.next(in: periods, after: d(2026, 12, 23))
    #expect(result?.period.title == "Weihnachtsferien")
    #expect(result?.days == 0)
  }

  @Test("Nach dem letzten Zeitraum gibt es keine Aussicht")
  func outlookNoneAfterLastIsNil() {
    #expect(NonTeachingOutlook.next(in: periods, after: d(2027, 2, 15)) == nil)
    #expect(NonTeachingOutlook.next(in: [], after: d(2026, 12, 15)) == nil)
  }
}
