import SwiftUI
import WidgetKit

/// Einstieg der Widget-Erweiterung (FR-20.7): das Widget „Arbeitszeit“ auf iPad, iPhone und Mac, unter iOS
/// zusätzlich die Live-Aktivität der laufenden Erfassung und das Steuerelement fürs Kontrollzentrum.
///
/// Swift-Hinweis: Eine Erweiterung hat kein eigenes `App`; `@main` steht am `WidgetBundle`. Live-Aktivitäten gibt es
/// am Mac erst ab macOS 27.3 (`ActivityConfiguration`), deshalb nur unter iOS.
@main
struct FrontstageWidgetsBundle: WidgetBundle {
  var body: some Widget {
    WorkTimeWidget()
    #if os(iOS)
      WorkTimeLiveActivity()
      WorkTimeControl()
    #endif
  }
}
