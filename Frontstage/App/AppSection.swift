import SwiftUI

/// Die fünf Bereiche der App (Tab- bzw. Seitenleiste).
enum AppSection: String, CaseIterable, Hashable {
  case dayView
  case preparation
  case coursePlan
  case workTime
  case setup

  /// Startbereich: ohne Stundenplan gibt es nichts anzuzeigen – dann Einrichten; sonst „Heute“.
  /// Am iPad ist das die Tagesansicht, am Mac die Übersicht (FR-4.1, UI-29 „C als Startbildschirm“).
  /// `isMac` bleibt als Parameter, damit eine spätere Plattformweiche hier und nicht im Aufrufer steht.
  static func initial(isMac: Bool, hasTimetable: Bool) -> AppSection {
    guard hasTimetable else { return .setup }
    return .dayView
  }

  /// Schlüssel in `Localizable.xcstrings`.
  var titleKey: LocalizedStringKey {
    switch self {
    case .dayView: "app.section.dayView"
    case .preparation: "app.section.preparation"
    case .coursePlan: "app.section.coursePlan"
    case .workTime: "app.section.workTime"
    case .setup: "app.section.setup"
    }
  }

  /// SF-Symbol als Systemstandard; die Wahl der Symbole ist eine offene Gestaltungskategorie.
  var systemImage: String {
    switch self {
    case .dayView: "calendar.day.timeline.left"
    case .preparation: "tray.full"
    case .coursePlan: "calendar"
    case .workTime: "clock"
    case .setup: "gearshape"
    }
  }
}
