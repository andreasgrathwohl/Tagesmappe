import FrontstageCore
import SwiftUI

/// „Einrichten › Kauf“ (FR-13): Angebote ansehen, Abo verwalten, Käufe wiederherstellen.
struct PurchaseSettingsSection: View {
  @State private var showsOffer = false

  /// Apples Seite mit den eigenen Abos; öffnet am iPad die Einstellungen, am Mac den App Store.
  private static let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")

  var body: some View {
    let unlock = ClassroomServices.shared.unlock
    Section {
      // Auch in TestFlight und mit laufendem Abo: Wer ein Abo hat, kann wechseln. Nach dem Einmalkauf gibt es nichts mehr.
      if !unlock.plans.contains(.lifetime) {
        Button("purchase.offer.show") { showsOffer = true }
          .sheet(isPresented: $showsOffer) { PurchaseOfferSheet().environment(unlock) }
      }
      if unlock.hasSubscription {
        if let url = Self.subscriptionsURL { Link("purchase.manage", destination: url) }
        if unlock.plans.contains(.lifetime) {
          Label("purchase.manage.redundant", systemImage: "info.circle")
        }
      }
      RestorePurchasesButton(unlock: unlock)
    } header: {
      HStack {
        Text("setup.purchase.title")
        Spacer()
        HelpButton(topic: .purchase)
      }
    } footer: {
      Text("purchase.offer.note")
    }
  }
}
