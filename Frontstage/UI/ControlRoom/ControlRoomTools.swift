#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Taste der unteren Zeile (UI-52): Akzent auf getönter Fläche, gewählt umgekehrt.
  struct ToolRowButtonStyle: ButtonStyle {
    var isSelected = false
    /// Engere Form für schmale Fenster.
    var isCompact = false
    /// Füllt die angebotene Breite.
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
      ToolRowButtonBody(
        configuration: configuration, isSelected: isSelected, isCompact: isCompact, fillsWidth: fillsWidth)
    }

    private struct ToolRowButtonBody: View {
      let configuration: ButtonStyleConfiguration
      let isSelected: Bool
      let isCompact: Bool
      let fillsWidth: Bool
      @Environment(\.themeStyle) private var style
      @Environment(\.isEnabled) private var isEnabled

      var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        configuration.label
          .scaledFont(isCompact ? .action : .materialName)
          .lineLimit(1)
          .foregroundStyle(isSelected ? style.background : style.accent)
          .padding(.horizontal, isCompact ? 12 : 20)
          .frame(minWidth: 56, maxWidth: fillsWidth ? .infinity : nil, minHeight: 64)
          .background(shape.fill(isSelected ? style.accent : style.accentTint))
          .contentShape(shape)
          .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
      }
    }
  }

  // MARK: Beim Unterrichten

  /// Zweite Zeile, solange nicht geschrieben wird: Timer, Sitzplan, Arbeitsform. Ohne Kauf tragen Timer und Arbeitsform
  /// je ein Schloss und öffnen das Angebot (FR-13); der Sitzplan bleibt frei.
  struct TeachingTools: View {
    let isLocked: Bool
    /// Zwei Zeilen untereinander (Hochformat).
    let isStacked: Bool
    /// Die Klasse hat eine Klassenliste (FR-22.5).
    let hasSeatingPlan: Bool
    let isSeatingPlanShown: Bool
    let onSeatingPlan: () -> Void
    let onOffer: () -> Void

    @Environment(LessonSessionState.self) private var session
    @Environment(DataStore.self) private var store: DataStore?

    var body: some View {
      if isLocked {
        HStack(spacing: 12) {
          LockedRow("timer.title", action: onOffer)
          LockedRow("workMode.title", action: onOffer)
          Spacer(minLength: 0)
          seatingButton(isCompact: false)
        }
      } else if isStacked {
        VStack(spacing: 12) {
          HStack(spacing: 10) {
            TimerRow(isCompact: false)
            Spacer(minLength: 0)
            seatingButton(isCompact: false)
          }
          HStack(spacing: 10) { workModeButtons(isCompact: false, fillsWidth: true) }
        }
      } else {
        // Swift-Hinweis: `ViewThatFits` nimmt die erste Form, die in die Breite passt; die letzte lässt sich schieben.
        ViewThatFits(in: .horizontal) {
          row(isCompact: false)
          row(isCompact: true)
          ScrollView(.horizontal) { row(isCompact: true) }.scrollIndicators(.hidden)
        }
      }
    }

    private func row(isCompact: Bool) -> some View {
      HStack(spacing: 10) {
        TimerRow(isCompact: isCompact)
        Spacer(minLength: 10)
        seatingButton(isCompact: isCompact)
        Spacer(minLength: 10)
        workModeButtons(isCompact: isCompact, fillsWidth: false)
      }
    }

    @ViewBuilder private func seatingButton(isCompact: Bool) -> some View {
      if hasSeatingPlan {
        Button("seating.sheet.open", action: onSeatingPlan)
          .buttonStyle(ToolRowButtonStyle(isSelected: isSeatingPlanShown, isCompact: isCompact))
          .accessibilityAddTraits(isSeatingPlanShown ? .isSelected : [])
      }
    }

    /// Drei Umschalttasten; ein zweiter Tipp nimmt die Wahl zurück.
    private func workModeButtons(isCompact: Bool, fillsWidth: Bool) -> some View {
      ForEach(WorkMode.allCases, id: \.self) { mode in
        let isSelected = session.workMode == mode
        Button(mode.titleKey) {
          let key = store.flatMap { RunningLesson.key(in: $0, at: .now) }
          session.selectWorkMode(isSelected ? nil : mode, for: key)
        }
        .buttonStyle(ToolRowButtonStyle(isSelected: isSelected, isCompact: isCompact, fillsWidth: fillsWidth))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isToggle] : .isToggle)
      }
    }
  }

  /// Kleine Zeile mit Schloss für nicht Freigeschaltetes.
  private struct LockedRow: View {
    let title: LocalizedStringKey
    let action: () -> Void
    @Environment(\.themeStyle) private var style

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
      self.title = title
      self.action = action
    }

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
      Button(action: action) {
        HStack(spacing: 12) {
          Image(systemName: "lock.fill").font(.footnote).accessibilityHidden(true)
          Text(title)
        }
        .scaledFont(.listTitle)
        .foregroundStyle(style.text)
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .overlay(shape.strokeBorder(style.hairline, lineWidth: 1.5))
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(title))
      .accessibilityValue(Text("controls.notUnlocked"))
    }
  }

  // MARK: Timer

  /// Übliche Arbeitsphasen in Minuten, ein Tipp genügt.
  private let timerPresets = [5, 10, 15, 20]
  private let timerRange = 1...60

  extension LessonSessionState {
    fileprivate func startFromControlRoom(_ minutes: Int) {
      timerMinutes = minutes
      startTimer(minutes: minutes, now: .now)
    }
  }

  /// Timer in einer Zeile (FR-11.2): vier Zeiten; läuft er, die Restzeit groß mit „+1 Min.“ und „Beenden“. Die Taste
  /// vorn öffnet andere Zeiten bzw. hält an.
  private struct TimerRow: View {
    let isCompact: Bool
    @Environment(LessonSessionState.self) private var session
    @State private var showsOtherMinutes = false

    var body: some View {
      HStack(spacing: 10) {
        if session.timer.state == .idle {
          Button { showsOtherMinutes = true } label: { Image(systemName: "timer") }
            .buttonStyle(ToolRowButtonStyle(isCompact: isCompact))
            .accessibilityLabel(Text("timer.otherMinutes"))
            .popover(isPresented: $showsOtherMinutes) {
              OtherMinutes { minutes in
                showsOtherMinutes = false
                session.startFromControlRoom(minutes)
              }
              .padding(18)
            }
          ForEach(timerPresets, id: \.self) { minutes in
            Button { session.startFromControlRoom(minutes) } label: { Text("timer.minutesShort \(minutes)") }
              .buttonStyle(ToolRowButtonStyle(isCompact: isCompact))
              .accessibilityLabel(Text("timer.startMinutes \(minutes)"))
          }
        } else {
          PauseButton(isCompact: isCompact)
          RemainingTime(size: isCompact ? 34 : 46)
          Button("timer.addMinute") { session.extendTimer(minutes: 1, now: .now) }
            .buttonStyle(ToolRowButtonStyle(isCompact: isCompact))
          Button("timer.stop") { session.stopTimer() }
            .buttonStyle(ToolRowButtonStyle(isCompact: isCompact))
        }
      }
    }
  }

  /// Anhalten und Weiter; nach dem Ablauf ohne Wirkung und deshalb gesperrt.
  private struct PauseButton: View {
    let isCompact: Bool
    @Environment(LessonSessionState.self) private var session

    var body: some View {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        if case .paused = session.timer.state {
          Button { session.resumeTimer(now: .now) } label: { Image(systemName: "play.fill") }
            .buttonStyle(ToolRowButtonStyle(isSelected: true, isCompact: isCompact))
            .accessibilityLabel(Text("timer.resume"))
        } else {
          Button { session.pauseTimer(now: .now) } label: { Image(systemName: "pause.fill") }
            .buttonStyle(ToolRowButtonStyle(isCompact: isCompact))
            .disabled(session.timer.isExpired(at: context.date))
            .accessibilityLabel(Text("timer.pause"))
        }
      }
    }
  }

  /// Große Restzeit. Sekundentakt nur hier; sie rechnet aus dem Endzeitpunkt, nicht aus Ticks. Die Mindestbreite hält die
  /// Tasten daneben ruhig, wenn eine Stelle wegfällt.
  private struct RemainingTime: View {
    let size: CGFloat
    @Environment(LessonSessionState.self) private var session
    @Environment(\.themeStyle) private var style

    var body: some View {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let isExpired = session.timer.isExpired(at: context.date)
        Group {
          if isExpired {
            Text("timer.expired").font(.system(size: size * 0.5, weight: .semibold, design: .rounded))
          } else {
            Text(verbatim: PhaseTimer.format(session.timer.remaining(at: context.date) ?? 0))
              .font(.system(size: size, weight: .bold, design: .rounded))
              .monospacedDigit()
          }
        }
        .contentTransition(.identity)
        .lineLimit(1)
        .fixedSize()
        .frame(minWidth: size * 2.8)
        .foregroundStyle(style.text)
      }
    }
  }

  /// Andere Zeit als die vier Tasten: Minuten zählen und starten.
  private struct OtherMinutes: View {
    let onStart: (Int) -> Void
    @Environment(LessonSessionState.self) private var session
    @Environment(\.themeStyle) private var style

    init(onStart: @escaping (Int) -> Void) { self.onStart = onStart }

    var body: some View {
      VStack(spacing: 14) {
        HStack(spacing: 10) {
          // Swift-Hinweis: `buttonRepeatBehavior(.enabled)` zählt beim Gedrückthalten weiter.
          Button { change(by: -1) } label: { Image(systemName: "minus") }
            .buttonStyle(ToolRowButtonStyle())
            .buttonRepeatBehavior(.enabled)
            .disabled(session.timerMinutes <= timerRange.lowerBound)
            .accessibilityLabel(Text("timer.lessMinutes"))
          Text("timer.minutesShort \(session.timerMinutes)")
            .scaledFont(.materialName, weight: .semibold, tabular: true)
            .foregroundStyle(style.text)
            .frame(minWidth: 96)
            .accessibilityLabel(Text("timer.minutes \(session.timerMinutes)"))
          Button { change(by: 1) } label: { Image(systemName: "plus") }
            .buttonStyle(ToolRowButtonStyle())
            .buttonRepeatBehavior(.enabled)
            .disabled(session.timerMinutes >= timerRange.upperBound)
            .accessibilityLabel(Text("timer.moreMinutes"))
        }
        Button("timer.start") { onStart(session.timerMinutes) }
          .buttonStyle(ToolRowButtonStyle(isSelected: true, fillsWidth: true))
      }
    }

    private func change(by step: Int) {
      let minutes = session.timerMinutes + step
      if timerRange.contains(minutes) { session.timerMinutes = minutes }
    }
  }

  // MARK: Beim Schreiben

  /// Zweite Zeile, solange Tafel oder Material offen ist: links, was zur Seite gehört, in der Mitte die Stifte, rechts der
  /// Timer als eine Taste.
  struct WritingTools<Leading: View>: View {
    private let metrics: ControlRoomMetrics
    private let showsPens: Bool
    private let leading: Leading

    init(metrics: ControlRoomMetrics, showsPens: Bool, @ViewBuilder leading: () -> Leading) {
      self.metrics = metrics
      self.showsPens = showsPens
      self.leading = leading()
    }

    var body: some View {
      if metrics.stacksTools {
        VStack(spacing: 12) {
          HStack(spacing: 10) {
            leading
            Spacer(minLength: 0)
            TimerPopoverButton()
          }
          if showsPens { PenToolsBar() }
        }
      } else {
        ViewThatFits(in: .horizontal) {
          CenteredRow {
            HStack(spacing: 10) { leading }
            if showsPens { PenToolsBar().fixedSize() }
            TimerPopoverButton()
          }
          ScrollView(.horizontal) {
            HStack(spacing: 10) {
              leading
              if showsPens { PenToolsBar().fixedSize() }
              TimerPopoverButton()
            }
          }
          .scrollIndicators(.hidden)
        }
      }
    }
  }

  /// Links, Mitte, rechts: Die Mitte steht in der Mitte der Zeile und weicht nur aus, wenn eine Seite sie sonst verdeckte.
  ///
  /// Swift-Hinweis: Ein eigenes `Layout` misst seine Unteransichten und setzt sie selbst; `HStack` mit `Spacer` stünde
  /// bei ungleich breiten Seiten schief.
  private struct CenteredRow: Layout {
    private static let spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
      let needed = sizes.reduce(0) { $0 + $1.width } + Self.spacing * CGFloat(max(0, sizes.count - 1))
      return CGSize(width: max(needed, proposal.width ?? needed), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
      guard let first = subviews.first, let last = subviews.last, subviews.count > 1 else { return }
      let leadingWidth = first.sizeThatFits(.unspecified).width
      let trailingWidth = last.sizeThatFits(.unspecified).width
      first.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
      last.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
      guard subviews.count == 3 else { return }
      let width = subviews[1].sizeThatFits(.unspecified).width
      let lowest = bounds.minX + leadingWidth + Self.spacing
      let highest = bounds.maxX - trailingWidth - Self.spacing - width
      let x = max(lowest, min(highest, bounds.midX - width / 2))
      subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
    }
  }

  /// „Timer“ bzw. die Restzeit; öffnet die Zeiten in einem Popover. Ohne Kauf mit Schloss, führt dann zum Angebot.
  private struct TimerPopoverButton: View {
    @Environment(LessonSessionState.self) private var session
    @Environment(Unlock.self) private var unlock
    @State private var showsTimer = false
    @State private var showsOffer = false

    var body: some View {
      Button {
        SecondScreenState.shared.pauseCoveredPlayer()
        if unlock.isUnlocked { showsTimer = true } else { showsOffer = true }
      } label: {
        if !unlock.isUnlocked {
          Label("timer.title", systemImage: "lock.fill")
        } else if session.timer.state == .idle {
          Text("timer.title")
        } else {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: PhaseTimer.format(session.timer.remaining(at: context.date) ?? 0))
              .monospacedDigit()
              .contentTransition(.identity)
          }
        }
      }
      .buttonStyle(ToolRowButtonStyle())
      .accessibilityLabel(Text("timer.title"))
      .popover(isPresented: $showsTimer) { TimerPopover { showsTimer = false } }
      .sheet(isPresented: $showsOffer) { PurchaseOfferSheet() }
    }
  }

  private struct TimerPopover: View {
    let onStarted: () -> Void
    @Environment(LessonSessionState.self) private var session
    @Environment(\.themeStyle) private var style

    init(onStarted: @escaping () -> Void) { self.onStarted = onStarted }

    var body: some View {
      VStack(alignment: .leading, spacing: 14) {
        Text("timer.title")
          .scaledFont(.materialName, weight: .semibold)
          .foregroundStyle(style.text)
          .accessibilityAddTraits(.isHeader)
        if session.timer.state == .idle {
          Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach([Array(timerPresets.prefix(2)), Array(timerPresets.suffix(2))], id: \.self) { pair in
              GridRow {
                ForEach(pair, id: \.self) { minutes in
                  Button { start(minutes) } label: { Text("timer.minutesShort \(minutes)") }
                    .buttonStyle(ToolRowButtonStyle(fillsWidth: true))
                    .accessibilityLabel(Text("timer.startMinutes \(minutes)"))
                }
              }
            }
          }
          Divider()
          OtherMinutes(onStart: start)
        } else {
          HStack(spacing: 14) {
            PauseButton(isCompact: false)
            RemainingTime(size: 60).frame(maxWidth: .infinity)
          }
          HStack(spacing: 10) {
            Button("timer.addMinute") { session.extendTimer(minutes: 1, now: .now) }
              .buttonStyle(ToolRowButtonStyle(fillsWidth: true))
            Button("timer.stop") { session.stopTimer() }
              .buttonStyle(ToolRowButtonStyle(fillsWidth: true))
          }
        }
      }
      .padding(18)
      .frame(width: 340)
    }

    private func start(_ minutes: Int) {
      session.startFromControlRoom(minutes)
      onStarted()
    }
  }

  /// Blättern in Tafel und Material: vor, Stand, zurück.
  struct PageButtons: View {
    let index: Int
    let count: Int
    let previousTitle: LocalizedStringKey
    let nextTitle: LocalizedStringKey
    let onSelect: (Int) -> Void

    @Environment(\.themeStyle) private var style

    var body: some View {
      HStack(spacing: 8) {
        Button { onSelect(index - 1) } label: { Image(systemName: "chevron.left") }
          .disabled(index <= 0)
          .accessibilityLabel(Text(previousTitle))
        Text(verbatim: "\(index + 1) / \(count)")
          .scaledFont(.action, tabular: true)
          .foregroundStyle(style.text)
          .fixedSize()
          .accessibilityLabel(Text("viewer.pageOfPages \(index + 1) \(count)"))
        Button { onSelect(index + 1) } label: { Image(systemName: "chevron.right") }
          .disabled(index >= count - 1)
          .accessibilityLabel(Text(nextTitle))
      }
      .buttonStyle(ToolRowButtonStyle(isCompact: true))
    }
  }
#endif
