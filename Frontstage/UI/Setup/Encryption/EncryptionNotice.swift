import FrontstageCore
import SwiftUI

/// Ruhige Zeile auf „Heute“, bis die Daten verschlüsselt sind (FR-29, UI-47). „Später“ blendet sie bis morgen aus.
struct EncryptionNotice: View {
  /// Im laufenden Unterricht stört sie, und am Beamer geht sie niemanden etwas an.
  let isTeaching: Bool

  @AppStorage("encryption.notice.hiddenDay") private var hiddenDay = ""
  @Environment(DataLocationController.self) private var controller
  @Environment(\.showSetup) private var showSetup
  @Environment(\.themeStyle) private var style

  // Swift-Hinweis: Explizit, weil ein privates `@AppStorage` den automatisch erzeugten Initialisierer privat macht.
  init(isTeaching: Bool) { self.isTeaching = isTeaching }

  var body: some View {
    if isVisible {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          message
          Spacer(minLength: 12)
          buttons
        }
        VStack(alignment: .leading, spacing: 8) {
          message
          buttons
        }
      }
      .scaledFont(.detailMeta)
      .foregroundStyle(style.text)
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(.quaternary, in: .rect(cornerRadius: 12))
    }
  }

  private var message: some View {
    Label("encryption.notice.message", systemImage: "lock.open")
      .fixedSize(horizontal: false, vertical: true)
  }

  private var buttons: some View {
    HStack(spacing: 12) {
      Button("encryption.notice.later") { hiddenDay = Self.today }
        .frame(minHeight: 44)
      Button("encryption.notice.action") { showSetup() }
        .frame(minHeight: 44)
        .fontWeight(.semibold)
    }
    .buttonStyle(.borderless)
  }

  private var isVisible: Bool {
    #if DEBUG
      if DebugLaunch.demoData { return DebugLaunch.encryption == .notice }
    #endif
    let screen = SecondScreenState.shared
    return controller.encryption == .off && !isTeaching && !screen.isConnected && !screen.isMirroring
      && hiddenDay != Self.today
  }

  private static var today: String { CalendarDay(Date(), calendar: .current).storageText }
}
