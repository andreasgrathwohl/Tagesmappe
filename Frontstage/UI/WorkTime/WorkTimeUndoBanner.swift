import SwiftUI

/// Schmaler Hinweis unten nach einem umkehrbaren Schritt (UI-19, UI-32): „Eintrag gelöscht“ oder eine Antwort im
/// Tagesrückblick, jeweils mit „Rückgängig“; verschwindet nach 6 s.
///
/// Bedienungshilfen: VoiceOver sagt den Hinweis beim Erscheinen an. Läuft VoiceOver, bleibt der Hinweis
/// stehen, bis er ersetzt oder die Liste geschlossen wird – 6 s reichen nicht, um ihn anzusteuern (WCAG 2.2.1).
struct WorkTimeUndoBanner: View {
  /// Kennung des Schritts; ein neuer Schritt startet die 6 s neu.
  let id: String
  let text: String
  /// Ansage für VoiceOver; ohne Angabe `text`.
  var announcement: String?
  let undo: @MainActor () -> Void
  let dismiss: @MainActor () -> Void

  /// Wie lange der Hinweis stehen bleibt.
  static let visibleSeconds = 6

  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

  var body: some View {
    HStack(spacing: 12) {
      Text(verbatim: text)
        .scaledFont(.listMeta)
      Spacer(minLength: 8)
      Button("workTime.undo") { undo() }
        .buttonStyle(.borderless)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .padding(.horizontal, 16)
    .background(.regularMaterial, in: Capsule())
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
    .accessibilityElement(children: .contain)
    // Swift-Hinweis: `.task(id:)` startet die Aufgabe neu, sobald sich `id` ändert, und bricht sie ab, wenn die
    // Ansicht verschwindet. `Task.sleep` wirft beim Abbruch; dann bleibt `dismiss` aus.
    .task(id: id) {
      // Swift-Hinweis: `AccessibilityNotification.Announcement` (iOS 17, macOS 14) lässt die Bedienungshilfe einen
      // Text sprechen, ohne den Fokus zu verschieben; ohne laufende Bedienungshilfe geschieht nichts.
      AccessibilityNotification.Announcement(announcement ?? text).post()
      guard !voiceOverEnabled else { return }
      do { try await Task.sleep(for: .seconds(Self.visibleSeconds)) } catch { return }
      dismiss()
    }
  }
}
