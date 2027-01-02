import FrontstageCore
import Foundation

/// Was ein Tipp auf eine Material-Zeile auslöst. Die Naht zu Teilplan 06: `.viewer` zeigt die Datei
/// im eigenen Betrachter, solange `AppEnvironment.viewerAvailable` gesetzt ist.
enum MaterialOpenAction: Equatable {
  case viewer(MaterialLinkItem)
  case open(MaterialReference)
  /// YouTube und Websites öffnen vorerst außerhalb der App (FR-26, FR-27).
  case browse(URL)
  case unavailable(MaterialReference)
}
