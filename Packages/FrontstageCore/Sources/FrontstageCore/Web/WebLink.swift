import Foundation

/// Was hinter einem Link steht. Wird nie gespeichert, sondern aus der Adresse bestimmt: So braucht eine weitere Art kein neues
/// Feld (wie bei „Video“, ADR-0030 E2).
public enum WebLinkKind: Hashable, Sendable {
  /// Videodatei oder Stream, den die App selbst abspielt.
  case video
  case youTube
  case website

  /// Lässt sich in der App abspielen.
  public var isVideo: Bool { self != .website }
}

/// Internetadresse an einer Unterrichtsstunde (Glossar `WebLink`, FR-26).
public struct WebLink: Hashable, Sendable {
  public var url: URL
  /// Name der Lehrkraft; leer = aus der Adresse.
  public var title: String

  public init(url: URL, title: String = "") {
    self.url = url
    self.title = title
  }

  public var kind: WebLinkKind { WebAddress.kind(of: url) }

  /// Name, sonst bei Videos der Dateiname, bei YouTube „YouTube“, sonst die Website ohne „www.“.
  public var displayName: String {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !name.isEmpty { return name }
    let host = WebAddress.host(of: url)
    switch kind {
    case .video: return url.lastPathComponent.isEmpty ? host : url.lastPathComponent
    case .youTube: return "YouTube"
    case .website: return host
    }
  }
}

/// Adressen prüfen und einordnen. Fragt nie im Netz nach: Beim Einfügen gehen keine Daten an fremde Server.
public enum WebAddress {
  /// Endungen, die die App selbst abspielt; `m3u8` ist ein Stream (HLS).
  private static let videoExtensions: Set<String> = ["mp4", "m4v", "mov", "m3u8"]

  /// Adresse aus einer Eingabe; `nil`, wenn es keine Internetadresse ist. `http` wird zu `https`, weil das System
  /// unverschlüsselte Verbindungen ablehnt. Adressen mit Zugangsdaten werden nicht angenommen: Sie landeten im Datenordner.
  public static func url(from text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
    let full = trimmed.contains("://") ? trimmed : "https://" + trimmed
    guard var parts = URLComponents(string: full), let scheme = parts.scheme?.lowercased(),
      scheme == "https" || scheme == "http", parts.user == nil, parts.password == nil,
      let host = parts.host, isPublicName(host)
    else { return nil }
    parts.scheme = "https"
    return parts.url
  }

  /// Mindestens ein Punkt in der Mitte: Sonst gälte jedes eingefügte Wort als Adresse.
  private static func isPublicName(_ host: String) -> Bool {
    let labels = host.split(separator: ".", omittingEmptySubsequences: false)
    return labels.count > 1 && labels.allSatisfy { !$0.isEmpty }
  }

  public static func kind(of url: URL) -> WebLinkKind {
    if videoExtensions.contains(url.pathExtension.lowercased()) { return .video }
    return youTubeVideoID(url) == nil ? .website : .youTube
  }

  /// Website ohne „www.“ und „m.“.
  static func host(of url: URL) -> String {
    let host = (url.host ?? "").lowercased()
    for prefix in ["www.", "m."] where host.hasPrefix(prefix) { return String(host.dropFirst(prefix.count)) }
    return host
  }

  /// Kennung des Videos; `nil` bei Kanälen, Listen und anderen Websites.
  public static func youTubeVideoID(_ url: URL) -> String? {
    let path = url.path.split(separator: "/").map(String.init)
    let candidate: String?
    switch host(of: url) {
    case "youtu.be":
      candidate = path.first
    case "youtube.com", "music.youtube.com", "youtube-nocookie.com":
      if path.first == "watch" {
        candidate = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
      } else if path.count > 1, ["embed", "shorts", "live"].contains(path[0]) {
        candidate = path[1]
      } else {
        candidate = nil
      }
    default:
      candidate = nil
    }
    guard let candidate, isYouTubeVideoID(candidate) else { return nil }
    return candidate
  }

  /// Elf Zeichen aus dem Vorrat von YouTube. Nur so darf eine Kennung in die Seite des Players.
  static func isYouTubeVideoID(_ text: String) -> Bool {
    text.count == 11 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
  }

  /// Startzeit eines YouTube-Links in Sekunden (`t=90`, `t=1m30s`, `start=90`); `nil` ohne brauchbare Angabe.
  public static func youTubeStart(_ url: URL) -> Double? {
    guard youTubeVideoID(url) != nil,
      let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
      let value = (items.first { $0.name == "t" } ?? items.first { $0.name == "start" })?.value
    else { return nil }
    return seconds(value)
  }

  /// „90“, „90s“ oder „1h2m3s“.
  private static func seconds(_ text: String) -> Double? {
    var rest = Substring(text)
    var total = 0
    // Höchstens sechs Ziffern je Teil, damit die Rechnung nicht überläuft. Vorzeichen sind keine Ziffern.
    func number(_ digits: Substring) -> Int? {
      digits.count <= 6 && digits.allSatisfy { $0.isASCII && $0.isNumber } ? Int(digits) : nil
    }
    if let plain = number(rest) { return Double(plain) }
    for (unit, factor) in [("h", 3600), ("m", 60), ("s", 1)] as [(Character, Int)] {
      guard let end = rest.firstIndex(of: unit) else { continue }
      guard let value = number(rest[..<end]) else { return nil }
      total += value * factor
      rest = rest[rest.index(after: end)...]
    }
    // Bleibt etwas übrig oder wurde nichts gelesen, ist die Angabe unbrauchbar.
    return rest.isEmpty && !text.isEmpty ? Double(total) : nil
  }
}
