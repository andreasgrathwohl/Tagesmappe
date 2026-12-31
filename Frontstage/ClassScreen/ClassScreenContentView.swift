import FrontstageCore
import SwiftUI

/// Inhalt des Klassenbildschirms (FR-11, FR-11.1, FR-11.7). Reine Darstellung: bekommt nur die
/// fertige `ClassScreenDisplay` und die Uhrzeit, nie Stundenlisten oder Zuordnungen.
///
/// Alle Maße wachsen mit dem Bildschirm (UI-50, `ClassScreenMetrics`): Auf einem Beamer mit 1920 × 1080 Punkten sind
/// feste Systemgrößen kaum lesbar, während die Vorschau am iPad sie doppelt so groß zeigt. Farben bleiben Systemfarben.
struct ClassScreenContentView: View {
  let display: ClassScreenDisplay
  let now: Date
  /// Unten rechts steht die große Restzeit (`PhaseTimerOverlay`): Die Zeilen unter dem Kopf bleiben links davon.
  let showsTimer: Bool

  init(display: ClassScreenDisplay, now: Date, showsTimer: Bool = false) {
    self.display = display
    self.now = now
    self.showsTimer = showsTimer
  }

  var body: some View {
    GeometryReader { proxy in
      let unit = CGFloat(ClassScreenMetrics.unit(width: proxy.size.width, height: proxy.size.height))
      lines(unit: unit)
        .padding(40 * unit)
        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
    }
    .background(SystemBackground.color)
  }

  private func lines(unit: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 16 * unit) {
      if display.kind == .upcoming {
        Text("classScreen.upcoming").font(font(36, unit))
      }
      header(unit: unit)
      VStack(alignment: .leading, spacing: 14 * unit) {
        details(unit: unit)
        workModeLabel(unit: unit)
      }
      .frame(maxWidth: showsTimer ? 420 * unit : nil, alignment: .leading)
      Spacer(minLength: 0)
      clock(unit: unit)
    }
    // Swift-Hinweis: Passt ein langer Text nicht, verkleinert `minimumScaleFactor` ihn, statt ihn abzuschneiden.
    .minimumScaleFactor(0.5)
  }

  /// Zeilen je Phase; Kopf, Arbeitsform und Uhr stehen immer an derselben Stelle.
  @ViewBuilder private func details(unit: CGFloat) -> some View {
    switch display.kind {
    case .upcoming:
      toPrepareLine(unit: unit)
    case .inLesson:
      untilLine(unit: unit)
      topicLine(unit: unit)
      toPrepareLine(unit: unit)
    case .finalMinutes:
      untilLine(unit: unit)
      if let homework = display.homework {
        Text("classScreen.homework \(homework)")
          .font(font(44, unit, weight: .bold))
          .lineLimit(3)
      } else {
        topicLine(unit: unit)
        toPrepareLine(unit: unit)
      }
    case .clockOnly:
      EmptyView()
    }
  }

  private func font(_ size: CGFloat, _ unit: CGFloat, weight: Font.Weight = .regular) -> Font {
    .system(size: size * unit, weight: weight, design: .rounded)
  }

  /// Klasse und Fach; fehlt eines, entsteht keine leere Lücke.
  @ViewBuilder private func header(unit: CGFloat) -> some View {
    let parts = [display.schoolClass, display.subject].compactMap { $0 }
    if !parts.isEmpty {
      Text(verbatim: parts.joined(separator: " · "))
        .font(font(64, unit, weight: .bold))
        .lineLimit(1)
    }
  }

  @ViewBuilder private func untilLine(unit: CGFloat) -> some View {
    if let end = display.endTime {
      // Systemformat statt fester 24-Stunden-Schreibweise (UI-15), wie die Uhr daneben.
      let text = LessonTimeFormat.time(end, on: CalendarDay(now, calendar: .current))
      Text("classScreen.until \(text)").font(font(34, unit)).lineLimit(1)
    }
  }

  @ViewBuilder private func topicLine(unit: CGFloat) -> some View {
    if let topic = display.topic {
      Text(verbatim: topic).font(font(40, unit, weight: .semibold)).lineLimit(2)
    }
  }

  @ViewBuilder private func toPrepareLine(unit: CGFloat) -> some View {
    if let toPrepare = display.toPrepare {
      Text("classScreen.toPrepare \(toPrepare)").font(font(32, unit)).lineLimit(2)
    }
  }

  /// Symbol und Wort der Arbeitsform (FR-11.3), auch vor und nach dem Unterricht.
  @ViewBuilder private func workModeLabel(unit: CGFloat) -> some View {
    if let mode = display.workMode {
      Label(mode.titleKey, systemImage: mode.symbolName)
        .font(font(46, unit, weight: .semibold))
        .lineLimit(1)
        .padding(.top, 6 * unit)
    }
  }

  /// Uhrzeit ist immer sichtbar (AK-24); Datum nur ohne laufende Stunde groß dabei.
  private func clock(unit: CGFloat) -> some View {
    let isLarge = display.kind == .clockOnly && !showsTimer
    return VStack(alignment: .leading, spacing: 4 * unit) {
      Text(now.formatted(date: .omitted, time: .shortened))
        .font(font(isLarge ? 120 : 44, unit, weight: .semibold))
        .monospacedDigit()
      if display.kind == .clockOnly {
        Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(font(34, unit))
      }
    }
    .lineLimit(1)
  }
}

/// Beschriftung und Symbol der Arbeitsform, gemeinsam für Klassenbildschirm und Bedienung.
extension WorkMode {
  var titleKey: LocalizedStringKey {
    switch self {
    case .individual: "workMode.individual"
    case .pairs: "workMode.pairs"
    case .groups: "workMode.groups"
    }
  }

  var symbolName: String {
    switch self {
    case .individual: "person"
    case .pairs: "person.2"
    case .groups: "person.3"
    }
  }
}
