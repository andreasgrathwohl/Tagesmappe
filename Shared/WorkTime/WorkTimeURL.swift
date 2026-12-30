import Foundation
import FrontstageCore

/// Adressen `frontstage://worktime[/start/<raw>|/pause|/resume|/stop]` (FR-20.7): Tippen auf das Widget öffnet den Bereich; am Mac
/// sind die Widget-Knöpfe Links auf Starten und Stoppen, die die App ausführt.
enum WorkTimeURL {
  static let scheme = "frontstage"
  static let host = "worktime"

  enum Action: Equatable {
    case show
    case start(WorkActivity)
    case pause
    case resume
    case stop
  }

  /// `nil` für fremde Adressen (etwa die Rückkehr der Microsoft-Anmeldung) und unbekannte Pfade.
  static func action(for url: URL) -> Action? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      components.scheme?.lowercased() == scheme, components.host?.lowercased() == host
    else { return nil }
    let parts = components.path.split(separator: "/").map(String.init)
    switch parts.count {
    case 0:
      return .show
    case 1 where parts[0] == "stop":
      return .stop
    case 1 where parts[0] == "pause":
      return .pause
    case 1 where parts[0] == "resume":
      return .resume
    case 2 where parts[0] == "start":
      // Unbekannte Tätigkeit (neuere App-Fassung im Widget): nichts tun statt „Sonstiges“ zu starten.
      return WorkActivity(rawValue: parts[1]).map(Action.start)
    default:
      return nil
    }
  }

  /// Adresse zu `action`; Gegenstück zu `action(for:)`.
  static func url(for action: Action) -> URL {
    var components = URLComponents()
    components.scheme = scheme
    components.host = host
    switch action {
    case .show: components.path = ""
    case .start(let activity): components.path = "/start/\(activity.rawValue)"
    case .pause: components.path = "/pause"
    case .resume: components.path = "/resume"
    case .stop: components.path = "/stop"
    }
    // Die Teile sind feste ASCII-Wörter; die Adresse entsteht immer.
    return components.url ?? URL(string: "\(scheme)://\(host)")!
  }
}
