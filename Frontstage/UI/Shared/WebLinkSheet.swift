import FrontstageCore
import SwiftUI

/// Ziel des Blatts „Link“ (FR-26): die Stunde und beim Ändern der vorhandene Link.
struct WebLinkTarget: Identifiable {
  let key: LessonKey
  let item: MaterialLinkItem?
  var id: String { item?.id.uuidString ?? key.storageText }
}

/// Blatt „Link einfügen“ und „Link bearbeiten“ (FR-26): Adresse und ein Name nach Wunsch. Die Art erkennt die App an der
/// Adresse, ohne sie abzurufen.
struct WebLinkSheet: View {
  let target: WebLinkTarget
  let actions: LessonActions
  let onChange: () -> Void

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.dismiss) private var dismiss
  @State private var address: String
  @State private var title: String
  @State private var saveFailed = false

  init(target: WebLinkTarget, actions: LessonActions, onChange: @escaping () -> Void) {
    self.target = target
    self.actions = actions
    self.onChange = onChange
    _address = State(initialValue: target.item?.webLink?.url.absoluteString ?? "")
    _title = State(initialValue: target.item?.webLink?.title ?? "")
  }

  private var url: URL? { WebAddress.url(from: address) }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          addressField
          PasteButton(payloadType: String.self) { @Sendable strings in
            // Swift-Hinweis: Das System sagt nicht zu, auf welchem Thread es das Eingefügte liefert; `@Sendable` löst den
            // Block vom Hauptakteur, `Task { @MainActor in … }` kehrt für die Änderung dorthin zurück.
            let text = strings.first ?? ""
            Task { @MainActor in address = text.trimmingCharacters(in: .whitespacesAndNewlines) }
          }
        } footer: {
          Text(hint)
        }
        Section {
          TextField("webLink.name", text: $title)
        }
      }
      .formStyle(.grouped)
      .navigationTitle(target.item == nil ? LocalizedStringKey("webLink.add") : LocalizedStringKey("webLink.edit"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("common.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("viewer.done") { save() }
            .disabled(url == nil)
        }
      }
    }
    .alert("webLink.saveFailed", isPresented: $saveFailed) {
      Button("dayView.ok", role: .cancel) {}
    }
    #if os(macOS)
      .frame(minWidth: 480, minHeight: 320)
    #endif
  }

  private var addressField: some View {
    TextField("webLink.address", text: $address, prompt: Text(verbatim: "https://example.com"))
      .autocorrectionDisabled()
      #if os(iOS)
        .keyboardType(.URL)
        .textInputAutocapitalization(.never)
        .textContentType(.URL)
      #endif
      .onSubmit { if url != nil { save() } }
  }

  /// Sagt vor dem Sichern, was ein Tipp auf die Kachel tun wird.
  private var hint: LocalizedStringKey {
    if address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "webLink.hint.empty" }
    guard let url else { return "webLink.hint.invalid" }
    switch WebAddress.kind(of: url) {
    case .video: return "webLink.hint.video"
    case .youTube: return environment.youTubeAvailable ? "webLink.hint.youTube" : "webLink.hint.browser"
    case .website: return "webLink.hint.browser"
    }
  }

  private func save() {
    guard let url else { return }
    let link = WebLink(url: url, title: title.trimmingCharacters(in: .whitespacesAndNewlines))
    do throws(AssignError) {
      if let item = target.item {
        try actions.updateLink(link, id: item.id)
      } else {
        try actions.addLink(link, to: target.key)
      }
      onChange()
      dismiss()
    } catch {
      saveFailed = true
    }
  }
}
