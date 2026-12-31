#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Ruhiger Kasten der Regieansicht (UI-49): deckend wie die Bühne, Radius 24, feine Linie, ohne Schatten.
  struct ControlPanel<Content: View>: View {
    static var radius: CGFloat { 24 }

    private let content: Content
    @Environment(\.themeStyle) private var style

    init(@ViewBuilder content: () -> Content) {
      self.content = content()
    }

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
      VStack(alignment: .leading, spacing: 12) { content }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DayViewLayout.tilePadding)
        .background(shape.fill(style.background).overlay(shape.strokeBorder(style.hairline)))
    }
  }

  /// Überschrift eines Kastens; Rang über Gewicht und Größe, kein Grau (UI-6, UI-28.2).
  struct PanelHeading: View {
    let title: LocalizedStringKey
    @Environment(\.themeStyle) private var style

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
      Text(title)
        .scaledFont(.action, weight: .semibold)
        .foregroundStyle(style.text)
        .accessibilityAddTraits(.isHeader)
    }
  }

  /// Große Taste der Regieansicht (UI-49): mindestens 60 pt hoch, füllt ihre Breite.
  struct PanelButtonStyle: ButtonStyle {
    enum Role {
      /// Getönt, Beschriftung im Akzent.
      case normal
      /// Deckend im Akzent, für die eine Hauptaktion eines Kastens.
      case prominent
      /// Deckend in Textfarbe: gewählt (UI-8, wie in der Smartboard-Leiste).
      case selected
    }

    var role: Role = .normal

    func makeBody(configuration: Configuration) -> some View {
      PanelButtonBody(configuration: configuration, role: role)
    }

    private struct PanelButtonBody: View {
      let configuration: ButtonStyleConfiguration
      let role: Role
      @Environment(\.themeStyle) private var style
      @Environment(\.isEnabled) private var isEnabled

      var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        configuration.label
          .scaledFont(.action, weight: .semibold)
          .multilineTextAlignment(.center)
          .foregroundStyle(role == .normal ? style.accent : style.background)
          .padding(.horizontal, 6)
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, minHeight: 60)
          .background(shape.fill(fill))
          .contentShape(shape)
          .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
      }

      private var fill: Color {
        switch role {
        case .normal: style.accentTint
        case .prominent: style.accent
        case .selected: style.text
        }
      }
    }
  }

  /// Symbol über kurzem Wort, für die großen Tasten.
  struct StackedLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    init(_ title: LocalizedStringKey, systemImage: String) {
      self.title = title
      self.systemImage = systemImage
    }

    var body: some View {
      VStack(spacing: 4) {
        Image(systemName: systemImage)
          .font(.title3.weight(.semibold))
          .accessibilityHidden(true)
        // Lange Wörter („Gruppenarbeit“) werden etwas kleiner statt mitten im Wort umzubrechen.
        Text(title).lineLimit(1).minimumScaleFactor(0.7)
      }
    }
  }

  /// Timer und Arbeitsform als große Kästen (UI-49, FR-11.2, FR-11.3), neben- oder untereinander.
  ///
  /// Meldet wie `ClassroomControls` jede Minute die laufende Stunde, weil der Klassenbildschirm nur läuft, solange der
  /// Zweitbildschirm ihn zeigt. Ohne Kauf stehen hier zwei kleine Zeilen mit Schloss, die zum Angebot führen (FR-13).
  struct ClassroomPanels: View {
    let axis: Axis

    @Environment(Unlock.self) private var unlock
    @Environment(LessonSessionState.self) private var session
    @Environment(DataStore.self) private var store: DataStore?
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showOffer = false
    /// Große Restzeit, wächst mit der Schriftgröße des Systems.
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize: CGFloat = 64

    /// Schnellstart in Minuten: die üblichen Arbeitsphasen, ein Tipp genügt.
    private static let presets = [5, 10, 15, 20]
    private static let minuteRange = 1...60

    init(axis: Axis) { self.axis = axis }

    var body: some View {
      TimelineView(.everyMinute) { context in
        Group {
          if unlock.isUnlocked {
            stack {
              timerPanel
              workModePanel
            }
          } else {
            lockedPanel
          }
        }
        .onChange(of: runningKey(at: context.date), initial: true) { _, key in
          session.lessonDidChange(to: key)
        }
      }
    }

    private var stack: AnyLayout {
      axis == .horizontal
        ? AnyLayout(HStackLayout(alignment: .top, spacing: DayViewLayout.tileSpacing))
        : AnyLayout(VStackLayout(alignment: .leading, spacing: DayViewLayout.tileSpacing))
    }

    private func runningKey(at date: Date) -> LessonKey? {
      store.flatMap { RunningLesson.key(in: $0, at: date) }
    }

    /// Ohne Kauf klein und ruhig (UI-51.5): je Funktion eine Zeile mit Schloss; beide öffnen das Angebot.
    private var lockedPanel: some View {
      stack {
        lockedRow("timer.title")
        lockedRow("workMode.title")
      }
      .sheet(isPresented: $showOffer) { PurchaseOfferView() }
    }

    private func lockedRow(_ title: LocalizedStringKey) -> some View {
      let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
      return Button { showOffer = true } label: {
        HStack(spacing: 8) {
          Image(systemName: "lock.fill").font(.footnote).accessibilityHidden(true)
          Text(title)
          Spacer(minLength: 0)
        }
        .scaledFont(.detailMeta)
        .foregroundStyle(style.text)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay(shape.strokeBorder(style.hairline))
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(title))
      .accessibilityValue(Text("controls.notUnlocked"))
    }

    // MARK: Timer

    private var timerPanel: some View {
      ControlPanel {
        HStack {
          PanelHeading("timer.title")
          Spacer(minLength: 0)
          HelpButton(topic: .classScreen)
        }
        switch session.timer.state {
        case .idle: idleTimer
        case .running, .paused: activeTimer
        }
      }
    }

    /// Tasten nebeneinander; bei sehr großer Schrift untereinander.
    private var buttonRow: AnyLayout {
      typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(spacing: DayViewLayout.tileSpacing))
        : AnyLayout(HStackLayout(spacing: DayViewLayout.tileSpacing))
    }

    @ViewBuilder private var idleTimer: some View {
      buttonRow {
        ForEach(Self.presets, id: \.self) { minutes in
          Button { start(minutes) } label: {
            VStack(spacing: 0) {
              Text(verbatim: "\(minutes)").scaledFont(.materialName, weight: .semibold, tabular: true)
              Text("timer.minutesUnit")
            }
          }
          .buttonStyle(PanelButtonStyle())
          .accessibilityLabel(Text("timer.startMinutes \(minutes)"))
        }
      }
      buttonRow {
        Button { changeMinutes(by: -1) } label: { Image(systemName: "minus").font(.title3.weight(.semibold)) }
          .buttonStyle(PanelButtonStyle())
          .disabled(session.timerMinutes <= Self.minuteRange.lowerBound)
          .buttonRepeatBehavior(.enabled)
          .accessibilityLabel(Text("timer.lessMinutes"))
          .accessibilityValue(Text("timer.minutes \(session.timerMinutes)"))
        Text("timer.minutesShort \(session.timerMinutes)")
          .scaledFont(.materialName, weight: .semibold, tabular: true)
          .foregroundStyle(style.text)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .frame(maxWidth: .infinity)
          .accessibilityLabel(Text("timer.minutes \(session.timerMinutes)"))
        Button { changeMinutes(by: 1) } label: { Image(systemName: "plus").font(.title3.weight(.semibold)) }
          .buttonStyle(PanelButtonStyle())
          .disabled(session.timerMinutes >= Self.minuteRange.upperBound)
          // Swift-Hinweis: `buttonRepeatBehavior(.enabled)` zählt beim Gedrückthalten weiter.
          .buttonRepeatBehavior(.enabled)
          .accessibilityLabel(Text("timer.moreMinutes"))
          .accessibilityValue(Text("timer.minutes \(session.timerMinutes)"))
        Button { start(session.timerMinutes) } label: {
          Text("timer.start").lineLimit(1).minimumScaleFactor(0.7)
        }
        .buttonStyle(PanelButtonStyle(role: .prominent))
      }
    }

    /// Eigene Sekundentaktung nur hier; die Restzeit rechnet aus dem Endzeitpunkt, nicht aus Ticks.
    private var activeTimer: some View {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let isExpired = session.timer.isExpired(at: context.date)
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: PhaseTimer.format(session.timer.remaining(at: context.date) ?? 0))
              .font(.system(size: digitSize, weight: .bold, design: .rounded))
              .monospacedDigit()
              .contentTransition(.identity)
              .lineLimit(1)
              .minimumScaleFactor(0.5)
            if isExpired {
              Text("timer.expired").scaledFont(.materialName, weight: .semibold)
            }
          }
          .foregroundStyle(style.text)
          .accessibilityElement(children: .combine)
          buttonRow {
            if !isExpired { pauseButton }
            Button { session.extendTimer(minutes: 1, now: .now) } label: {
              StackedLabel("timer.addMinute", systemImage: "goforward.60")
            }
            .buttonStyle(PanelButtonStyle())
            Button { session.stopTimer() } label: { StackedLabel("timer.stop", systemImage: "stop.fill") }
              .buttonStyle(PanelButtonStyle())
          }
        }
      }
    }

    @ViewBuilder private var pauseButton: some View {
      if case .paused = session.timer.state {
        Button { session.resumeTimer(now: .now) } label: { StackedLabel("timer.resume", systemImage: "play.fill") }
          .buttonStyle(PanelButtonStyle(role: .prominent))
      } else {
        Button { session.pauseTimer(now: .now) } label: { StackedLabel("timer.pause", systemImage: "pause.fill") }
          .buttonStyle(PanelButtonStyle())
      }
    }

    private func start(_ minutes: Int) {
      session.timerMinutes = minutes
      session.startTimer(minutes: minutes, now: .now)
    }

    private func changeMinutes(by step: Int) {
      let minutes = session.timerMinutes + step
      if Self.minuteRange.contains(minutes) { session.timerMinutes = minutes }
    }

    // MARK: Arbeitsform

    /// Drei Umschaltknöpfe; ein zweiter Tipp nimmt die Wahl zurück.
    private var workModePanel: some View {
      ControlPanel {
        PanelHeading("workMode.title")
        buttonRow {
          ForEach(WorkMode.allCases, id: \.self) { mode in
            let isSelected = session.workMode == mode
            Button {
              session.selectWorkMode(isSelected ? nil : mode, for: runningKey(at: .now))
            } label: {
              StackedLabel(mode.titleKey, systemImage: mode.symbolName)
            }
            .buttonStyle(PanelButtonStyle(role: isSelected ? .selected : .normal))
            .accessibilityAddTraits(isSelected ? [.isSelected, .isToggle] : .isToggle)
          }
        }
      }
    }
  }
#endif
