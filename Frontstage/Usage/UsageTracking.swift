import FrontstageCore
import SwiftUI
#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

extension AppSection {
  /// `nil`: „Einrichten“ wird nicht gezählt.
  var usageMetric: UsageMetric? {
    switch self {
    case .dayView: .sectionToday
    case .preparation: .sectionPreparation
    case .coursePlan: .sectionCoursePlan
    case .workTime: .sectionWorkTime
    case .seatingPlans: .sectionSeatingPlans
    case .setup: nil
    // Nur am iPad ein Eintrag der Leiste; am Mac zählt `QuickAccessPresenter.toggle()`.
    case .quickAccess: .quickAccessOpen
    }
  }
}

#if os(iOS)
  extension PhoneTab {
    var usageMetric: UsageMetric? {
      switch self {
      case .today: .sectionWorkTime
      case .report: .sectionWorkTimeReport
      case .setup: nil
      }
    }
  }
#endif

/// Bindeglied an der Wurzel (`RootView`, `PhoneRootView`): zählt Bereiche, sendet fällige Wochen und stellt einmal die
/// Frage nach Nutzungsdaten (FR-24). Tut nichts, solange die Funktion nicht freigeschaltet ist.
struct UsageTracking: ViewModifier {
  let dataLocation: DataLocationController
  let section: UsageMetric?

  @State private var isAsking = false
  @State private var wasInBackground = true
  @Environment(\.scenePhase) private var scenePhase

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(dataLocation: DataLocationController, section: UsageMetric?) {
    self.dataLocation = dataLocation
    self.section = section
  }

  func body(content: Content) -> some View {
    content
      // Eigener Hintergrund: ein Blatt am selben View wie andere Blätter verträgt SwiftUI nicht.
      .background { Color.clear.sheet(isPresented: $isAsking) { UsageConsentSheet() } }
      .onChange(of: scenePhase, initial: true) { _, phase in
        switch phase {
        case .active: activate()
        case .background: wasInBackground = true
        default: break
        }
      }
      .onChange(of: section) { _, section in
        if let section { UsageRecorder.shared.record(section) }
      }
  }

  private func activate() {
    let recorder = UsageRecorder.shared
    guard recorder.isAvailable else { return }
    recorder.readStored()
    if recorder.isCounting {
      // Kontrollzentrum oder ein anderes Fenster sind kein neues Öffnen. Bleibt die App über Wochen offen (Mac), zählt der
      // Bereich trotzdem einmal je Woche. Der Schnellzugriff zählt nur, wenn ihn jemand öffnet.
      if let section, section != .quickAccessOpen, wasInBackground || recorder.bandsThisWeek[section] == nil {
        recorder.record(section)
      }
      wasInBackground = false
      countSetup(recorder)
      Task { await recorder.sendDue() }
    }
    askIfDue(recorder)
  }

  private func countSetup(_ recorder: UsageRecorder) {
    let store = dataLocation.store
    if (try? store.timetable()) != nil { recorder.record(.setupTimetable) }
    if !materialDays().isEmpty { recorder.record(.setupMaterial) }
  }

  /// Tage der letzten zwölf Monate bis heute, denen Material zugeordnet ist.
  private func materialDays() -> Set<String> {
    let today = CalendarDay(Date(), calendar: .current)
    let links = (try? dataLocation.store.links(from: today.adding(days: -365), through: today)) ?? []
    let webLinks = (try? dataLocation.store.webLinks(from: today.adding(days: -365), through: today)) ?? []
    return Set(links.map(\.content.dayText)).union(webLinks.map(\.content.dayText))
  }

  /// Gelesen aus vorhandenen Daten: Vor der Zustimmung zählt die App nichts eigens dafür.
  private func activeDays() -> Int {
    let now = Date()
    let entries = (try? dataLocation.store.workTimeEntries()) ?? []
    let workDays = entries.filter { $0.start <= now }.map { CalendarDay($0.start, calendar: .current).storageText }
    return materialDays().union(workDays).count
  }

  private func askIfDue(_ recorder: UsageRecorder) {
    guard !recorder.hasAskedThisLaunch else { return }
    #if DEBUG
      if let mode = DebugLaunch.usage {
        recorder.hasAskedThisLaunch = true
        isAsking = mode != .on
        return
      }
    #endif
    // Erst die billige Prüfung: Meist ist längst geantwortet, dann müssen keine Einträge gelesen werden.
    guard UsagePromptRules.shouldAsk(consent: recorder.consent, activeDays: .max, isTeaching: false) else { return }
    Task {
      // Nicht mitten in den Start der App hinein.
      try? await Task.sleep(for: .seconds(2))
      // Über einem offenen Blatt ginge die Frage verloren; dann beim nächsten Aktivwerden.
      guard !recorder.hasAskedThisLaunch, !Self.hasOpenSheet,
        UsagePromptRules.shouldAsk(consent: recorder.consent, activeDays: activeDays(), isTeaching: isTeaching())
      else { return }
      recorder.hasAskedThisLaunch = true
      isAsking = true
    }
  }

  private static var hasOpenSheet: Bool {
    #if os(iOS)
      return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        .contains { $0.rootViewController?.presentedViewController != nil }
    #else
      return NSApplication.shared.windows.contains { $0.attachedSheet != nil }
    #endif
  }

  /// Läuft gerade eine Stunde oder hängt ein Beamer am Gerät? Dann sieht womöglich die Klasse mit.
  private func isTeaching() -> Bool {
    let status = LessonStatusSource()
    status.bind(store: dataLocation.store)
    let screen = SecondScreenState.shared
    return status.current != nil || screen.isConnected || screen.isMirroring
  }
}
