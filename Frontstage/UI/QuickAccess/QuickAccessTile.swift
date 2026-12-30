#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Beschriftung einer Kachel im Schnellzugriff: Titel im Akzentton, darunter eine Zeile in Textfarbe. Ohne
  /// Zeilenbegrenzung – bei großer Schrift bricht der Text um, gekürzt wird nichts (UI-34).
  struct QuickAccessTileLabel: View {
    let title: String
    var subtitle: String?
    var systemImage: String?
    /// Hält oben rechts Platz für den Knopf „…“ frei, den die Kachel darüberlegt.
    var hasMenu = false

    /// Kantenlänge des Knopfs „…“, die Mindestgröße für Tippflächen.
    static let menuWidth: CGFloat = 44

    @Environment(\.themeStyle) private var style

    var body: some View {
      HStack(alignment: .firstTextBaseline, spacing: DayViewLayout.tileSpacing) {
        if let systemImage {
          Image(systemName: systemImage)
            .foregroundStyle(style.accent)
            .accessibilityHidden(true)
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: title)
            .scaledFont(.listTitle)
            .foregroundStyle(style.accent)
          if let subtitle {
            Text(verbatim: subtitle)
              .scaledFont(.listMeta, tabular: true)
              .foregroundStyle(style.text)
          }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
      }
      .padding(DayViewLayout.tilePadding)
      .padding(.trailing, hasMenu ? Self.menuWidth - DayViewLayout.tilePadding : 0)
      .frame(maxWidth: .infinity, minHeight: DayViewLayout.rowHeight, alignment: .topLeading)
      .contentShape(Rectangle())
    }
  }

  /// Abschnitt des Schnellzugriffs: Überschrift und Kacheln in einem Raster, das sich der Breite anpasst.
  struct QuickAccessSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    @Environment(\.themeStyle) private var style

    var body: some View {
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        Text(title)
          .scaledFont(.materialName)
          .foregroundStyle(style.text)
          .accessibilityAddTraits(.isHeader)
        LazyVGrid(
          columns: [
            GridItem(
              .adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
          ],
          alignment: .leading, spacing: DayViewLayout.tileSpacing
        ) {
          content()
        }
      }
    }
  }
#endif
