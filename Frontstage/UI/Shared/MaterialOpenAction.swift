import FrontstageCore
import Foundation

/// Was ein Tipp auf eine Material-Zeile auslöst. Die Naht zu Teilplan 06: `.viewer` zeigt die Datei
/// im eigenen Betrachter, solange `AppEnvironment.viewerAvailable` gesetzt ist.
enum MaterialOpenAction: Equatable {
  case viewer(MaterialLinkItem)
  case open(MaterialReference)
  /// Websites öffnen vorerst außerhalb der App (FR-27), YouTube nur ohne Schlüssel (FR-26).
  case browse(URL)
  case unavailable(MaterialReference)
}
