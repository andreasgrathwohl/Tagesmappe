import SwiftUI

#if os(iOS)
  import UIKit
#elseif os(macOS)
  import AppKit
  import PDFKit
#endif

/// Knopf „Drucken …“ für einen Sitzplan (Nachtrag „Drucken“ zu Teilplan 28). Erzeugt zuerst das PDF
/// (`SeatingPrintout`) und öffnet dann den Druckdialog des Systems: am iPad `UIPrintInteractionController`, am Mac
/// `NSPrintOperation` über PDFKit. Während das PDF entsteht, ist der Knopf deaktiviert und zeigt einen `ProgressView`.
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
    guard !data.isEmpty else { return }
    present(data)
  }

  #if os(iOS)
    private func present(_ data: Data) {
      let info = UIPrintInfo(dictionary: nil)
      info.outputType = .general
      info.orientation = .landscape
      info.jobName = jobName
      let controller = UIPrintInteractionController.shared
      controller.printInfo = info
      controller.printingItem = data
      // Am iPad erscheint der Dialog ohne Bezugsrahmen als Blatt über dem Fenster.
      _ = controller.present(animated: true, completionHandler: nil)
    }
  #elseif os(macOS)
    private func present(_ data: Data) {
      guard let document = PDFDocument(data: data) else { return }
      let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
      info.orientation = .landscape
      guard
        let operation = document.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true)
      else { return }
      operation.jobTitle = jobName
      if let window = NSApp.keyWindow ?? NSApp.mainWindow {
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
      } else {
        operation.run()
      }
    }
  #endif
}
