import FrontstageCore
import SwiftUI

/// Schmaler Hinweis unten nach dem Löschen (UI-19): „Eintrag gelöscht“ mit „Rückgängig“; verschwindet nach 6 s.
struct WorkTimeUndoBanner: View {
  /// Der gelöschte Eintrag; ein neuer Eintrag startet die 6 s neu.
  let entry: WorkTimeEntry
  let undo: @MainActor () -> Void
  let dismiss: @MainActor () -> Void

  /// Wie lange der Hinweis stehen bleibt.
  static let visibleSeconds = 6

  var body: some View {
    HStack(spacing: 12) {
      Text("workTime.undo.deleted")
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
    .task(id: entry.id) {
      do { try await Task.sleep(for: .seconds(Self.visibleSeconds)) } catch { return }
      dismiss()
    }
  }
}
