import FrontstageCore
import StoreKit
import SwiftUI

/// Ein Angebot mit dem Preis, wie ihn der App Store nennt.
private struct PurchaseOffer: Identifiable {
  let plan: UnlockPlan
  let displayPrice: String
  let price: Decimal
  /// `nil` nur bei den Beispielpreisen der Bildschirmfotos; dann kauft ein Tipp nichts.
  let product: Product?
  var id: UnlockPlan { plan }
}

/// Kaufangebot als Blatt: rollt, lässt sich schließen und schließt nach dem Kauf von selbst.
struct PurchaseOfferSheet: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        // Oben ohne Rand und eng gesetzt, damit die Pflichtangaben auf dem iPad ohne Rollen zu sehen sind.
        PurchaseOfferView { dismiss() }
          .padding([.horizontal, .bottom])
          #if os(macOS)
            .padding(.top)
          #endif
      }
      .themedBackground()
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("purchase.offer.close") { dismiss() }
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; eine `ScrollView` möchte fast nichts.
    #if os(macOS)
      .frame(minWidth: 460, idealWidth: 520, minHeight: 480, idealHeight: 660)
    #endif
  }
}

/// Kaufangebot (FR-13): Jahresabo, Monatsabo und Einmalkauf zum selben Umfang. Preise und Kaufdialog kommen vom App Store.
///
/// Eigene Darstellung statt `SubscriptionStoreView`, weil die nur Abos zeigt und der Einmalkauf danebenstehen soll.
/// Die Gestaltung ist noch nicht beschlossen (Q-39).
struct PurchaseOfferView: View {
  /// Nach einem erfolgreichen Kauf; das Blatt schließt dann.
  let onPurchased: () -> Void

  @Environment(Unlock.self) private var unlock
  @Environment(\.themeStyle) private var style
  /// Swift-Hinweis: `\.purchase` ist die Kauf-Aktion von StoreKit für SwiftUI; sie zeigt den Kaufdialog im richtigen
  /// Fenster, was `Product.purchase()` auf dem iPad mit mehreren Fenstern nicht wüsste.
  @Environment(\.purchase) private var purchase
  @State private var offers: [PurchaseOffer] = []
  @State private var isLoading = true
  @State private var buying: UnlockPlan?
  @State private var problem: Problem?

  private enum Problem { case pending, failed }

  init(onPurchased: @escaping () -> Void = {}) { self.onPurchased = onPurchased }

  private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

  var body: some View {
    VStack(spacing: 16) {
      VStack(spacing: 4) {
        Text("purchase.offer.title")
          .font(.title2.weight(.semibold))
          .foregroundStyle(style.text)
          .accessibilityAddTraits(.isHeader)
        Text("purchase.offer.note")
          .foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      includes
      offerList
      problemLabel
      if unlock.hasSubscription, !unlock.plans.contains(.lifetime) {
        Label("purchase.offer.keepsSubscription", systemImage: "info.circle")
          .font(.footnote)
      }
      RestorePurchasesButton(unlock: unlock)
        .buttonStyle(.borderless)
        // Antippbares in Akzent; sonst sähen Knopf und Links aus wie Text.
        .foregroundStyle(style.accent)
      legal
    }
    .frame(maxWidth: 480)
    .frame(maxWidth: .infinity)
    .task { await load() }
  }

  private var includes: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label("purchase.offer.includes.classScreen", systemImage: "checkmark")
      Label("purchase.offer.includes.board", systemImage: "checkmark")
      Label("purchase.offer.includes.seatingPlan", systemImage: "checkmark")
      Label("purchase.offer.includes.appearance", systemImage: "checkmark")
    }
    .foregroundStyle(style.text)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var offerList: some View {
    if !offers.isEmpty {
      VStack(spacing: 10) {
        ForEach(offers) { offer in
          Button {
            Task { await buy(offer) }
          } label: {
            OfferRow(
              offer: offer, savings: offer.plan == .yearly ? savings : nil, isBuying: buying == offer.plan,
              isActive: unlock.plans.contains(offer.plan))
          }
          .buttonStyle(OfferButtonStyle(isHighlighted: offer.plan == .yearly))
          .disabled(buying != nil || unlock.plans.contains(offer.plan))
        }
      }
    } else if isLoading {
      ProgressView("purchase.offer.loading")
        .padding(.vertical, 24)
    } else {
      VStack(spacing: 12) {
        InlineErrorLabel(Text("purchase.offer.unavailable"))
        Button("purchase.offer.retry") { Task { await load() } }
          .buttonStyle(CapsuleActionButtonStyle())
      }
      .padding(.vertical, 12)
    }
  }

  @ViewBuilder private var problemLabel: some View {
    switch problem {
    case .pending: Label("purchase.offer.pending", systemImage: "hourglass")
    case .failed: InlineErrorLabel(Text("purchase.offer.failed"))
    case nil: EmptyView()
    }
  }

