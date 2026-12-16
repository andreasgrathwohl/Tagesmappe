import StoreKit
import SwiftUI

/// Kaufangebot (FR-13). Systemdarstellung von StoreKit, kein eigenes Design; Wortlaut ist ein Platzhalter
/// (Gestaltungskategorie „Wortlaut“ offen).
struct PurchaseOfferView: View {
  @Environment(Unlock.self) private var unlock
  @Environment(\.themeStyle) private var style
  /// Ergebnis von „Käufe wiederherstellen“; `nil`, solange nichts versucht wurde.
  @State private var restoreOutcome: RestoreOutcome?

  /// Rückmeldung nach „Käufe wiederherstellen“ – auch bei Erfolg, damit klar ist, ob jetzt freigeschaltet ist.
  private enum RestoreOutcome {
    case unlocked, nothingFound, failed

    var messageKey: LocalizedStringKey {
      switch self {
      case .unlocked: "purchase.restore.unlocked"
      case .nothingFound: "purchase.restore.nothingFound"
      case .failed: "purchase.restore.failed"
      }
    }

    var systemImage: String {
      switch self {
      case .unlocked: "checkmark.circle"
      case .nothingFound: "info.circle"
      case .failed: "exclamationmark.triangle"
      }
    }
  }

  var body: some View {
    VStack(spacing: 16) {
      Text("purchase.offer.title")
        .font(.title2)
      Text("purchase.offer.note")
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      // Swift-Hinweis: `ProductView` holt Preis und Text vom App Store (in Tests aus der .storekit-Datei).
      // Der Closure-Parameter ist das Produkt, das Ergebnis trägt den Beleg; `async`, daher `await`.
      ProductView(id: Unlock.productID)
        .productViewStyle(.compact)
        .onInAppPurchaseCompletion { _, result in
          if case .success(.success(let verification)) = result {
            await unlock.handle(verification)
          }
        }
      Button("purchase.restore") {
        Task {
          do {
            try await unlock.restore()
            restoreOutcome = unlock.isUnlocked ? .unlocked : .nothingFound
          } catch {
            restoreOutcome = .failed
          }
        }
      }
      // Wie die Hinweise der Statusleiste: Symbol plus Text in Textfarbe, nicht nur über Rot (UI-11).
      if let restoreOutcome {
        Label(restoreOutcome.messageKey, systemImage: restoreOutcome.systemImage)
          .foregroundStyle(style.text)
          .multilineTextAlignment(.center)
      }
    }
    .padding()
  }
}
