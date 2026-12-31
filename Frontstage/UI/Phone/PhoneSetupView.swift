#if os(iOS)
  import FrontstageCore
  import SwiftUI
  import UIKit

  /// „Einrichten“ am iPhone (UI-32): Datenort, Erinnerung, Schuljahre, Hilfe. Stundenplan, Zeitraster und Material
  /// richtet man an iPad oder Mac ein; sie kommen über den Datenort hierher.
  ///
  /// Wie `SetupView` steht der Rahmen außerhalb des Datenorts, damit ein Wechsel das Blatt zum Koppeln nicht abreißt.
  struct PhoneSetupView: View {
    let dataLocation: DataLocationController
    let account: MicrosoftAccount
    let services: ScopedServicesHolder

    @State private var feedbackSession: FeedbackSession?
    @Environment(\.feedbackContext) private var feedbackContext

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init(dataLocation: DataLocationController, account: MicrosoftAccount, services: ScopedServicesHolder) {
      self.dataLocation = dataLocation
      self.account = account
      self.services = services
    }

    var body: some View {
      NavigationStack {
        Form {
          DataLocationSettingsView(
            controller: dataLocation, isOneDriveAvailable: account.isConfigured,
            accountUsername: { account.signedInUsername })
          EncryptionSettingsView(controller: dataLocation, allowsTurningOn: false)
          Section {
            // Welche Daten auf dem Telefon liegen, hängt vom Datenort ab (ADR-0025).
            Text(dataLocation.location == .oneDrive ? "phone.setup.scope.oneDrive" : "phone.setup.scope.iCloud")
              .fixedSize(horizontal: false, vertical: true)
          } header: {
            Text("phone.setup.scope.title")
          }
          ReviewReminderSection(dataLocation: dataLocation)
          Section {
            NavigationLink("setup.schoolYears.title") {
              EncryptionGate(controller: dataLocation) {
                ScopedAppContent(controller: dataLocation, services: services) { SchoolYearSettingsScreen() }
              }
            }
          } footer: {
            Text("phone.setup.elsewhere")
          }
          UsageSettingsSection()
          Section {
            NavigationLink("help.center.title") {
              HelpCenterView { kind in startFeedback(kind: kind, topic: nil) }
            }
          }
        }
        .themedBackground()
        .navigationTitle(Text("app.section.setup"))
        .toolbar { ToolbarItem { HelpButton(topic: .phone) } }
        .navigationDestination(for: HelpTopic.self) { topic in
          if let article = HelpLibrary.shared.article(for: topic) {
            HelpArticleView(article: article) { shown in startFeedback(kind: .issue, topic: shown) }
          }
        }
        // Eigener Hintergrund: ein Blatt am selben View wie andere Blätter verträgt SwiftUI nicht.
        .background { Color.clear.feedbackSheet($feedbackSession) }
      }
    }

    private func startFeedback(kind: FeedbackKind, topic: HelpTopic?) {
      feedbackSession = FeedbackStarter.start(kind: kind, topic: topic, context: feedbackContext)
    }
  }

  /// Abendliche Erinnerung (FR-20.12): Vorgabe aus; die Erlaubnis des Systems wird erst beim Einschalten erfragt.
  private struct ReviewReminderSection: View {
    let dataLocation: DataLocationController

    @AppStorage(ReviewReminder.enabledKey) private var isEnabled = false
    @AppStorage(ReviewReminder.minutesKey) private var minutes = ReviewReminder.defaultMinutes
    @State private var isDenied = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init(dataLocation: DataLocationController) {
      self.dataLocation = dataLocation
    }

    var body: some View {
      Section {
        Toggle("review.reminder.toggle", isOn: enabledBinding)
        if isEnabled {
          DatePicker("review.reminder.time", selection: timeBinding, displayedComponents: .hourAndMinute)
        }
        if isDenied {
          InlineErrorLabel(Text("review.reminder.denied"))
          Button("review.reminder.openSettings") {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
          }
        }
      } footer: {
        Text("review.reminder.footer")
      }
      // Beim Erscheinen und bei der Rückkehr aus den Einstellungen des Systems nachsehen.
      .task(id: scenePhase) {
        if scenePhase == .active, isEnabled { isDenied = await ReviewReminder.shared.isDenied() }
      }
    }

    private var enabledBinding: Binding<Bool> {
      Binding(
        get: { isEnabled },
        set: { wanted in
          isEnabled = wanted
          isDenied = false
          Task { @MainActor in
            if wanted, await !ReviewReminder.shared.requestPermission() {
              // Ohne Erlaubnis käme nie eine Erinnerung: Der Schalter soll das nicht vortäuschen.
              isEnabled = false
              isDenied = true
            }
            await ReviewReminder.shared.refresh(store: dataLocation.store)
          }
        })
    }

    /// Uhrzeit als Datum von heute; gespeichert werden Minuten seit Mitternacht.
    private var timeBinding: Binding<Date> {
      Binding(
        get: {
          Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        },
        set: { date in
          let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
          minutes = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
          Task { @MainActor in await ReviewReminder.shared.refresh(store: dataLocation.store) }
        })
    }
  }
#endif
