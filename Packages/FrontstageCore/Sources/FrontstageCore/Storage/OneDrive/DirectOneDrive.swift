import Foundation

/// Zustand der Fassung eines direkt gewählten Materials im Zwischenspeicher der App.
public enum DirectCacheState: Hashable, Sendable {
  /// Keine Fassung gespeichert.
  case none
  /// Gespeichert und so neu wie der zuletzt bekannte Stand in OneDrive.
  case current
  /// Gespeichert, aber OneDrive meldete zuletzt einen neueren Stand (anderer eTag).
  case stale
}

/// Öffnen-Weg für direkt gewähltes Material: der gewöhnliche Weg des Routers oder die OneDrive-Webadresse.
public enum DirectOpenRoute: Hashable, Sendable {
  case route(OpenRoute)
  /// Die Webadresse der Datei im System öffnen (OneDrive-App oder Browser); nie eine Kopie übergeben (FR-3.4).
  case webAddress
}

/// Was nach einer Arbeit am Spiegel der Notizen nach OneDrive zurück muss (Pfade relativ zum Ordner des Dokuments).
public struct DirectMirrorChanges: Hashable, Sendable {
  /// Neu oder geändert: hochladen.
  public var uploads: [String]
  /// Verschwunden: in OneDrive löschen.
  public var deletions: [String]

  public init(uploads: [String], deletions: [String]) {
    self.uploads = uploads
    self.deletions = deletions
  }
}

/// Material direkt aus OneDrive, ohne Ordnerfreigabe (ADR-0022, FR-3.5).
///
/// Ein direkter Verweis ist ein gewöhnlicher `MaterialReference` ohne neues Feld (ADR-0020): fester Freigabename,
/// Pfad ab der OneDrive-Wurzel, OneDrive-Kennung und Laufwerk. Hier liegen die Entscheidungen; die App sammelt nur
/// Fakten (angemeldet, online, Zwischenspeicher) und führt aus.
public enum DirectOneDrive {
  /// Fester Freigabename aller direkt gewählten Verweise. Lesbar, weil ältere App-Fassungen ihn unter „Auf diesem
  /// Gerät noch nicht freigegeben“ zeigen. Er ist reserviert: Keine Ordnerfreigabe darf ihn tragen.
  public static let grantName = "OneDrive (direkt)"

  /// Gilt `name` als der reservierte Name (NFC, ohne Groß-/Kleinschreibung, ohne Leerraum am Rand)?
  public static func isReservedName(_ name: String) -> Bool {
    folded(name.trimmingCharacters(in: .whitespacesAndNewlines)) == folded(grantName)
  }

  /// Verweis aus einem Graph-Element. `parentPath` ist `parentReference.path` (z. B. `/drive/root:/Englisch`, Teile
  /// prozentkodiert); fehlt er oder liegt das Element nicht unter `root:`, bleibt nur der Name. `nil` ohne Kennung oder
  /// Name.
  public static func reference(driveID: String, itemID: String, name: String, parentPath: String?)
    -> MaterialReference?
  {
    let fileName = name.precomposedStringWithCanonicalMapping
    guard !driveID.isEmpty, !itemID.isEmpty, !fileName.isEmpty, !fileName.contains("/") else { return nil }
    let path = (folderComponents(fromParentPath: parentPath) + [fileName]).joined(separator: "/")
    return MaterialReference(
      folderGrantName: grantName, relativePath: path, displayName: (fileName as NSString).deletingPathExtension,
      fileKind: MaterialFileKind(fileExtension: (fileName as NSString).pathExtension),
      oneDriveItemID: itemID, oneDriveDriveID: driveID)
  }

  /// Zieht Pfad, Anzeigenamen und Dateiart nach, wenn die Datei in OneDrive umbenannt oder verschoben wurde. Ohne
  /// `parentPath` bleibt der Ordner. `nil` = unverändert oder kein direkter Verweis (Verweise über eine Freigabe werden
  /// nie umgeschrieben).
  public static func updated(_ reference: MaterialReference, name: String, parentPath: String?)
    -> MaterialReference?
  {
    guard reference.isDirectOneDrive else { return nil }
    let fileName = name.precomposedStringWithCanonicalMapping
    guard !fileName.isEmpty, !fileName.contains("/") else { return nil }
    let folder: [String] =
      parentPath == nil
      ? StoragePath.components(ofRelativePath: folderPath(of: reference))
      : folderComponents(fromParentPath: parentPath)
    let path = (folder + [fileName]).joined(separator: "/")
    guard path != reference.relativePath else { return nil }
    var updated = reference
    updated.relativePath = path
    updated.displayName = (fileName as NSString).deletingPathExtension
    updated.fileKind = MaterialFileKind(fileExtension: (fileName as NSString).pathExtension)
    return updated
  }

