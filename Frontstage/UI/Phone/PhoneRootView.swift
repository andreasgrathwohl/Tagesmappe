#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Bereiche der iPhone-App (UI-32).
  enum PhoneTab: String, Hashable {
    case today, report, setup
  }

  /// Wurzel der Oberfläche am iPhone (ADR-0025, UI-32, UI-33): nur die Arbeitszeit, in drei Bereichen. Kein Zweitbildschirm,
  /// kein Material und kein Abruf des Stundenplans – das bleibt an iPad und Mac.
  ///
  /// Wie in `RootView` steht die Leiste außerhalb des Datenorts; nur der Inhalt eines Bereichs hängt daran.
  struct PhoneRootView: View {
    private let dataLocation: DataLocationController
    private let account: MicrosoftAccount
    @State private var services: ScopedServicesHolder
    @State private var selection: PhoneTab
    @State private var support = SupportCoordinator.shared
    @State private var showsClock = false
    @Environment(\.scenePhase) private var scenePhase

    init(
      dataLocation: DataLocationController, account: MicrosoftAccount, network: NetworkMonitor,
      sourceCoordinators: SourceCoordinatorHolder
    ) {
      self.dataLocation = dataLocation
      self.account = account
      _services = State(
        initialValue: ScopedServicesHolder(
          account: account, network: network, dataLocation: dataLocation,
          sourceCoordinators: sourceCoordinators))
      var initial = PhoneTab.today
      #if DEBUG
        // Nur für die Bildschirmfotos im CI-Lauf (`-FrontstagePhoneTab report`).
        if let requested = DebugLaunch.phoneTab { initial = requested }
      #endif
      _selection = State(initialValue: initial)
    }

    var body: some View {
      TabView(selection: $selection) {
        Tab("phone.tab.today", systemImage: "sun.max", value: PhoneTab.today) {
          EncryptionGate(controller: dataLocation) {
            ScopedAppContent(controller: dataLocation, services: services) { PhoneTodayScreen() }
          }
            .fontDesign(.rounded)
        }
        Tab("phone.tab.report", systemImage: "chart.bar", value: PhoneTab.report) {
          EncryptionGate(controller: dataLocation) {
            ScopedAppContent(controller: dataLocation, services: services) { WorkTimeScreen(layout: .report) }
          }
            .fontDesign(.rounded)
        }
        Tab(AppSection.setup.titleKey, systemImage: AppSection.setup.systemImage, value: PhoneTab.setup) {
          PhoneSetupView(dataLocation: dataLocation, account: account, services: services)
            .fontDesign(.rounded)
        }
      }
      // Die Uhr über den Tabs (UI-33), in jedem Bereich gleich. Swift-Hinweis: `tabViewBottomAccessory` (iOS 26) setzt
      // eine Leiste aus Glas über die Tab-Leiste; der Inhalt der Bereiche weicht ihr von selbst aus.
      .tabViewBottomAccessory {
        ScopedAppContent(controller: dataLocation, services: services) {
          PhoneClockHost { PhoneClockAccessory(model: $0) { showsClock = true } }
        }
        .fontDesign(.rounded)
      }
      .tabBarMinimizeBehavior(.never)
      // Vor `.appTheme`, damit das Blatt das Erscheinungsbild erbt; am eigenen Hintergrund, siehe unten.
      .background {
        Color.clear.sheet(isPresented: $showsClock) {
          ScopedAppContent(controller: dataLocation, services: services) {
            PhoneClockHost { PhoneClockSheet(model: $0) }
          }
          .fontDesign(.rounded)
          .presentationDetents([.medium, .large])
        }
      }
      .modifier(EncryptionWatch(controller: dataLocation))
      .environment(account)
      .environment(dataLocation)
      .environment(\.feedbackContext, .app(dataLocation: dataLocation))
      .onAppear { support.context = .app(dataLocation: dataLocation) }
      .modifier(UsageTracking(dataLocation: dataLocation, section: selection.usageMetric))
      .modifier(UnlockRefresh())
      .appTheme(store: dataLocation.store, unlock: ClassroomServices.shared.unlock)
      .sheet(isPresented: $support.showsHelpCenter, onDismiss: { support.helpCenterDidDismiss() }) {
        HelpSheet(root: .center) { kind, _ in support.requestFeedbackFromHelpCenter(kind: kind) }
      }
      // Eigener Hintergrund: ein Blatt am selben View wie das Hilfecenter-Blatt verträgt SwiftUI nicht.
      .background { Color.clear.feedbackSheet($support.feedbackSession) }
      .environment(\.showSetup, ShowSectionAction(.setup) { selection = .setup })
      // Widget und Live-Aktivität führen nach „Heute“, Blätter („Einträge“, „Nachtragen“) öffnet die Auswertung.
      .onChange(of: WorkTimeCommandCenter.shared.requestID, initial: true) { _, _ in
        // Ein offenes Uhr-Blatt verdeckte den Bereich und hielte dessen Blätter zurück.
        if WorkTimeCommandCenter.shared.pendingAction != nil { showsClock = false }
        switch WorkTimeCommandCenter.shared.pendingAction {
        case .showSection:
          selection = .today
          WorkTimeCommandCenter.shared.pendingAction = nil
        case .addEntry, .showEntries:
          selection = .report
        case nil:
          break
        }
      }
      // Die Erinnerung (FR-20.12) hängt an Stundenplan, Einträgen und Datum: neu planen beim Aktivwerden, beim Gehen
      // und nach jeder Änderung.
      .onChange(of: scenePhase, initial: true) { _, phase in
        if phase != .inactive { planReminder() }
      }
      .onChange(of: dataLocation.store.revision) { planReminder() }
      .onChange(of: dataLocation.generation) { planReminder() }
    }

    private func planReminder() {
      let store = dataLocation.store
      Task { await ReviewReminder.shared.refresh(store: store) }
    }
  }
#endif
