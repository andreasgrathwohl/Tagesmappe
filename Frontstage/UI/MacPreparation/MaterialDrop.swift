import Foundation
import FrontstageCore

#if os(macOS)
  import CoreTransferable
  import UniformTypeIdentifiers
#endif

/// Was auf eine Karte des Wochenrasters gezogen wird (UI-29.3, FR-4.3): eine Datei aus einem freigegebenen Ordner
/// (aus dem Regal oder direkt aus dem Finder), ein OneDrive-Eintrag aus dem Regal als fertiger Verweis oder eine andere
/// Karte, deren Vorbereitung hierher soll (FR-8.1).
///
/// Der Typ selbst ist plattformneutral, damit das Zuordnen (`assign(_:to:actions:)`) auch im Testziel (iPad-Simulator)
/// läuft. Ziehbar (`Transferable`) ist er nur am Mac: Den eigenen Datentyp `com.frontstage.material-reference`
/// deklariert nur das macOS-Ziel (`project.yml`, `UTExportedTypeDeclarations`).
///
/// Swift-Hinweis: Ein `enum` mit angehängten Werten bekommt `Codable` vom Compiler erzeugt, wenn alle angehängten
/// Werte `Codable` sind (`URL`, `MaterialReference`).
enum MaterialDrop: Hashable, Codable, Sendable {
  case file(URL)
  case reference(MaterialReference)
  case lesson(LessonKey)

  /// Die Datei, wenn es eine ist.
  var fileURL: URL? {
    if case .file(let url) = self { return url }
    return nil
  }

  /// Der Verweis, wenn es einer ist.
  var materialReference: MaterialReference? {
    if case .reference(let reference) = self { return reference }
    return nil
  }

  /// Die Stunde, deren Vorbereitung gezogen wird. Verschoben wird sie über `PreparationMoveModel`, nicht über `assign`.
  var lessonKey: LessonKey? {
    if case .lesson(let key) = self { return key }
    return nil
  }

  /// Ordnet Gezogenes der Stunde zu: Dateien über `assign(fileURLs:to:)` (prüft die Freigaben), Verweise über
  /// `assign(references:to:)`. Liefert beim ersten Fehler den Hinweis für die Oberfläche (wie `MaterialDropTarget`),
  /// sonst `nil`. Bereits Zugeordnetes bleibt bei einem Fehler stehen (wie in `LessonActions`).
  @MainActor static func assign(
    _ drops: [MaterialDrop], to key: LessonKey, actions: LessonActions
  ) async -> PreparationNotice? {
    let urls = drops.compactMap(\.fileURL)
    let references = drops.compactMap(\.materialReference)
    do throws(AssignError) {
      if !urls.isEmpty { try await actions.assign(fileURLs: urls, to: key) }
      if !references.isEmpty { try await actions.assign(references: references, to: key) }
    } catch {
      return PreparationNotice(error)
    }
    return nil
  }
}

#if os(macOS)
  extension UTType {
    /// Ein OneDrive-Verweis aus dem Materialregal oder eine Stunde des Wochenrasters (nur innerhalb der App gezogen).
    static let frontstageMaterialReference = UTType(exportedAs: "com.frontstage.material-reference")
  }

  /// Swift-Hinweis: `transferRepresentation` zählt die Wege in der Reihenfolge der Vorliebe auf. Verweis und Stunde reisen
  /// als JSON im eigenen Datentyp (`CodableRepresentation`), eine Datei über die eingebaute Darstellung von `URL`
  /// (`ProxyRepresentation`). Darüber nimmt das Ablageziel auch Dateien aus dem Finder an, die nur als URL kommen.
  /// `exportingCondition` sorgt dafür, dass jeder Fall nur auf seinem Weg hinausgeht.
  extension MaterialDrop: Transferable {
    static var transferRepresentation: some TransferRepresentation {
      CodableRepresentation(contentType: .frontstageMaterialReference)
        .exportingCondition { drop in drop.fileURL == nil }
      ProxyRepresentation { (drop: MaterialDrop) throws -> URL in
        guard let url = drop.fileURL else { throw CocoaError(.fileNoSuchFile) }
        return url
      } importing: { (url: URL) in
        MaterialDrop.file(url)
      }
      .exportingCondition { drop in drop.fileURL != nil }
    }
  }
#endif
