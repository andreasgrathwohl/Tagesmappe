#if os(iOS)
  import FrontstageCore
  import SwiftUI
  import TipKit

  /// Smartboard-Leiste am Tablet (FR-11.4, FR-11.5): Vorschaubild, Umschalter, Timer und Arbeitsform.
  /// Seit UI-30.2 die runde Leiste: eine schwebende Glasfläche (seit UI-49 Höhe 84, Radius 24), mittig und nur
  /// so breit wie ihr Inhalt. Links die Vorschau mit Punkt für den Verbindungsstand, dann je ein Knopf aus Symbol und
  /// kurzem Wort für Material, Tafel, Klasse und Dunkel, nach einem Trenner Timer und Arbeitsform. Vorher (UI-28.4) ein
  /// Glas-Rechteck über die volle Breite mit Segment-Umschalter.
  ///
  /// Swift-Hinweis: `@Environment(SecondScreenState.self)` holt ein `@Observable`-Objekt aus der Umgebung. Liest
  /// der `body` eine Eigenschaft daraus (hier `isConnected`, `content`), zeichnet SwiftUI die Leiste bei
  /// Änderung von selbst neu – so erscheint der Verbindungsstand ohne Zutun (AK-35).
  struct SmartboardBar: View {
    @Environment(SecondScreenState.self) private var state
    @Environment(\.themeStyle) private var style
    /// Die geteilte Tafel-Sitzung (`classroomEnvironment()`); `nil` nur kurz beim Start.
    @Environment(BoardSession.self) private var board: BoardSession?
    @Environment(Unlock.self) private var unlock
    /// Die Leiste steht unter „Heute“, nicht unter einer Anzeige: „Material“ entfällt, solange keins offen ist (UI-49).
    let isInDayView: Bool
    /// Öffnet in „Heute“ die Tafel der gewählten Stunde; `nil` = Tafel nur wählbar, wenn schon eine bereitsteht.
    let onOpenBoard: (() -> Void)?
    /// Aus über einem YouTube-Video: Die Blase des Kurz-Tipps ragte über den Player (FR-26).
    let showsTip: Bool
    @State private var showHowTo = false
    /// Kennung für den Bestätigungsdialog des Sitzplans (`seatingPlanConfirmation`, ADR-0024).
    @State private var seatingConfirmationHost = UUID()

    /// Höhe der Leiste bei einer Zeile (UI-49, vorher 76).
    private static let barHeight: CGFloat = 84
    /// Eckenradius der Leiste (UI-49, vorher halbe Höhe): So rückt die Vorschau weiter nach links und bleibt eckiger.
    private static let barRadius: CGFloat = 24
    /// Größe der Vorschau (UI-49).
    private static let previewSize = CGSize(width: 120, height: 68)
    /// Abstand der Vorschau zum Rand der Leiste, oben, unten und links gleich: (84 − 68) / 2.
    private static var barInset: CGFloat { (barHeight - previewSize.height) / 2 }
    /// Konzentrischer Radius der Vorschau an der linken Seite: Außenradius minus Abstand (HIG „concentric“).
    private static var previewOuterRadius: CGFloat { barRadius - barInset }
    /// Radius der Vorschau an der rechten Seite, zu den Knöpfen hin.
    private static let previewInnerRadius: CGFloat = 12
    /// Kantenlänge eines Knopfs ohne Wort; zugleich Mindestbreite und -höhe mit Wort (≥ 44 pt, HIG).
    private static let buttonSize: CGFloat = 58

    init(isInDayView: Bool = false, onOpenBoard: (() -> Void)? = nil, showsTip: Bool = true) {
      self.isInDayView = isInDayView
      self.onOpenBoard = onOpenBoard
      self.showsTip = showsTip
    }

    var body: some View {
      // Swift-Hinweis: `GlassEffectContainer` fasst die Glasformen darin zu einer gemeinsam gerenderten Ebene
      // zusammen; `glassEffect(_:in:)` legt das Liquid-Glass-Material in der angegebenen Form hinter den Inhalt.
      GlassEffectContainer(spacing: 16) {
        // Swift-Hinweis: `ViewThatFits(in: .horizontal)` misst jede Variante in ihrer natürlichen Breite und zeigt die
        // erste, die passt; die letzte gilt immer. Ohne das quetscht ein `HStack` bei Platzmangel seine Kinder:
        // Beschriftungen brechen Buchstabe für Buchstabe um, der Start-Knopf schrumpft zum leeren Balken
        // (Rückmeldung zu 0.1.1 am iPad). Reihenfolge nach UI-30.2: erst fallen die Wörter weg, dann die Knöpfe
        // (Menü wie seit PR #67), zuletzt bricht die Leiste in zwei Zeilen.
        ViewThatFits(in: .horizontal) {
          roundRow(labeled: true)
          roundRow(labeled: false)
          compactRow
          twoRows
        }
        .padding(.leading, Self.barInset)
        .padding(.trailing, 14)
        .padding(.vertical, Self.barInset)
        .frame(minHeight: Self.barHeight)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.barRadius, style: .continuous))
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 16)
      // Die Kapsel ist so breit wie ihr Inhalt; die volle Breite gehört nur dem unsichtbaren Rahmen, der sie mittig hält.
      .frame(maxWidth: .infinity)
      .sheet(isPresented: $showHowTo) { ConnectHowToView() }
      .popoverTip(showsTip ? SmartboardBarTip() : nil)
      .seatingPlanConfirmation(host: seatingConfirmationHost)
    }

    // MARK: Varianten

    /// Die runde Leiste: Vorschau, Knöpfe je Inhalt, Trenner, Timer und Arbeitsform; mit oder ohne kurze Wörter.
    private func roundRow(labeled: Bool) -> some View {
      HStack(spacing: 6) {
        preview
        ForEach(buttonModes, id: \.self) { mode in
          modeButton(mode, labeled: labeled)
        }
        closeSeatingPlanButton(labeled: labeled)
        separator
        ClassroomControls(compact: !labeled)
        howToButton(labeled: labeled)
      }
    }

    /// Rückfallstufe wie seit PR #67: Vorschau, Menü statt der Knöpfe, Symbole statt Überschriften.
    private var compactRow: some View {
      HStack(spacing: 12) {
        preview
        switcherMenu
        closeSeatingPlanButton(labeled: false)
        ClassroomControls(compact: true)
        connectionStatus
      }
    }

    /// Letzte Rückfallstufe für schmale Fenster (Split View, Hochformat): Vorschau links, rechts zwei Zeilen.
    private var twoRows: some View {
      HStack(spacing: 12) {
        preview
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 12) {
            switcherMenu
            closeSeatingPlanButton(labeled: false)
            Spacer(minLength: 0)
            connectionStatus
          }
          ClassroomControls(compact: true)
        }
      }
    }

    // MARK: Vorschaubild

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto), verkleinert (`SecondScreenPreview`); auch ohne
    /// Bildschirm sichtbar. Die feste Fläche 120 × 68 zeigt das ganze Bild (aspect-fit, FR-11.5); weicht das Format des Bildschirms von 16:9 ab, bleibt
    /// links und rechts bzw. oben und unten ein Rand im Hintergrund – die Lehrkraft sieht, was die Klasse sieht.
    private var preview: some View {
      let size = Self.previewSize
      // Swift-Hinweis: `UnevenRoundedRectangle` erlaubt je Ecke einen eigenen Radius – links konzentrisch zur Kapsel,
      // rechts kleiner zu den Knöpfen hin.
      let shape = UnevenRoundedRectangle(
        topLeadingRadius: Self.previewOuterRadius,
        bottomLeadingRadius: Self.previewOuterRadius,
        bottomTrailingRadius: Self.previewInnerRadius,
        topTrailingRadius: Self.previewInnerRadius,
        style: .continuous)
      return SecondScreenPreview(state: state)
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(shape.stroke(.separator, lineWidth: 1))
        .overlay(alignment: .topTrailing) { connectionDot }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(previewAccessibilityLabel)
    }

    /// Grün bei verbundenem Bildschirm, sonst grau. Nicht allein über die Farbe: Ohne Verbindung steht zusätzlich
    /// „So verbinden“ in der Leiste, und VoiceOver liest den Stand im Namen der Vorschau.
    private var connectionDot: some View {
      Circle()
        .fill(state.isConnected ? Color.green : Color.gray)
        .frame(width: 8, height: 8)
        .padding(7)
    }

    private var previewAccessibilityLabel: String {
      let mode = String(localized: state.content.titleResource)
      let label = String(localized: "secondScreen.preview.accessibility \(mode)")
      guard !state.isConnected else { return label }
      return label + ", " + String(localized: "secondScreen.disconnected")
    }

    // MARK: Knöpfe je Inhalt

    /// Knöpfe der runden Leiste. Unter einer Anzeige stehen Material und Tafel immer da (sonst deaktiviert), damit die
    /// Leiste nicht springt; der Sitzplan nur, solange er gezeigt ist (FR-22.6), „Material“ in „Heute“ nur, wenn eins
    /// offen ist.
    private var buttonModes: [SecondScreenContent] {
      Self.buttonOrder.filter { isListed($0) }
    }

    private func isListed(_ mode: SecondScreenContent) -> Bool {
      switch mode {
      case .seatingPlan: state.state.availableModes.contains(mode)
      case .material: !isInDayView || state.state.availableModes.contains(mode)
      case .board, .classScreen, .dark: true
      }
    }

    /// Wählbar: Der Kern bietet den Inhalt an, oder „Heute“ kann die Tafel der gewählten Stunde öffnen.
    private func isSelectable(_ mode: SecondScreenContent) -> Bool {
      state.state.availableModes.contains(mode) || (mode == .board && onOpenBoard != nil)
    }

    private static let buttonOrder: [SecondScreenContent] = [.material, .board, .classScreen, .seatingPlan, .dark]

    /// Ein Knopf aus Symbol und (wenn Platz ist) kurzem Wort; gewählt deckend in Textfarbe mit hellem Inhalt.
    private func modeButton(_ mode: SecondScreenContent, labeled: Bool) -> some View {
      let isSelected = state.content == mode
      let isAvailable = isSelectable(mode)
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“ (iOS 17+).
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button {
        choose(mode)
      } label: {
        VStack(spacing: 2) {
          Image(systemName: mode.symbolName)
            .font(.body.weight(.semibold))
          if labeled {
            // `fixedSize()`: Das Wort behält seine natürliche Breite. Passt es nicht, wählt `ViewThatFits` die Form
            // ohne Wörter, statt dass es umbricht oder gekürzt wird (AK-115).
            Text(mode.shortTitleKey)
              .font(.caption2.weight(.semibold))
              .fixedSize()
          }
        }
        .padding(.horizontal, labeled ? 12 : 0)
        .frame(minWidth: Self.buttonSize, minHeight: Self.buttonSize)
        .foregroundStyle(foreground(isSelected: isSelected, isAvailable: isAvailable))
        .background {
          if isSelected { Capsule().fill(style.text) }
        }
        // Nicht freigeschaltet: kleines Schloss am Knopf (UI-51.5).
        .overlay(alignment: .topTrailing) {
          if mode.needsUnlock, !unlock.isUnlocked {
            Image(systemName: "lock.fill")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(foreground(isSelected: isSelected, isAvailable: true))
              .padding(8)
              .accessibilityHidden(true)
          }
        }
        // Die Tippfläche eines Buttons ist sein Label: `contentShape` macht die ganze Kapsel tippbar, nicht nur
        // Symbol und Wort.
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .disabled(!isAvailable)
      // VoiceOver liest den langen Titel („Klassenbildschirm“), nicht das kurze Wort.
      .accessibilityLabel(Text(mode.titleKey))
      .accessibilityValue(
        mode.needsUnlock && !unlock.isUnlocked ? Text("controls.notUnlocked") : Text(verbatim: "")
      )
      .accessibilityAddTraits(traits)
    }

    /// Gewählt: Inhalt im Grundton auf der deckenden Fläche in Textfarbe (UI-8; beide kehren sich im Dunkelmodus mit
    /// um); nicht verfügbar: blass.
    private func foreground(isSelected: Bool, isAvailable: Bool) -> Color {
      if isSelected { return style.background }
      return isAvailable ? Color.primary : Color(uiColor: .tertiaryLabel)
    }

    /// „Dunkel“ schaltet um (ein zweiter Tipp führt zum vorigen Inhalt zurück, AK-28); jeder andere Knopf wählt.
    ///
    /// „Tafel“ aus der Anzeige heraus: Die Anzeige macht die Tafel ihrer Stunde nur wählbar, die Tafel-Sitzung ist dabei
    /// zu. Ohne offene Sitzung zeigte der Bildschirm eine leere Fläche; deshalb öffnet der Knopf sie hier wie Regieansicht
    /// und Stundenbühne (`BoardSession.open`, zeigt sich selbst am Bildschirm). Review 2026-12-16, Befund 5.
    private func choose(_ mode: SecondScreenContent) {
      if mode == .dark {
        state.toggleDark()
      } else if mode == .board, let onOpenBoard {
        onOpenBoard()
      } else if mode == .board, let board, board.mode == .closed, let key = state.boardLessonKey {
        do {
          try board.open(key)
        } catch {
          // Scheitert das Öffnen, bleibt der Bildschirm, wie er ist, statt eine leere Fläche zu zeigen.
          return
        }
      } else {
        state.select(mode, confirmationHost: seatingConfirmationHost)
      }
    }

    /// „Schließen“ für den Sitzplan (UI-24.1): führt zum Klassenbildschirm. Nur, solange ein Sitzplan gezeigt ist oder
    /// hinter „Dunkel“ als Rückweg wartet – wie der Knopf „Sitzplan“ selbst. Ein erneutes Zeigen braucht dann wieder
    /// „Am Smartboard zeigen“ mit Dialog (ADR-0024).
    @ViewBuilder private func closeSeatingPlanButton(labeled: Bool) -> some View {
      if state.state.availableModes.contains(.seatingPlan) {
        Button {
          state.closeSeatingPlan()
        } label: {
          VStack(spacing: 2) {
            Image(systemName: "xmark")
              .font(.body.weight(.semibold))
            if labeled {
              Text("secondScreen.short.close")
                .font(.caption2.weight(.semibold))
                .fixedSize()
            }
          }
          .padding(.horizontal, labeled ? 12 : 0)
          .frame(minWidth: Self.buttonSize, minHeight: Self.buttonSize)
          .foregroundStyle(Color.primary)
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("secondScreen.closeSeatingPlan"))
      }
    }

    private func openHowTo() {
      state.pauseCoveredPlayer()
      showHowTo = true
    }

    private var separator: some View {
      Rectangle()
        .fill(.separator)
        .frame(width: 1, height: 34)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    /// Ohne Verbindung „So verbinden“, mit Wort als Text, ohne Wort als Symbol (VoiceOver liest weiter den Text).
    @ViewBuilder private func howToButton(labeled: Bool) -> some View {
      if !state.isConnected {
        Button {
          openHowTo()
        } label: {
          Group {
            if labeled {
              Text("secondScreen.howTo").fixedSize()
            } else {
              Label("secondScreen.howTo", systemImage: "tv.slash").labelStyle(.iconOnly)
            }
          }
          .padding(.horizontal, 8)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
        }
      }
    }

    // MARK: Rückfallformen (PR #67)

    /// Ein Menü zeigt nur die aktuelle Wahl und braucht damit ein Viertel der Breite der Knöpfe.
    private var switcherMenu: some View {
      Picker("secondScreen.picker", selection: selection) {
        ForEach(menuModes, id: \.self) { mode in
          Text(mode.titleKey)
            .tag(mode)
            .disabled(!isSelectable(mode))
        }
      }
      .labelsHidden()
      .pickerStyle(.menu)
      .fixedSize()
    }

    /// Der Sitzplan steht nur im Menü, solange er gezeigt ist (FR-22.6).
    private var menuModes: [SecondScreenContent] {
      Self.menuOrder.filter { isListed($0) }
    }

    private static let menuOrder: [SecondScreenContent] = [.material, .board, .classScreen, .seatingPlan, .dark]

    private var selection: Binding<SecondScreenContent> {
      Binding(get: { state.content }, set: { choose($0) })
    }

    /// Verbindungsstand als Symbol (VoiceOver liest den vollen Text), ohne Verbindung mit „So verbinden“.
    @ViewBuilder private var connectionStatus: some View {
      if state.isConnected {
        Label("secondScreen.connected", systemImage: "tv")
          .labelStyle(.iconOnly)
          .foregroundStyle(.secondary)
      } else {
        Label("secondScreen.disconnected", systemImage: "tv.slash")
          .labelStyle(.iconOnly)
          .foregroundStyle(.secondary)
        Button {
          openHowTo()
        } label: {
          // Die Tippfläche eines Buttons ist sein Label: Rahmen und contentShape gehören deshalb
          // ins Label, damit die Fläche wirklich mindestens 44 pt hoch ist (accessibility.md › Control size).
          Text("secondScreen.howTo")
            .fixedSize()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
      }
    }
  }

  /// Knopf in der Werkzeugleiste von Anzeige und Tafel, der die Smartboard-Leiste ein- und ausblendet (UI-51.1): Beim
  /// Schreiben gehört die ganze Fläche dem Stift. Läuft der Timer, steht die Restzeit neben dem Symbol.
  struct SmartboardBarToggle: View {
    @Binding var isShown: Bool
    @Environment(SecondScreenState.self) private var state
    @Environment(LessonSessionState.self) private var session: LessonSessionState?

    init(isShown: Binding<Bool>) { _isShown = isShown }

    var body: some View {
      Button {
        withAnimation(.smooth(duration: 0.2)) { isShown.toggle() }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: state.isConnected ? "tv" : "tv.slash")
          if let session, session.timer.state != .idle {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              Text(verbatim: PhaseTimer.format(session.timer.remaining(at: context.date) ?? 0))
                .monospacedDigit()
            }
          }
        }
      }
      .accessibilityLabel(Text("secondScreen.bar.toggle"))
      .accessibilityValue(isShown ? Text("board.sidebar.shown") : Text("board.sidebar.hidden"))
    }
  }
#endif
