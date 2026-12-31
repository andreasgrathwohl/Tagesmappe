import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Nutzungsdaten (FR-24, ADR-0029): Ohne Zustimmung bleibt das Gerät leer, nach dem Ausschalten auch.
@MainActor @Suite struct UsageRecorderTests {
  /// Uhr und Dienst eines Tests. Swift-Hinweis: Eine Klasse, damit die Abschlüsse denselben Stand sehen.
  @MainActor final class Bench {
    // 20.1.2027, 12:00 UTC (Mittwoch, KW 3).
    var now = Date(timeIntervalSince1970: 1_800_446_400)
    var sent: [UsagePayload] = []
    var outcome = UsageUploader.Outcome.accepted
    /// Läuft mitten in einer Sendung.
    var whileSending: @MainActor () async -> Void = {}
    let defaults = UserDefaults(suiteName: "UsageTests-\(UUID().uuidString)")!

    func makeRecorder(isAvailable: Bool = true, platform: UsagePlatform = .iPad) -> UsageRecorder {
      UsageRecorder(
        isAvailable: isAvailable, platform: platform, appVersion: "0.2.0", defaults: defaults, now: { self.now },
        timeZone: { TimeZone(secondsFromGMT: 0)! },
        send: { payload in
          self.sent.append(payload)
          await self.whileSending()
          return self.outcome
        })
    }

    var hasLog: Bool { defaults.data(forKey: UsageRecorder.logKey) != nil }
    func nextWeek() { now += 7 * 86_400 }
  }

  @Test("Vor der Freischaltung und ohne Zustimmung wird nichts gespeichert und nichts gesendet")
  func silentWithoutConsent() async {
    let locked = Bench()
    let lockedRecorder = locked.makeRecorder(isAvailable: false)
    lockedRecorder.answer(isGranted: true)
    lockedRecorder.record(.boardOpen)
    #expect(locked.defaults.data(forKey: UsageRecorder.consentKey) == nil)
    #expect(!locked.hasLog)

    let bench = Bench()
    let recorder = bench.makeRecorder()
    recorder.record(.boardOpen)
    #expect(!bench.hasLog)
    recorder.answer(isGranted: false)
    recorder.record(.boardOpen)
    #expect(!bench.hasLog)
    bench.nextWeek()
    await recorder.sendDue()
    #expect(bench.sent.isEmpty)
  }

  @Test("Dieser Bau ist nicht freigeschaltet")
  func notReleased() {
    // Beim Freischalten fällt dieser Test auf: erst die Checkliste in docs/release/nutzungsdaten-texte.md.
    #expect(!UsageAvailability.isReleased)
    #expect(!UsageRecorder.shared.isAvailable)
  }

  @Test("Zählt nach Zustimmung, übersteht einen Neustart und sendet die abgeschlossene Woche einmal")
  func countsAndSends() async {
    let bench = Bench()
    bench.makeRecorder().answer(isGranted: true)
    let recorder = bench.makeRecorder()
    #expect(recorder.isCounting)
    for _ in 0..<3 { recorder.record(.boardOpen) }
    #expect(recorder.bandsThisWeek == [.boardOpen: .some])
    await recorder.sendDue()
    #expect(bench.sent.isEmpty)

    bench.nextWeek()
    let restarted = bench.makeRecorder()
    await restarted.sendDue()
    await restarted.sendDue()
    #expect(bench.sent.map(\.week) == ["2027-W03"])
    #expect(bench.sent.first?.counts == ["board.open": .some])
    #expect(restarted.waitingWeeks.isEmpty)
  }

  @Test("Was es an diesem Gerät nicht gibt, zählt nicht")
  func ignoresOtherPlatforms() {
    let bench = Bench()
    let recorder = bench.makeRecorder(platform: .iPhone)
    recorder.answer(isGranted: true)
    recorder.record(.boardOpen)
    recorder.record(.gradingStackAdd)
    #expect(recorder.bandsThisWeek == [.gradingStackAdd: .few])
  }

  @Test("Ausschalten löscht die Zähler")
  func withdrawalDeletes() {
    let bench = Bench()
    let recorder = bench.makeRecorder()
    recorder.answer(isGranted: true)
    recorder.record(.boardOpen)
    #expect(bench.hasLog)
    recorder.answer(isGranted: false)
    #expect(!bench.hasLog)
    #expect(recorder.bandsThisWeek.isEmpty)
  }

