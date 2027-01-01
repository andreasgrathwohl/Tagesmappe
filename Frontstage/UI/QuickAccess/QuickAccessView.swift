#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Wurzel des Schnellzugriffs (FR-23): legt das Modell an; es entsteht je Datenort neu (`ScopedAppContent`).
  struct QuickAccessScreen: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
      QuickAccessHost(environment: environment)
    }
  }

  private struct QuickAccessHost: View {
    let environment: AppEnvironment

    var body: some View {
      ModelHost { QuickAccessModel(environment: environment, history: .shared) } content: { model in
        QuickAccessView(model: model)
      }
    }
  }

  /// Schnellzugriff am iPad (FR-23, UI-34): ohne Eingabe die laufende oder nächste Stunde, Angeheftetes, zuletzt
  /// Geöffnetes, die Klassen und schnelle Handgriffe; mit Eingabe Treffer. Geöffnet wird immer in „Heute“
  /// (`QuickAccessRouter`), hier gibt es weder Anzeige noch Tafel.
  struct QuickAccessView: View {
    let model: QuickAccessModel

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.themeStyle) private var style
    @State private var text = ""
    @State private var isSearchPresented = false
    @State private var saveFailed = false
    /// Der Bereich ist zu sehen. Die TabView hält ihn sonst am Leben; versteckt soll er nicht bei jeder Änderung neu lesen.
    @State private var isOnScreen = false

    var body: some View {
      NavigationStack {
        ScrollView {
          page
            .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
            .padding(.vertical, DayViewLayout.detailVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .extendedThemedBackground()
        .navigationTitle(Text("app.section.quickAccess"))
        .toolbar {
          ToolbarItem { HelpButton(topic: .dayView) }
        }
        // Swift-Hinweis: Ohne `placement` schrumpft das Feld am iPad zu einer Lupe oben rechts, neben der Lupe der
        // Leiste. `navigationBarDrawer(displayMode: .always)` stellt es fest unter den Titel. `isPresented` steuert es
        // an: Mit `true` bekommt es den Fokus; beim Öffnen des Bereichs bleibt es ohne, sonst käme die Tastatur.
        .searchable(
          text: $text, isPresented: $isSearchPresented, placement: .navigationBarDrawer(displayMode: .always),
          prompt: Text("quickAccess.prompt"))
      }
      .onChange(of: text) { _, new in model.search(new) }
      .onAppear {
        isOnScreen = true
        model.reload()
        takeSearchRequest()
      }
      .onDisappear { isOnScreen = false }
      .onChange(of: environment.store.revision) { if isOnScreen { model.reload() } }
      .onChange(of: QuickAccessRouter.shared.requestID) { _, _ in takeSearchRequest() }
      // Takt für Restzeit und Stundenwechsel, wie in der Tagesansicht.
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

    /// ⌘K: das Suchfeld ansteuern, aber erst, wenn der Bereich zu sehen ist – versteckt nähme es den Fokus nicht an.
    private func takeSearchRequest() {
      guard isOnScreen, QuickAccessRouter.shared.takePendingSearch() else { return }
      isSearchPresented = true
    }

    @ViewBuilder private var page: some View {
      if model.isSearching {
        results
      } else {
        startPage
      }
    }

    // MARK: Startseite

    private var startPage: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        if model.loadFailed {
          Label("quickAccess.loadFailed", systemImage: "exclamationmark.triangle")
            .scaledFont(.detailMeta)
            .foregroundStyle(style.text)
        }
        if let focus = model.focus {
          QuickAccessFocusCard(focus: focus, dayText: model.dayText(focus.row.lesson.key.date))
        }
        materials("quickAccess.pinned", model.pinned)
        materials("quickAccess.recent", model.recent)
        lessons("quickAccess.classes", model.classes)
        QuickAccessActions()
      }
    }

    @ViewBuilder private func materials(_ title: LocalizedStringKey, _ items: [QuickAccessMaterial]) -> some View {
      if !items.isEmpty {
        QuickAccessSection(title: title) {
          ForEach(items) { item in
            materialTile(item)
          }
        }
      }
    }

    private func materialTile(_ item: QuickAccessMaterial) -> some View {
      Button {
        QuickAccessRouter.shared.open(.material(linkID: item.id, key: item.key))
      } label: {
        QuickAccessTileLabel(title: item.title, subtitle: item.subtitle, hasMenu: true)
      }
      .buttonStyle(TileButtonStyle())
      .contextMenu { materialMenu(item) }
      // Dieselben Befehle sichtbar: Langes Drücken allein findet niemand, der es nicht kennt (UI-34).
      .overlay(alignment: .topTrailing) {
        Menu {
          materialMenu(item)
        } label: {
          Label("quickAccess.more \(item.title)", systemImage: "ellipsis")
            .labelStyle(.iconOnly)
            .scaledFont(.listTitle)
            .foregroundStyle(style.accent)
            .frame(width: QuickAccessTileLabel.menuWidth, height: QuickAccessTileLabel.menuWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }

    @ViewBuilder private func materialMenu(_ item: QuickAccessMaterial) -> some View {
      if model.isPinned(item) {
        Button("quickAccess.unpin", systemImage: "pin.slash") { model.togglePin(item) }
      } else if model.isPinnedFull {
        // Sagt, warum es nicht geht, statt still ein anderes Material zu verdrängen.
        Button("quickAccess.pin.full", systemImage: "pin") {}
          .disabled(true)
      } else {
        Button("quickAccess.pin", systemImage: "pin") { model.togglePin(item) }
      }
      if model.runningKey != nil {
        Button("quickAccess.placeInRunning", systemImage: "tray.and.arrow.down") { place(item) }
      }
    }

    private func place(_ item: QuickAccessMaterial) {
      do throws(AssignError) {
        if let request = try model.placeInRunningLesson(item) { QuickAccessRouter.shared.open(request) }
      } catch {
        saveFailed = true
      }
    }

    @ViewBuilder private func lessons(_ title: LocalizedStringKey, _ items: [QuickAccessLesson]) -> some View {
      if !items.isEmpty {
        QuickAccessSection(title: title) {
          ForEach(items) { item in
            Button {
              QuickAccessRouter.shared.open(.lesson(item.lesson.key))
            } label: {
              QuickAccessTileLabel(title: item.title, subtitle: item.subtitle)
            }
            .buttonStyle(TileButtonStyle())
          }
        }
      }
    }

    // MARK: Treffer

    @ViewBuilder private var results: some View {
      if model.results.isEmpty {
        ContentUnavailableView.search(text: text)
      } else {
        VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
          materials("quickAccess.results.materials", model.results.materials)
          lessons("quickAccess.results.lessons", model.results.lessons)
          if !model.results.sections.isEmpty {
            QuickAccessSection(title: "quickAccess.results.sections") {
              ForEach(model.results.sections, id: \.self) { section in
                Button {
                  QuickAccessRouter.shared.show(section)
                } label: {
                  QuickAccessTileLabel(title: section.title, systemImage: section.systemImage)
                }
                .buttonStyle(TileButtonStyle())
              }
            }
          }
        }
      }
    }
  }

  // MARK: Jetzt, Als Nächstes

  /// Fläche der laufenden oder nächsten Stunde (wie die Stundenbühne, UI-30.1): Klasse und Fach, Zeit, Thema; darunter
  /// das erste Material mit Akzentrahmen, höchstens drei weitere, „Tafel“ und „Stunde zeigen“.
  private struct QuickAccessFocusCard: View {
    let focus: QuickAccessFocus
    let dayText: String

    @Environment(\.themeStyle) private var style

    /// Erstes und höchstens drei weitere.
    private static let materialLimit = 4

    private var row: LessonRow { focus.row }
    private var key: LessonKey { row.lesson.key }

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: DayViewLayout.stageRadius, style: .continuous)
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        header
        if !row.materials.isEmpty { materials }
        actions
      }
      .padding(DayViewLayout.detailVerticalPadding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(shape.fill(style.background))
      .overlay(shape.strokeBorder(style.hairline))
    }

    private var header: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.headerSpacing) {
        if case .running(let minutes, _) = focus.moment {
          SignalCapsule(.now(remainingMinutes: minutes), size: .detail)
        } else {
          Text("quickAccess.next")
            .scaledFont(.detailMeta, weight: .medium)
        }
        Text(verbatim: "\(key.schoolClass.normalized) · \(key.subject.display)")
          .scaledFont(.detailTitle)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
          Text(verbatim: "\(dayText) · \(QuickAccessModel.periodText(row.lesson))")
          if case .startsIn(let minutes) = focus.moment {
            Text(verbatim: " · ")
            Text("dayView.startsIn \(minutes)")
          }
        }
        .scaledFont(.detailMeta, weight: .medium, tabular: true)
        .contentTransition(.identity)
        .accessibilityElement(children: .combine)
        if let topic = row.info.topic ?? row.planHint?.plannedTopic {
          Text(verbatim: topic)
            .scaledFont(.topic)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .foregroundStyle(style.text)
    }

    private var materials: some View {
      LazyVGrid(
        columns: [
          GridItem(.adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        ForEach(row.materials.prefix(Self.materialLimit)) { material in
          Button {
            QuickAccessRouter.shared.open(.material(linkID: material.id, key: key))
          } label: {
            QuickAccessTileLabel(
              title: material.item.reference.displayName,
              subtitle: MaterialTile.fileTypeLabel(material.item.reference))
          }
          .buttonStyle(TileButtonStyle())
          // Das erste Material ist das, mit dem die Stunde beginnt – betont wie auf der Bühne (UI-30.1).
          .overlay {
            if material.id == row.materials.first?.id {
              RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
                .strokeBorder(style.accent, lineWidth: DayViewLayout.stageFirstTileBorder)
                .allowsHitTesting(false)
            }
          }
        }
      }
    }

    /// Nebeneinander, bei großer Schrift untereinander.
    private var actions: some View {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: DayViewLayout.tileSpacing) { actionButtons }
        VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) { actionButtons }
      }
    }

    @ViewBuilder private var actionButtons: some View {
      Button("board.title") { QuickAccessRouter.shared.open(.board(key)) }
        .buttonStyle(CapsuleActionButtonStyle())
      Button("quickAccess.showLesson") { QuickAccessRouter.shared.open(.lesson(key)) }
        .buttonStyle(CapsuleActionButtonStyle())
    }
  }

  // MARK: Schnell erledigt

  /// Handgriffe ohne Umweg: Arbeitszeit, Klassenbildschirm, Sitzpläne, Einrichten. Die Wege gehören den vorhandenen
  /// Diensten (`WorkTimeCommandCenter`, `SecondScreenState`); die Kaufsperre bleibt (FR-13).
  private struct QuickAccessActions: View {
    @Environment(SecondScreenState.self) private var secondScreen
    @Environment(Unlock.self) private var unlock
    @Environment(\.themeStyle) private var style
    @State private var showsOffer = false

    var body: some View {
      QuickAccessSection(title: "quickAccess.actions") {
        workTime
        classScreen
        sectionButton(.seatingPlans)
        sectionButton(.setup)
      }
      .sheet(isPresented: $showsOffer) { PurchaseOfferSheet() }
    }

    /// Läuft eine Erfassung, stoppt ein Tipp sie, eine Pause setzt er fort; sonst öffnet er die Wahl der Tätigkeit.
    @ViewBuilder private var workTime: some View {
      let center = WorkTimeCommandCenter.shared
      if let running = center.running {
        Button {
          center.stop()
        } label: {
          QuickAccessTileLabel(
            title: String(localized: "quickAccess.workTime.stop"), subtitle: running.activity.titleText,
            systemImage: "stop.circle")
        }
        .buttonStyle(TileButtonStyle())
      } else if let paused = center.paused {
        Button {
          center.resume()
        } label: {
          QuickAccessTileLabel(
            title: String(localized: "quickAccess.workTime.resume"), subtitle: paused.activity.titleText,
            systemImage: "play.circle")
        }
        .buttonStyle(TileButtonStyle())
      } else {
        Menu {
          ForEach(center.startableActivities, id: \.self) { activity in
            Button {
              center.start(activity)
            } label: {
              Label(activity.title, systemImage: activity.systemImage)
            }
          }
        } label: {
          // Swift-Hinweis: Ein `Menu` nimmt den Kachelstil nicht zuverlässig an; die Fläche steht deshalb am Label.
          QuickAccessTileLabel(
            title: String(localized: "quickAccess.workTime.start"), systemImage: AppSection.workTime.systemImage
          )
          .background(
            RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(style.accentTint))
        }
        .buttonStyle(.plain)
        .disabled(center.startableActivities.isEmpty)
      }
    }

    /// Ohne verbundenen Bildschirm ausgegraut, mit dem Grund darunter.
    private var classScreen: some View {
      Button {
        if unlock.isUnlocked {
          secondScreen.select(.classScreen)
        } else {
          showsOffer = true
        }
      } label: {
        QuickAccessTileLabel(
          title: String(localized: "quickAccess.classScreen"),
          subtitle: secondScreen.isConnected ? nil : String(localized: "secondScreen.disconnected"),
          systemImage: SecondScreenContent.classScreen.symbolName)
      }
      .buttonStyle(TileButtonStyle())
      .disabled(!secondScreen.isConnected)
      .opacity(secondScreen.isConnected ? 1 : 0.6)
    }

    private func sectionButton(_ section: AppSection) -> some View {
      Button {
        QuickAccessRouter.shared.show(section)
      } label: {
        QuickAccessTileLabel(title: section.title, systemImage: section.systemImage)
      }
      .buttonStyle(TileButtonStyle())
    }
  }
#endif
