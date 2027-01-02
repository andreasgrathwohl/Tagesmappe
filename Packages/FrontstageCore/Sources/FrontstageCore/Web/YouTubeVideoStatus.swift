import Foundation

// Unter Windows und Linux liegt `URLRequest` in einem eigenen Modul.
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Die Antwort ließ sich nicht lesen. Bewusst ohne Inhalt der Antwort, damit nichts davon in Logs gerät.
public enum YouTubeVideoStatusError: Error, Equatable, Sendable {
  case unreadable
}

/// Was Google vor dem Abspielen über ein Video sagt (FR-26), abgefragt über `videos.list` der Data API.
public struct YouTubeVideoStatus: Equatable, Sendable {
  public let isMadeForKids: Bool
  public let isEmbeddable: Bool
  /// Länge in Sekunden; `nil` bei live, angekündigt oder unbekannt.
  public let duration: Double?

  public init(isMadeForKids: Bool, isEmbeddable: Bool, duration: Double?) {
    self.isMadeForKids = isMadeForKids
    self.isEmbeddable = isEmbeddable
    self.duration = duration
  }

  /// Der Schlüssel steht nur im Kopf, nie in der Adresse. Die Bundle-ID braucht Google, um den auf die App
  /// beschränkten Schlüssel anzunehmen.
  public static func request(videoID: String, apiKey: String, bundleID: String) -> URLRequest {
    // Swift-Hinweis: `!` ist hier sicher, weil die Adresse fest ist; `queryItems` kodiert die Kennung selbst.
    var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/videos")!
    components.queryItems = [
      URLQueryItem(name: "part", value: "status,contentDetails"),
      URLQueryItem(name: "id", value: videoID),
      URLQueryItem(name: "fields", value: "items(status(embeddable,madeForKids),contentDetails/duration)"),
    ]
    // Nie eine alte Antwort von der Platte: Der Status kann sich geändert haben.
    var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.setValue(apiKey, forHTTPHeaderField: "X-goog-api-key")
    request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
    return request
  }

  /// Liest den Rumpf einer 200-Antwort; `nil`, wenn es das Video nicht gibt oder es privat ist.
  /// Fehlt „für Kinder“ oder „einbettbar“, wirft die Funktion: Bei unbekanntem Status wird nicht abgespielt.
  public static func read(_ data: Data) throws -> YouTubeVideoStatus? {
    let answer: Answer
    do {
      answer = try JSONDecoder().decode(Answer.self, from: data)
    } catch {
      // Der `DecodingError` kann Teile der Antwort enthalten und wird deshalb nicht weitergereicht.
      throw YouTubeVideoStatusError.unreadable
    }
    guard let item = answer.items.first else { return nil }
    return YouTubeVideoStatus(
      isMadeForKids: item.status.madeForKids,
      isEmbeddable: item.status.embeddable,
      duration: item.contentDetails?.duration.flatMap(seconds(in:)))
  }

  /// ISO 8601 wie `PT1H2M3S` oder `P1DT1S`; Wochen, Monate und Jahre kommen bei Videos nicht vor.
  /// `nil` auch bei null Sekunden (`P0D`): So meldet Google Live-Sendungen und angekündigte Videos.
  private static func seconds(in text: String) -> Double? {
    // Swift-Hinweis: `/…/` ist ein Regex-Literal, der Compiler prüft das Muster und die Gruppen.
    // Ein `T` ohne Zeitangabe danach ist ungültig, das lässt das Muster allein nicht erkennen.
    guard !text.hasSuffix("T"),
      let match = text.wholeMatch(
        of: /P(?:([0-9]{1,6})D)?(?:T(?:([0-9]{1,6})H)?(?:([0-9]{1,6})M)?(?:([0-9]{1,6})S)?)?/)
    else { return nil }
    let (_, days, hours, minutes, seconds) = match.output
    let total = [(days, 86400.0), (hours, 3600), (minutes, 60), (seconds, 1)]
      .reduce(0.0) { sum, part in sum + (part.0.flatMap { Double($0) } ?? 0) * part.1 }
    return total > 0 ? total : nil
  }

  private struct Answer: Decodable {
    let items: [Item]

    struct Item: Decodable {
      let status: Status
      let contentDetails: ContentDetails?
    }

    struct Status: Decodable {
      let embeddable: Bool
      let madeForKids: Bool
    }

    struct ContentDetails: Decodable {
      let duration: String?
    }
  }
}
