import FrontstageCore
import SwiftUI

/// Tätigkeiten als Kacheln mit Symbol in ihrer Farbe (UI-33): am iPhone die Vorschläge einer Lücke und die Uhr.
/// Das Symbol steht nie allein, das Wort trägt die Bedeutung (UI-11).
struct ActivityTileGrid: View {
  let activities: [WorkActivity]
  let fill: Color
  /// Ansage für VoiceOver je Tätigkeit, etwa „Korrektur eintragen, 9:35–11:45“.
  let accessibilityLabel: (WorkActivity) -> Text
  let action: @MainActor (WorkActivity) -> Void

  @Environment(\.themeStyle) private var style
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  /// Wächst mit der Schrift: aus drei Spalten werden zwei, dann eine, statt Wörter zu kürzen.
  @ScaledMetric(relativeTo: .subheadline) private var columnWidth: CGFloat = 100

  // Swift-Hinweis: Explizit, weil ein `private var` mit Anfangswert den erzeugten Initialisierer privat macht.
  init(
    activities: [WorkActivity], fill: Color, accessibilityLabel: @escaping (WorkActivity) -> Text,
    action: @escaping @MainActor (WorkActivity) -> Void
  ) {
    self.activities = activities
    self.fill = fill
    self.accessibilityLabel = accessibilityLabel
    self.action = action
  }

  /// Eine anpassende Spalte wird nie schmaler als ihr Minimum. Bei Bedienungshilfe-Größen wäre das breiter als der
  /// Bildschirm, deshalb dort eine Spalte.
  private var columns: [GridItem] {
    dynamicTypeSize.isAccessibilitySize
      ? [GridItem(.flexible(), spacing: 8)] : [GridItem(.adaptive(minimum: columnWidth), spacing: 8)]
  }

  var body: some View {
    LazyVGrid(columns: columns, spacing: 8) {
      ForEach(activities, id: \.self) { activity in
        Button {
          action(activity)
        } label: {
          VStack(spacing: 8) {
            Image(systemName: activity.systemImage)
              .font(.title2.weight(.medium))
              .foregroundStyle(activity.color(style))
              // Feste Höhe, damit die Wörter nebeneinander auf einer Linie stehen.
              .frame(minHeight: 30)
              .accessibilityHidden(true)
            Text(activity.shortTitle)
              .scaledFont(.action)
              .foregroundStyle(style.text)
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
          .padding(.horizontal, 6)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity, minHeight: 88)
        }
        .buttonStyle(ActivityTileButtonStyle(fill: fill))
        .accessibilityLabel(accessibilityLabel(activity))
        // Die Sprachsteuerung hört auf das sichtbare Wort und auf den vollen Namen.
        .accessibilityInputLabels([Text(activity.shortTitle), Text(activity.title)])
      }
    }
  }
}

/// Deckende Kachel mit Radius 16 (UI-10); gedrückt wie alle Knöpfe etwas blasser (UI-14).
private struct ActivityTileButtonStyle: ButtonStyle {
  let fill: Color

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous).fill(fill))
      .contentShape(RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous))
      .opacity(configuration.isPressed ? 0.7 : 1)
  }
}
