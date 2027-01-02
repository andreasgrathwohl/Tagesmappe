#if os(macOS)
  import FrontstageCore
  import SwiftUI

  /// Bedienung des Zweitbildschirms oben in der Glasspalte der Stundenbühne (UI-29.2, FR-11.9). Ohne Bildschirm nur
  /// die Zeile „Kein Bildschirm verbunden“; bleibt er frei zum Arbeiten, „Zweiter Bildschirm ist frei“ mit
  /// „Klassenbildschirm zeigen“ (FR-11.11, UI-61); mit Bildschirm „Das sieht die Klasse“ mit grünem Punkt, das Vorschaubild im
  /// Format des Bildschirms, darunter die Knöpfe Klasse, Material, Tafel, Sitzplan (nur solange er gezeigt ist) und
  /// Dunkel aus Symbol und kurzem Wort wie in der Regieansicht (UI-30.2, UI-30.3), zuletzt Timer und Arbeitsform.
  ///
  /// „Material“ öffnet das erste Material der Stunde in der Anzeige; erst die geöffnete Anzeige liefert den Inhalt an
  /// den Zweitbildschirm (`ViewerModel` → `SecondScreenState.openMaterial`). Ist schon Material am Zweitbildschirm,
  /// wählt der Knopf es nur aus. „Tafel“ öffnet die Tafel der Stunde wie in der Regieansicht.
  ///
  /// Swift-Hinweis: `SecondScreenState` ist `@Observable` und kommt über `@Environment` – liest der `body`
  /// `isConnected` oder `content`, zeichnet SwiftUI die Spalte bei jeder Änderung neu, auch wenn sie vom Beobachter
  /// der Bildschirme (`MacExternalDisplayController`) kommt.
  struct SecondScreenPanel: View {
    let row: LessonRow
    let actions: DayRowActions
    /// Blatt „Sitzplan“ der Bühne (FR-22.5). Öffnen bleibt beim vorhandenen `SeatingPlanButton` darunter; der Knopf
    /// „Sitzplan“ hier wählt nur den schon gezeigten Sitzplan (FR-22.6).
    @Binding var showsSeatingPlan: Bool

    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(\.themeStyle) private var style
    /// Ort für `actions.open` (am Mac ohne Menü, aber dieselbe Schnittstelle wie an der Kachel).
    @State private var anchor = HandOffAnchor()
    /// Popover „So verbinden“ ist offen.
    @State private var showsHowTo = false
    /// Kennung für den Bestätigungsdialog des Sitzplans (`seatingPlanConfirmation`, ADR-0024).
    @State private var seatingConfirmationHost = UUID()

    /// Eckenradius des Vorschaubilds.
    private static let previewRadius: CGFloat = 10
    /// Höhe eines Knopfs (≥ 44 pt, HIG), wie in der Regieansicht.
    private static let buttonSize: CGFloat = 58
    /// Abstand zwischen den Knöpfen, wie in der Regieansicht.
    private static let buttonSpacing: CGFloat = 6
    /// Feste Spaltenzahl: In der 242 pt breiten Glasspalte passen fünf Knöpfe nicht in eine Reihe; drei je Reihe
    /// ergeben zwei Reihen, statt Wörter abzuschneiden.
    private static let buttonColumns = 3

    init(row: LessonRow, actions: DayRowActions, showsSeatingPlan: Binding<Bool>) {
      self.row = row
      self.actions = actions
      // Swift-Hinweis: Eine `@Binding`-Eigenschaft wird im eigenen `init` über ihren Speicher `_name` gesetzt.
      self._showsSeatingPlan = showsSeatingPlan
    }

    var body: some View {
      Group {
        if secondScreen.isConnected {
          connected
        } else if secondScreen.isStandby {
          standby
        } else {
          disconnected
        }
      }
      .seatingPlanConfirmation(host: seatingConfirmationHost)
    }

    private var isCancelled: Bool {
      if case .cancelled = row.status { return true }
      return false
    }

    // MARK: Ohne Bildschirm

    /// Ohne eigenen Bildschirm: Zeile „Kein Bildschirm verbunden“ oder, bei reiner Spiegelung, „Bildschirm wird
    /// gespiegelt“; darunter „So verbinden“ mit der Anleitung als Popover (`MacConnectHowToView`).
    private var disconnected: some View {
      VStack(alignment: .leading, spacing: 6) {
        disconnectedStatus
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
        Button("secondScreen.howTo") { showsHowTo = true }
          .buttonStyle(.link)
          .font(.caption)
          .popover(isPresented: $showsHowTo, arrowEdge: .leading) {
            MacConnectHowToView().environment(secondScreen)
          }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var disconnectedStatus: some View {
      if secondScreen.isMirroring {
        Label("secondScreen.mirroring", systemImage: "rectangle.on.rectangle")
      } else {
        Label("secondScreen.disconnected", systemImage: "tv.slash")
      }
    }

    // MARK: Bildschirm frei

    /// Ein Bildschirm ist da, gehört aber gerade der Lehrkraft (FR-11.11).
    private var standby: some View {
      VStack(alignment: .leading, spacing: 8) {
        Label("secondScreen.standby", systemImage: "display")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
        Button("quickAccess.classScreen") { MacExternalDisplayController.shared.setShown(true) }
          .controlSize(.large)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Mit Bildschirm

    private var connected: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        classSeesLabel
        preview
        modeButtons
        ClassroomControls(compact: false, axis: .vertical)
        Button("secondScreen.hide") { MacExternalDisplayController.shared.setShown(false) }
          .buttonStyle(.link)
          .font(.caption)
          .help(Text("secondScreen.hide.hint"))
      }
    }

    /// „Das sieht die Klasse“ mit grünem Punkt für die bestehende Verbindung (der Text steht nur bei Verbindung).
    private var classSeesLabel: some View {
      HStack(spacing: 8) {
        Circle()
          .fill(Color.green)
          .frame(width: 8, height: 8)
          .accessibilityHidden(true)
        Text("controlRoom.classSees")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .fixedSize()
      }
      .accessibilityAddTraits(.isHeader)
    }

    /// Dieselbe Ansicht wie auf dem Bildschirm (kein Bildschirmfoto), in voller Spaltenbreite im Format des
    /// Bildschirms.
    ///
    /// Swift-Hinweis: `aspectRatio(_:contentMode: .fit)` an einer leeren Fläche ergibt den größten Rahmen im
    /// Bildformat, der in die Spaltenbreite passt; darin liegt die Vorschau ohne Rand.
    private var preview: some View {
      let ratio = CGFloat(secondScreen.screenAspectRatio)
      let shape = RoundedRectangle(cornerRadius: Self.previewRadius, style: .continuous)
      return Color.black
        .aspectRatio(ratio, contentMode: .fit)
        .overlay { SecondScreenPreview(state: secondScreen) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(style.hairline))
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("controlRoom.classSees"))
        .accessibilityValue(Text(secondScreen.content.titleKey))
    }

    // MARK: Knöpfe

    /// Klasse, Material, Tafel, Sitzplan (nur solange er gezeigt ist, FR-22.6) und Dunkel in zwei Reihen.
    private var modeButtons: some View {
      let columns = Array(
        repeating: GridItem(.flexible(), spacing: Self.buttonSpacing), count: Self.buttonColumns)
      return LazyVGrid(columns: columns, alignment: .leading, spacing: Self.buttonSpacing) {
        modeButton(.classScreen, isEnabled: true) { secondScreen.select(.classScreen) }
        materialButton
        boardButton
        if secondScreen.state.availableModes.contains(.seatingPlan) {
          modeButton(.seatingPlan, isEnabled: true) {
            secondScreen.select(.seatingPlan, confirmationHost: seatingConfirmationHost)
          }
        }
        modeButton(.dark, isEnabled: true) { secondScreen.toggleDark() }
      }
    }

    /// Ist schon Material am Zweitbildschirm, wählt der Knopf es aus; sonst öffnet er das erste Material der Stunde
    /// in der Anzeige. Gesperrt nur, wenn die Stunde kein Material hat und auch keines am Bildschirm offen ist – so ist
    /// der Knopf nie zugleich gewählt und gesperrt.
    private var materialButton: some View {
      let isEnabled = !row.materials.isEmpty || secondScreen.state.isMaterialOpen
      return modeButton(.material, isEnabled: isEnabled) { showMaterial() }
        // Wie an der Kachel (`MaterialTile`): der Knopf selbst ist der Ort für `actions.open`.
        .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
    }

    private func showMaterial() {
      if secondScreen.content == .material || secondScreen.state.isMaterialOpen {
        secondScreen.select(.material)
      } else if let first = row.materials.first {
        actions.open(first, anchor)
      }
    }

    /// „Tafel“ öffnet die Tafel der Stunde; sie zeigt sich dabei selbst am Bildschirm (Teilplan 07). Gewählt nur, wenn
    /// am Bildschirm die Tafel **dieser** Stunde steht; bei Ausfall gesperrt.
    private var boardButton: some View {
      modeButton(
        .board, isEnabled: !isCancelled,
        isSelected: secondScreen.content == .board && secondScreen.boardLessonKey == row.lesson.key
      ) { actions.openBoard(row.lesson.key) }
    }

    /// Knopf aus Symbol und kurzem Wort (UI-30.2); gewählt deckend in Textfarbe mit hellem Inhalt wie in der
    /// Regieansicht. VoiceOver und der Hilfetext beim Verweilen nennen den langen Titel.
    private func modeButton(
      _ mode: SecondScreenContent, isEnabled: Bool, isSelected: Bool? = nil, action: @escaping () -> Void
    ) -> some View {
      let isSelected = isSelected ?? (secondScreen.content == mode)
      // „Dunkel“ ist ein Schalter: VoiceOver sagt zusätzlich „Schalter“.
      var traits: AccessibilityTraits = isSelected ? .isSelected : []
      if mode == .dark { traits.insert(.isToggle) }
      return Button(action: action) {
        modeButtonLabel(mode, isEnabled: isEnabled, isSelected: isSelected)
      }
      .buttonStyle(.plain)
      .disabled(!isEnabled)
      .help(Text(mode.titleKey))
      .accessibilityLabel(Text(mode.titleKey))
      .accessibilityAddTraits(traits)
    }

    private func modeButtonLabel(_ mode: SecondScreenContent, isEnabled: Bool, isSelected: Bool) -> some View {
      VStack(spacing: 2) {
        Image(systemName: mode.symbolName)
          .font(.body.weight(.semibold))
        Text(mode.shortTitleKey)
          .font(.caption2.weight(.semibold))
          .fixedSize()
      }
      .padding(.horizontal, 4)
      .frame(maxWidth: .infinity, minHeight: Self.buttonSize)
      .foregroundStyle(foreground(isSelected: isSelected, isEnabled: isEnabled))
      .background {
        if isSelected { Capsule().fill(Color.primary) }
      }
      // Die Klickfläche eines Buttons ist sein Label: `contentShape` macht die ganze Kapsel klickbar.
      .contentShape(Capsule())
    }

    /// Gewählt: heller Inhalt auf der deckenden Fläche (die Fensterfarbe kehrt sich im Dunkelmodus mit um);
    /// gesperrt: sekundär wie in der Regieansicht – `.disabled` blasst zusätzlich ab, deshalb nicht noch blasser.
    private func foreground(isSelected: Bool, isEnabled: Bool) -> Color {
      if isSelected { return Color(nsColor: .windowBackgroundColor) }
      return isEnabled ? Color.primary : Color.secondary
    }
  }
#endif
