import CoreGraphics
import FrontstageCore
import SwiftUI

/// Der Wiederherstellungscode in Vierergruppen, mit Drucken und Teilen (FR-29, UI-47).
struct RecoveryCodeView: View {
  let secret: RecoverySecret

  /// Größe der Gruppen; wächst mit der Schriftgröße des Systems.
  @ScaledMetric(relativeTo: .title2) private var groupWidth: CGFloat = 92

  // Swift-Hinweis: Explizit, weil ein privates `@ScaledMetric` den automatisch erzeugten Initialisierer privat macht.
  init(secret: RecoverySecret) { self.secret = secret }

  var body: some View {
    HiddenWhileMirrored {
      VStack(spacing: 16) {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: groupWidth), spacing: 8)], spacing: 8) {
          ForEach(Array(secret.codeGroups.enumerated()), id: \.offset) { index, group in
            VStack(spacing: 2) {
              Text(verbatim: "\(index + 1)")
                .font(.caption)
                .foregroundStyle(.secondary)
              Text(verbatim: group)
                .font(.title2.monospaced().weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.quaternary, in: .rect(cornerRadius: 10))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("encryption.code.group \(index + 1)"))
            // Einzeln vorlesen: „A7K2“ spräche VoiceOver sonst als Wort.
            .accessibilityValue(Text(verbatim: group.map(String.init).joined(separator: " ")))
          }
        }
        HStack(spacing: 12) {
          Button("encryption.code.print", systemImage: "printer") {
            PDFPrinter.present(
              RecoveryCodePrintout.pdfData(secret: secret), jobName: String(localized: "encryption.code.title"),
              isLandscape: false)
          }
          ShareLink(item: String(localized: "encryption.code.shareText \(secret.code)")) {
            Label("encryption.code.share", systemImage: "square.and.arrow.up")
          }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
      }
    }
    // Kein Fensterfoto in der Rückmeldung, solange der Code zu sehen ist (FR-17.4).
    .containsPersonalData()
  }
}

/// Hält Vertrauliches zurück, solange das Bild gespiegelt wird: Die Klasse sähe am Beamer mit. Zeigen geht dann nur ausdrücklich.
struct HiddenWhileMirrored<Content: View>: View {
  @ViewBuilder let content: () -> Content
  @State private var showsAnyway = false
  #if os(iOS)
    /// `nil`, bis das System es gemeldet hat; so lange bleibt der Inhalt verborgen.
    @State private var isCaptured: Bool?
  #endif

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

  private var isMirrored: Bool {
    #if os(iOS)
      // Am iPad kennt `SecondScreenState` nur das eigene Bild des Zweitbildschirms, nicht das Spiegeln durch das System.
      SecondScreenState.shared.isMirroring || isCaptured != false
    #else
      SecondScreenState.shared.isMirroring
    #endif
  }

  var body: some View {
    VStack(spacing: 0) { shown }
      #if os(iOS)
        .background { ScreenCaptureReader(isCaptured: $isCaptured) }
      #endif
  }

  @ViewBuilder private var shown: some View {
    if isMirrored && !showsAnyway {
      VStack(spacing: 12) {
        Label("encryption.mirrored.message", systemImage: "rectangle.on.rectangle")
          .multilineTextAlignment(.center)
        Button("encryption.mirrored.show") { showsAnyway = true }
          .buttonStyle(.bordered)
      }
      .frame(maxWidth: .infinity, minHeight: 160)
    } else {
      content()
    }
  }
}

/// Ausdruck des Codes: eine Seite A4 hoch, Schwarz auf Weiß.
///
/// Swift-Hinweis: `ImageRenderer` zeichnet eine SwiftUI-Ansicht in einen PDF-Kontext (Vektor, kein Bild); er ist an den Main Actor gebunden.
@MainActor enum RecoveryCodePrintout {
  /// A4 in Punkt (1/72 Zoll).
  static let pageSize = CGSize(width: 595, height: 842)

  static func pdfData(secret: RecoverySecret, date: Date = .now) -> Data {
    let renderer = ImageRenderer(
      content: RecoveryCodePage(groups: secret.codeGroups, date: date)
        .frame(width: pageSize.width, height: pageSize.height))
    renderer.proposedSize = ProposedViewSize(pageSize)
    let data = NSMutableData()
    renderer.render { _, draw in
      var mediaBox = CGRect(origin: .zero, size: pageSize)
      guard let consumer = CGDataConsumer(data: data as CFMutableData),
        let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
      else { return }
      context.beginPDFPage(nil)
      draw(context)
      context.endPDFPage()
      context.closePDF()
    }
    return data as Data
  }
}

private struct RecoveryCodePage: View {
  let groups: [String]
  let date: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text("encryption.print.title")
        .font(.system(size: 22, weight: .semibold))
      Text("encryption.print.message")
        .font(.system(size: 12))
        .fixedSize(horizontal: false, vertical: true)
      VStack(alignment: .leading, spacing: 8) {
        ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
          HStack(spacing: 16) {
            Text(verbatim: "\(index + 1)").font(.system(size: 12)).frame(width: 20, alignment: .trailing)
            Text(verbatim: group).font(.system(size: 24, weight: .semibold, design: .monospaced))
          }
        }
      }
      Text("encryption.print.date \(date.formatted(date: .long, time: .omitted))")
        .font(.system(size: 12))
      Spacer()
    }
    .foregroundStyle(.black)
    .padding(56)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(.white)
  }
}
