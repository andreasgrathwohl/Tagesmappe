import Foundation

/// Eingabe eines Anzeigenamens in der Zeile der Klassenliste (FR-22.1, UI-60): gesicherter Name und der Text im Feld.
///
/// Gesichert wird erst beim Verlassen des Felds. Bis dahin kann ein anderes Gerät den Namen ändern; `storedNameChanged`
/// entscheidet, was das Feld dann zeigt.
public struct StudentNameDraft: Hashable, Sendable {
  /// Name, wie er zuletzt in der Klassenliste stand.
  public private(set) var stored: String
  /// Text im Feld.
  public var text: String

  public init(stored: String) {
    self.stored = stored
    self.text = stored
  }

  /// Was beim Verlassen des Felds zu tun ist.
  public enum Outcome: Hashable, Sendable {
    case unchanged
    /// Diesen Namen sichern (getrimmt, 1 bis `Student.nameLimit` Zeichen).
    case save(String)
    /// Das Feld war leer und zeigt wieder den gesicherten Namen.
    case empty
    /// Der Text bleibt stehen, damit er sich kürzen lässt.
    case tooLong
  }

  public var isEdited: Bool { text != stored }

  public var isTooLong: Bool { trimmed.count > Student.nameLimit }

  /// Der gesicherte Name hat sich geändert, durch eigenes Sichern oder ein anderes Gerät. Eigene Eingaben bleiben
  /// stehen; ohne solche zeigt das Feld den neuen Namen.
  public mutating func storedNameChanged(to name: String) {
    if !isEdited { text = name }
    stored = name
  }

  /// Schließt die Eingabe ab.
  public mutating func finish() -> Outcome {
    if trimmed.isEmpty {
      text = stored
      return .empty
    }
    guard let name = Student.normalizedName(text) else { return .tooLong }
    text = name
    return name == stored ? .unchanged : .save(name)
  }

  public mutating func discard() { text = stored }

  private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Neue Namen aus einer Eingabe, eine Zeile je Name (FR-22.1): Leere und doppelte Zeilen entfallen, zu lange Namen und
/// solche, die schon in der Klassenliste stehen, auch.
public struct StudentNameBatch: Hashable, Sendable {
  /// Zu übernehmende Namen in der Reihenfolge der Eingabe.
  public private(set) var names: [String] = []
  public private(set) var hasTooLong = false
  public private(set) var hasListed = false

  public init(text: String, listed: [String]) {
    // Vorhandene Namen gleich normalisiert wie die Eingabe.
    let known = Set(listed.map { Student.normalizedName($0) ?? $0 })
    var seen = Set<String>()
    for line in text.components(separatedBy: .newlines) {
      let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      guard let name = Student.normalizedName(trimmed) else {
        hasTooLong = true
        continue
      }
      if known.contains(name) {
        hasListed = true
        continue
      }
      if seen.insert(name).inserted { names.append(name) }
    }
  }
}

extension Student {
  /// Personen, deren Anzeigename noch einmal in der Liste steht. Erlaubt (Q-77), aber im Sitzplan nicht zu
  /// unterscheiden.
  public static func idsSharingName(in students: [Student]) -> Set<UUID> {
    let groups = Dictionary(grouping: students) { normalizedName($0.displayName) ?? $0.displayName }
    return Set(groups.values.filter { $0.count > 1 }.joined().map(\.id))
  }
}
