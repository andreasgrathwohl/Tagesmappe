import FrontstageCore
import SwiftUI

/// Der Tag als Zeitstrahl in Glas (UI-29.2): Stunden als Blöcke in ihrer Dauer, die gewählte im Akzent,
/// Freistunden schraffiert mit „Frei“, ausgefallene durchgestrichen; die Uhrzeit als gelbe Linie mit Uhrzeit-Marke.
///
/// Die Ansicht rechnet nichts selbst: Lage und Breite der Blöcke und der Jetzt-Linie kommen aus `DayTimeline`
/// (Kern-Paket, getestet). Hat keine Stunde eine Glockenzeit, sind alle Blöcke gleich breit und die Linie fehlt;
/// hat nur ein Teil der Stunden eine Zeit, fehlen die übrigen im Strahl (sie stehen weiter in der Liste).
/// Überschneiden sich Stunden (Ausfall und Vertretung in derselben Stunde), liegen sie als Spuren übereinander
/// (`Block.lane`, `Block.laneCount`); jede Spur behält die volle Blockhöhe, der Strahl wird dafür höher. So bleibt
/// jede Stunde gut anklickbar und ihr Text lesbar.
///
/// Läuft am Mac und am iPad (Teilplan 25): die Blockhöhe von 44 pt ist zugleich das Mindest-Tippziel am iPad.
struct DayTimelineView: View {
  let rows: [DayRow]
  let selected: LessonKey?
  let now: TimeOfDay?
  let onSelect: (LessonKey) -> Void

  /// Eckenradius des Glases, wie die Bühne darunter (UI-29.2).
  private static let glassRadius: CGFloat = 20
  /// Innenabstand des Glases.
  private static let inset: CGFloat = 10
  /// Konzentrischer Radius der Blöcke: Außenradius minus Innenabstand (HIG „concentric“).
  private static var blockRadius: CGFloat { glassRadius - inset }
  /// Höhe eines Blocks; am iPad zugleich das Tippziel (≥ 44 pt, HIG).
  private static let blockHeight: CGFloat = 44
  /// Platz über den Blöcken für die Uhrzeit-Marke.
  private static let markerHeight: CGFloat = 20
  /// Lücke zwischen zwei aneinanderstoßenden Blöcken (und zwischen Spuren); am Rand des Strahls keine.
  private static let gap: CGFloat = 3

  @Environment(\.themeStyle) private var style
  @Environment(\.timetableSubjects) private var subjects
  /// Gemessene Breite der Uhrzeit-Marke; hält sie am Rand ganz im Glas, auch bei „10:10 AM“ und großer Schrift.
  @State private var markerWidth: CGFloat = 0

  init(rows: [DayRow], selected: LessonKey?, now: TimeOfDay?, onSelect: @escaping (LessonKey) -> Void) {
    self.rows = rows
    self.selected = selected
    self.now = now
    self.onSelect = onSelect
  }

