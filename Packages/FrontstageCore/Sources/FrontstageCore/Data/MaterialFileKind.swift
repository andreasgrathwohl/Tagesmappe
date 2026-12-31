import Foundation

/// Dateiart des Materials; entscheidet Anzeige (im eigenen Betrachter) oder Übergabe (an eine andere App).
public enum MaterialFileKind: String, Codable, Sendable, CaseIterable {
  case pdf, image, presentation, document, spreadsheet, video, other

  /// Bestimmt die Dateiart aus der Endung (ohne Punkt, Groß-/Kleinschreibung egal); Unbekanntes ist `.other`.
  public init(fileExtension: String) {
    switch fileExtension.lowercased() {
    case "pdf": self = .pdf
    case "png", "jpg", "jpeg", "heic", "gif", "tif", "tiff": self = .image
    case "ppt", "pptx", "pps", "ppsx", "key", "odp": self = .presentation
    case "doc", "docx", "pages", "odt", "rtf": self = .document
    case "xls", "xlsx", "numbers", "ods", "csv": self = .spreadsheet
    // Auch Formate, die das System vielleicht nicht abspielt: Das prüft die App je Datei (FR-25).
    case "mp4", "m4v", "mov", "qt", "3gp", "3g2", "mpg", "mpeg", "avi", "mkv", "webm", "wmv": self = .video
    default: self = .other
    }
  }

  /// Blatt für die Anzeige mit Stift und Lösung (FR-6, FR-6.3).
  public var opensInViewer: Bool {
    self == .pdf || self == .image
  }

  /// Öffnet in der App statt in einer anderen: Blätter und Videos (FR-25).
  public var opensInApp: Bool { opensInViewer || self == .video }

  // MARK: Speichern

  /// Wert für Datenbank und Datenordner. `.video` steht dort als `other`: Ältere Versionen kennen die Art nicht und
  /// könnten den ganzen Datensatz sonst nicht lesen (Q-75, ADR-0030).
  public var storedRaw: String { self == .video ? Self.other.rawValue : rawValue }

  /// Liest den gespeicherten Wert. `other` und Unbekanntes sind `.other`, außer die Endung nennt ein Video.
  public init(storedRaw: String, fileExtension: String) {
    let stored = Self(rawValue: storedRaw) ?? .other
    let isVideo = stored == .other && Self(fileExtension: fileExtension) == .video
    self = isVideo ? .video : stored
  }

  /// Swift-Hinweis: Eigenes `Codable` statt des erzeugten, das bei einem unbekannten Wert einen Fehler wirft. Die Endung
  /// kennt erst `MaterialReference`; sie bestimmt dort, ob `other` ein Video ist.
  public init(from decoder: any Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(storedRaw)
  }
}
