import Foundation

/// Kalenderwoche nach ISO 8601, geschrieben „2027-W03“. Das Jahr ist das der Woche: Der 1. Januar 2027 liegt in 2026-W53.
public struct UsageWeek: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
  /// Montag der Woche als Tage seit dem 1. Januar 1970; daran lässt sich rechnen, ohne Jahreslängen zu kennen.
  private let mondayNumber: Int

  public init(containing date: Date, timeZone: TimeZone) {
    let localSeconds = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
    let day = Int((localSeconds / 86_400).rounded(.down))
    // Der 1. Januar 1970 war ein Donnerstag, also drei Tage nach Montag.
    mondayNumber = day - Self.floorMod(day + 3, 7)
  }

  private static func floorMod(_ value: Int, _ divisor: Int) -> Int {
    let rest = value % divisor
    return rest < 0 ? rest + divisor : rest
  }

  /// Wochen von hier bis `other`; negativ, wenn `other` früher liegt.
  public func weeks(until other: UsageWeek) -> Int { (other.mondayNumber - mondayNumber) / 7 }

  public var description: String {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let monday = Date(timeIntervalSince1970: Double(mondayNumber) * 86_400)
    let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: monday)
    let week = parts.weekOfYear ?? 0
    return "\(parts.yearForWeekOfYear ?? 0)-W\(week < 10 ? "0" : "")\(week)"
  }

  public static func < (left: UsageWeek, right: UsageWeek) -> Bool { left.mondayNumber < right.mondayNumber }
}
