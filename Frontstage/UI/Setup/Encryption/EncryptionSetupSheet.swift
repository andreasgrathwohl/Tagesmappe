import FrontstageCore
import SwiftUI

/// Blatt „Daten verschlüsseln“ (FR-29, UI-47): Hinweis, Code, zwei Gruppen abtippen, Umstellung.
struct EncryptionSetupSheet: View {
  @State private var model: EncryptionSetupModel
  @FocusState private var focusedEntry: Int?
  @Environment(\.dismiss) private var dismiss
  private let controller: DataLocationController

  init(controller: DataLocationController) {
    self.controller = controller
    #if DEBUG
      // Bildschirmfotos zeigen immer denselben erfundenen Code.
      let secret = DebugLaunch.encryption == nil ? RecoverySecret.random() : DebugLaunch.encryptionSecret
    #else
      let secret = RecoverySecret.random()
    #endif
    _model = State(
      initialValue: EncryptionSetupModel(
        secret: secret,
        findsExistingKey: {
          controller.lookForKey()
          return controller.encryption != .off
        },
        turnOn: { secret, progress in try await controller.turnOnEncryption(with: secret, progress: progress) }))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        content
          .padding(24)
          .frame(maxWidth: 560, alignment: .leading)
          .frame(maxWidth: .infinity)
      }
      .safeAreaInset(edge: .bottom) { action }
      .navigationTitle(Text("encryption.setup.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        if !model.isWorking && model.step != .done {
          ToolbarItem(placement: .cancellationAction) {
            Button("encryption.cancel") { dismiss() }
          }
        }
        ToolbarItem(placement: .sheetAction) { HelpButton(topic: .encryption) }
      }
    }
    .interactiveDismissDisabled(model.isWorking)
    // Inzwischen kam Verschlüsseltes von einem anderen Gerät, aber nicht sein Schlüssel: Hier hilft nur dessen Code.
    .onChange(of: controller.encryption) { _, state in
      if state == .keyMissing { dismiss() }
    }
    .fontDesign(.rounded)
    #if os(macOS)
      .frame(width: 520, height: 560)
    #endif
    #if DEBUG
      .task {
        guard let mode = DebugLaunch.encryption, mode == .code || mode == .confirm else { return }
        await model.begin()
        if mode == .confirm { model.codeIsSaved() }
      }
    #endif
  }

  @ViewBuilder private var content: some View {
    switch model.step {
    case .intro:
      VStack(alignment: .leading, spacing: 16) {
        Text("encryption.intro.what")
        Label("encryption.intro.update", systemImage: "arrow.down.app")
        Label("encryption.intro.code", systemImage: "key")
        Label("encryption.intro.exceptions", systemImage: "doc")
      }
    case .code:
      VStack(alignment: .leading, spacing: 20) {
        if model.isReplaced { Label("encryption.code.replaced", systemImage: "exclamationmark.arrow.triangle.2.circlepath") }
        Text("encryption.code.message")
        RecoveryCodeView(secret: model.secret)
        Label("encryption.code.warning", systemImage: "exclamationmark.triangle")
      }
    case .confirm:
      confirmation
    case .working(let value):
      ProgressView(value: value) { Text("encryption.working") }
        .padding(.top, 40)
    case .done:
      VStack(alignment: .leading, spacing: 16) {
        Label("encryption.done.title", systemImage: "checkmark.circle")
          .font(.title3.weight(.semibold))
        Text("encryption.done.message")
      }
    case .failed:
      InlineErrorLabel(Text("encryption.failed"))
    }
  }

  private var confirmation: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("encryption.confirm.message")
      ForEach(Array(model.askedGroups.enumerated()), id: \.element) { position, group in
        VStack(alignment: .leading, spacing: 4) {
          Text("encryption.code.group \(group + 1)").font(.callout)
          TextField(text: $model.entries[position]) { Text("encryption.code.group \(group + 1)") }
            .textFieldStyle(.roundedBorder)
            .codeEntry()
            .focused($focusedEntry, equals: position)
            .submitLabel(position == 0 ? .next : .done)
            .onSubmit {
              if position == 0 { focusedEntry = 1 } else if model.canConfirm { Task { await model.confirm() } }
            }
        }
      }
      if model.isMismatch { InlineErrorLabel(Text("encryption.confirm.mismatch")) }
      Button("encryption.confirm.showAgain") { model.showCodeAgain() }
        .buttonStyle(.borderless)
        .frame(minHeight: 44)
    }
    .onAppear { focusedEntry = 0 }
  }

  /// Der eine Knopf, der weiterführt; immer ohne Scrollen zu sehen.
  @ViewBuilder private var action: some View {
    switch model.step {
    case .intro: actionButton("encryption.intro.next") { await model.begin() }
    case .code: actionButton("encryption.code.next") { model.codeIsSaved() }
    case .confirm: actionButton("encryption.confirm.action", isEnabled: model.canConfirm) { await model.confirm() }
    case .working: EmptyView()
    case .done: actionButton("encryption.done.close") { dismiss() }
    case .failed: actionButton("encryption.retry") { await model.retry() }
    }
  }

  private func actionButton(
    _ title: LocalizedStringKey, isEnabled: Bool = true, action: @escaping @MainActor () async -> Void
  ) -> some View {
    Button {
      Task { await action() }
    } label: {
      Text(title).frame(maxWidth: .infinity, minHeight: 28)
    }
    .buttonStyle(.borderedProminent)
    .controlSize(.large)
    .disabled(!isEnabled)
    .frame(maxWidth: 560)
    .padding(.horizontal, 24)
    .padding(.vertical, 16)
    .frame(maxWidth: .infinity)
    .background(.bar)
  }
}

extension View {
  /// Eingabefeld für Teile des Wiederherstellungscodes: feste Zeichenbreite, keine Korrektur, große Buchstaben.
  func codeEntry() -> some View {
    font(.title3.monospaced())
      .autocorrectionDisabled()
      #if os(iOS)
        .textInputAutocapitalization(.characters)
        .keyboardType(.asciiCapable)
      #endif
  }
}
