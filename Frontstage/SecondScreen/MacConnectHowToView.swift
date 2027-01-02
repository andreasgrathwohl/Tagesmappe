#if os(macOS)
  import SwiftUI

  /// Anleitung zum Verbinden eines Bildschirms am Mac (FR-11.6, FR-11.9), Inhalt des Popovers „So verbinden“ in der
  /// Stundenbühne: AirPlay in drei Schritten bis „Als separaten Bildschirm verwenden“, Kabel, Hinweis auf die
  /// automatische Erkennung. Gegenstück zu `ConnectHowToView` am iPad, gleicher Aufbau und gleiche Überschriften.
  /// Die Anleitung beschreibt den Weg nur; das Kontrollzentrum lässt sich nicht aus der App öffnen.
  struct MacConnectHowToView: View {
    @Environment(SecondScreenState.self) private var state
    @Environment(\.dismiss) private var dismiss

    /// Breite des Popovers; die Texte brechen darin um.
    private static let width: CGFloat = 320

    var body: some View {
      VStack(alignment: .leading, spacing: 14) {
        Text("secondScreen.howTo.title")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        section("secondScreen.howTo.airplay") {
          step(1, "secondScreen.howTo.mac.step1")
          step(2, "secondScreen.howTo.mac.step2")
          step(3, "secondScreen.howTo.mac.step3")
        }
        section("secondScreen.howTo.cable") {
          Text("secondScreen.howTo.mac.cableText")
        }
        Text("secondScreen.howTo.mac.autoDetect")
          .foregroundStyle(.secondary)
      }
      // Swift-Hinweis: `fixedSize(horizontal: false, vertical: true)` lässt Text bei fester Breite in die Höhe
      // wachsen, statt ihn mit „…“ abzuschneiden; das Popover übernimmt die so ermittelte Größe.
      .fixedSize(horizontal: false, vertical: true)
      .frame(width: Self.width, alignment: .leading)
      .padding(16)
      // Verbindung hergestellt → Anleitung wird überflüssig.
      .onChange(of: state.isConnected, initial: true) { _, connected in
        if connected { dismiss() }
      }
    }

    /// Abschnitt mit kleiner Überschrift wie die Abschnittsköpfe der Liste am iPad.
    private func section<Content: View>(
      _ title: LocalizedStringKey, @ViewBuilder content: () -> Content
    ) -> some View {
      VStack(alignment: .leading, spacing: 6) {
        Text(title)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityAddTraits(.isHeader)
        content()
      }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(verbatim: "\(number).").monospacedDigit().foregroundStyle(.secondary)
        Text(text)
      }
    }
  }
#endif
