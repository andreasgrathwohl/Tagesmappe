import FrontstageCore
import StoreKit
import StoreKitTest
import Testing

@testable import Frontstage

/// `SKTestSession` teilt eine Umgebung, daher laufen die Tests seriell.
@Suite(.serialized) @MainActor struct UnlockTests {
  let session: SKTestSession

  init() throws {
    session = try SKTestSession(configurationFileNamed: "Frontstage")
    session.disableDialogs = true
    session.clearTransactions()
  }

  @Test("AK-40: ohne Kauf gesperrt")
  func lockedWithoutPurchase() async {
    let unlock = Unlock(listenForUpdates: false)
    await unlock.refresh()
    #expect(unlock.isUnlocked == false)
  }

  @Test("FR-13: eine TestFlight-Fassung ist ohne Kauf frei")
  func testFlightBuildUnlocksWithoutPurchase() async {
    let unlock = Unlock(listenForUpdates: false, isTestFlightBuild: { true })
    await unlock.refresh()
    #expect(unlock.isUnlocked)
  }

  @Test("AK-40: nach dem Kauf frei, ohne Ablaufdatum")
  func unlockedAfterPurchase() async throws {
    try await withPurchaseEntitlement {
      let transaction = try await session.buyProduct(identifier: UnlockPlan.lifetime.rawValue, options: [])
      #expect(transaction.expirationDate == nil)
      let unlock = Unlock(listenForUpdates: false)
      await unlock.refresh()
      switch await Self.entitlementState(of: .lifetime) {
      case .verified:
        #expect(unlock.isUnlocked)
        #expect(unlock.plans == [.lifetime])
        #expect(!unlock.hasSubscription)
      case .onlyUnverified, .missing:
        // Ab Xcode 27 darf der unsignierte Test-Host im CI-Simulator kaufen, StoreKit liefert dort aber keinen
        // verifizierbaren Beleg: je nach Lauf einen unverifizierten oder gar keinen (Release v0.1.1, Lauf
        // 49048425919: `buyProduct` gelingt, `currentEntitlements` bleibt leer). Gesperrt bleiben ist dann richtig
        // (nur verifizierte Belege zählen, AK-40); das Freischalten selbst prüft der Test nur signiert (Mac, Gerät).
        #expect(unlock.isUnlocked == false)
        withKnownIssue("Unsignierter Test-Host: kein verifizierbarer Beleg") { #expect(unlock.isUnlocked) }
      }
    }
  }

  private enum EntitlementState { case verified, onlyUnverified, missing }

  /// Welche Belege meldet StoreKit gerade für dieses Produkt?
  private static func entitlementState(of plan: UnlockPlan) async -> EntitlementState {
    var sawUnverified = false
    for await result in Transaction.currentEntitlements {
      switch result {
      case .verified(let transaction) where transaction.productID == plan.rawValue:
        return .verified
      case .unverified(let transaction, _) where transaction.productID == plan.rawValue:
        sawUnverified = true
      default:
        continue
      }
    }
    return sawUnverified ? .onlyUnverified : .missing
  }

  @Test("FR-13: ein Abo schaltet frei und sperrt nach dem Ablauf", arguments: [UnlockPlan.yearly, .monthly])
  func subscriptionUnlocksUntilItExpires(plan: UnlockPlan) async throws {
    try await withPurchaseEntitlement {
      let transaction = try await session.buyProduct(identifier: plan.rawValue, options: [])
      #expect(transaction.expirationDate != nil)
      let unlock = Unlock(listenForUpdates: false)
      await unlock.refresh()
      // Ohne verifizierbaren Beleg (siehe `unlockedAfterPurchase`) bleibt es gesperrt, und es gibt nichts ablaufen zu lassen.
      guard await Self.entitlementState(of: plan) == .verified else {
        #expect(unlock.isUnlocked == false)
        return
      }
      #expect(unlock.isUnlocked)
      #expect(unlock.plans == [plan])
      #expect(unlock.hasSubscription)
      try session.expireSubscription(productIdentifier: plan.rawValue)
      await unlock.refresh()
      #expect(unlock.isUnlocked == false)
      #expect(unlock.plans.isEmpty)
    }
  }

  /// Umschaltbare Quelle der Freischaltung. Swift-Hinweis: Eine `@MainActor`-Klasse gilt als `Sendable` und darf deshalb
  /// in die `@Sendable`-Closure.
  @MainActor private final class Switchboard {
    var isGranted = true
    var isShowing = true
  }

  @Test("FR-13: ein Ablauf sperrt erst, wenn nichts mehr gezeigt wird")
  func expiryWaitsWhileShowing() async {
    let board = Switchboard()
    let unlock = Unlock(
      listenForUpdates: false, isTestFlightBuild: { await board.isGranted }, isInUse: { board.isShowing })
    await unlock.refresh()
    #expect(unlock.isUnlocked)
    board.isGranted = false
    await unlock.refresh()
    #expect(unlock.isUnlocked)
    board.isShowing = false
    await unlock.refresh()
    #expect(unlock.isUnlocked == false)
  }

  @Test("Review Focus 4: Erstattung sperrt wieder")
  func refundRelocks() async throws {
    try await withPurchaseEntitlement {
      let transaction = try await session.buyProduct(identifier: UnlockPlan.lifetime.rawValue, options: [])
      try session.refundTransaction(identifier: UInt(transaction.id))
      let unlock = Unlock(listenForUpdates: false)
      await unlock.refresh()
      #expect(unlock.isUnlocked == false)
    }
  }

  /// Der unsignierte Test-Host im CI-Simulator darf nicht kaufen (`notEntitled`), wie beim
  /// Schlüsselbund. Dort gilt der Fehler als bekanntes Problem; signiert (Mac, Gerät) läuft
  /// der Test normal. Jeder andere Fehler bleibt ein Fehlschlag.
  private func withPurchaseEntitlement(_ body: () async throws -> Void) async throws {
    try await withKnownIssue("Kauf braucht einen signierten Test-Host", isIntermittent: true) {
      try await body()
    } matching: { issue in
      issue.error.map { String(describing: $0).contains("notEntitled") } ?? false
    }
  }
}