  /// Pflichtangaben für Abos (App-Prüfung 3.1.2): Verlängerung, Kündigung, Nutzungsbedingungen, Datenschutz.
  private var legal: some View {
    VStack(spacing: 8) {
      Text("purchase.offer.renewal")
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      HStack(spacing: 20) {
        if let url = Self.termsURL { Link("purchase.offer.terms", destination: url).buttonStyle(.borderless) }
        if let url = FeedbackConfiguration.service()?.privacyURL {
          Link("purchase.offer.privacy", destination: url).buttonStyle(.borderless)
        }
      }
      .foregroundStyle(style.accent)
    }
    .font(.footnote)
  }

  private var savings: Int? {
    guard let yearly = offers.first(where: { $0.plan == .yearly }),
      let monthly = offers.first(where: { $0.plan == .monthly })
    else { return nil }
    return UnlockRules.savingsPercent(yearly: yearly.price, monthly: monthly.price)
  }

  /// Holt die Angebote vom App Store. Fehlt dort eines, erscheinen die übrigen.
  private func load() async {
    #if DEBUG
      if DebugLaunch.purchaseOffer {
        offers = [
          PurchaseOffer(plan: .yearly, displayPrice: "11,99 €", price: 11.99, product: nil),
          PurchaseOffer(plan: .monthly, displayPrice: "1,99 €", price: 1.99, product: nil),
          PurchaseOffer(plan: .lifetime, displayPrice: "29,99 €", price: 29.99, product: nil),
        ]
        isLoading = false
        return
      }
    #endif
    isLoading = true
    defer { isLoading = false }
    let products = (try? await Product.products(for: UnlockPlan.allCases.map(\.rawValue))) ?? []
    // Der App Store liefert in beliebiger Reihenfolge; gezeigt wird die von `UnlockPlan`.
    offers = UnlockPlan.allCases.compactMap { plan in
      products.first { $0.id == plan.rawValue }.map {
        PurchaseOffer(plan: plan, displayPrice: $0.displayPrice, price: $0.price, product: $0)
      }
    }
  }

  private func buy(_ offer: PurchaseOffer) async {
    guard let product = offer.product, buying == nil else { return }
    buying = offer.plan
    problem = nil
    defer { buying = nil }
    do {
      switch try await purchase(product) {
      case .success(let verification):
        await unlock.handle(verification)
        // Ein Beleg ohne gültige Signatur schaltet nie frei.
        if unlock.plans.contains(offer.plan) { onPurchased() } else { problem = .failed }
      case .pending:
        problem = .pending
      case .userCancelled:
        break
      @unknown default:
        break
      }
    } catch {
      problem = .failed
    }
  }
}

/// Zeile eines Angebots: links Name und Ersparnis, rechts Preis und Zeitraum.
private struct OfferRow: View {
  let offer: PurchaseOffer
  let savings: Int?
  let isBuying: Bool
  let isActive: Bool

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        if let savings {
          Text("purchase.offer.savings \(savings)").font(.subheadline)
        }
      }
      Spacer(minLength: 8)
      if isBuying {
        ProgressView()
      } else if isActive {
        Label("purchase.offer.active", systemImage: "checkmark.circle.fill").font(.headline)
      } else {
        VStack(alignment: .trailing, spacing: 2) {
          Text(verbatim: offer.displayPrice).font(.headline)
          Text(period).font(.subheadline)
        }
      }
    }
    .multilineTextAlignment(.leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(minHeight: 60)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private var title: LocalizedStringKey {
    switch offer.plan {
    case .yearly: "purchase.plan.yearly"
    case .monthly: "purchase.plan.monthly"
    case .lifetime: "purchase.plan.lifetime"
    }
  }

  private var period: LocalizedStringKey {
    switch offer.plan {
    case .yearly: "purchase.period.yearly"
    case .monthly: "purchase.period.monthly"
    case .lifetime: "purchase.period.lifetime"
    }
  }
}

/// Fläche eines Angebots: hervorgehoben in der Farbe der laufenden Stunde, sonst getönt; kein Rahmen, kein Schatten (UI-5).
private struct OfferButtonStyle: ButtonStyle {
  let isHighlighted: Bool

  func makeBody(configuration: Configuration) -> some View {
    OfferBody(configuration: configuration, isHighlighted: isHighlighted)
  }

  private struct OfferBody: View {
    let configuration: ButtonStyleConfiguration
    let isHighlighted: Bool
    @Environment(\.themeStyle) private var style

    var body: some View {
      configuration.label
        .foregroundStyle(isHighlighted ? style.nowText : style.text)
        .background(
          RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
            .fill(isHighlighted ? style.nowFill : style.accentTint)
        )
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
  }
}
