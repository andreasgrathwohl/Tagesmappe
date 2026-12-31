import FrontstageCore
import Foundation
import Observation

/// Flüchtiger Zustand der laufenden Unterrichtsstunde: Timer und Arbeitsform (FR-11.2, FR-11.3).
///
/// Nichts davon wird gespeichert oder gespiegelt. Der Timer rechnet aus einem Endzeitpunkt und überdauert
/// den Stundenwechsel (er gehört dem Unterricht, nicht der Stunde); die Arbeitsform gilt nur für die
/// Unterrichtsstunde, für die sie gewählt wurde.
@MainActor @Observable final class LessonSessionState {
  var timer = PhaseTimer()
  /// Zuletzt verwendete Dauer des Timers in Minuten (Vorgabe 5); flüchtig, gilt für alle Smartboard-Leisten.
  var timerMinutes = 5
  var workMode: WorkMode?
  /// Die Unterrichtsstunde, für die `workMode` gilt; `nil`, solange keine läuft.
  private(set) var lessonKey: LessonKey?
  /// Tag, an dem `workMode` ohne laufende Stunde gewählt wurde (Pause); `nil` = in einer Stunde gewählt.
  @ObservationIgnored private var breakChoiceDay: CalendarDay?

  /// Wird gerufen, wenn die gemeldete Unterrichtsstunde wechselt, mit vorheriger und neuer Stunde (`nil` = keine
  /// läuft); schließt z. B. einen gezeigten Sitzplan (`SecondScreenState.runningLessonChanged(from:to:)`, FR-22.6).
  /// Verdrahtet in `ClassroomServices.shared`.
  @ObservationIgnored var onLessonChange: (@MainActor (_ previous: LessonKey?, _ current: LessonKey?) -> Void)?

  @ObservationIgnored private let signal: TimerSignalPlayer?
  /// Wartet bis zum Endzeitpunkt und spielt dann das Signal. Erbt den MainActor.
  @ObservationIgnored private var signalTask: Task<Void, Never>?

  init(signal: TimerSignalPlayer?) {
    self.signal = signal
  }

  /// Meldet die aktuelle Unterrichtsstunde. Wechselt sie, wird die Arbeitsform zurückgesetzt und `onLessonChange`
  /// gerufen; der Timer bleibt unberührt. Dieselbe Stunde erneut zu melden ändert nichts. In der Pause gewählt, gilt
  /// die Arbeitsform auch für die Stunde, die am selben Tag als Nächstes beginnt.
  func lessonDidChange(to key: LessonKey?) {
    guard key != lessonKey else { return }
    let previous = lessonKey
    lessonKey = key
    let isCarriedOver = previous == nil && key != nil && breakChoiceDay == key?.date
    if !isCarriedOver { workMode = nil }
    breakChoiceDay = nil
    onLessonChange?(previous, key)
  }

  /// Meldet den heutigen Tag: Eine ohne laufende Stunde gewählte Arbeitsform gilt nur an dem Tag, an dem sie gewählt
  /// wurde. Sonst stünde sie am nächsten Morgen noch vor der ersten Stunde am Klassenbildschirm.
  func dayDidChange(to day: CalendarDay) {
    guard let chosen = breakChoiceDay, chosen != day else { return }
    workMode = nil
    breakChoiceDay = nil
  }

  /// Wählt die Arbeitsform für die laufende Stunde `key`. Meldet die Stunde vorher, damit eine Wahl nicht an einer
  /// veralteten Stunde hängt und beim nächsten Melden verworfen wird.
  func selectWorkMode(_ mode: WorkMode?, for key: LessonKey?, now: Date = .now) {
    lessonDidChange(to: key)
    workMode = mode
    breakChoiceDay = key == nil && mode != nil ? CalendarDay(now, calendar: .current) : nil
  }

  func startTimer(minutes: Int, now: Date) {
    timer.start(duration: TimeInterval(max(0, minutes)) * 60, now: now)
    scheduleSignal()
  }

  func pauseTimer(now: Date) {
    timer.pause(now: now)
    cancelSignal()
  }

  func resumeTimer(now: Date) {
    timer.resume(now: now)
    scheduleSignal()
  }

  /// „+1 Min.“ (FR-11.2); plant das Signal zum neuen Ende.
  func extendTimer(minutes: Int, now: Date) {
    timer.extend(by: TimeInterval(max(0, minutes)) * 60, now: now)
    scheduleSignal()
  }

  func stopTimer() {
    timer.stop()
    cancelSignal()
  }

  private func cancelSignal() {
    signalTask?.cancel()
    signalTask = nil
  }

  /// Plant das Signal zum Endzeitpunkt neu. `Task.sleep(for:)` mit der Restdauer, weil `ContinuousClock`
  /// nicht an `Date` gebunden ist. Kehrt die App erst nach dem Ablauf zurück, lehnt `shouldPlaySignal`
  /// das verspätete Signal ab (Review Focus 1).
  private func scheduleSignal() {
    cancelSignal()
    guard case .running(let endDate) = timer.state else { return }
    signalTask = Task { [weak self] in
      let delay = max(0, endDate.timeIntervalSinceNow)
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard let self, !Task.isCancelled else { return }
      if self.timer.shouldPlaySignal(at: .now) { self.signal?.play() }
    }
  }
}
