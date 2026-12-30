import Foundation
import Testing

@testable import FrontstageCore

@Suite("Nutzungsdaten")
struct UsageTests {
  private static let berlin = TimeZone(identifier: "Europe/Berlin")!

  private func week(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> UsageWeek {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = Self.berlin
    let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    return UsageWeek(containing: date, timeZone: Self.berlin)
  }

  @Test("Stufen", arguments: [(-1, nil), (0, nil), (1, "1-2"), (2, "1-2"), (3, "3-9"), (9, "3-9"), (10, "10+"), (500, "10+")])
  func bands(count: Int, expected: String?) {
    #expect(UsageBand(count: count)?.rawValue == expected)
  }

  @Test("Kalenderwochen um den Jahreswechsel und an der Wochengrenze")
  func weeks() {
    #expect(week(2027, 1, 1).description == "2026-W53")
    #expect(week(2027, 1, 3, hour: 23).description == "2026-W53")
    #expect(week(2027, 1, 4, hour: 0).description == "2027-W01")
    #expect(week(2026, 1, 1).description == "2026-W01")
    #expect(week(2024, 12, 30).description == "2025-W01")
    #expect(week(2026, 7, 6, hour: 0).description == "2026-W28")
    #expect(week(2026, 12, 30).weeks(until: week(2027, 1, 11)) == 2)
    #expect(week(2026, 12, 30) < week(2027, 1, 4))
  }

  @Test("Zählt je Woche; Zustände nur einmal")
  func record() {
    let now = week(2027, 1, 20)
    var log = UsageLog()
    for _ in 0..<4 {
      log.record(.boardOpen, in: now)
      log.record(.setupTimetable, in: now)
    }
    #expect(log.bands(in: now) == [.boardOpen: .some, .setupTimetable: .few])
    #expect(log.bands(in: week(2027, 1, 13)).isEmpty)
  }

  @Test("Fällig sind nur abgeschlossene Wochen, höchstens zwei zurück")
  func due() {
    let now = week(2027, 1, 20)
    var log = UsageLog()
    for day in [week(2026, 12, 30), week(2027, 1, 6), week(2027, 1, 13), now, week(2027, 1, 27)] {
      log.record(.sectionToday, in: day)
    }
    #expect(log.due(at: now).map(\.week.description) == ["2027-W01", "2027-W02"])
    // Zukunft und Altes sind weg, die laufende Woche zählt weiter.
    #expect(log.bands(in: week(2027, 1, 27)).isEmpty)
    #expect(log.bands(in: week(2026, 12, 30)).isEmpty)
    #expect(log.bands(in: now) == [.sectionToday: .few])
  }

  @Test("Eine Wiederholung behält die Kennung, auch nach dem Speichern")
  func batchIsStable() throws {
    let now = week(2027, 1, 20)
    var log = UsageLog()
    log.record(.sectionToday, in: week(2027, 1, 13))
    let first = try #require(log.due(at: now).first)
    var restored = try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log))
    #expect(restored.due(at: now) == [first])
    #expect(restored.waitingWeeks(before: now) == [first.week])
    restored.remove(batch: first.id, wasAccepted: false)
    #expect(restored.isEmpty)
  }

  @Test("Eine angenommene Woche zählt nach zurückgestellter Uhr nicht noch einmal, eine abgelehnte sperrt nichts")
  func sentWeekIsClosed() throws {
    let sent = week(2027, 1, 13)
    let now = week(2027, 1, 20)
    var log = UsageLog()
    log.record(.sectionToday, in: sent)
    log.remove(batch: try #require(log.due(at: now).first).id, wasAccepted: true)
    log.record(.sectionToday, in: sent)
    #expect(log.bands(in: sent).isEmpty)
    log.record(.sectionToday, in: now)
    #expect(log.bands(in: now) == [.sectionToday: .few])

    var rejected = UsageLog()
    rejected.record(.sectionToday, in: now)
    rejected.remove(batch: try #require(rejected.due(at: week(2027, 1, 27)).first).id, wasAccepted: false)
    rejected.record(.sectionToday, in: sent)
    #expect(!rejected.bands(in: sent).isEmpty)
  }

  @Test("Sendung enthält genau die vereinbarten Felder")
  func payload() throws {
    var log = UsageLog()
    log.record(.workTimePause, in: week(2027, 1, 13))
    let id = UUID(uuidString: "0A000000-0000-4000-8000-000000000001")!
    let batch = try #require(log.due(at: week(2027, 1, 20), makeID: { id }).first)
    let data = try UsagePayload(batch: batch, platform: .iPad, appVersion: "0.2.0").jsonData()
    #expect(
      String(decoding: data, as: UTF8.self)
        == #"{"appVersion":"0.2.0","batch":"0a000000-0000-4000-8000-000000000001","counts":{"workTime.pause":"1-2"},"platform":"ipad","schema":1,"week":"2027-W02"}"#
    )
  }

  @Test("Dieselben Zählernamen wie der Dienst")
  func namesMatchService() throws {
    // …/Packages/FrontstageCore/Tests/FrontstageCoreTests/Usage/UsageTests.swift → Wurzel des Repos
    var root = URL(filePath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    let source = try String(
      contentsOf: root.appending(path: "server/src/frontstage_service/usage_metrics.py"), encoding: .utf8)
    let platforms: [String: Set<UsagePlatform>] = [
      "_DESK": [.iPad, .mac], "_ALL": [.iPad, .mac, .iPhone], "_PHONE": [.iPhone],
    ]
    let entries = source.matches(of: /Metric\("([A-Za-z.]+)", "[^"]+", "[A-Za-z]+", (_[A-Z]+)\)/)
    #expect(entries.count == UsageMetric.allCases.count)
    #expect(Set(entries.map { String($0.1) }) == Set(UsageMetric.allCases.map(\.rawValue)))
    for entry in entries {
      #expect(UsageMetric(rawValue: String(entry.1))?.platforms == platforms[String(entry.2)], "\(entry.1)")
    }
  }

  @Test("Zustimmung gilt nur für die jetzige Fassung")
  func consent() {
    let now = Date(timeIntervalSince1970: 0)
    #expect(UsageConsent(isGranted: true, answeredAt: now).allowsCounting)
    #expect(!UsageConsent(isGranted: false, answeredAt: now).allowsCounting)
    #expect(!UsageConsent(isGranted: true, version: 0, answeredAt: now).allowsCounting)
  }

  @Test("Gefragt wird ab fünf Tagen, nie im Unterricht, nach einem Nein nie wieder")
  func prompt() {
    let now = Date(timeIntervalSince1970: 0)
    func ask(_ consent: UsageConsent?, days: Int = 5, teaching: Bool = false) -> Bool {
      UsagePromptRules.shouldAsk(consent: consent, activeDays: days, isTeaching: teaching)
    }
    #expect(ask(nil))
    #expect(!ask(nil, days: 4))
    #expect(!ask(nil, teaching: true))
    #expect(!ask(UsageConsent(isGranted: true, answeredAt: now)))
    #expect(!ask(UsageConsent(isGranted: false, answeredAt: now)))
    #expect(!ask(UsageConsent(isGranted: false, version: 0, answeredAt: now)))
    #expect(ask(UsageConsent(isGranted: true, version: 0, answeredAt: now)))
  }

  @Test("Adresse des Dienstes")
  func endpoint() throws {
    let endpoint = try #require(FeedbackServiceEndpoint.resolve("https://rueckmeldung.frontstage-app.de"))
    #expect(endpoint.usageURL.absoluteString == "https://rueckmeldung.frontstage-app.de/api/v1/usage")
  }
}
