import FrontstageCore
import SwiftUI

/// Steht statt der Bereiche, solange dieses Gerät verschlüsselte Daten hat, aber keinen Schlüssel (FR-29.1, UI-47). „Einrichten“ bleibt
/// erreichbar.
struct KeyMissingView: View {
  let controller: DataLocationController
  /// Solange ein Blatt offen ist, bleibt diese Ansicht stehen: Mit ihr verschwände auch „Gekoppelt“ oder eine Fehlermeldung.
  @Binding var isSheetShown: Bool

  @State private var sheet: KeyMissingSheet?
  @Environment(MicrosoftAccount.self) private var account

  private enum KeyMissingSheet: Identifiable {
    case code, pairing
    var id: Self { self }
  }

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(controller: DataLocationController, isSheetShown: Binding<Bool>) {
    self.controller = controller
    _isSheetShown = isSheetShown
  }

  var body: some View {
    ContentUnavailableView {
      Label("encryption.missing.title", systemImage: "lock")
    } description: {
      Text("encryption.missing.message")
    } actions: {
      Button("encryption.enter.action") { sheet = .code }
        .buttonStyle(.borderedProminent)
      Button("setup.dataLocation.pair") { sheet = .pairing }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .themedBackground()
    .sheet(item: $sheet) { shown in
      switch shown {
      case .code: RecoveryCodeEntrySheet(controller: controller)
      case .pairing: PairingSheet(controller: controller, accountUsername: { account.signedInUsername })
      }
    }
    .onChange(of: sheet) { _, shown in isSheetShown = shown != nil }
    // Der iCloud-Schlüsselbund bringt den Schlüssel ohne Meldung nach.
    .task {
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(5)) } catch { return }
        controller.lookForKey()
      }
    }
  }
}

/// Eingabe des Wiederherstellungscodes.
struct RecoveryCodeEntrySheet: View {
  let controller: DataLocationController

  @State private var code = ""
  @State private var error: RecoveryCodeError?
  @FocusState private var isFocused: Bool
  @Environment(\.dismiss) private var dismiss

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(controller: DataLocationController) { self.controller = controller }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField(text: $code, prompt: Text(verbatim: "XXXX-XXXX-…"), axis: .vertical) {
            Text("encryption.code.title")
          }
          .labelsHidden()
          .codeEntry()
          .focused($isFocused)
          if let error { InlineErrorLabel(Text(Self.message(for: error))) }
        } header: {
          Text("encryption.code.title")
        } footer: {
          Text("encryption.enter.message")
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("encryption.enter.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("encryption.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("encryption.enter.confirm") { submit() }
            .disabled(RecoverySecret.normalized(code).isEmpty)
        }
      }
      .onAppear { isFocused = true }
      // Ein mehrzeiliges Feld macht aus der Eingabetaste einen Umbruch; hier heißt sie „fertig“.
      .onChange(of: code) { old, text in
        // Das Entfernen des Umbruchs löst noch einmal aus; die Meldung soll dabei stehen bleiben.
        if RecoverySecret.normalized(old) != RecoverySecret.normalized(text) { error = nil }
        if text.contains(where: \.isNewline) {
          code = text.filter { !$0.isNewline }
          submit()
        }
      }
    }
    .containsPersonalData()
    .fontDesign(.rounded)
    #if os(macOS)
      .frame(width: 460, height: 280)
    #endif
  }

  private func submit() {
    do throws(RecoveryCodeError) {
      try controller.enterRecoveryCode(code)
      dismiss()
    } catch {
      self.error = error
    }
  }

  private static func message(for error: RecoveryCodeError) -> LocalizedStringKey {
    switch error {
    case .invalid: "encryption.enter.error.invalid"
    case .otherData: "encryption.enter.error.otherData"
    case .notSaved: "encryption.enter.error.notSaved"
    }
  }
}

/// Zeigt den Inhalt nur, wenn die Daten lesbar sind.
struct EncryptionGate<Content: View>: View {
  let controller: DataLocationController
  @ViewBuilder let content: () -> Content
  @State private var isSheetShown = false

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(controller: DataLocationController, @ViewBuilder content: @escaping () -> Content) {
    self.controller = controller
    self.content = content
  }

  var body: some View {
    if controller.encryption == .keyMissing || isSheetShown {
      KeyMissingView(controller: controller, isSheetShown: $isSheetShown)
    } else {
      content()
    }
  }
}

/// Zieht `DataLocationController.encryption` nach: Beim Lesen bemerkt der `DataVault` fehlende Schlüssel, meldet sie aber nicht.
struct EncryptionWatch: ViewModifier {
  let controller: DataLocationController

  func body(content: Content) -> some View {
    content
      .onChange(of: controller.store.revision, initial: true) { controller.refreshEncryption() }
      .onChange(of: controller.folderSync?.status) { controller.refreshEncryption() }
  }
}
