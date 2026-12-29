#if os(iOS)
  import Combine
  import FrontstageCore
  import SwiftUI

  /// Bereich „Heute“ am iPhone (UI-33): legt die Modelle je Datenort an (Muster wie `WorkTimeScreen`).
  struct PhoneTodayScreen: View {
    @Environment(DataStore.self) private var dataStore
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
      PhoneTodayHost(store: dataStore, now: environment.now)
    }
  }

  /// Stapel und Rückblick lesen denselben Speicher; ein Eintrag aus dem einen erscheint über `revision` im anderen.
  @MainActor private final class PhoneTodayModels {
    let workTime: WorkTimeModel
    let review: DayReviewModel

    init(store: DataStore, now: @escaping @MainActor () -> Date) {
      workTime = WorkTimeModel(store: store, now: now, calendar: .current)
      review = DayReviewModel(store: store, now: now, calendar: .current)
    }

    func reload() {
      workTime.reload()
      review.reload()
    }
  }

  private struct PhoneTodayHost: View {
    let store: DataStore
    let now: @MainActor () -> Date

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
      ModelHost { PhoneTodayModels(store: store, now: now) } content: { models in
        PhoneTodayView(model: models.workTime, review: models.review, stacks: .shared)
          .onChange(of: store.revision) { models.reload() }
          .onChange(of: scenePhase) { _, phase in
            if phase == .active { models.reload() }
          }
          // Swift-Hinweis: Die Meldung kommt auf einem beliebigen Thread; `receive(on:)` holt sie auf den Hauptthread.
          .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)
          ) { _ in models.reload() }
          // Bleibt „Heute“ offen, entsteht die nächste Lücke mit dem Beginn der nächsten Stunde: jede Minute nachsehen.
          .task {
            while !Task.isCancelled {
              do { try await Task.sleep(for: .seconds(60)) } catch { return }
              models.review.reload()
            }
          }
      }
    }
  }

  /// „Heute“ (UI-33): der Tag als Band mit der nächsten offenen Lücke (FR-20.10), darunter die Korrekturstapel
  /// (FR-20.11). Die Uhr steht als Leiste über den Tabs (`PhoneClockAccessory`).
  struct PhoneTodayView: View {
    let model: WorkTimeModel
    let review: DayReviewModel
    let stacks: GradingStackStore

    @State private var sheet: PhoneTodaySheet?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum PhoneTodaySheet: Identifiable {
      case addEntry, addStack
      case edit(WorkTimeEntry)

      var id: String {
        switch self {
        case .addEntry: "addEntry"
        case .addStack: "addStack"
        case .edit(let entry): entry.id.uuidString
        }
      }
    }

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init(model: WorkTimeModel, review: DayReviewModel, stacks: GradingStackStore) {
      self.model = model
      self.review = review
      self.stacks = stacks
    }

    var body: some View {
      NavigationStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 32) {
            DayReviewSection(model: review) { id in edit(id) }
            GradingStackSection(model: model, stacks: stacks) { sheet = .addStack }
              .padding(.horizontal, DayViewLayout.detailPadding)
          }
          // Seitlich ohne Rand: Die Tage wischen von Kante zu Kante und setzen ihren Rand selbst.
          .padding(.vertical, DayViewLayout.detailPadding)
          // Im Querformat bleibt der Inhalt eine lesbare Spalte.
          .frame(maxWidth: 600, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        .themedBackground()
        .navigationTitle(Text("phone.tab.today"))
        .toolbar {
          ToolbarItem {
            Button("workTime.add", systemImage: "plus") { sheet = .addEntry }
          }
          ToolbarItem { HelpButton(topic: .phone) }
        }
        .safeAreaInset(edge: .bottom) {
          // Die Animation gilt nur dem Hinweis, nicht dem Inhalt darüber.
          ZStack {
            if let action = review.lastAction {
              WorkTimeUndoBanner(
                id: action.id, text: Self.text(action), undo: { review.undoLast() },
                dismiss: { review.forgetLastAction() }
              )
              .transition(
                reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
            }
          }
          .animation(.default, value: review.lastAction?.id)
        }
        // Der Hinweis zählt seine Sekunden nur, solange er zu sehen ist; nach einem Bereichswechsel gilt er nicht mehr.
        .onDisappear { review.forgetLastAction() }
      }
      .sheet(item: $sheet) { item in
        switch item {
        case .addEntry: WorkTimeEntrySheet(model: model, entry: nil)
        case .addStack: GradingStackSheet(model: model, stacks: stacks)
        case .edit(let entry): WorkTimeEntrySheet(model: model, entry: entry)
        }
      }
      .alert(
        Text("workTime.error.title"), isPresented: errorShown,
        actions: { Button("workTime.ok") { clearErrors() } },
        message: { Text(LocalizedStringKey(errorKey ?? "workTime.error.save")) })
      // Eine gelungene Antwort im Rückblick ist auch zu spüren; das Zurücknehmen nicht.
      .sensoryFeedback(.success, trigger: review.lastAction?.id) { _, new in new != nil }
    }

    /// Tipp auf einen Eintrag im Band. Eine laufende Erfassung bedient die Uhr.
    private func edit(_ id: UUID) {
      guard let entry = model.entries.first(where: { $0.id == id }), entry.end != nil else { return }
      sheet = .edit(entry)
    }

    private var errorKey: String? { model.errorMessageKey ?? review.errorMessageKey }

    private var errorShown: Binding<Bool> {
      Binding(get: { errorKey != nil }, set: { if !$0 { clearErrors() } })
    }

    private func clearErrors() {
      model.clearError()
      review.clearError()
    }

    private static func text(_ action: DayReviewModel.LastAction) -> String {
      switch action {
      case .filled(let entry): String(localized: "review.undo.filled \(entry.activity.shortTitleText)")
      case .dismissed: String(localized: "review.undo.dismissed")
      }
    }
  }
#endif
