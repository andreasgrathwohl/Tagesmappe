#if os(macOS)
  import AppKit
  import FrontstageCore
  import SwiftUI

  /// Schnellzugriff eines Mac-Fensters (FR-23.4): ob die Palette offen ist, und der Router dieses Fensters.
  @MainActor @Observable final class QuickAccessPresenter {
    var isPresented = false
    /// Kaufangebot nach „Klassenbildschirm zeigen“ ohne Kauf (FR-13).
    var showsOffer = false
    /// Suchtext beim Öffnen, nur für die Bildschirmfotos.
    @ObservationIgnored var initialText = ""
    let router = QuickAccessRouter()

    /// ⌘K. Über einem Blatt (Anzeige, Tafel, Formular) bleibt es ohne Wirkung: Die Palette läge verdeckt dahinter.
    ///
    /// Swift-Hinweis: Hängt ein Blatt am Fenster, ist das Blatt das Tastaturfenster (`keyWindow`); das Hauptfenster
    /// (`mainWindow`) kennt es als `attachedSheet`.
    func toggle() {
      guard NSApp.mainWindow?.attachedSheet == nil else { return }
      isPresented.toggle()
      if isPresented { UsageRecorder.shared.record(.quickAccessOpen) }
    }
  }

  extension FocusedValues {
    /// Schnellzugriff des vorderen Hauptfensters, für das Menü „Darstellung“.
    @Entry var quickAccess: QuickAccessPresenter?
  }

  extension EnvironmentValues {
    /// Router des Fensters; `DayView` nimmt daraus Stunde, Tafel oder Material.
    @Entry var quickAccessRouter: QuickAccessRouter? = nil
  }

  /// Bindeglied an der Wurzel (`RootView`): legt die Palette über das Fenster, wechselt den Bereich für ihre Wünsche und
  /// setzt „Schnellzugriff ⌘K“ oben in die Seitenleiste.
  struct QuickAccessPaletteHost<Palette: View>: ViewModifier {
    @Binding var selection: AppSection
    @Bindable var presenter: QuickAccessPresenter
    @ViewBuilder let palette: () -> Palette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
      selection: Binding<AppSection>, presenter: QuickAccessPresenter, @ViewBuilder palette: @escaping () -> Palette
    ) {
      _selection = selection
      self.presenter = presenter
      self.palette = palette
    }

    func body(content: Content) -> some View {
      content
        .tabViewSidebarHeader { QuickAccessSidebarButton(presenter: presenter) }
        .environment(\.quickAccessRouter, presenter.router)
        .focusedSceneValue(\.quickAccess, presenter)
        .overlay {
          if presenter.isPresented {
            palette()
              .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
          }
        }
        .animation(.snappy(duration: 0.15), value: presenter.isPresented)
        // ⌘1 bis ⌘6 gelten auch bei offener Palette; der neue Bereich soll nicht darunter verschwinden.
        .onChange(of: selection) { presenter.isPresented = false }
        .onChange(of: presenter.router.requestID, initial: true) { _, _ in
          if let section = presenter.router.takePendingSection() { selection = section }
        }
        .background {
          Color.clear.sheet(isPresented: $presenter.showsOffer) { PurchaseOfferSheet() }
        }
        #if DEBUG
          .onAppear {
            if let request = DebugLaunch.videoRequest {
              // Erst wenn das Fenster steht: Beim Start verwirft SwiftUI ein Blatt still (Lauf 52833809292).
              Task {
                try? await Task.sleep(for: .seconds(4))
                DebugLaunch.traceVideo("Wunsch gestellt")
                presenter.router.open(request)
              }
            }
            guard let text = DebugLaunch.quickAccessText else { return }
            presenter.initialText = text
            presenter.isPresented = true
          }
        #endif
    }
  }

  /// Einstieg oben in der Seitenleiste, in der Form eines Suchfelds; das Kürzel steht daneben.
  private struct QuickAccessSidebarButton: View {
    let presenter: QuickAccessPresenter

    @State private var isHovering = false

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
      Button {
        presenter.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .accessibilityHidden(true)
          // Swift-Hinweis: `ViewThatFits` nimmt die erste Fassung, die in die Breite passt. Beim ersten Start ist die
          // Seitenleiste so schmal, dass „Schnellzugriff“ nur als „Sch…“ erschiene.
          ViewThatFits(in: .horizontal) {
            Text("quickAccess.sidebar").fixedSize()
            Text("quickAccess.sidebar.short").lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          Text(verbatim: "⌘K")
            .font(.caption)
            .fixedSize()
            .accessibilityHidden(true)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 28)
        .background(shape.fill(Color.primary.opacity(isHovering ? 0.1 : 0.06)))
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .onHover { isHovering = $0 }
      .help("quickAccess.sidebar.help")
      .accessibilityLabel(Text("app.section.quickAccess"))
      .padding(.vertical, 4)
    }
  }

  /// Wurzel der Palette: legt das Modell bei jedem Öffnen neu an (`ScopedAppContent` liefert den Datenort).
  struct QuickAccessPaletteScreen: View {
    let presenter: QuickAccessPresenter

    @Environment(AppEnvironment.self) private var environment

    var body: some View {
      let environment = environment
      ModelHost { QuickAccessModel(environment: environment, history: .shared) } content: { model in
        QuickAccessPalette(model: model, presenter: presenter)
      }
    }
  }

  /// Schnellzugriff am Mac als Befehlspalette (UI-40): Suchfeld mit Fokus, darunter Zeilen, die ↑ und ↓ wählen und ↩
  /// auslöst; Esc leert die Eingabe und schließt dann, ein Klick daneben schließt gleich.
  private struct QuickAccessPalette: View {
    let model: QuickAccessModel
    let presenter: QuickAccessPresenter

    @Environment(AppEnvironment.self) private var environment
    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(Unlock.self) private var unlock
    @Environment(\.themeStyle) private var style
    @State private var text = ""
    @State private var selectedID: String?
    @State private var listHeight: CGFloat = 0
    @State private var saveFailed = false
    @FocusState private var isFieldFocused: Bool

    private static let width: CGFloat = 640
    private static let radius: CGFloat = 22
    private static let topInset: CGFloat = 56
    /// Suchfeld, Fußzeile und Rand unter der Palette; der Rest der Fensterhöhe gehört der Liste.
    private static let chromeHeight: CGFloat = 116
    private static let maxListHeight: CGFloat = 460

    var body: some View {
      let groups = groups
      let selected = QuickAccessRows.selection(selectedID, in: groups)
      GeometryReader { proxy in
        let available = max(proxy.size.height - Self.topInset - Self.chromeHeight, 120)
        ZStack(alignment: .top) {
          // Abdunkeln trennt die Palette vom Fenster; ein Klick daneben schließt sie.
          Color.black.opacity(0.2)
            .ignoresSafeArea()
            .onTapGesture { close() }
            .accessibilityHidden(true)
          panel(groups, selected: selected, maxHeight: min(available, Self.maxListHeight))
            .frame(maxWidth: Self.width)
            .padding(.horizontal, 24)
            .padding(.top, Self.topInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      }
      .onExitCommand { cancel() }
      .onAppear {
        model.reload()
        text = presenter.initialText
        presenter.initialText = ""
        isFieldFocused = true
      }
      .onChange(of: text) { _, new in
        model.search(new)
        // Neue Treffer: wieder der erste.
        selectedID = nil
      }
      .onChange(of: environment.store.revision) { model.reload() }
      .task {
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(30))
          model.tick()
        }
      }
      .alert("preparation.saveFailed", isPresented: $saveFailed) {
        Button("dayView.ok", role: .cancel) {}
      }
    }

    private var groups: [QuickAccessRowGroup] {
      let center = WorkTimeCommandCenter.shared
      return QuickAccessRows.groups(
        model: model, query: text,
        commands: QuickAccessRows.Commands(
          running: center.running?.activity, paused: center.paused?.activity, startable: center.startableActivities,
          hasSecondScreen: secondScreen.isConnected || secondScreen.isStandby))
    }

    private func panel(
      _ groups: [QuickAccessRowGroup], selected: QuickAccessRow?, maxHeight: CGFloat
    ) -> some View {
      let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
      return VStack(spacing: 0) {
        searchField(groups, selected: selected)
        Divider()
        if groups.isEmpty {
          noResults
        } else {
          list(groups, selected: selected, maxHeight: maxHeight)
        }
        Divider()
        footer
      }
      .clipShape(shape)
      // Swift-Hinweis: `tint` färbt das Glas im Grundton: Die Zeilen bleiben über jedem Fensterinhalt lesbar.
      .glassEffect(.regular.tint(style.background.opacity(0.85)), in: shape)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text("app.section.quickAccess"))
      .accessibilityAddTraits(.isModal)
    }

    // MARK: Suchfeld

    private func searchField(_ groups: [QuickAccessRowGroup], selected: QuickAccessRow?) -> some View {
      HStack(spacing: 12) {
        Image(systemName: "magnifyingglass")
          .font(.title2)
          .foregroundStyle(style.accent)
          .accessibilityHidden(true)
        TextField("app.section.quickAccess", text: $text, prompt: Text("quickAccess.prompt"))
          .textFieldStyle(.plain)
          .font(.title2)
          .foregroundStyle(style.text)
          .focused($isFieldFocused)
          .onSubmit {
            if let selected { perform(selected) }
          }
          // Swift-Hinweis: `onKeyPress` sieht die Taste vor dem Textfeld; `.handled` heißt, das Feld bekommt sie nicht
          // mehr – sonst spränge die Schreibmarke an den Anfang oder ans Ende.
          .onKeyPress(keys: [.downArrow, .upArrow]) { press in
            move(press.key == .downArrow ? 1 : -1, from: selected, in: groups)
            return .handled
          }
          .onKeyPress(.escape) {
            cancel()
            return .handled
          }
      }
      .padding(.horizontal, 20)
      .frame(height: 56)
    }

    private func move(_ steps: Int, from selected: QuickAccessRow?, in groups: [QuickAccessRowGroup]) {
      guard let next = QuickAccessRows.selection(selected?.id, movedBy: steps, in: groups) else { return }
      selectedID = next.id
      // Der Fokus bleibt im Suchfeld; VoiceOver erführe die Wahl sonst nicht.
      AccessibilityNotification.Announcement([next.title, next.subtitle].compactMap { $0 }.joined(separator: ", ")).post()
    }

    // MARK: Zeilen

    private func list(
      _ groups: [QuickAccessRowGroup], selected: QuickAccessRow?, maxHeight: CGFloat
    ) -> some View {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            if model.loadFailed {
              Label("quickAccess.loadFailed", systemImage: "exclamationmark.triangle")
                .scaledFont(.detailMeta)
                .foregroundStyle(style.text)
                .padding(.horizontal, 12)
            }
            ForEach(groups) { group in
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group.title)
                  .scaledFont(.listMeta, weight: .semibold, tabular: true)
                  .foregroundStyle(style.text.opacity(0.7))
                  .padding(.horizontal, 12)
                  .padding(.bottom, 2)
                  .accessibilityAddTraits(.isHeader)
                ForEach(group.rows) { row in
                  QuickAccessPaletteRow(
                    row: row, query: text, isSelected: row.id == selected?.id, isPinned: row.material.map { model.isPinned($0) } ?? false,
                    canPin: !model.isPinnedFull, canPlace: model.runningKey != nil, onOpen: { perform(row) },
                    onPin: { if let material = row.material { model.togglePin(material) } },
                    onPlace: { if let material = row.material { place(material) } }
                  )
                  .id(row.id)
                }
              }
            }
          }
          .padding(12)
          // Die Palette ist nur so hoch wie ihre Zeilen, höchstens so hoch wie das Fenster.
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
        }
        .frame(height: min(max(listHeight, 60), maxHeight))
        .onChange(of: selectedID) { _, id in
          if let id { proxy.scrollTo(id) }
        }
      }
    }

    private var noResults: some View {
      VStack(spacing: 4) {
        Text("quickAccess.palette.noResults \(text)")
          .scaledFont(.listTitle)
        Text("quickAccess.palette.noResults.hint")
          .scaledFont(.detailMeta)
      }
      .foregroundStyle(style.text)
      .multilineTextAlignment(.center)
      .padding(28)
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .combine)
    }

    private var footer: some View {
      HStack(spacing: 16) {
        hint("↑↓", "quickAccess.palette.choose")
        hint("↩", "quickAccess.palette.open")
        hint("esc", "quickAccess.palette.close")
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 20)
      .frame(height: 32)
      .accessibilityHidden(true)
    }

    private func hint(_ keys: String, _ label: LocalizedStringKey) -> some View {
      HStack(spacing: 4) {
        Text(verbatim: keys).fontWeight(.semibold)
        Text(label)
      }
      .scaledFont(.listMeta)
      .foregroundStyle(style.text.opacity(0.7))
    }

    // MARK: Aktionen

    private func close() { presenter.isPresented = false }

    /// Esc leert zuerst die Eingabe und schließt dann, wie Spotlight.
    private func cancel() {
      if text.isEmpty { close() } else { text = "" }
    }

    private func perform(_ row: QuickAccessRow) {
      switch row.action {
      case .open(let request):
        close()
        presenter.router.open(request)
      case .show(let section):
        close()
        presenter.router.show(section)
      case .stopWork:
        WorkTimeCommandCenter.shared.stop()
        close()
      case .pauseWork:
        WorkTimeCommandCenter.shared.pause()
        close()
      case .resumeWork:
        WorkTimeCommandCenter.shared.resume()
        close()
      case .startWork(let activity):
        WorkTimeCommandCenter.shared.start(activity)
        close()
      case .chooseWork:
        text = String(localized: "quickAccess.workTime.start")
        isFieldFocused = true
      case .classScreen:
        if unlock.isUnlocked {
          secondScreen.select(.classScreen)
          // Bleibt der Bildschirm gerade frei (FR-11.11), holt der Befehl den Klassenbildschirm hervor.
          if secondScreen.isStandby { MacExternalDisplayController.shared.setShown(true) }
        } else {
          presenter.showsOffer = true
        }
        close()
      }
    }

    private func place(_ material: QuickAccessMaterial) {
      do throws(AssignError) {
        guard let request = try model.placeInRunningLesson(material) else { return }
        close()
        presenter.router.open(request)
      } catch {
        saveFailed = true
      }
    }
  }

  /// Zeile der Palette: Symbol, Titel, Angaben rechts daneben; gewählt im Akzent mit Schrift im Grundton.
  private struct QuickAccessPaletteRow: View {
    let row: QuickAccessRow
    let query: String
    let isSelected: Bool
    let isPinned: Bool
    let canPin: Bool
    let canPlace: Bool
    let onOpen: () -> Void
    let onPin: () -> Void
    let onPlace: () -> Void

    @Environment(\.themeStyle) private var style
    /// Der Zeiger tönt nur, er wählt nicht: Beim Blättern mit ↓ liefe die Liste sonst unter ihm weg und nähme die Wahl mit.
    @State private var isHovering = false

    /// Titel mit fetten Treffern (UI-43).
    private var title: AttributedString {
      var result = AttributedString()
      for part in QuickAccessRows.titleParts(row.title, query: query) {
        var piece = AttributedString(part.text)
        // Swift-Hinweis: Die Absicht „betont“ statt einer festen Schrift; Größe und Schnitt kommen weiter von `scaledFont`.
        if part.isMatch { piece.inlinePresentationIntent = .stronglyEmphasized }
        result.append(piece)
      }
      return result
    }

    private var foreground: Color { isSelected ? style.background : style.text }

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous)
      HStack(spacing: 0) {
        Button(action: onOpen) {
          HStack(spacing: 10) {
            Image(systemName: row.systemImage)
              .font(.body)
              .foregroundStyle(isSelected ? style.background : style.accent)
              .frame(width: 22)
              .accessibilityHidden(true)
            Text(title)
              // Beim Suchen steht der Rest normal, damit der fette Treffer sich abhebt.
              .scaledFont(.listTitle, weight: query.isEmpty ? nil : .regular)
              .lineLimit(1)
              .truncationMode(.middle)
              .layoutPriority(1)
            Spacer(minLength: 8)
            if let subtitle = row.subtitle {
              Text(verbatim: subtitle)
                .scaledFont(.detailMeta, tabular: true)
                .lineLimit(1)
            }
            if let shortcut = row.shortcut {
              Text(verbatim: shortcut)
                .scaledFont(.detailMeta, weight: .medium)
                .accessibilityHidden(true)
            }
          }
          .padding(.horizontal, 12)
          .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        if row.material != nil { pinButton }
      }
      .foregroundStyle(foreground)
      .background(shape.fill(isSelected ? style.accent : style.accent.opacity(isHovering ? 0.1 : 0)))
      .onHover { isHovering = $0 }
      .contextMenu { menu }
    }

    /// Anheften steht sichtbar an der gewählten und der überfahrenen Zeile, Angeheftetes immer.
    private var pinButton: some View {
      let isVisible = isPinned || ((isSelected || isHovering) && canPin)
      return Button(action: onPin) {
        Image(systemName: isPinned ? "pin.fill" : "pin")
          .font(.body)
          .frame(width: 32, height: 34)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .opacity(isVisible ? 1 : 0)
      .disabled(!isPinned && !canPin)
      .help(pinTitle)
      .accessibilityLabel(Text(pinTitle))
    }

    private var pinTitle: LocalizedStringKey {
      if isPinned { return "quickAccess.unpin" }
      return canPin ? "quickAccess.pin" : "quickAccess.pin.full"
    }

    @ViewBuilder private var menu: some View {
      if row.material != nil {
        Button(pinTitle, systemImage: isPinned ? "pin.slash" : "pin", action: onPin)
          .disabled(!isPinned && !canPin)
        if canPlace {
          Button("quickAccess.placeInRunning", systemImage: "tray.and.arrow.down", action: onPlace)
        }
      }
    }
  }
#endif
