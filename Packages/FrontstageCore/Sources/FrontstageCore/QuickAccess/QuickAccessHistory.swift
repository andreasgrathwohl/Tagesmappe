import Foundation

/// Angeheftetes und zuletzt geöffnetes Material des Schnellzugriffs (FR-23.2): nur Kennungen von Zuordnungen, keine
/// Namen. Liegt nur auf diesem Gerät.
public struct QuickAccessHistory: Hashable, Codable, Sendable {
  /// Höchstzahl je Abschnitt.
  public static let limit = 8
  /// Gemerkt wird mehr als gezeigt: Angeheftetes fällt aus „Zuletzt geöffnet“ heraus, die Plätze dort füllen sich nach.
  private static let openedLimit = limit * 2

  /// Zuletzt angeheftetes zuerst.
  public private(set) var pinned: [UUID]
  /// Zuletzt geöffnetes zuerst, auch Angeheftetes.
  private var opened: [UUID]

  public init() {
    pinned = []
    opened = []
  }

  private enum CodingKeys: String, CodingKey {
    case pinned, opened
  }

  /// Hält die Grenzen auch bei einem fremden oder älteren Stand ein.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    pinned = Self.unique(try container.decodeIfPresent([UUID].self, forKey: .pinned) ?? [], limit: Self.limit)
    opened = Self.unique(try container.decodeIfPresent([UUID].self, forKey: .opened) ?? [], limit: Self.openedLimit)
  }

  /// „Zuletzt geöffnet“ ohne Angeheftetes, höchstens acht.
  public var recent: [UUID] {
    Array(opened.filter { !pinned.contains($0) }.prefix(Self.limit))
  }

  public func isPinned(_ id: UUID) -> Bool { pinned.contains(id) }

  public mutating func noteOpened(_ id: UUID) {
    opened = Self.unique([id] + opened, limit: Self.openedLimit)
  }

  /// Heftet an; `false`, wenn alle acht Plätze belegt sind – es fällt nie etwas still heraus. Nur Plätze von
  /// Zuordnungen, die es nicht mehr gibt (nicht in `known`), werden dabei frei.
  @discardableResult
  public mutating func pin(_ id: UUID, known: Set<UUID>) -> Bool {
    if pinned.contains(id) { return true }
    if pinned.count >= Self.limit { pinned.removeAll { !known.contains($0) } }
    guard pinned.count < Self.limit else { return false }
    pinned.insert(id, at: 0)
    return true
  }

  public mutating func unpin(_ id: UUID) {
    pinned.removeAll { $0 == id }
  }

  private static func unique(_ ids: [UUID], limit: Int) -> [UUID] {
    var seen = Set<UUID>()
    return Array(ids.filter { seen.insert($0).inserted }.prefix(limit))
  }
}
