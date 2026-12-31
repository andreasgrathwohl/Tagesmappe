import Foundation
import FrontstageCore

/// Verschlüsselt, was nur auf diesem Gerät liegt: Buch des Abgleichs, Entwürfe, Warteliste, Zwischenstände, Schnappschuss für das Widget
/// (NFR-5, ADR-0032). Braucht kein Einschalten und keinen Wiederherstellungscode: Der Schlüssel verlässt das Gerät nie, und was damit
/// verschlüsselt ist, lässt sich neu bilden.
///
/// Liegt in `Shared/`, weil das Widget den Schnappschuss liest, den die App schreibt.
struct LocalSealer: Sendable {
  enum Failure: Error {
    /// Der Schlüsselbund ist gerade nicht lesbar, etwa vor dem ersten Entsperren. Dann lieber nicht schreiben als lesbar schreiben.
    case keyUnavailable
  }

  static let shared = LocalSealer(key: LocalKey())

  private let sealer: @Sendable () -> (any ContentSealer)?

  init(key: LocalKey) { sealer = { key.sealer() } }

  /// Für Tests: fester Schlüssel oder keiner.
  init(sealer: (any ContentSealer)?) { self.sealer = { sealer } }

  /// `name` bindet den Inhalt an seine Ablage; er muss beim Lesen derselbe sein.
  func seal(_ plain: Data, name: String) throws -> Data {
    guard let sealer = sealer() else { throw Failure.keyUnavailable }
    return try sealer.seal(plain, as: .local(name))
  }

  /// Gibt Lesbares aus älteren Versionen unverändert zurück; das nächste Schreiben ersetzt es. `nil`: nicht zu öffnen.
  func open(_ stored: Data, name: String) -> Data? {
    guard SealedFrame.isSealed(stored) else { return stored }
    return try? sealer()?.open(stored, as: .local(name))
  }

  /// Verschlüsselt, und der Schlüsselbund ist gerade nicht lesbar: weder „keine Datei“ noch überschreiben.
  func isLocked(_ stored: Data) -> Bool { SealedFrame.isSealed(stored) && sealer() == nil }

  func read(_ url: URL, name: String) -> Data? {
    (try? Data(contentsOf: url)).flatMap { open($0, name: name) }
  }

  /// Schreibt atomar: Ein Abbruch lässt die alte Datei unversehrt.
  func write(_ plain: Data, to url: URL, name: String) throws {
    try seal(plain, name: name).write(to: url, options: .atomic)
  }
}
