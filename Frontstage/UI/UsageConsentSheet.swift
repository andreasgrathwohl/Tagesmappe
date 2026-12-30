import FrontstageCore
import SwiftUI

/// Die einmalige Frage nach Nutzungsdaten (FR-24). Beide Antworten sind gleich groß, gleich gestaltet und immer ohne
/// Scrollen zu sehen; ohne Antwort geschlossen gilt als nicht beantwortet.
///
/// Der Wortlaut gehört zur Fassung `UsageConsent.currentVersion`. Wer ihn inhaltlich ändert, erhöht die Fassung und legt
/// den alten Text in `docs/release/nutzungsdaten-texte.md` ab.
struct UsageConsentSheet: View {
  @State private var showsPreview = false
  @Environment(\.dismiss) private var dismiss

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init() {}

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("usage.ask.title")
          .font(.title2.bold())
          .accessibilityAddTraits(.isHeader)
        Text("usage.ask.what")
        Text("usage.ask.without")
        Text("usage.ask.stop")
        VStack(alignment: .leading, spacing: 4) {
          Button("usage.preview.title") { showsPreview = true }
            .frame(minHeight: 44)
          if let url = FeedbackConfiguration.service()?.privacyURL {
            Link("usage.privacy", destination: url)
              .frame(minHeight: 44)
          }
        }
        .buttonStyle(.borderless)
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(24)
    }
    .safeAreaInset(edge: .bottom) { answers }
    // Eigenes Blatt statt eines Ziels im `NavigationStack`: In einem Blatt am Mac fehlt der Zurück-Knopf.
    .sheet(isPresented: $showsPreview) { preview }
    .fontDesign(.rounded)
    #if os(macOS)
      .frame(width: 480, height: 440)
      .onExitCommand { dismiss() }
    #endif
    #if DEBUG
      .onAppear { showsPreview = DebugLaunch.usage == .preview }
    #endif
  }

  private var answers: some View {
    HStack(spacing: 12) {
      answerButton("usage.ask.decline", isGranted: false)
      answerButton("usage.ask.accept", isGranted: true)
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 16)
    .background(.bar)
  }

  private var preview: some View {
    NavigationStack {
      UsagePreviewView()
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("usage.preview.done") { showsPreview = false }
          }
        }
    }
    .fontDesign(.rounded)
    #if os(macOS)
      .frame(width: 480, height: 560)
    #endif
  }

  private func answerButton(_ title: LocalizedStringKey, isGranted: Bool) -> some View {
    Button {
      UsageRecorder.shared.answer(isGranted: isGranted)
      dismiss()
    } label: {
      Text(title).frame(maxWidth: .infinity)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
  }
}
