import FrontstageCore
import SwiftUI

/// Bereich „Einrichten“. Systemstandard (`Form`); Gestaltung ist offen.
///
/// Der Rahmen steht **außerhalb** von `DataScopedRoot` (Entscheidung Bündel A/B): `DataLocationSettingsView`
/// mit dem Kopplungs-Sheet (QR) hält seinen Zustand in der Ansicht und im `DataLocationController`, so
/// dass ein Wechsel des Datenorts das Sheet mitten im Koppeln nicht abreißt. Alles, was an Daten hängt,
/// öffnet sich als Ziel mit eigenem `ScopedAppContent` und wird beim Wechsel neu aufgebaut.
///
/// Ablage und Stundenplan-Quelle folgen nach dem Datenort und öffnen sich als Ziel mit eigenem Datenbezug.
/// Die Ansicht der Stundenplan-Quelle ist selbst ein `Form` und deshalb ein `NavigationLink`-Ziel.
struct SetupView: View {
  let dataLocation: DataLocationController
  let account: MicrosoftAccount
  let services: ScopedServicesHolder
  /// Ergebnis von „Käufe wiederherstellen“; `nil`, solange nichts versucht wurde.
  @State private var restoreOutcome: RestoreOutcome?
  @State private var feedbackSession: FeedbackSession?
  @Environment(\.feedbackContext) private var feedbackContext

  var body: some View {
    NavigationStack {
      Form {
        Section {
          NavigationLink("setup.timetable.title") {
            scoped { TimetableEditorScreen() }
          }
          NavigationLink("setup.bellSchedule.title") {
            scoped { BellScheduleEditorScreen() }
          }
          NavigationLink("setup.nonTeaching.title") {
            scoped { NonTeachingPeriodsScreen() }
          }
          NavigationLink("setup.schoolYears.title") {
            scoped { SchoolYearSettingsScreen() }
          }
          // Klassen und Sitzpläne stehen seit 2026-12-17 im eigenen Bereich „Sitzpläne“ (UI-31), nicht mehr hier.
        }
        DataLocationSettingsView(
          controller: dataLocation, isOneDriveAvailable: account.isConfigured,
          accountUsername: { account.signedInUsername })
        EncryptionSettingsView(controller: dataLocation)
        Section {
          NavigationLink("setup.storage.title") {
            scoped { StorageSettingsScreen(account: account) }
          }
          // Nur „von Hand“ angeboten (Schulmanager abgeschaltet, ADR-0016): Eine Seite mit einer einzigen
          // Wahl wäre leer, darum entfällt der Eintrag.
          if TimetableSourceKind.availableCases.count > 1 {
            NavigationLink("timetableSource.title") {
              scoped { TimetableSourceSettingsView() }
            }
          }
        }
        Section {
          NavigationLink("setup.appearance.title") {
            scoped { AppearanceSettingsScreen() }
          }
        }
        Section {
          Button("purchase.restore") {
            Task {
              do {
                let unlock = ClassroomServices.shared.unlock
                try await unlock.restore()
                // Rückmeldung in jedem Fall (HIG): freigeschaltet oder kein Kauf unter dieser Apple-ID.
                restoreOutcome = unlock.isUnlocked ? .restored : .nothingFound
              } catch {
                restoreOutcome = .failed
              }
            }
          }
          switch restoreOutcome {
          case .restored:
            Label("purchase.restore.unlocked", systemImage: "checkmark.circle")
          case .nothingFound:
            Label("purchase.restore.nothingFound", systemImage: "info.circle")
          case .failed:
            // Wort in Textfarbe, Signalfarbe nur im Symbol (UI-11).
            InlineErrorLabel(Text("purchase.restore.failed"))
          case nil:
            EmptyView()
          }
        } header: {
          HStack {
            Text("setup.purchase.title")
            Spacer()
            HelpButton(topic: .purchase)
          }
        } footer: {
          Text("purchase.offer.note")
        }
        UsageSettingsSection()
        Section {
          NavigationLink("help.center.title") {
            HelpCenterView { kind in startFeedback(kind: kind, topic: nil) }
          }
        }
      }
      .formStyle(.grouped)
      .settingsPageWidth()
      .themedBackground()
      .navigationTitle(Text("app.section.setup"))
      .toolbar { ToolbarItem { HelpButton(topic: .gettingStarted) } }
      // Ziele der Hilfethemen (Hilfecenter und verwandte Themen) – der Stapel gehört hier.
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

  private func scoped<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
    EncryptionGate(controller: dataLocation) {
      ScopedAppContent(controller: dataLocation, services: services, content: content)
    }
  }
}

/// Ergebnis von „Käufe wiederherstellen“ unter „Einrichten › Kauf“.
private enum RestoreOutcome {
  case restored, nothingFound, failed
}
