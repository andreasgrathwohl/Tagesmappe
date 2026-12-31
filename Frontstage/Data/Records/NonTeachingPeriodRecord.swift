import Foundation
import SwiftData

/// Unterrichtsfreier Zeitraum (Ferien, Studientage). `fromText`/`toText` im Format `yyyy-MM-dd`.
@Model
final class NonTeachingPeriodRecord {
  var id: UUID = UUID()
  var createdAt: Date = Date.now
  var fromText: String = ""
  var toText: String = ""
  var title: String = ""
  /// Herkunft (FR-7.1), seit Schemaversion 3: `nil` = von Hand, `"imported"` = aus dem Ferienkalender übernommen.
  /// Gleicher Name wie in `NonTeachingPeriodPayload`; lesen und schreiben über `makePeriod()`/`apply(_:)`.
  var originRaw: String?
  /// Verschlüsselter Inhalt (ADR-0031); ist er gesetzt, sind die Inhaltsfelder oben leer. Zugriff nur über `content`.
  var sealedContent: Data?

  init(fromText: String = "", toText: String = "", title: String = "") {
    self.fromText = fromText
    self.toText = toText
    self.title = title
  }
}
