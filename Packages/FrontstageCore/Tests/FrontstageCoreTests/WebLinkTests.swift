import Foundation
import Testing

@testable import FrontstageCore

@Suite("FR-26: Links an der Stunde")
struct WebLinkTests {
  @Test(
    "Eingaben werden zu https-Adressen",
    arguments: [
      ("https://example.com/film.mp4", "https://example.com/film.mp4"),
      ("  https://example.com/a?b=1 \n", "https://example.com/a?b=1"),
      ("http://example.com/a", "https://example.com/a"),
      ("HTTP://example.com", "https://example.com"),
      ("example.com/seite", "https://example.com/seite"),
      ("example.com:8443/a", "https://example.com:8443/a"),
    ])
  func addresses(input: String, expected: String) {
    #expect(WebAddress.url(from: input)?.absoluteString == expected)
  }

  @Test(
    "Anderes wird abgelehnt",
    arguments: [
      "", "   ", "Hausaufgabe", "javascript:alert(1)", "file:///etc/hosts", "mailto:a@example.com",
      "ftp://example.com/a", "https://", "https://localhost", "zwei Wörter.de", "https://nutzer:geheim@example.com/",
    ])
  func rejected(input: String) {
    #expect(WebAddress.url(from: input) == nil)
  }

  @Test(
    "Die Art folgt aus der Adresse",
    arguments: [
      ("https://example.com/film.mp4", WebLinkKind.video),
      ("https://example.com/film.MOV?token=1", .video),
      ("https://example.com/stream/master.m3u8", .video),
      ("https://www.youtube.com/watch?v=abcdefghijk", .youTube),
      ("https://youtu.be/abcdefghijk?t=30", .youTube),
      ("https://www.youtube.com/@kanal", .website),
      ("https://example.com/film.mp4/info", .website),
      ("https://example.com/", .website),
    ])
  func kinds(input: String, expected: WebLinkKind) throws {
    #expect(WebAddress.kind(of: try #require(URL(string: input))) == expected)
  }

  @Test(
    "Kennung eines YouTube-Videos",
    arguments: [
      ("https://www.youtube.com/watch?list=x&v=abcdefghijk", "abcdefghijk"),
      ("https://m.youtube.com/watch?v=abc-_fghijk", "abc-_fghijk"),
      ("https://youtube.com/shorts/abcdefghijk", "abcdefghijk"),
      ("https://www.youtube.com/live/abcdefghijk?feature=share", "abcdefghijk"),
      ("https://www.youtube-nocookie.com/embed/abcdefghijk", "abcdefghijk"),
      ("https://youtu.be/abcdefghijk", "abcdefghijk"),
      ("https://youtu.be/kurz", nil),
      ("https://notyoutube.com/watch?v=abcdefghijk", nil),
      ("https://youtube.com.example.com/watch?v=abcdefghijk", nil),
    ] as [(String, String?)])
  func youTubeIDs(input: String, expected: String?) throws {
    #expect(WebAddress.youTubeVideoID(try #require(URL(string: input))) == expected)
  }

  @Test(
    "Startzeit im YouTube-Link",
    arguments: [
      ("https://youtu.be/abcdefghijk?t=90", 90),
      ("https://www.youtube.com/watch?v=abcdefghijk&t=90s", 90),
      ("https://youtu.be/abcdefghijk?t=1m30s", 90),
      ("https://youtu.be/abcdefghijk?t=1h2m3s", 3723),
      ("https://www.youtube.com/embed/abcdefghijk?start=90", 90),
      ("https://youtu.be/abcdefghijk?t=abc", nil),
      ("https://youtu.be/abcdefghijk?t=-5", nil),
      ("https://youtu.be/abcdefghijk?t=30s1m", nil),
      ("https://youtu.be/abcdefghijk?t=", nil),
      ("https://youtu.be/abcdefghijk?t=9999999999999999h", nil),
      ("https://youtu.be/abcdefghijk", nil),
      ("https://example.com/film?t=90", nil),
    ] as [(String, Double?)])
  func youTubeStarts(input: String, expected: Double?) throws {
    #expect(WebAddress.youTubeStart(try #require(URL(string: input))) == expected)
  }

  @Test("Videodatei und YouTube sind Videos, eine Website nicht")
  func videoKinds() {
    #expect(WebLinkKind.video.isVideo)
    #expect(WebLinkKind.youTube.isVideo)
    #expect(!WebLinkKind.website.isVideo)
  }

  @Test("Ohne Titel steht der Dateiname oder die Website da")
  func displayNames() throws {
    func name(_ text: String, _ title: String = "") throws -> String {
      WebLink(url: try #require(URL(string: text)), title: title).displayName
    }
    #expect(try name("https://example.com/a/Vulkan%20Film.mp4") == "Vulkan Film.mp4")
    #expect(try name("https://www.example.com/seite") == "example.com")
    #expect(try name("https://youtu.be/abcdefghijk") == "YouTube")
    #expect(try name("https://example.com", "  Karte ") == "Karte")
  }
}
