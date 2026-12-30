import FrontstageCore
import SwiftUI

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
        if phase == .active { activate() }
      }
      .onChange(of: section) { _, section in
        if let section { UsageRecorder.shared.record(section) }
      }
  }

  private func activate() {
    let recorder = UsageRecorder.shared
    guard recorder.isAvailable else { return }
    if recorder.isCounting {
      // Der Schnellzugriff zählt nur, wenn ihn jemand öffnet, nicht beim Zurückkehren in die App.
      if let section, section != .quickAccessOpen { recorder.record(section) }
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
    return Set(links.map(\.dayText))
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
      guard !recorder.hasAskedThisLaunch,
        UsagePromptRules.shouldAsk(consent: recorder.consent, activeDays: activeDays(), isTeaching: isTeaching())
      else { return }
      recorder.hasAskedThisLaunch = true
      isAsking = true
    }
  }

  /// Läuft gerade eine Stunde oder hängt ein Beamer am Gerät? Dann sieht womöglich die Klasse mit.
  private func isTeaching() -> Bool {
    let status = LessonStatusSource()
    status.bind(store: dataLocation.store)
    return status.current != nil || SecondScreenState.shared.isConnected
  }
}
