import Foundation

/// Geräteart in den Nutzungsdaten.
public enum UsagePlatform: String, Codable, Sendable {
  case iPad = "ipad"
  case mac
  case iPhone = "iphone"
}

/// Genau das, was eine Sendung enthält (Vertrag mit `POST /api/v1/usage`).
public struct UsagePayload: Encodable, Equatable, Sendable {
  public let schema = 1
  public let batch: String
  public let week: String
  public let platform: UsagePlatform
  public let appVersion: String
  public let counts: [String: UsageBand]

  public init(batch: UsageBatch, platform: UsagePlatform, appVersion: String) {
    self.batch = batch.id.uuidString.lowercased()
    week = batch.week.description
    self.platform = platform
    self.appVersion = appVersion
    counts = batch.counts
  }

  private enum CodingKeys: String, CodingKey { case schema, batch, week, platform, appVersion, counts }

  public func jsonData() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(self)
  }
}
