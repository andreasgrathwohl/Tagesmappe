import SwiftUI

/// Legt das Modell einer Ansicht genau einmal an – beim ersten Erscheinen – und behält es danach.
///
/// Swift-Hinweis: `_model = State(initialValue: Model(...))` im `init` einer Ansicht wertet den Ausdruck bei **jedem**
/// Neuaufbau der Struktur aus; SwiftUI behält zwar das erste Modell, das neue wird aber trotzdem gebaut und gleich
/// verworfen. Lädt das Modell im `init` seine Daten, läuft das ganze Laden bei jeder Auswertung der Elternansicht
/// auf dem Hauptthread – am Mac mit echten Daten ein Hänger von über 20 s bei jedem Klick in der Seitenleiste
/// (Spindump vom 2026-12-15). Hier steht nur die Bauanleitung (`make`) in der Struktur; ausgeführt wird sie einmal,
/// das Ergebnis liegt in `@State`. Ein neuer Datenort baut die Ansicht per `.id` neu und damit auch das Modell.
struct ModelHost<Model, Content: View>: View {
  private let make: @MainActor () -> Model
  private let content: (Model) -> Content
  @State private var model: Model?

  init(_ make: @escaping @MainActor () -> Model, @ViewBuilder content: @escaping (Model) -> Content) {
    self.make = make
    self.content = content
  }

  var body: some View {
    if let model {
      content(model)
    } else {
      // Ein Bild lang leer, dann steht das Modell; `onAppear` läuft vor dem ersten sichtbaren Inhalt.
      Color.clear.onAppear {
        if model == nil { model = make() }
      }
    }
  }
}