  var body: some View {
    let timeline = DayTimeline.make(slots: rows.map(\.timelineSlot), now: now)
    // Höhe der Blockfläche: eine Blockhöhe je Spur der Stunde mit den meisten Spuren.
    let stripHeight = Self.stripHeight(lanes: timeline.blocks.map(\.laneCount).max() ?? 1)
    // Swift-Hinweis: `GeometryReader` gibt die tatsächlich verfügbare Breite heraus; daraus werden die Anteile
    // 0…1 aus `DayTimeline` in Punkte umgerechnet. `.offset` verschiebt nur die Zeichnung, nicht das Layout –
    // alle Blöcke liegen deshalb im `ZStack` übereinander bei x = 0 und werden an ihre Stelle geschoben.
    GeometryReader { proxy in
      let width = proxy.size.width
      ZStack(alignment: .topLeading) {
        ForEach(timeline.blocks, id: \.index) { block in
          if rows.indices.contains(block.index) {
            let frame = Self.frame(of: block, width: width)
            blockView(rows[block.index])
              .frame(width: frame.width, height: frame.height)
              .offset(x: frame.minX, y: frame.minY)
          }
        }
        if let fraction = timeline.nowFraction, let now {
          nowLine(at: width * fraction, width: width, now: now, stripHeight: stripHeight)
        }
      }
    }
    .frame(height: Self.markerHeight + stripHeight)
    .padding(Self.inset)
    // Swift-Hinweis: `glassEffect(_:in:)` legt Liquid Glass in der angegebenen Form hinter den Inhalt (wie
    // `SmartboardBar`); `.contain` lässt VoiceOver die Blöcke einzeln ansteuern, unter einem gemeinsamen Namen.
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.glassRadius, style: .continuous))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text("macOverview.timeline.accessibility"))
  }

  // MARK: Blöcke

  /// Rechteck eines Blocks in Punkten. Die Lücke wird je zur Hälfte von beiden Nachbarn abgezogen, am Rand des
  /// Strahls (Anteil 0 bzw. 1) nicht – so enden erster und letzter Block bündig. Jede Spur ist eine volle
  /// Blockhöhe hoch; Spuren liegen mit einer Lücke untereinander.
  private static func frame(of block: DayTimeline.Block, width: CGFloat) -> CGRect {
    let leading: CGFloat = block.start > 0 ? gap / 2 : 0
    let trailing: CGFloat = block.end < 1 ? gap / 2 : 0
    let x = width * block.start + leading
    let w = max(width * (block.end - block.start) - leading - trailing, 0)
    let y = markerHeight + CGFloat(block.lane) * (blockHeight + gap)
    return CGRect(x: x, y: y, width: w, height: blockHeight)
  }

  /// Höhe der Blockfläche für `lanes` Spuren: je Spur eine Blockhöhe, dazwischen die Lücke.
  private static func stripHeight(lanes: Int) -> CGFloat {
    let count = CGFloat(max(lanes, 1))
    return blockHeight * count + gap * (count - 1)
  }

  @ViewBuilder private func blockView(_ row: DayRow) -> some View {
    switch row {
    case .lesson(let lessonRow):
      lessonBlock(lessonRow)
    case .noLesson(let period, let time):
      freeBlock(period: period, time: time)
    }
  }

  private func lessonBlock(_ row: LessonRow) -> some View {
    let lesson = row.lesson
    let isSelected = lesson.key == selected
    let isCancelled = lesson.isCancelled
    let shape = RoundedRectangle(cornerRadius: Self.blockRadius, style: .continuous)
    return Button {
      onSelect(lesson.key)
    } label: {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 3) {
          // Ausfall nicht nur über Deckkraft und Durchstreichen: dazu das Symbol der Aussage „fällt aus“ (UI-11),
          // Signalfarbe nur im Symbol. VoiceOver sagt es über `lessonAccessibilityLabel`.
          if isCancelled {
            Image(systemName: LessonStatement.cancellation.symbolName)
              .foregroundStyle(isSelected ? style.background : style.cancellationSymbol)
              .accessibilityHidden(true)
          }
          Text(verbatim: lesson.key.schoolClass.normalized)
            .strikethrough(isCancelled)
        }
        .scaledFont(.listMeta, weight: .semibold)
        Text(verbatim: lesson.key.subject.display)
          .scaledFont(.listMeta)
          .strikethrough(isCancelled)
      }
      .lineLimit(1)
      // Swift-Hinweis: `minimumScaleFactor` lässt den Text in schmalen Blöcken etwas schrumpfen, statt ihn
      // sofort mit „…“ abzuschneiden.
      .minimumScaleFactor(0.8)
      // Auf dem Akzent steht die Schrift im Grundton (wie `CapsuleActionButtonStyle`), sonst in Textfarbe.
      .foregroundStyle(isSelected ? style.background : style.text)
      .padding(.leading, 12)
      .padding(.trailing, 6)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      // Streifen in der Fachfarbe wie im Wochenraster (UI-43); auf dem Akzent im Grundton, damit er sich abhebt.
      .overlay(alignment: .leading) {
        Capsule()
          .fill(isSelected ? style.background : SubjectTint.color(for: lesson.key.subject, among: subjects))
          .frame(width: 3)
          .padding(.vertical, 9)
          .padding(.leading, 5)
          .accessibilityHidden(true)
      }
      .background(shape.fill(isSelected ? style.accent : style.selection))
      .opacity(isCancelled && !isSelected ? 0.6 : 1)
      .contentShape(shape)
    }
    // Swift-Hinweis: `.plain` nimmt dem Knopf den Mac-Standardrahmen; die Fläche zeichnet der Block selbst.
    .buttonStyle(.plain)
    .accessibilityLabel(lessonAccessibilityLabel(lesson))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    // UI-Rauchtest: unterscheidet den Block von der gleich beschrifteten Zeile der (eingeklappten) Liste.
    .accessibilityIdentifier("timeline.lesson")
  }

  private func freeBlock(period: Int, time: ClosedRange<TimeOfDay>?) -> some View {
    let shape = RoundedRectangle(cornerRadius: Self.blockRadius, style: .continuous)
    return Text("macOverview.timeline.free")
      .scaledFont(.listMeta)
      .foregroundStyle(style.text)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(HatchPattern().stroke(style.hairline, lineWidth: 1).clipShape(shape))
      .overlay(shape.strokeBorder(style.hairline))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(freeAccessibilityLabel(period: period, time: time))
  }

  // MARK: Jetzt-Linie

  /// Gelbe Linie über die Blockhöhe mit der Uhrzeit als Kapsel darüber (UI-29.2; Gelb nur für „jetzt“).
  private func nowLine(at x: CGFloat, width: CGFloat, now: TimeOfDay, stripHeight: CGFloat) -> some View {
    // Die Marke bleibt ganz im Glas, auch wenn die Linie am Rand steht: eingeklemmt um ihre halbe gemessene Breite.
    let half = markerWidth / 2
    let markerX = min(max(x, half), max(width - half, half))
    let timeText = LessonTimeFormat.time(now, on: day)
    return ZStack(alignment: .topLeading) {
      Rectangle()
        .fill(SignalCapsule.fill)
        .frame(width: 2, height: stripHeight + 4)
        .position(x: x, y: Self.markerHeight + stripHeight / 2)
      Text(verbatim: timeText)
        .scaledFont(.listMeta, weight: .medium, tabular: true)
        .foregroundStyle(SignalCapsule.word)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(SignalCapsule.fill))
        // Swift-Hinweis: `onGeometryChange` meldet die Breite der Marke, sobald sie sich ändert (andere Uhrzeit,
        // Schriftgröße); gemessen wird vor `.position`, das die Ansicht sonst auf die volle Fläche aufzieht.
        .onGeometryChange(for: CGFloat.self) { proxy in
          proxy.size.width
        } action: { newWidth in
          markerWidth = newWidth
        }
        .position(x: markerX, y: Self.markerHeight / 2 - 1)
    }
    // Die Linie fängt keine Klicks ab; die Blöcke darunter bleiben bedienbar.
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("macOverview.timeline.now.accessibility \(timeText)"))
  }

  // MARK: Hilfen

  /// Kalendertag für die Uhrzeitformate: der Tag der ersten Stunde, sonst heute.
  private var day: CalendarDay {
    for row in rows {
      if case .lesson(let lessonRow) = row { return lessonRow.lesson.key.date }
    }
    return CalendarDay(Date(), calendar: .current)
  }

  private func lessonAccessibilityLabel(_ lesson: Lesson) -> Text {
    let title = "\(lesson.key.schoolClass.normalized) · \(lesson.key.subject.display)"
    var parts = [title, String(localized: "dayView.period \(lesson.period)")]
    if let time = lesson.time { parts.append(LessonTimeFormat.accessibilityRange(time, on: day)) }
    if lesson.isCancelled { parts.append(String(localized: "macOverview.timeline.cancelled.accessibility")) }
    return Text(verbatim: parts.joined(separator: ", "))
  }

  private func freeAccessibilityLabel(period: Int, time: ClosedRange<TimeOfDay>?) -> Text {
    var parts = [String(localized: "dayView.statement.noLesson"), String(localized: "dayView.period \(period)")]
    if let time { parts.append(LessonTimeFormat.accessibilityRange(time, on: day)) }
    return Text(verbatim: parts.joined(separator: ", "))
  }
}

extension DayRow {
  /// Zeitspanne der Zeile für den Zeitstrahl; `nil` ohne Glockenzeit.
  fileprivate var timelineSlot: ClosedRange<TimeOfDay>? {
    switch self {
    case .lesson(let row): row.lesson.time
    case .noLesson(_, let time): time
    }
  }
}

/// Schraffur für Freistunden: parallele Diagonalen im Abstand `spacing`, über das ganze Rechteck.
private struct HatchPattern: Shape {
  var spacing: CGFloat = 6

  func path(in rect: CGRect) -> Path {
    var path = Path()
    // Linien von links unten nach rechts oben; Start links außerhalb, damit auch die Ecken gefüllt sind.
    var x = rect.minX - rect.height
    while x < rect.maxX {
      path.move(to: CGPoint(x: x, y: rect.maxY))
      path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
      x += spacing
    }
    return path
  }
}
