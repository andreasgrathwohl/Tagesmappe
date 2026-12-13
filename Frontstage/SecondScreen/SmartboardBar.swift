#if os(iOS)
  import FrontstageCore
  import SwiftUI
  import TipKit

  /// Smartboard-Leiste am Tablet (FR-11.4, FR-11.5): Vorschaubild, Umschalter und Verbindungsstand in einer Zeile.
  /// Seit UI-28.4 ein schwebendes Glas-Bedienelement mit Rand (16 pt seitlich, 12 pt unten) statt eines Bands über
  /// die volle Breite; die Inhalte laufen darunter durch, die Vorschau hat einen konzentrischen Radius.
  ///
  /// Swift-Hinweis: `@Environment(SecondScreenState.self)` holt ein `@Observable`-Objekt aus der Umgebung. Liest
  /// der `body` eine Eigenschaft daraus (hier `isConnected`, `content`), zeichnet SwiftUI die Leiste bei
  /// Änderung von selbst neu – so erscheint der Verbindungsstand ohne Zutun (AK-35).
  struct SmartboardBar: View {
    @Environment(SecondScreenState.self) private var state
    @State private var showHowTo = false

    /// Breite des Vorschaubilds in Punkten.
    private static let previewWidth: CGFloat = 160
    /// Feste virtuelle Breite, in der der Klassenbildschirm gezeichnet wird; so erscheinen Schriftgrößen im
    /// selben Verhältnis wie auf dem echten Bildschirm.
    private static let virtualWidth: CGFloat = 960
    /// Eckenradius des schwebenden Glases (UI-28.4).
    private static let barRadius: CGFloat = 26
    /// Innenabstand des Glases um die Vorschau.
    private static let barInset: CGFloat = 10
    /// Konzentrischer Radius der Vorschau: Außenradius minus Innenabstand (HIG „concentric“), hier 16 pt wie die
    /// Kacheln (UI-10).
    private static var previewRadius: CGFloat { barRadius - barInset }

    var body: some View {
      // Swift-Hinweis: `GlassEffectContainer` fasst die Glasformen darin zu einer gemeinsam gerenderten Ebene
      // zusammen; `glassEffect(_:in:)` legt das Liquid-Glass-Material in der angegebenen Form hinter den Inhalt.
      GlassEffectContainer(spacing: 16) {
        // Swift-Hinweis: `ViewThatFits(in: .horizontal)` misst jede Variante in ihrer natürlichen Breite und zeigt die
        // erste, die passt; die letzte gilt immer. Ohne das quetscht ein `HStack` bei Platzmangel seine Kinder:
        // Beschriftungen brechen Buchstabe für Buchstabe um, der Start-Knopf schrumpft zum leeren Balken
        // (Rückmeldung zu 0.1.1 am iPad).
        ViewThatFits(in: .horizontal) {
          singleRow(compact: false)
          singleRow(compact: true)
          twoRows
        }
        .padding(.leading, Self.barInset)
        .padding(.trailing, 16)
        .padding(.vertical, Self.barInset)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.barRadius, style: .continuous))
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 12)
      .sheet(isPresented: $showHowTo) { ConnectHowToView() }
      .popoverTip(SmartboardBarTip())
    }

    // MARK: Varianten

    /// Alles in einer Zeile; kompakt mit Symbolen statt Beschriftungen und einem Menü statt der Segmente.
    private func singleRow(compact: Bool) -> some View {
      HStack(spacing: compact ? 12 : 16) {
        preview
        switcher(compact: compact)
        ClassroomControls(compact: compact)
        Spacer(minLength: 0)
        connectionStatus(compact: compact)
      }
    }

    /// Letzte Rückfallstufe für schmale Fenster (Split View, Hochformat): Vorschau links, rechts zwei Zeilen.
    private var twoRows: some View {
      HStack(spacing: 12) {
        preview
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 12) {
            switcher(compact: true)
            Spacer(minLength: 0)
            connectionStatus(compact: true)
          }
          ClassroomControls(compact: true)
        }
      }
    }

    // MARK: Vorschaubild

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto), verkleinert; auch ohne Bildschirm sichtbar.
    private var preview: some View {
      let ratio = state.screenAspectRatio
      let scale = Self.previewWidth / Self.virtualWidth
      let virtualHeight = Self.virtualWidth / ratio
      return SecondScreenRootView(state: state)
        .frame(width: Self.virtualWidth, height: virtualHeight)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: Self.previewWidth, height: Self.previewWidth / ratio, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: Self.previewRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Self.previewRadius, style: .continuous).strokeBorder(.separator))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(previewAccessibilityLabel)
    }

    private var previewAccessibilityLabel: String {
      let mode = String(localized: state.content.titleResource)
      let label = String(localized: "secondScreen.preview.accessibility \(mode)")
      guard !state.isConnected else { return label }
      return label + ", " + String(localized: "secondScreen.disconnected")
    }

    // MARK: Umschalter

    @ViewBuilder private func switcher(compact: Bool) -> some View {
      let picker = Picker("secondScreen.picker", selection: selection) {
        ForEach(switcherModes, id: \.self) { mode in
          Text(mode.titleKey)
            .tag(mode)
            .disabled(!state.state.availableModes.contains(mode))
        }
      }
      .labelsHidden()
      if compact {
        // Ein Menü zeigt nur die aktuelle Wahl und braucht damit ein Viertel der Breite der Segmente.
        picker.pickerStyle(.menu).fixedSize()
      } else {
        // `fixedSize()` hält die Segmente in ihrer natürlichen Breite; passt das nicht, greift die kompakte Variante,
        // statt dass die Beschriftungen zu „Klass…“ gekürzt werden.
        picker.pickerStyle(.segmented).fixedSize()
      }
    }

    /// Der Sitzplan steht nur im Umschalter, solange er gezeigt ist (FR-22.6).
    private var switcherModes: [SecondScreenContent] {
      let available = state.state.availableModes
      return Self.modes.filter { $0 != .seatingPlan || available.contains(.seatingPlan) }
    }

    private static let modes: [SecondScreenContent] = [.classScreen, .material, .board, .seatingPlan, .dark]

    private var selection: Binding<SecondScreenContent> {
      Binding(get: { state.content }, set: { state.select($0) })
    }

    // MARK: Verbindungsstand

    /// Kompakt nur als Symbol; VoiceOver liest weiter den vollen Text (die Beschriftung des `Label`).
    @ViewBuilder private func connectionStatus(compact: Bool) -> some View {
      if state.isConnected {
        if compact {
          Label("secondScreen.connected", systemImage: "tv")
            .labelStyle(.iconOnly)
            .foregroundStyle(.secondary)
        } else {
          Label("secondScreen.connected", systemImage: "tv")
            .foregroundStyle(.secondary)
            .fixedSize()
        }
      } else {
        if compact {
          Label("secondScreen.disconnected", systemImage: "tv.slash")
            .labelStyle(.iconOnly)
            .foregroundStyle(.secondary)
        } else {
          Text("secondScreen.disconnected")
            .foregroundStyle(.secondary)
            .fixedSize()
        }
        Button {
          showHowTo = true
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

  extension SecondScreenContent {
    /// Beschriftung im Umschalter.
    fileprivate var titleKey: LocalizedStringKey {
      switch self {
      case .classScreen: "secondScreen.mode.classScreen"
      case .material: "secondScreen.mode.material"
      case .board: "secondScreen.mode.board"
      case .seatingPlan: "secondScreen.mode.seatingPlan"
      case .dark: "secondScreen.mode.dark"
      }
    }

    /// Dieselbe Beschriftung als `LocalizedStringResource`, um daraus einen `String` zu bilden.
    fileprivate var titleResource: LocalizedStringResource {
      switch self {
      case .classScreen: "secondScreen.mode.classScreen"
      case .material: "secondScreen.mode.material"
      case .board: "secondScreen.mode.board"
      case .seatingPlan: "secondScreen.mode.seatingPlan"
      case .dark: "secondScreen.mode.dark"
      }
    }
  }
#endif
