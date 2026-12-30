import Foundation
import FrontstageCore
import Observation

/// Was der Schnellzugriff in „Heute“ öffnen lässt (FR-23): eine Stunde, ihre Tafel oder ein Material.
enum QuickAccessRequest: Hashable {
  case lesson(LessonKey)
  case board(LessonKey)
  case material(linkID: UUID, key: LessonKey)

  /// Die Stunde, die dafür gewählt wird.
  var key: LessonKey {
    switch self {
    case .lesson(let key), .board(let key), .material(_, let key): key
    }
  }
}

/// Leitet Wünsche aus dem Schnellzugriff an die Stelle, die sie schon erfüllen kann: Alles zu einer Stunde öffnet
/// „Heute“ – es gibt keinen zweiten Gastgeber für Anzeige und Tafel.
///
/// Ein Wunsch hat bis zu drei Teile mit je einem Abnehmer: Bereich (`QuickAccessNavigation` an der Wurzel), Stunde
/// (`DayView`), Suchfeld (`QuickAccessView`). Die TabView hält besuchte Bereiche am Leben, also sehen alle denselben
/// Zähler; jeder verbraucht nur seinen Teil und liest oder löscht nie den eines anderen (wie `LessonStatusSource`).
///
/// Am iPad gibt es einen für die App (`shared`), am Mac je Fenster einen eigenen (`QuickAccessPresenter`): Sonst öffnete
/// ⌘K in einem Fenster das Material auch in allen anderen.
@MainActor @Observable final class QuickAccessRouter {
  static let shared = QuickAccessRouter()

  /// Steigt mit jedem Wunsch; Ansichten reagieren hierauf, damit derselbe Wunsch zweimal auch zweimal auslöst.
  private(set) var requestID = 0

  // Swift-Hinweis: `@ObservationIgnored` nimmt die Teile aus der Beobachtung – gemeldet wird nur `requestID`.
  @ObservationIgnored private var pendingSection: AppSection?
  @ObservationIgnored private var pendingLesson: QuickAccessRequest?
  @ObservationIgnored private var pendingSearch = false

  init() {}

  /// Öffnet Stunde, Tafel oder Material in „Heute“.
  func open(_ request: QuickAccessRequest) {
    pendingSection = .dayView
    pendingLesson = request
    requestID += 1
  }

  /// Wechselt nur den Bereich. Ein noch offener Stundenwunsch verfällt: Er käme sonst später unerwartet.
  func show(_ section: AppSection) {
    pendingSection = section
    pendingLesson = nil
    requestID += 1
  }

  /// ⌘K: Schnellzugriff zeigen und das Suchfeld ansteuern.
  func startSearch() {
    pendingSearch = true
    show(.quickAccess)
  }

  /// Nur die Wurzel: gibt den gewünschten Bereich genau einmal her.
  func takePendingSection() -> AppSection? {
    defer { pendingSection = nil }
    return pendingSection
  }

  /// Nur `DayView`: gibt den Stundenwunsch genau einmal her.
  func takePendingLesson() -> QuickAccessRequest? {
    defer { pendingLesson = nil }
    return pendingLesson
  }

  /// Nur `QuickAccessView`: gibt den Suchwunsch genau einmal her.
  func takePendingSearch() -> Bool {
    defer { pendingSearch = false }
    return pendingSearch
  }
}
