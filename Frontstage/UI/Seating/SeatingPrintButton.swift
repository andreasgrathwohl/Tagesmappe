import SwiftUI

/// Knopf „Drucken …“ für einen Sitzplan (Nachtrag „Drucken“ zu Teilplan 28). Erzeugt zuerst das PDF
/// (`SeatingPrintout`) und öffnet dann den Druckdialog des Systems (`PDFPrinter`). Während das PDF entsteht, ist der
/// Knopf deaktiviert und zeigt einen `ProgressView`.
struct SeatingPrintButton: View {
  /// Name des Druckauftrags (Klasse und Planname, keine Personennamen).
  let jobName: String
  let makePDF: @MainActor () -> Data

  @State private var isPreparing = false

  var body: some View {
    Button {
      Task { await printPlan() }
    } label: {
      if isPreparing {
        ProgressView()
          .controlSize(.small)
          .accessibilityLabel(Text("seating.print.preparing"))
      } else {
        Label("seating.print.button", systemImage: "printer")
      }
    }
    .disabled(isPreparing)
    .help(Text("seating.print.button"))
  }

  private func printPlan() async {
    guard !isPreparing else { return }
    isPreparing = true
    defer { isPreparing = false }
    // Swift-Hinweis: Das PDF entsteht auf dem Main Actor (`ImageRenderer`). Die kurze Pause gibt SwiftUI vorher
    // Gelegenheit, den deaktivierten Knopf mit `ProgressView` zu zeichnen; sonst bliebe der alte Zustand stehen.
    try? await Task.sleep(for: .milliseconds(50))
    let data = makePDF()
    PDFPrinter.present(data, jobName: jobName, isLandscape: true)
  }
}
