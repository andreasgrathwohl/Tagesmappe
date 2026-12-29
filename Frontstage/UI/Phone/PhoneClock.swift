#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Legt das Modell der Uhr je Datenort an und hält es aktuell; gemeinsam für Leiste und Blatt.
  struct PhoneClockHost<Content: View>: View {
    private let content: (WorkTimeModel) -> Content

    @Environment(DataStore.self) private var dataStore
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase

    init(@ViewBuilder content: @escaping (WorkTimeModel) -> Content) { self.content = content }

    var body: some View {
      let store = dataStore
      let now = environment.now
      ModelHost { WorkTimeModel(store: store, now: now, calendar: .current) } content: { model in
        content(model)
          .onChange(of: store.revision) { model.reload() }
          .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload() }
          }
          .alert(
            Text("workTime.error.title"),
            isPresented: Binding(get: { model.errorMessageKey != nil }, set: { if !$0 { model.clearError() } }),
            actions: { Button("workTime.ok") { model.clearError() } },
            message: { Text(LocalizedStringKey(model.errorMessageKey ?? "workTime.error.save")) })
      }
    }
  }

  /// Die Uhr als Leiste über den Tabs (UI-33), wie „Jetzt läuft“ in Musik: in jedem Bereich zu sehen, ein Tipp stoppt.
  /// Ein Tipp auf den Text öffnet die Uhr mit allen Tätigkeiten, Klasse und Fach.
  struct PhoneClockAccessory: View {
    let model: WorkTimeModel
    let onOpen: @MainActor () -> Void

    @Environment(\.themeStyle) private var style

    // Swift-Hinweis: Explizit, weil die private Eigenschaft den erzeugten Initialisierer privat macht.
    init(model: WorkTimeModel, onOpen: @escaping @MainActor () -> Void) {
      self.model = model
      self.onOpen = onOpen
    }

    var body: some View {
      HStack(spacing: 8) {
        Button {
          onOpen()
        } label: {
          HStack(spacing: 8) {
            if let running = model.running {
              runningLabel(running)
            } else {
              Text("phone.clock.title")
              Spacer(minLength: 0)
            }
          }
          .frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("phone.clock.hint"))
        // Swift-Hinweis: Bei Bedienungshilfe-Größen zeigt langes Drücken den Inhalt groß in der Bildschirmmitte.
        .accessibilityShowsLargeContentViewer {
          if let running = model.running {
            Label(running.activity.title, systemImage: running.activity.systemImage)
          } else {
            Label("phone.clock.title", systemImage: "clock")
          }
        }

        if let running = model.running {
          Button {
            model.stop()
          } label: {
            symbol("stop.fill")
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text("workTime.stop.named \(running.activity.titleText)"))
          .accessibilityShowsLargeContentViewer { Label("workTime.stop", systemImage: "stop.fill") }
        } else {
          Menu {
            let quick = model.quickActivities(limit: 3)
            Section {
              ForEach(quick, id: \.self) { startButton($0) }
            }
            Section {
              ForEach(model.startableActivities.filter { !quick.contains($0) }, id: \.self) { startButton($0) }
            }
          } label: {
            symbol("play.fill")
          }
          .accessibilityLabel(Text("phone.clock.start"))
          .accessibilityShowsLargeContentViewer { Label("phone.clock.start", systemImage: "play.fill") }
        }
      }
      .scaledFont(.action, weight: .semibold)
      .foregroundStyle(style.text)
      .padding(.leading, 16)
      .padding(.trailing, 4)
      // Das System gibt der Leiste eine feste Höhe. Größere Schrift zeigt die Uhr, die ein Tipp öffnet.
      .dynamicTypeSize(...DynamicTypeSize.xxLarge)
      // Ein Start oder Stopp ist auch zu spüren.
      .sensoryFeedback(.impact, trigger: model.running?.id)
    }

    @ViewBuilder private func runningLabel(_ running: WorkTimeEntry) -> some View {
      Circle()
        .fill(running.activity.color(style))
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
      // Swift-Hinweis: `ViewThatFits` nimmt die erste Variante, die passt – auf schmalen Geräten ohne Klasse.
      ViewThatFits(in: .horizontal) {
        Text(verbatim: Self.title(running))
        Text(running.activity.shortTitle)
      }
      .lineLimit(1)
      Spacer(minLength: 4)
      // Swift-Hinweis: `TimelineView(.periodic(from:by:))` zeichnet seinen Inhalt jede Sekunde neu, ohne Timer.
      TimelineView(.periodic(from: .now, by: 1)) { context in
        Text(verbatim: WorkTimeFormat.clock(seconds: running.duration(now: context.date)))
          .monospacedDigit()
          .fixedSize()
          .accessibilityLabel(
            Text(verbatim: WorkTimeFormat.duration(minutes: Int(running.duration(now: context.date) / 60))))
          .accessibilityAddTraits(.updatesFrequently)
      }
    }

    private func startButton(_ activity: WorkActivity) -> some View {
      Button(activity.title, systemImage: activity.systemImage) {
        model.start(activity, schoolClassText: nil, subjectText: nil)
      }
    }

    private func symbol(_ name: String) -> some View {
      Image(systemName: name)
        .foregroundStyle(style.background)
        .frame(width: 36, height: 36)
        .background(Circle().fill(style.accent))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }

    /// „Korrektur · 8b“.
    private static func title(_ running: WorkTimeEntry) -> String {
      [running.activity.shortTitleText, running.schoolClassText].compactMap { $0 }.filter { !$0.isEmpty }
        .joined(separator: " · ")
    }
  }

  /// Die Uhr als Blatt (UI-33): Klasse und Fach wählen, alle Tätigkeiten als Kacheln, laufende Erfassung groß.
  struct PhoneClockSheet: View {
    let model: WorkTimeModel

    @Environment(\.dismiss) private var dismiss

    // Swift-Hinweis: Explizit, weil die private Eigenschaft den erzeugten Initialisierer privat macht.
    init(model: WorkTimeModel) { self.model = model }

    var body: some View {
      NavigationStack {
        ScrollView {
          WorkTimeClockCard(model: model, compact: true)
            .padding(DayViewLayout.detailPadding)
        }
        .themedBackground()
        .navigationTitle(Text(model.running == nil ? "phone.clock.title" : "app.section.workTime"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("workTime.done") { dismiss() }
          }
        }
      }
      // Gestartet oder gewechselt: Weiter geht es in der Leiste. Nach „Stoppen“ bleibt das Blatt für den nächsten Start.
      .onChange(of: model.running?.id) { _, new in
        if new != nil { dismiss() }
      }
    }
  }
#endif
