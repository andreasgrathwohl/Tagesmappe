import FrontstageCore
import SwiftUI

/// Tafel hinter der Kaufschranke (FR-13), für die Tagesansicht und „Vorbereiten“. Ohne Kauf zeigt sie das Angebot
/// samt „Fertig“, sonst gäbe es im Vollbild keinen Weg zurück; mit Kauf bringt `BoardScreen` sein eigenes „Fertig“ mit.
struct PaidBoardCover: View {
  let lessonKey: LessonKey
  var mirror: Bool = true
  @Environment(Unlock.self) private var unlock
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    PaidGate(feature: .board) {
      BoardScreen(lessonKey: lessonKey, mirror: mirror)
    }
    .overlay(alignment: .topTrailing) {
      if !unlock.isUnlocked {
        Button("board.done") { dismiss() }
          .frame(minWidth: 44, minHeight: 44)
          .padding()
      }
    }
  }
}

/// Ziel für die Tafel: die Stunde, deren Tafel geöffnet wird.
///
/// Swift-Hinweis: `.fullScreenCover(item:)` und `.sheet(item:)` verlangen einen `Identifiable`-Wert; `LessonKey`
/// selbst ist es nicht, daher diese Hülle mit dem Speichertext als Kennung.
struct BoardTarget: Identifiable {
  let key: LessonKey
  /// Nur die Tagesansicht spiegelt die Tafel auf den Zweitbildschirm.
  var mirror: Bool = true
  var id: String { key.storageText }
}

extension View {
  /// Öffnet die Tafel der Stunde in `target`: am iPad als Vollbild, am Mac als Sheet.
  func boardPresentation(_ target: Binding<BoardTarget?>) -> some View {
    let host = environment(\.isBoardOpen, target.wrappedValue != nil)
    #if os(iOS)
      return host.fullScreenCover(item: target) { target in PaidBoardCover(lessonKey: target.key, mirror: target.mirror) }
    #else
      return host.sheet(item: target) { target in
        // Mindestmaße unter dem kleinsten Fenster (900 × 560, `FrontstageApp.minWindowSize`), Wunschgröße wie bisher;
        // Muster wie `SeatingPlanSheet` und `GradingKeySheet`.
        PaidBoardCover(lessonKey: target.key, mirror: target.mirror)
          .frame(minWidth: 720, idealWidth: 900, minHeight: 480, idealHeight: 620)
      }
    #endif
  }
}
