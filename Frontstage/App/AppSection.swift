import SwiftUI

/// Die sechs Bereiche der App (Tab- bzw. Seitenleiste). „Einrichten“ bleibt der letzte (UI-23), „Sitzpläne“ steht
/// davor (UI-31). Die Reihenfolge der Fälle ist die der Leiste und der Kürzel ⌘1 bis ⌘6 am Mac (UI-26.1).
enum AppSection: String, CaseIterable, Hashable {
  case dayView
  case preparation
  case coursePlan
  case workTime
  case seatingPlans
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
    case .seatingPlans: "app.section.seatingPlans"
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
    // Dasselbe Symbol wie der Knopf „Sitzplan“ der Smartboard-Leiste (`SecondScreenContent+Labels`).
    case .seatingPlans: "rectangle.grid.3x2"
    case .setup: "gearshape"
    }
  }
}
