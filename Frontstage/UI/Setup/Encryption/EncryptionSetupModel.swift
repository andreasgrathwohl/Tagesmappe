import Foundation
import FrontstageCore
import Observation

/// Ablauf „Daten verschlüsseln“ (FR-29): Hinweis → Wiederherstellungscode → zwei Gruppen abtippen → Umstellung.
///
/// Bis die beiden Gruppen stimmen, liegt der neue Schlüssel nur im Arbeitsspeicher: Wer vorher abbricht, hat nichts verändert.
@MainActor @Observable final class EncryptionSetupModel {
  enum Step: Equatable {
    case intro, code, confirm
    /// Anteil 0 bis 1.
    case working(Double)
    case done, failed
  }

  private(set) var step: Step = .intro
  /// Der letzte Versuch beim Abtippen stimmte nicht.
  private(set) var isMismatch = false
  /// Nummern (ab 0) der beiden Gruppen, die abzutippen sind.
  private(set) var askedGroups: [Int] = []
  /// Eingaben zu `askedGroups`, in derselben Reihenfolge.
  var entries = ["", ""]

  private(set) var secret: RecoverySecret
  /// Ein anderes Gerät hat während des Ablaufs eingeschaltet: Der zuerst gezeigte Code gilt nicht, `secret` ist jetzt der gültige.
  private(set) var isReplaced = false

  /// Liest den Schlüsselbund neu; `true`, wenn inzwischen ein anderes Gerät eingeschaltet hat.
  @ObservationIgnored private let findsExistingKey: @MainActor () -> Bool
  /// Legt den Schlüssel ab (`nil`: der vorhandene gilt) und stellt alles um; meldet den Anteil.
  @ObservationIgnored private let turnOn:
    @MainActor (RecoverySecret?, @escaping @MainActor (Double) -> Void) async throws -> Void
  @ObservationIgnored private let pickGroups: @MainActor (Int) -> [Int]
  @ObservationIgnored private var usesExistingKey = false

  init(
    secret: RecoverySecret = .random(), findsExistingKey: @escaping @MainActor () -> Bool,
    turnOn: @escaping @MainActor (RecoverySecret?, @escaping @MainActor (Double) -> Void) async throws -> Void,
    pickGroups: @escaping @MainActor (Int) -> [Int] = { Array((0..<$0).shuffled().prefix(2)).sorted() }
  ) {
    self.secret = secret
    self.findsExistingKey = findsExistingKey
    self.turnOn = turnOn
    self.pickGroups = pickGroups
  }

  var isWorking: Bool {
    if case .working = step { return true }
    return false
  }

  var canConfirm: Bool { entries.allSatisfy { !RecoverySecret.normalized($0).isEmpty } }

  /// Weiter nach dem Hinweis. Hat ein anderes Gerät inzwischen eingeschaltet, gilt dessen Schlüssel; einen zweiten Code gibt es dann nicht.
  func begin() async {
    guard step == .intro else { return }
    if findsExistingKey() {
      usesExistingKey = true
      await run()
    } else {
      step = .code
    }
  }

  func codeIsSaved() {
    guard step == .code else { return }
    askedGroups = pickGroups(secret.codeGroups.count)
    entries = askedGroups.map { _ in "" }
    isMismatch = false
    step = .confirm
  }

  func showCodeAgain() {
    guard step == .confirm else { return }
    step = .code
  }

  func confirm() async {
    guard step == .confirm else { return }
    let groups = secret.codeGroups
    let isMatching = zip(askedGroups, entries).allSatisfy { RecoverySecret.normalized($1) == groups[$0] }
    guard isMatching else {
      isMismatch = true
      return
    }
    await run()
  }

  func retry() async {
    guard step == .failed else { return }
    await run()
  }

  private func run() async {
    isMismatch = false
    step = .working(0)
    do {
      try await turnOn(usesExistingKey ? nil : secret) { [weak self] value in self?.step = .working(value) }
      step = .done
    } catch EncryptionSetupError.replaced(let active) {
      secret = active
      isReplaced = true
      step = .code
    } catch {
      step = .failed
    }
  }
}
