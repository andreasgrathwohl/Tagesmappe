import Foundation
import FrontstageCore
import Observation
#if os(iOS)
  import UIKit
#endif

/// Zählt nach Zustimmung, welche Funktionen auf diesem Gerät benutzt werden, und sendet abgeschlossene Wochen (FR-24,
/// ADR-0029). Ohne Zustimmung merkt sich die App nichts, auch nicht auf dem Gerät (§ 25 TDDDG).
///
/// Antwort und Zähler liegen in `UserDefaults`, nicht am Datenort: Die Zustimmung gilt je Gerät und wandert nicht mit.
@MainActor @Observable final class UsageRecorder {
  typealias Send = @MainActor (UsagePayload) async -> UsageUploader.Outcome

  static let shared = makeShared()

  static let consentKey = "usage.consent"
  static let logKey = "usage.log"

  /// Falsch: Die Funktion gibt es in diesem Bau nicht, weder Frage noch Schalter.
  let isAvailable: Bool
  let platform: UsagePlatform
  let appVersion: String
  private(set) var consent: UsageConsent?
  /// Je Start höchstens einmal fragen, auch bei mehreren Fenstern am Mac.
  @ObservationIgnored var hasAskedThisLaunch = false

  private var log = UsageLog()
  @ObservationIgnored private var sending: Task<Void, Never>?
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let send: Send
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let timeZone: () -> TimeZone

  init(
    isAvailable: Bool, platform: UsagePlatform, appVersion: String, defaults: UserDefaults,
    now: @escaping () -> Date = { Date() }, timeZone: @escaping () -> TimeZone = { .current }, send: @escaping Send
  ) {
    self.isAvailable = isAvailable
    self.platform = platform
    self.appVersion = appVersion
    self.defaults = defaults
    self.now = now
    self.timeZone = timeZone
    self.send = send
    readStored()
  }

  /// Startet das System die App im Hintergrund vor dem ersten Entsperren, liefern die Einstellungen womöglich noch nichts.
  /// Ohne gelesene Antwort wird deshalb nichts gelöscht und beim Aktivwerden noch einmal nachgesehen.
  func readStored() {
    guard consent == nil, let stored = Self.load(UsageConsent.self, key: Self.consentKey, from: defaults) else { return }
    consent = stored
    if isCounting {
      log = Self.load(UsageLog.self, key: Self.logKey, from: defaults) ?? UsageLog()
    } else {
      // Reste einer Zustimmung, die nicht mehr gilt.
      defaults.removeObject(forKey: Self.logKey)
    }
  }

  var isCounting: Bool { isAvailable && consent?.allowsCounting == true }

  func record(_ metric: UsageMetric) {
    guard isCounting, metric.platforms.contains(platform) else { return }
    log.record(metric, in: currentWeek)
    saveLog()
  }

  /// Antwort auf die Frage oder Schalter unter „Einrichten“. Ein Nein löscht die Zähler und bricht ein laufendes Senden ab.
  func answer(isGranted: Bool) {
    guard isAvailable else { return }
    let answered = UsageConsent(isGranted: isGranted, answeredAt: now())
    consent = answered
    if let data = try? JSONEncoder().encode(answered) { defaults.set(data, forKey: Self.consentKey) }
    guard !isGranted else { return }
    sending?.cancel()
    log = UsageLog()
    saveLog()
  }

  var currentWeek: UsageWeek { UsageWeek(containing: now(), timeZone: timeZone()) }

  /// Was diese Woche bisher gezählt ist, in den Stufen, in denen es gesendet wird.
  var bandsThisWeek: [UsageMetric: UsageBand] { log.bands(in: currentWeek) }

  /// Abgeschlossene Wochen, die noch hinausgehen, etwa weil das Netz fehlte.
  var waitingWeeks: [UsageWeek] { log.waitingWeeks(before: currentWeek) }

  func bands(in week: UsageWeek) -> [UsageMetric: UsageBand] { log.bands(in: week) }

  /// Sendet abgeschlossene Wochen. Läuft schon ein Versuch, wartet der Aufruf auf ihn, statt doppelt zu senden.
  func sendDue() async {
    if let sending { return await sending.value }
    guard isCounting else { return }
    let task = Task { await sendBatches() }
    sending = task
    await task.value
    sending = nil
  }

  private func sendBatches() async {
    let batches = log.due(at: currentWeek)
    // Vor dem Senden speichern: Endet die App dazwischen, behält die Wiederholung ihre Kennung.
    saveLog()
    for batch in batches {
      let outcome = await send(UsagePayload(batch: batch, platform: platform, appVersion: appVersion))
      // Währenddessen ausgeschaltet: Es ist schon alles gelöscht.
      if Task.isCancelled || outcome == .later { return }
      log.remove(batch: batch.id, wasAccepted: outcome == .accepted)
      saveLog()
    }
  }

  private func saveLog() {
    guard isCounting, !log.isEmpty, let data = try? JSONEncoder().encode(log) else {
      defaults.removeObject(forKey: Self.logKey)
      return
    }
    defaults.set(data, forKey: Self.logKey)
  }

  private static func load<Value: Decodable>(_ type: Value.Type, key: String, from defaults: UserDefaults) -> Value? {
    defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
  }

  // MARK: - Gemeinsame Instanz

  private static var currentPlatform: UsagePlatform {
    #if os(macOS)
      return .mac
    #else
      return UIDevice.current.userInterfaceIdiom == .phone ? .iPhone : .iPad
    #endif
  }

  private static func makeShared() -> UsageRecorder {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
    #if DEBUG
      if let mode = DebugLaunch.usage { return makeDemo(mode, version: version) }
    #endif
    guard let endpoint = FeedbackConfiguration.service(), let appKey = FeedbackConfiguration.appKey() else {
      return UsageRecorder(
        isAvailable: false, platform: currentPlatform, appVersion: version, defaults: .standard, send: { _ in .later })
    }
    let uploader = UsageUploader()
    return UsageRecorder(
      isAvailable: UsageAvailability.isReleased, platform: currentPlatform, appVersion: version, defaults: .standard,
      send: { await uploader.send($0, to: endpoint, appKey: appKey) })
  }

  #if DEBUG
    /// Für Bildschirmfotos (`-FrontstageUsage`): eigener, geleerter Speicher und ohne Netz.
    private static func makeDemo(_ mode: DebugLaunch.UsageMode, version: String) -> UsageRecorder {
      let suite = "frontstage.usage-demo"
      let defaults = UserDefaults(suiteName: suite) ?? .standard
      defaults.removePersistentDomain(forName: suite)
      let recorder = UsageRecorder(
        isAvailable: true, platform: currentPlatform, appVersion: version, defaults: defaults, send: { _ in .later })
      guard mode != .ask else { return recorder }
      recorder.answer(isGranted: true)
      for _ in 0..<12 { recorder.record(.sectionToday) }
      for _ in 0..<4 { recorder.record(.sectionWorkTime) }
      for metric in [UsageMetric.workTimePause, .workTimeStartApp, .setupTimetable, .setupMaterial] { recorder.record(metric) }
      return recorder
    }
  #endif
}
