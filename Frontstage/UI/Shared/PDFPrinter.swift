import SwiftUI

#if os(iOS)
  import UIKit
#elseif os(macOS)
  import AppKit
  import PDFKit
#endif

/// Öffnet den Druckdialog des Systems für ein fertiges PDF: am iPad und iPhone `UIPrintInteractionController`, am Mac
/// `NSPrintOperation` über PDFKit.
@MainActor enum PDFPrinter {
  /// `jobName` steht in der Druckerwarteschlange: nie Personennamen oder Geheimnisse.
  static func present(_ data: Data, jobName: String, isLandscape: Bool) {
    guard !data.isEmpty else { return }
    #if os(iOS)
      let info = UIPrintInfo(dictionary: nil)
      info.outputType = .general
      info.orientation = isLandscape ? .landscape : .portrait
      info.jobName = jobName
      let controller = UIPrintInteractionController.shared
      controller.printInfo = info
      controller.printingItem = data
      // Am iPad erscheint der Dialog ohne Bezugsrahmen als Blatt über dem Fenster.
      _ = controller.present(animated: true, completionHandler: nil)
    #elseif os(macOS)
      guard let document = PDFDocument(data: data) else { return }
      let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
      info.orientation = isLandscape ? .landscape : .portrait
      guard
        let operation = document.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true)
      else { return }
      operation.jobTitle = jobName
      if let window = NSApp.keyWindow ?? NSApp.mainWindow {
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
      } else {
        operation.run()
      }
    #endif
  }
}
