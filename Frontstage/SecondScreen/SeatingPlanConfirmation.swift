import SwiftUI

/// Dialog „Sitzplan auf dem Klassenbildschirm zeigen?“ (ADR-0024): Erst „Zeigen“ bringt die Namen an den
/// Zweitbildschirm. Jede Ansicht, die einen Sitzplan anfragt, hängt den Dialog an sich selbst und gibt ihre
/// Kennung mit (`host`); gezeigt wird er nur dort, wo angefragt wurde. So steht er immer in der obersten Darstellung
/// (etwa im Blatt „Sitzplan“), und zwei Ansichten im selben Fenster zeigen nie zugleich einen Dialog.
///
/// Fehlt der Dialog an einer Stelle, erscheint dort nichts – der Sitzplan bleibt dann aus, statt ungefragt zu kommen.
private struct SeatingPlanConfirmation: ViewModifier {
  let host: UUID
  @Environment(SecondScreenState.self) private var secondScreen

  func body(content: Content) -> some View {
    let request = secondScreen.pendingSeatingPlanRequest
    // Für den verzögerten Abbruch nur sendbare Werte mitnehmen, nicht die ganze Ansicht (Swift 6).
    let state = secondScreen
    let host = host
    return content.confirmationDialog(
      title(request),
      isPresented: Binding(
        get: { request?.host == host },
        set: { isPresented in
          // Swift-Hinweis: Beim Tipp auf einen Knopf setzt SwiftUI die Bindung zusätzlich auf `false`, in welcher
          // Reihenfolge zur Aktion, ist nicht festgelegt. Das Abbrechen läuft deshalb erst danach; nach „Zeigen“ gibt
          // es dann nichts mehr abzubrechen. Wegtippen (Popover am iPad) bricht so ebenfalls ab.
          guard !isPresented else { return }
          Task { @MainActor in
            if state.pendingSeatingPlanRequest?.host == host { state.cancelSeatingPlanRequest() }
          }
        }),
      titleVisibility: .visible
    ) {
      Button("seating.confirm.show") { secondScreen.confirmSeatingPlan() }
      Button("seating.confirm.cancel", role: .cancel) { secondScreen.cancelSeatingPlanRequest() }
    } message: {
      Text("seating.confirm.message")
    }
  }

  private func title(_ request: SeatingPlanRequest?) -> Text {
    guard let title = request?.title, !title.isEmpty else { return Text("seating.confirm.titlePlain") }
    return Text("seating.confirm.title \(title)")
  }
}

extension View {
  /// Zeigt den Bestätigungsdialog für Sitzplan-Anfragen dieser Ansicht (`host`, ADR-0024).
  func seatingPlanConfirmation(host: UUID) -> some View {
    modifier(SeatingPlanConfirmation(host: host))
  }
}
