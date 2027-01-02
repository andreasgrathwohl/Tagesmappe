import Foundation

/// Wie weit im Voraus Material bereitgehalten wird (FR-3.8); gilt je Gerät.
public enum PreloadHorizon: String, CaseIterable, Hashable, Sendable {
  case nextTeachingDay, week, twoWeeks

  public static let standard = PreloadHorizon.week

  /// Gespeicherter Wert; fehlt er oder ist er unbekannt, gilt die Vorgabe.
  public init(storedRaw: String?) {
    self = storedRaw.flatMap(Self.init(rawValue:)) ?? .standard
  }

  /// Tage nach heute; der nächste Unterrichtstag kommt immer dazu (`PrefetchPlanner`).
  public var days: Int {
    switch self {
    case .nextTeachingDay: 0
    case .week: 7
    case .twoWeeks: 14
    }
  }
}

/// Stand der Folien-Fassung einer Präsentation (FR-6.4).
public enum PreloadSlides: Hashable, Sendable {
  /// Die Datei öffnet nicht über eine Folien-Fassung.
  case notUsed
  case missing, outdated, current
}

/// Lässt sich ein Material ohne Netz zeigen?
public enum PreloadState: Hashable, Sendable {
  /// Auf dem Gerät, neuester bekannter Stand.
  case ready
  /// Auf dem Gerät, in der Ablage liegt ein neuerer Stand.
  case outdated
  /// Noch nicht geladen.
  case missing
  /// Öffnet nur mit Netz und wird nie geladen (Word, Excel und anderes direkt aus OneDrive).
  case needsNetwork
  /// Datei oder Freigabe fehlt, oder die Anmeldung bei Microsoft.
  case unavailable

  public static func of(_ reference: MaterialReference, availability: MaterialAvailability, slides: PreloadSlides)
    -> PreloadState
  {
    switch availability {
    case .unavailable(.fileMissing), .unavailable(.grantMissing): return .unavailable
    default: break
    }
    switch slides {
    case .current: return .ready
    case .outdated: return .outdated
    case .missing: return .missing
    case .notUsed: break
    }
    if reference.isDirectOneDrive && !reference.fileKind.opensInApp { return .needsNetwork }
    switch availability {
    case .onDevice(let isCurrent): return isCurrent ? .ready : .outdated
    case .downloading, .unavailable: return .missing
    }
  }
}

/// Überblick über das Vorladen mehrerer Materialien.
public struct PreloadSummary: Hashable, Sendable {
  public struct Item: Hashable, Sendable {
    public let reference: MaterialReference
    public let state: PreloadState
    /// Wann zuletzt mit der Ablage verglichen wurde; `nil` = seit dem Start der App noch nicht.
    public let checkedAt: Date?

    public init(reference: MaterialReference, state: PreloadState, checkedAt: Date?) {
      self.reference = reference
      self.state = state
      self.checkedAt = checkedAt
    }
  }

  public let items: [Item]

  public init(items: [Item]) {
    self.items = items
  }

  /// Was sich laden lässt; „nur mit Netz“ zählt nicht mit.
  private var loadable: [Item] { items.filter { $0.state != .needsNetwork } }

  public var total: Int { loadable.count }
  public var ready: Int { loadable.count { $0.state == .ready } }
  public var needsNetwork: Int { items.count - loadable.count }
  /// Was noch fehlt, veraltet oder nicht verfügbar ist.
  public var open: [Item] { loadable.filter { $0.state != .ready } }
  public var isComplete: Bool { total > 0 && ready == total }

  /// Ältester Vergleich über alles Ladbare; `nil`, solange etwas ungeprüft ist.
  public var checkedAt: Date? {
    let dates = loadable.compactMap(\.checkedAt)
    return dates.count == loadable.count ? dates.min() : nil
  }
}
