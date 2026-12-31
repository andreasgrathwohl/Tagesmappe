import FrontstageCore
import SwiftUI

/// „Einrichten › Verschlüsselung“ (FR-29, UI-47): Stand, Einschalten, Code zeigen oder eingeben. Abschnitt für ein `Form`.
struct EncryptionSettingsView: View {
  let controller: DataLocationController
  /// Am iPhone nur der Stand: Dort liegt bei OneDrive nicht der ganze Bestand, und der Code druckt sich an iPad und Mac besser.
  let allowsTurningOn: Bool

  @State private var sheet: EncryptionSheet?

  private enum EncryptionSheet: Identifiable {
    case setup, code, enter
    var id: Self { self }
  }

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(controller: DataLocationController, allowsTurningOn: Bool = true) {
    self.controller = controller
    self.allowsTurningOn = allowsTurningOn
  }

  var body: some View {
    Section {
      // Diese Zeile gibt es in jedem Zustand; daran hängt das Blatt, damit ein Wechsel des Zustands es nicht abreißt.
      LabeledContent("encryption.status") { Text(statusKey) }
        .sheet(item: $sheet) { shown in
          switch shown {
          case .setup: EncryptionSetupSheet(controller: controller)
          case .code: RecoveryCodeSheet(controller: controller)
          case .enter: RecoveryCodeEntrySheet(controller: controller)
          }
        }
        #if DEBUG
          .onAppear {
            switch DebugLaunch.encryption {
            case .intro, .code, .confirm: sheet = .setup
            case .notice, .on, .missing, nil: break
            }
          }
        #endif
      switch controller.encryption {
      case .off:
        if allowsTurningOn { Button("encryption.turnOn") { sheet = .setup } }
        // Der Wechsel auf OneDrive scheiterte am Schlüssel des Datenordners.
        if controller.folderKey != nil { enterButton }
      case .on(let isIncomplete):
        Button("encryption.code.show") { sheet = .code }
        if isIncomplete { InlineErrorLabel(Text("encryption.incomplete")) }
        if isIncomplete || controller.folderKey != nil { enterButton }
      case .keyMissing:
        InlineErrorLabel(Text("encryption.missing.title"))
        enterButton
      }
    } header: {
      HStack {
        Text("encryption.title")
        Spacer()
        HelpButton(topic: .encryption)
      }
    } footer: {
      Text(allowsTurningOn || controller.encryption != .off ? "encryption.footer" : "encryption.footer.phone")
    }
  }

  private var enterButton: some View {
    Button("encryption.enter.action") { sheet = .enter }
  }

  private var statusKey: LocalizedStringKey {
    switch controller.encryption {
    case .off: "encryption.status.off"
    case .on: "encryption.status.on"
    case .keyMissing: "encryption.status.missing"
    }
  }
}

/// Der vorhandene Code, erst nach einem ausdrücklichen Tippen.
private struct RecoveryCodeSheet: View {
  let controller: DataLocationController

  @State private var secret: RecoverySecret?
  @State private var isUnavailable = false
  @Environment(\.dismiss) private var dismiss

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(controller: DataLocationController) { self.controller = controller }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text("encryption.code.explanation")
          if let secret {
            RecoveryCodeView(secret: secret)
          } else {
            Button("encryption.code.reveal") {
              secret = controller.activeSecret
              isUnavailable = secret == nil
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
          }
          if isUnavailable { InlineErrorLabel(Text("encryption.code.unavailable")) }
        }
        .padding(24)
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity)
      }
      .navigationTitle(Text("encryption.code.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("encryption.done.close") { dismiss() }
        }
      }
    }
    .fontDesign(.rounded)
    #if os(macOS)
      .frame(width: 520, height: 460)
    #endif
  }
}
