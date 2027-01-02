import Foundation
import FrontstageCore

/// Woher der Player ein Video liest: eine Datei mit begrenztem Zugriff oder eine Adresse im Internet (FR-26).
@MainActor protocol VideoSource {
  var url: URL { get }
  /// Beendet den Zugriff; ein zweiter Aufruf tut nichts.
  func close()
}

extension ScopedFile: VideoSource {}

/// Videodatei oder Stream im Internet. Der Player lädt nur, was er zeigt; auf dem Gerät bleibt nichts liegen.
struct RemoteVideo: VideoSource {
  let url: URL
  func close() {}
}

/// Warum ein Video nicht läuft. Nur ein unbekanntes Format darf „andere App“ vorschlagen.
enum VideoLoadFailure: Error, Equatable {
  /// Keine Verbindung, Adresse gibt es nicht oder verlangt eine Anmeldung.
  case unreachable
  case format
  /// Ohne Anfang und Ende gibt es weder Ausschnitte noch eine Stelle zum Springen.
  case live

  /// Ordnet einen Fehler von AVFoundation ein: Der Netzfehler steckt oft erst im zugrunde liegenden Fehler.
  init(_ error: (any Error)?) {
    var current = error.map { $0 as NSError }
    // Begrenzt, damit eine Kette, die auf sich selbst zeigt, nicht endlos läuft.
    for _ in 0..<5 {
      guard let found = current else { break }
      if found.domain == NSURLErrorDomain {
        self = .unreachable
        return
      }
      current = found.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    self = .format
  }
}
