import SwiftUI

/// „Käufe wiederherstellen“ mit Rückmeldung darunter – auch bei Erfolg, damit klar ist, ob jetzt freigeschaltet ist (HIG).
struct RestorePurchasesButton: View {
  let unlock: Unlock
  @Environment(\.themeStyle) private var style
  /// `nil`, solange nichts versucht wurde.
  @State private var outcome: Outcome?

  private enum Outcome { case unlocked, nothingFound, failed }

  init(unlock: Unlock) { self.unlock = unlock }

  var body: some View {
    Button("purchase.restore") {
      Task {
        do {
          try await unlock.restore()
          outcome = unlock.isUnlocked ? .unlocked : .nothingFound
        } catch {
          outcome = .failed
        }
      }
    }
    // Symbol plus Text in Textfarbe, nicht nur über Rot (UI-11).
    switch outcome {
    case .unlocked:
      Label("purchase.restore.unlocked", systemImage: "checkmark.circle").foregroundStyle(style.text)
    case .nothingFound:
      Label("purchase.restore.nothingFound", systemImage: "info.circle").foregroundStyle(style.text)
    case .failed:
      InlineErrorLabel(Text("purchase.restore.failed")).foregroundStyle(style.text)
    case nil:
      EmptyView()
    }
  }
}
