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
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    // Bei Bedienungshilfe-Größen steht „Rückgängig“ unter dem Text, und die Fläche ist keine Kapsel mehr.
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout =
      isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
    layout {
      Text(verbatim: text)
        .scaledFont(.listMeta)
      if !isLarge { Spacer(minLength: 8) }
      // Die Größe gehört in die Beschriftung: Außen am Knopf vergrößerte sie nur das Layout, nicht die Trefferfläche.
      Button {
        undo()
      } label: {
        Text("workTime.undo")
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.borderless)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, isLarge ? 12 : 0)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
