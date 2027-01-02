import Foundation
import Testing

@testable import FrontstageCore

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("FR-26: YouTube-Player – Status bei Google abfragen")
struct YouTubeVideoStatusTests {
  private let request = YouTubeVideoStatus.request(videoID: "abc-_fghijk", apiKey: "test-key", bundleID: "com.Example.App")

  private func body(duration: String? = "PT45S", status: String = #""embeddable":true,"madeForKids":false"#) -> Data {
    let details = duration.map { #","contentDetails":{"duration":"\#($0)"}"# } ?? ""
    return Data(#"{"items":[{"status":{\#(status)}\#(details)}]}"#.utf8)
  }

  @Test("Die Anfrage fragt genau Status und Länge ab")
  func requestAddress() {
    #expect(
      request.url?.absoluteString
        == "https://www.googleapis.com/youtube/v3/videos?part=status,contentDetails&id=abc-_fghijk"
        + "&fields=items(status(embeddable,madeForKids),contentDetails/duration)")
  }

  @Test("Der Schlüssel steht nur im Kopf, die Kennung der App bleibt unverändert")
  func requestHeaders() {
    #expect(request.value(forHTTPHeaderField: "X-goog-api-key") == "test-key")
    #expect(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.Example.App")
    #expect(request.url?.absoluteString.contains("test-key") == false)
  }

  @Test("Nie aus dem Zwischenspeicher, höchstens 15 Sekunden warten")
  func requestPolicy() {
    #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
    #expect(request.timeoutInterval == 15)
  }

  @Test("Eine Kennung kann keine weiteren Parameter einschleusen")
  func requestEscapesVideoID() {
    let hostile = YouTubeVideoStatus.request(videoID: "a&key=b", apiKey: "test-key", bundleID: "com.example.app")
    #expect(hostile.url?.absoluteString.contains("id=a%26key%3Db&fields=") == true)
  }

  @Test("„Für Kinder“ und „einbettbar“ kommen aus der Antwort")
  func flags() throws {
    let kids = try YouTubeVideoStatus.read(body(status: #""embeddable":false,"madeForKids":true"#))
    #expect(kids == YouTubeVideoStatus(isMadeForKids: true, isEmbeddable: false, duration: 45))
    let other = try YouTubeVideoStatus.read(body())
    #expect(other == YouTubeVideoStatus(isMadeForKids: false, isEmbeddable: true, duration: 45))
  }

  @Test(
    "Die Länge kommt in Sekunden",
    arguments: [("PT1H2M3S", 3723.0), ("PT45S", 45), ("PT15M51S", 951), ("PT2H", 7200), ("P1DT1S", 86401), ("P1D", 86400)])
  func duration(text: String, seconds: Double) throws {
    #expect(try YouTubeVideoStatus.read(body(duration: text))?.duration == seconds)
  }

  @Test(
    "Live, angekündigt oder unlesbar: keine Länge",
    arguments: ["P0D", "PT0S", "", "P", "PT", "P1DT", "45", "PT45", "PT3S2M", "PT1.5S", "P1W", "xPT45S", "PT45Sx"])
  func noDuration(text: String) throws {
    let status = try #require(try YouTubeVideoStatus.read(body(duration: text)))
    #expect(status.duration == nil)
  }

  @Test("Fehlt die Länge ganz, bleibt der Status lesbar")
  func missingDuration() throws {
    let status = try #require(try YouTubeVideoStatus.read(body(duration: nil)))
    #expect(status.duration == nil)
    let empty = Data(#"{"items":[{"status":{"embeddable":true,"madeForKids":false},"contentDetails":{}}]}"#.utf8)
    #expect(try YouTubeVideoStatus.read(empty)?.duration == nil)
  }

  @Test("Kein Eintrag: Das Video gibt es nicht oder es ist privat")
  func noItem() throws {
    #expect(try YouTubeVideoStatus.read(Data(#"{"items":[]}"#.utf8)) == nil)
  }

  @Test(
    "Ohne vollständigen Status wird nicht abgespielt",
    arguments: [
      #"{"items":[{"status":{"embeddable":true}}]}"#,
      #"{"items":[{"status":{"madeForKids":false}}]}"#,
      #"{"items":[{"contentDetails":{"duration":"PT45S"}}]}"#,
      #"{}"#,
      "<html></html>",
      "",
    ])
  func unreadable(answer: String) {
    #expect(throws: YouTubeVideoStatusError.unreadable) { try YouTubeVideoStatus.read(Data(answer.utf8)) }
  }
}
