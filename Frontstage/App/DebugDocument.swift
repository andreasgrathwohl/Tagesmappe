#if DEBUG
  import CoreGraphics
  import CoreText
  import Foundation

  /// Erzeugtes PDF für die Bildschirmfotos: zwei Seiten A4 mit einer Zeile Text.
  enum DebugDocument {
    static func write(to url: URL) throws {
      var page = CGRect(x: 0, y: 0, width: 595, height: 842)
      guard let context = CGContext(url as CFURL, mediaBox: &page, nil) else { throw CocoaError(.fileWriteUnknown) }
      for number in 1...2 {
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Helvetica" as CFString, 28, nil)
        let text = NSAttributedString(
          string: "Arbeitsblatt Linsen – Seite \(number)",
          attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        context.textPosition = CGPoint(x: 60, y: 740)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        for row in 0..<8 {
          context.stroke(CGRect(x: 60, y: 660 - row * 70, width: 475, height: 1))
        }
        context.endPDFPage()
      }
      context.closePDF()
    }
  }
#endif
