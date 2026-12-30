/// Nutzungszähler (Glossar, ADR-0029): die feste Liste dessen, was nach Zustimmung gezählt wird.
///
/// Die Rohwerte stehen wortgleich in `server/src/frontstage_service/usage_metrics.py`; ein Test vergleicht beide.
/// Ein neuer Fall ändert, worin eingewilligt wurde: Dann `UsageConsent.currentVersion` erhöhen, damit neu gefragt wird.
public enum UsageMetric: String, CaseIterable, Codable, Sendable {
  case sectionToday = "section.today"
  case sectionPreparation = "section.preparation"
  case sectionCoursePlan = "section.coursePlan"
  case sectionWorkTime = "section.workTime"
  case sectionSeatingPlans = "section.seatingPlans"
  case sectionWorkTimeReport = "section.workTimeReport"
  case setupTimetable = "setup.timetable"
  case setupMaterial = "setup.material"
  case materialOpen = "material.open"
  case quickAccessOpen = "quickAccess.open"
  case boardOpen = "board.open"
  case secondScreenConnect = "secondScreen.connect"
  case seatingGenerate = "seating.generate"
  case workTimePause = "workTime.pause"
  case gradingStackAdd = "gradingStack.add"
  case workTimeStartApp = "workTime.start.app"
  case workTimeStartCommand = "workTime.start.command"
  case workTimeStartSystem = "workTime.start.system"
  case errorMaterialUnavailable = "error.materialUnavailable"
  case errorSyncFailed = "error.syncFailed"
  case errorSignInRequired = "error.signInRequired"

  /// Zustände statt Handlungen: höchstens einmal je Woche, sonst zählte jedes Öffnen der App mit.
  public var isOncePerWeek: Bool { self == .setupTimetable || self == .setupMaterial }

  /// Geräte, an denen es das Gezählte gibt (am iPhone nur die Arbeitszeit, ADR-0025).
  public var platforms: Set<UsagePlatform> {
    switch self {
    case .sectionWorkTime, .workTimePause, .workTimeStartApp, .workTimeStartSystem, .errorSyncFailed,
      .errorSignInRequired:
      [.iPad, .mac, .iPhone]
    case .sectionWorkTimeReport, .gradingStackAdd: [.iPhone]
    default: [.iPad, .mac]
    }
  }
}

/// Wie oft etwas benutzt wurde, in drei Stufen statt als genaue Zahl.
public enum UsageBand: String, Codable, Sendable {
  case few = "1-2"
  case some = "3-9"
  case many = "10+"

  /// `nil` für null und weniger.
  public init?(count: Int) {
    switch count {
    case ..<1: return nil
    case 1...2: self = .few
    case 3...9: self = .some
    default: self = .many
    }
  }
}