  @Test("Ausschalten während einer Sendung: nichts bleibt liegen, die zweite Woche geht nicht mehr hinaus")
  func withdrawalWhileSending() async {
    let bench = Bench()
    let recorder = bench.makeRecorder()
    recorder.answer(isGranted: true)
    recorder.record(.boardOpen)
    bench.nextWeek()
    recorder.record(.boardOpen)
    bench.nextWeek()
    bench.whileSending = { recorder.answer(isGranted: false) }
    await recorder.sendDue()
    #expect(bench.sent.count == 1)
    #expect(!bench.hasLog)
  }

  @Test("Behält die Woche samt Nummer, wenn der Dienst nicht erreichbar ist; verwirft Abgelehntes")
  func retriesLater() async {
    let bench = Bench()
    let recorder = bench.makeRecorder()
    recorder.answer(isGranted: true)
    recorder.record(.boardOpen)
    bench.nextWeek()
    bench.outcome = .later
    await recorder.sendDue()
    #expect(recorder.waitingWeeks.map(\.description) == ["2027-W03"])
    bench.outcome = .rejected
    await bench.makeRecorder().sendDue()
    #expect(bench.sent.count == 2)
    #expect(Set(bench.sent.map(\.batch)).count == 1)
    #expect(!bench.hasLog)
  }

  @Test("Zwei gleichzeitige Aufrufe senden einmal")
  func sendsOnceConcurrently() async {
    let bench = Bench()
    let recorder = bench.makeRecorder()
    recorder.answer(isGranted: true)
    recorder.record(.boardOpen)
    bench.nextWeek()
    bench.whileSending = { await Task.yield() }
    async let first: Void = recorder.sendDue()
    async let second: Void = recorder.sendDue()
    _ = await (first, second)
    #expect(bench.sent.count == 1)
  }

  @Test("Jeder Zähler hat einen Text für „Das wird gesendet“")
  func everyMetricHasTitle() {
    for metric in UsageMetric.allCases {
      #expect(metric.title != "usage.metric." + metric.rawValue)
    }
  }
}

@Suite struct UsageUploaderTests {
  private let endpoint = FeedbackServiceEndpoint.resolve("https://rueckmeldung.frontstage-app.de")!

  private func makePayload() throws -> UsagePayload {
    let day = Date(timeIntervalSince1970: 1_800_446_400)
    let zone = TimeZone(secondsFromGMT: 0)!
    var log = UsageLog()
    log.record(.boardOpen, in: UsageWeek(containing: day, timeZone: zone))
    let batch = try #require(log.due(at: UsageWeek(containing: day + 7 * 86_400, timeZone: zone)).first)
    return UsagePayload(batch: batch, platform: .iPad, appVersion: "0.2.0")
  }

  @Test("Vertrag: Methode, Pfad und Köpfe, ohne Angaben zum System")
  func sendsContract() async throws {
    let server = StubURLProtocol.Server { _ in (204, "") }
    let outcome = await UsageUploader(session: server.session).send(try makePayload(), to: endpoint, appKey: "test-key")
    #expect(outcome == .accepted)
    let request = try #require(server.requests.first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://rueckmeldung.frontstage-app.de/api/v1/usage")
    #expect(request.value(forHTTPHeaderField: "X-Frontstage-App-Key") == "test-key")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    #expect(request.value(forHTTPHeaderField: "User-Agent") == "Frontstage")
    #expect(request.value(forHTTPHeaderField: "Accept-Language") == "de")
  }

  @Test(
    "Antworten des Dienstes",
    arguments: [
      (204, UsageUploader.Outcome.accepted), (400, .rejected), (413, .rejected), (422, .rejected), (401, .later),
      (404, .later), (429, .later), (503, .later), (507, .later),
    ] as [(Int, UsageUploader.Outcome)])
  func outcomes(status: Int, expected: UsageUploader.Outcome) async throws {
    let server = StubURLProtocol.Server { _ in (status, "") }
    let outcome = await UsageUploader(session: server.session).send(try makePayload(), to: endpoint, appKey: "test-key")
    #expect(outcome == expected)
  }

  @Test("Ohne Netz später wieder")
  func offline() async throws {
    let server = StubURLProtocol.Server.responding { _ in .failure(.notConnectedToInternet) }
    let outcome = await UsageUploader(session: server.session).send(try makePayload(), to: endpoint, appKey: "test-key")
    #expect(outcome == .later)
  }
}