  /// Ordner des Verweises ab der Wurzel, `/`-getrennt; `""` = Wurzel.
  public static func folderPath(of reference: MaterialReference) -> String {
    var components = StoragePath.components(ofRelativePath: reference.relativePath)
    if !components.isEmpty { components.removeLast() }
    return components.joined(separator: "/")
  }

  /// Zustand des Materials (Glossar `MaterialAvailability`); die erste passende Regel gewinnt.
  ///
  /// - `needsLocalCopy`: PDFs und Bilder zeigt die eigene Anzeige aus dem Zwischenspeicher; Office-Dateien öffnen als
  ///   Cloud-Dokument und brauchen keine Kopie.
  public static func availability(isSignedIn: Bool, isOnline: Bool, needsLocalCopy: Bool, cache: DirectCacheState)
    -> MaterialAvailability
  {
    // Abgemeldet ist direkt gewähltes Material nicht erreichbar; der Grund heißt wie bei einer fehlenden Freigabe
    // (kein neuer Fall im gespeicherten `UnavailableReason`), die Oberfläche nennt die Anmeldung.
    guard isSignedIn else { return .unavailable(.grantMissing) }
    guard needsLocalCopy else { return isOnline ? .onDevice(isCurrent: true) : .unavailable(.notDownloadedOffline) }
    switch cache {
    case .current: return .onDevice(isCurrent: true)
    case .stale: return isOnline ? .downloading(progress: nil) : .onDevice(isCurrent: false)
    case .none: return isOnline ? .downloading(progress: nil) : .unavailable(.notDownloadedOffline)
    }
  }

  /// Öffnen-Weg: Präsentation in der Anzeige, Cloud-Dokument und Dateiarten der Anzeige wie `OpenRouter`; alles, was
  /// sonst als Datei übergeben würde, öffnet über die Webadresse (es gibt keine Datei auf dem Gerät).
  public static func route(_ context: OpenContext, isSignedIn: Bool) -> DirectOpenRoute {
    let routed = OpenRouter.route(context)
    switch routed {
    case .presentationViewer, .officeCloud, .viewer, .unavailable:
      return .route(routed)
    case .waitForDownload(let then) where then == .viewer:
      return .route(routed)
    case .handOff, .waitForDownload:
      guard isSignedIn else { return .route(.unavailable(.grantMissing)) }
      guard context.isOnline else { return .route(.unavailable(.notDownloadedOffline)) }
      return .webAddress
    }
  }

  /// Vergleicht den Spiegel vor und nach der Arbeit. Nur Pfade, die `PenNoteFileLayout.isNotesPath` zulässt, zählen;
  /// alles andere – auch das Original – wird nie hochgeladen oder gelöscht (FR-3.4). Ordner (leere Daten unter dem
  /// Namen des Notiz-Ordners) zählen nicht. Ergebnis sortiert.
  public static func mirrorChanges(before: [String: Data], after: [String: Data], documentFileName: String)
    -> DirectMirrorChanges
  {
    let folder = PenNoteFileLayout.notesFolderName(documentFileName: documentFileName)
    func isFile(_ path: String) -> Bool {
      path != folder && PenNoteFileLayout.isNotesPath(path, documentFileName: documentFileName)
    }
    let uploads = after.filter { isFile($0.key) && before[$0.key] != $0.value }.map(\.key).sorted()
    let deletions = before.keys.filter { isFile($0) && after[$0] == nil }.sorted()
    return DirectMirrorChanges(uploads: uploads, deletions: deletions)
  }

  // MARK: Intern

  /// `/drive/root:/Englisch/Unit%203` → `["Englisch", "Unit 3"]` (NFC); ohne `root:` → `[]`.
  static func folderComponents(fromParentPath path: String?) -> [String] {
    guard let path, let marker = path.range(of: "root:") else { return [] }
    return path[marker.upperBound...].split(separator: "/", omittingEmptySubsequences: true)
      .map { (String($0).removingPercentEncoding ?? String($0)).precomposedStringWithCanonicalMapping }
  }

  private static func folded(_ text: String) -> String {
    text.precomposedStringWithCanonicalMapping.lowercased()
  }
}

extension MaterialReference {
  /// Direkt aus OneDrive gewählt (ADR-0022)? Berechnet aus dem festen Freigabenamen; ändert die Kodierung nicht.
  public var isDirectOneDrive: Bool {
    folderGrantName == DirectOneDrive.grantName
  }
}
