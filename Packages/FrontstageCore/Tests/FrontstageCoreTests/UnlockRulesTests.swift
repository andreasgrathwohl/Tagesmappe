import Foundation
import Testing

@testable import FrontstageCore

@Suite struct UnlockRulesTests {
  private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

  @Test("Jedes der drei Produkte schaltet frei (FR-13)", arguments: UnlockPlan.allCases)
  func everyPlanUnlocks(plan: UnlockPlan) {
    #expect(UnlockRules.plan(productID: plan.rawValue, isVerified: true, revocationDate: nil) == plan)
  }

  @Test("Unverifiziert, widerrufen oder fremd schaltet nie frei (AK-40)", arguments: UnlockPlan.allCases)
  func unverifiedOrRevokedNeverUnlocks(plan: UnlockPlan) {
    #expect(UnlockRules.plan(productID: plan.rawValue, isVerified: false, revocationDate: nil) == nil)
    #expect(UnlockRules.plan(productID: plan.rawValue, isVerified: true, revocationDate: now) == nil)
    #expect(UnlockRules.plan(productID: "other", isVerified: true, revocationDate: nil) == nil)
  }

  @Test("Die Produktkennungen bleiben, wie sie im App Store stehen")
  func productIDsAreStable() {
    #expect(UnlockPlan.lifetime.rawValue == "frontstage.classroom")
    #expect(UnlockPlan.monthly.rawValue == "frontstage.plus.monthly")
    #expect(UnlockPlan.yearly.rawValue == "frontstage.plus.yearly")
    #expect(UnlockPlan.allCases.filter(\.isSubscription) == [.yearly, .monthly])
  }

  private func stays(
    wasUnlocked: Bool = true, isGranted: Bool = false, isInUse: Bool, since: TimeInterval? = nil
  ) -> Bool {
    UnlockRules.staysUnlocked(
      wasUnlocked: wasUnlocked, isGranted: isGranted, isInUse: isInUse,
      deferredSince: since.map { now.addingTimeInterval(-$0) }, now: now)
  }

  @Test("Ablauf sperrt nicht, während etwas gezeigt wird, danach schon")
  func expiryWaitsForTheLesson() {
    #expect(stays(isInUse: true))
    #expect(stays(isInUse: true, since: 3600))
    #expect(!stays(isInUse: false))
    #expect(!stays(isInUse: false, since: 3600))
  }

  @Test("Der Aufschub endet nach zwölf Stunden")
  func deferralIsLimited() {
    #expect(stays(isInUse: true, since: UnlockRules.maximumDeferral - 1))
    #expect(!stays(isInUse: true, since: UnlockRules.maximumDeferral))
  }

  @Test("Zeigen allein schaltet nichts frei")
  func showingNeverUnlocks() {
    #expect(!stays(wasUnlocked: false, isInUse: true))
    #expect(stays(wasUnlocked: false, isGranted: true, isInUse: false))
  }

  @Test("Ersparnis des Jahresabos, abgerundet")
  func savings() throws {
    let monthly = try #require(Decimal(string: "1.99"))
    let yearly = try #require(Decimal(string: "11.99"))
    #expect(UnlockRules.savingsPercent(yearly: yearly, monthly: monthly) == 49)
    #expect(UnlockRules.savingsPercent(yearly: monthly * 12, monthly: monthly) == nil)
    #expect(UnlockRules.savingsPercent(yearly: 30, monthly: monthly) == nil)
    #expect(UnlockRules.savingsPercent(yearly: yearly, monthly: 0) == nil)
  }
}
